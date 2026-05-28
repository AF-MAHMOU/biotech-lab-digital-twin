const admin = require('firebase-admin');
const { getDeviceConfig } = require('./device-config');

// Initialize Firebase Admin SDK from GitHub secrets
try {
  if (!process.env.FIREBASE_SERVICE_ACCOUNT) {
    throw new Error('FIREBASE_SERVICE_ACCOUNT environment variable is not set');
  }

  const serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
  
  // Get database URL from environment
  let databaseURL = process.env.FIREBASE_DATABASE_URL;
  if (!databaseURL || databaseURL.trim() === '') {
    throw new Error('FIREBASE_DATABASE_URL environment variable is not set');
  }
  
  // Clean up the URL - remove quotes, whitespace, trailing slashes, and newlines
  databaseURL = databaseURL
    .trim()
    .replace(/^["']|["']$/g, '') // Remove surrounding quotes
    .replace(/\/+$/, '') // Remove trailing slashes
    .replace(/\s+/g, '') // Remove all whitespace/newlines
    .replace(/[\n\r]/g, ''); // Remove newlines
  
  // Validate URL format
  if (!databaseURL.startsWith('https://')) {
    throw new Error(`Invalid database URL: must start with https://. Got: ${databaseURL}`);
  }
  
  if (!databaseURL.includes('.firebasedatabase.app')) {
    throw new Error(`Invalid database URL: must contain .firebasedatabase.app. Got: ${databaseURL}`);
  }
  
  console.log(`📡 Using database URL: ${databaseURL}`);

  if (!admin.apps.length) {
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
      databaseURL: databaseURL,
    });
    console.log('✅ Firebase Admin initialized with service account credentials');
  }
} catch (error) {
  console.error('❌ Failed to initialize Firebase Admin:', error.message);
  if (error.message.includes('JSON')) {
    console.error('   Make sure FIREBASE_SERVICE_ACCOUNT is valid JSON');
  }
  if (error.message.includes('not set')) {
    console.error('   Make sure PREDICTIVE_MAINTENANCE_BOT secret is configured in GitHub');
  }
  process.exit(1);
}

let db;
try {
  db = admin.database();
} catch (error) {
  console.error('❌ Failed to get database reference:', error.message);
  process.exit(1);
}

// Analysis period: last 7 days
const ANALYSIS_DAYS = 7;
const ANALYSIS_MS = ANALYSIS_DAYS * 24 * 60 * 60 * 1000;

/**
 * Main function - runs predictive maintenance analysis
 */
async function main() {
  console.log('🔍 Predictive maintenance analysis started');
  console.log(`📅 Analyzing last ${ANALYSIS_DAYS} days of data`);
  
  try {
    // Get all organizations
    const orgsRef = db.ref('organizations');
    const orgsSnapshot = await orgsRef.once('value');
    
    if (!orgsSnapshot.exists()) {
      console.log('ℹ️ No organizations found - this is normal if no organizations are registered yet');
      return;
    }
    
    const organizations = orgsSnapshot.val();
    const orgIds = Object.keys(organizations);
    console.log(`🏢 Found ${orgIds.length} organizations`);
    
    // Process each organization
    const orgPromises = orgIds.map((orgId) => processOrganization(orgId));
    await Promise.all(orgPromises);
    
    console.log('✅ Predictive maintenance analysis finished');
  } catch (error) {
    console.error('❌ Error in predictive maintenance analysis:', error);
    process.exit(1);
  }
}

/**
 * Process all devices in an organization
 */
async function processOrganization(orgId) {
  try {
    // Get organization profile for logging
    const orgProfileRef = db.ref(`organizations/${orgId}/profile`);
    const orgProfileSnapshot = await orgProfileRef.once('value');
    const orgProfile = orgProfileSnapshot.val();
    const orgName = orgProfile?.name || 'Unknown Organization';
    
    console.log(`\n📊 Processing organization: ${orgName} (${orgId})`);
    
    // Get devices for this organization
    const devicesRef = db.ref(`organizations/${orgId}/devices`);
    const devicesSnapshot = await devicesRef.once('value');
    const devices = devicesSnapshot.val();
    
    if (!devices) {
      console.log(`   ℹ️ No devices found for ${orgName}`);
      return;
    }
    
    const deviceIds = Object.keys(devices);
    console.log(`   📊 Found ${deviceIds.length} devices in ${orgName}`);
    
    // Analyze each device (pass orgId for data collection)
    const analysisPromises = deviceIds.map((deviceId) =>
      analyzeDevice(deviceId, devices[deviceId], orgId)
    );
    
    await Promise.all(analysisPromises);
    console.log(`   ✅ Finished processing ${orgName}`);
  } catch (error) {
    console.error(`❌ Error processing organization ${orgId}:`, error);
  }
}

/**
 * Analyze a single device
 */
async function analyzeDevice(deviceId, deviceData, organizationId) {
  try {
    console.log(`\n📱 Analyzing device: ${deviceId}`);
    
    // Get device type from profile
    const deviceType = deviceData?.profile?.type || deviceData?.type || 'other';
    const deviceConfig = getDeviceConfig(deviceType);
    
    console.log(`   Type: ${deviceType}`);
    console.log(`   Sensors: ${deviceConfig.sensors.join(', ') || 'none'}`);
    
    // Collect data for analysis period
    const [timeseries, alerts] = await Promise.all([
      collectTimeseriesData(deviceId, ANALYSIS_DAYS, organizationId),
      collectAlerts(deviceId, ANALYSIS_DAYS, organizationId),
    ]);
    
    console.log(`   Timeseries samples: ${timeseries.length}`);
    console.log(`   Alerts: ${alerts.length}`);
    
    if (timeseries.length === 0 && alerts.length === 0) {
      console.log(`   ⚠️ No data available for analysis`);
      // Write default analytics (no data)
      // Note: This is a "soft unknown" - no data at all, so we default to neutral values
      // Compare with analyzeProbableFailures which uses strict validation (HI=0.0, RUL=0, confidence=0.0)
      await writeAnalytics(deviceId, [], {
        healthIndex: 0.5,
        rulDays: 180,
        confidence: 0.2,
        riskLevel: 'unknown',
        predictions: ['Not enough data for analysis'],
        lastAnalysis: Date.now(),
        modelVer: { anomaly: 'v2.0', rul: 'v2.0' },
        hiHistory: {},
        degradationRate: 0,
      });
      return;
    }
    
    // Run analysis
    const abnormalEvents = analyzeAbnormalBehavior(deviceId, deviceType, deviceConfig, timeseries, alerts);
    
    // Get previous analytics to calculate degradation rate
    let previousAnalytics = null;
    try {
      const analyticsRef = db.ref(`organizations/${organizationId}/analytics/${deviceId}/probable`);
      const analyticsSnapshot = await analyticsRef.once('value');
      previousAnalytics = analyticsSnapshot.val();
    } catch (error) {
      // No previous data - that's fine for first run
    }
    
    const probableData = analyzeProbableFailures(deviceId, deviceType, deviceConfig, timeseries, alerts, abnormalEvents, previousAnalytics);
    
    console.log(`   Abnormal events: ${abnormalEvents.length}`);
    console.log(`   Health index: ${probableData.healthIndex.toFixed(2)}`);
    console.log(`   Risk level: ${probableData.riskLevel}`);
    console.log(`   RUL: ${probableData.rulDays} days`);
    
    // Write results (idempotent - overwrites probable, cleans old abnormal events)
    await writeAnalytics(deviceId, abnormalEvents, probableData, organizationId);
    
  } catch (error) {
    console.error(`❌ Error analyzing device ${deviceId}:`, error);
  }
}

/**
 * Collect timeseries data for the last N days
 * Efficient: only reads data from the analysis period
 */
async function collectTimeseriesData(deviceId, days, organizationId) {
  try {
    const timeseriesRef = db.ref(`organizations/${organizationId}/timeseries/${deviceId}`);
    const snapshot = await timeseriesRef.once('value');
    const data = snapshot.val();
    
    if (!data) return [];
    
    const cutoffTime = Date.now() - (days * 24 * 60 * 60 * 1000);
    const allSamples = [];
    
    // Flatten timeseries structure: /timeseries/{deviceId}/{date}/{hour}/{minute}
    // Or: /timeseries/{deviceId}/{date}/{minuteKey}
    // Helper function to process a sample or bucket
    const processSampleOrBucket = (sampleData) => {
      if (!sampleData || typeof sampleData !== 'object') return;
      
      if (sampleData.timestamp) {
        // Direct sample
        const ts = normalizeTimestamp(sampleData.timestamp);
        if (ts >= cutoffTime) {
          allSamples.push({ ...sampleData, timestamp: ts });
        }
      } else if (sampleData.samples && Array.isArray(sampleData.samples)) {
        // Samples array
        sampleData.samples.forEach(sample => {
          if (sample && sample.timestamp) {
            const ts = normalizeTimestamp(sample.timestamp);
            if (ts >= cutoffTime) {
              allSamples.push({ ...sample, timestamp: ts });
            }
          }
        });
      }
    };
    
    Object.keys(data).forEach(date => {
      const dateData = data[date];
      if (!dateData || typeof dateData !== 'object') return;
      
      Object.keys(dateData).forEach(levelKey => {
        const levelData = dateData[levelKey];
        if (!levelData || typeof levelData !== 'object') return;
        
        // Check if this is nested (hour -> minute -> sample) or direct (minuteKey -> sample)
        const firstChildKey = Object.keys(levelData)[0];
        const maybeFirstChild = firstChildKey ? levelData[firstChildKey] : null;
        const isNested = maybeFirstChild && typeof maybeFirstChild === 'object' && 
                        (maybeFirstChild.timestamp || maybeFirstChild.samples);
        
        if (isNested) {
          // Case 1: Nested structure (hour -> minute -> sample)
          Object.keys(levelData).forEach(innerKey => {
            const sampleOrBucket = levelData[innerKey];
            processSampleOrBucket(sampleOrBucket);
          });
        } else {
          // Case 2: levelData itself is a sample/bucket (date -> minuteKey -> sample)
          processSampleOrBucket(levelData);
        }
      });
    });
    
    // Sort by timestamp (oldest first)
    return allSamples.sort((a, b) => a.timestamp - b.timestamp);
    
  } catch (error) {
    console.error(`   ⚠️ Error collecting timeseries for ${deviceId}:`, error.message);
    return [];
  }
}

/**
 * Collect alerts for the last N days
 */
async function collectAlerts(deviceId, days, organizationId) {
  try {
    const alertsRef = db.ref(`organizations/${organizationId}/alerts`);
    const snapshot = await alertsRef.once('value');
    const alerts = snapshot.val() || {};
    
    const cutoffTime = Date.now() - (days * 24 * 60 * 60 * 1000);
    
    return Object.entries(alerts)
      .filter(([alertId, alert]) => {
        if (alert.deviceId !== deviceId) return false;
        const ts = normalizeTimestamp(alert.timestamp);
        return ts >= cutoffTime;
      })
      .map(([alertId, alert]) => ({
        id: alertId,
        ...alert,
        timestamp: normalizeTimestamp(alert.timestamp),
      }))
      .sort((a, b) => b.timestamp - a.timestamp); // Most recent first
      
  } catch (error) {
    console.error(`   ⚠️ Error collecting alerts for ${deviceId}:`, error.message);
    return [];
  }
}

/**
 * Normalize timestamp to milliseconds
 */
function normalizeTimestamp(timestamp) {
  if (!timestamp) return Date.now();
  // If timestamp is too small (< year 2001 in milliseconds), assume it's in seconds
  if (timestamp < 946684800000) {
    return timestamp * 1000;
  }
  return timestamp;
}

/**
 * Analyze abnormal behavior
 * Returns array of abnormal events
 */
function analyzeAbnormalBehavior(deviceId, deviceType, deviceConfig, timeseries, alerts) {
  const events = [];
  const now = Date.now();
  
  if (timeseries.length === 0) return events;
  
  // 1. Temperature anomalies
  const tempEvents = analyzeTemperatureAnomalies(deviceId, deviceType, deviceConfig, timeseries);
  events.push(...tempEvents);
  
  // 2. Door anomalies
  const doorEvents = analyzeDoorAnomalies(deviceId, deviceType, deviceConfig, timeseries);
  events.push(...doorEvents);
  
  // 3. Sensor-specific anomalies
  const sensorEvents = analyzeSensorAnomalies(deviceId, deviceType, deviceConfig, timeseries);
  events.push(...sensorEvents);
  
  // 4. Cross-feature anomalies
  const crossEvents = analyzeCrossFeatureAnomalies(deviceId, deviceType, deviceConfig, timeseries);
  events.push(...crossEvents);
  
  // 5. Recovery time analysis
  const recoveryEvents = analyzeRecoveryTime(deviceId, deviceType, deviceConfig, timeseries);
  events.push(...recoveryEvents);
  
  // 6. Temperature variance trends
  const varianceEvents = analyzeVarianceTrends(deviceId, deviceType, deviceConfig, timeseries);
  events.push(...varianceEvents);
  
  // 7. Sensor aging / stuck behavior
  const agingEvents = analyzeSensorAging(deviceId, deviceType, deviceConfig, timeseries);
  events.push(...agingEvents);
  
  return events;
}

/**
 * Extract temperature value from a sample, handling nested objects and validating numbers
 */
function extractTemp(sample) {
  const raw = typeof sample.temperatureC === 'object' && sample.temperatureC
    ? sample.temperatureC.air
    : sample.temperatureC;
  return typeof raw === 'number' && !Number.isNaN(raw) ? raw : null;
}

/**
 * Analyze temperature anomalies
 */
function analyzeTemperatureAnomalies(deviceId, deviceType, deviceConfig, timeseries) {
  const events = [];
  const thresholds = deviceConfig.thresholds || {};
  
  if (!deviceConfig.sensors.includes('temperature')) return events;
  
  const temps = timeseries
    .map(s => extractTemp(s))
    .filter(t => t != null); // filters out both null and undefined
  
  if (temps.length === 0) return events;
  
  const avgTemp = temps.reduce((a, b) => a + b, 0) / temps.length;
  const minTemp = Math.min(...temps);
  const maxTemp = Math.max(...temps);
  const tempRange = maxTemp - minTemp;
  
  // Check for out-of-range temperatures
  if (thresholds.tempHigh !== undefined && maxTemp > thresholds.tempHigh) {
    events.push({
      type: 'temperature_high',
      severity: 'critical',
      message: `Temperature reached ${maxTemp.toFixed(1)}°C (critical threshold: ${thresholds.tempHigh}°C)`,
      timestamp: Date.now(),
      meta: {
        value: maxTemp,
        threshold: thresholds.tempHigh,
        deviceType: deviceType,
        average: avgTemp,
      },
    });
  }
  
  if (thresholds.tempWarning !== undefined && maxTemp > thresholds.tempWarning && maxTemp <= (thresholds.tempHigh || Infinity)) {
    events.push({
      type: 'temperature_high',
      severity: 'warning',
      message: `Temperature reached ${maxTemp.toFixed(1)}°C (warning threshold: ${thresholds.tempWarning}°C)`,
      timestamp: Date.now(),
      meta: {
        value: maxTemp,
        threshold: thresholds.tempWarning,
        deviceType: deviceType,
        average: avgTemp,
      },
    });
  }
  
  if (thresholds.tempLow !== undefined && minTemp < thresholds.tempLow) {
    events.push({
      type: 'temperature_low',
      severity: 'critical',
      message: `Temperature dropped to ${minTemp.toFixed(1)}°C (critical threshold: ${thresholds.tempLow}°C)`,
      timestamp: Date.now(),
      meta: {
        value: minTemp,
        threshold: thresholds.tempLow,
        deviceType: deviceType,
        average: avgTemp,
      },
    });
  }
  
  // Check for rapid temperature changes
  for (let i = 1; i < timeseries.length; i++) {
    const prevTemp = extractTemp(timeseries[i - 1]);
    const currTemp = extractTemp(timeseries[i]);
    
    if (prevTemp != null && currTemp != null) {
      const change = Math.abs(currTemp - prevTemp);
      const timeDiff = (timeseries[i].timestamp - timeseries[i - 1].timestamp) / (1000 * 60); // minutes
      
      if (timeDiff <= 5 && change > 2) {
        events.push({
          type: 'temperature_rapid_change',
          severity: 'warning',
          message: `Rapid temperature change: ${change.toFixed(1)}°C in ${timeDiff.toFixed(1)} minutes`,
          timestamp: timeseries[i].timestamp,
          meta: {
            change: change,
            timeDiff: timeDiff,
            deviceType: deviceType,
          },
        });
        break; // Only report once per analysis period
      }
    }
  }
  
  // Check for temperature instability (high variance)
  if (tempRange > (deviceConfig.analysis?.varianceBaseline || 1.0) * 2) {
    events.push({
      type: 'temperature_instability',
      severity: 'warning',
      message: `Temperature instability detected: range of ${tempRange.toFixed(1)}°C over analysis period`,
      timestamp: Date.now(),
      meta: {
        range: tempRange,
        baseline: deviceConfig.analysis?.varianceBaseline || 1.0,
        deviceType: deviceType,
      },
    });
  }
  
  return events;
}

/**
 * Analyze door anomalies
 */
function analyzeDoorAnomalies(deviceId, deviceType, deviceConfig, timeseries) {
  const events = [];
  const thresholds = deviceConfig.thresholds || {};
  
  if (!deviceConfig.sensors.includes('door')) return events;
  
  // Count door events
  let doorOpenCount = 0;
  let doorClosedCount = 0;
  let lastDoorStatus = null;
  let doorOpenStartTime = null;
  let maxDoorOpenDuration = 0;
  
  timeseries.forEach(sample => {
    const doorStatus = sample.doorStatus || (sample.door === 1 ? 'closed' : sample.door === 0 ? 'open' : null);
    
    if (doorStatus === 'open' || doorStatus === 'closed') {
      if (doorStatus !== lastDoorStatus) {
        if (doorStatus === 'open') {
          doorOpenCount++;
          doorOpenStartTime = sample.timestamp;
        } else {
          doorClosedCount++;
          if (doorOpenStartTime) {
            const duration = (sample.timestamp - doorOpenStartTime) / (1000 * 60); // minutes
            maxDoorOpenDuration = Math.max(maxDoorOpenDuration, duration);
            doorOpenStartTime = null;
          }
        }
        lastDoorStatus = doorStatus;
      }
    }
  });
  
  // Check for excessive door events
  const totalDoorEvents = doorOpenCount + doorClosedCount;
  const days = ANALYSIS_DAYS;
  const eventsPerDay = totalDoorEvents / days;
  
  if (eventsPerDay > 20) {
    events.push({
      type: 'door_excessive_events',
      severity: 'warning',
      message: `Excessive door activity: ${totalDoorEvents} events over ${days} days (${eventsPerDay.toFixed(1)} per day)`,
      timestamp: Date.now(),
      meta: {
        totalEvents: totalDoorEvents,
        eventsPerDay: eventsPerDay,
        deviceType: deviceType,
      },
    });
  }
  
  // Check for door open too long
  if (maxDoorOpenDuration > (thresholds.doorOpenMaxMinutes || 30)) {
    events.push({
      type: 'door_open_long',
      severity: 'warning',
      message: `Door was open for ${maxDoorOpenDuration.toFixed(1)} minutes (threshold: ${thresholds.doorOpenMaxMinutes || 30} minutes)`,
      timestamp: Date.now(),
      meta: {
        duration: maxDoorOpenDuration,
        threshold: thresholds.doorOpenMaxMinutes || 30,
        deviceType: deviceType,
      },
    });
  }
  
  return events;
}

/**
 * Analyze sensor-specific anomalies
 */
function analyzeSensorAnomalies(deviceId, deviceType, deviceConfig, timeseries) {
  const events = [];
  const thresholds = deviceConfig.thresholds || {};
  
  // Humidity (incubator)
  if (deviceConfig.sensors.includes('humidity')) {
    const humidities = timeseries
      .map(s => {
        const raw = s.humidity;
        return typeof raw === 'number' && !Number.isNaN(raw) ? raw : null;
      })
      .filter(h => h != null);
    if (humidities.length > 0) {
      const minHumidity = Math.min(...humidities);
      if (thresholds.humidityLow !== undefined && minHumidity < thresholds.humidityLow) {
        events.push({
          type: 'humidity_low',
          severity: 'warning',
          message: `Humidity dropped to ${minHumidity.toFixed(1)}% (threshold: ${thresholds.humidityLow}%)`,
          timestamp: Date.now(),
          meta: {
            value: minHumidity,
            threshold: thresholds.humidityLow,
            deviceType: deviceType,
          },
        });
      }
    }
  }
  
  // CO2 (incubator)
  if (deviceConfig.sensors.includes('co2')) {
    const co2s = timeseries
      .map(s => {
        const raw = s.co2Percent ?? s.co2; // Use ?? so 0 values are treated as valid
        return typeof raw === 'number' && !Number.isNaN(raw) ? raw : null;
      })
      .filter(c => c != null);
    if (co2s.length > 0) {
      const maxCO2 = Math.max(...co2s);
      const minCO2 = Math.min(...co2s);
      if (thresholds.co2High !== undefined && maxCO2 > thresholds.co2High) {
        events.push({
          type: 'co2_high',
          severity: 'warning',
          message: `CO₂ reached ${maxCO2.toFixed(1)}% (threshold: ${thresholds.co2High}%)`,
          timestamp: Date.now(),
          meta: {
            value: maxCO2,
            threshold: thresholds.co2High,
            deviceType: deviceType,
          },
        });
      }
      if (thresholds.co2Low !== undefined && minCO2 < thresholds.co2Low) {
        events.push({
          type: 'co2_low',
          severity: 'warning',
          message: `CO₂ dropped to ${minCO2.toFixed(1)}% (threshold: ${thresholds.co2Low}%)`,
          timestamp: Date.now(),
          meta: {
            value: minCO2,
            threshold: thresholds.co2Low,
            deviceType: deviceType,
          },
        });
      }
    }
  }
  
  // Vibration (centrifuge) - check both vibration and vibRms field names
  if (deviceConfig.sensors.includes('vibration')) {
    const vibrations = timeseries
      .map(s => {
        const raw = (typeof s.vibration === 'number' ? s.vibration : s.vibRms);
        return typeof raw === 'number' && !Number.isNaN(raw) ? raw : null;
      })
      .filter(v => v != null);
    if (vibrations.length > 0) {
      const maxVibration = Math.max(...vibrations);
      if (thresholds.vibrationHigh !== undefined && maxVibration > thresholds.vibrationHigh) {
        events.push({
          type: 'vibration_high',
          severity: 'critical',
          message: `Vibration reached ${maxVibration.toFixed(3)} (critical threshold: ${thresholds.vibrationHigh})`,
          timestamp: Date.now(),
          meta: {
            value: maxVibration,
            threshold: thresholds.vibrationHigh,
            deviceType: deviceType,
          },
        });
      } else if (thresholds.vibrationWarning !== undefined && maxVibration > thresholds.vibrationWarning) {
        events.push({
          type: 'vibration_high',
          severity: 'warning',
          message: `Vibration reached ${maxVibration.toFixed(3)} (warning threshold: ${thresholds.vibrationWarning})`,
          timestamp: Date.now(),
          meta: {
            value: maxVibration,
            threshold: thresholds.vibrationWarning,
            deviceType: deviceType,
          },
        });
      }
    }
  }
  
  // Voltage (microscope)
  if (deviceConfig.sensors.includes('voltage')) {
    const voltages = timeseries
      .map(s => {
        const raw = s.voltage;
        return typeof raw === 'number' && !Number.isNaN(raw) ? raw : null;
      })
      .filter(v => v != null);
    if (voltages.length > 0) {
      const minVoltage = Math.min(...voltages);
      const maxVoltage = Math.max(...voltages);
      if (thresholds.voltageLow !== undefined && minVoltage < thresholds.voltageLow) {
        events.push({
          type: 'voltage_low',
          severity: 'warning',
          message: `Voltage dropped to ${minVoltage.toFixed(1)}V (threshold: ${thresholds.voltageLow}V)`,
          timestamp: Date.now(),
          meta: {
            value: minVoltage,
            threshold: thresholds.voltageLow,
            deviceType: deviceType,
          },
        });
      }
      if (thresholds.voltageHigh !== undefined && maxVoltage > thresholds.voltageHigh) {
        events.push({
          type: 'voltage_high',
          severity: 'warning',
          message: `Voltage reached ${maxVoltage.toFixed(1)}V (threshold: ${thresholds.voltageHigh}V)`,
          timestamp: Date.now(),
          meta: {
            value: maxVoltage,
            threshold: thresholds.voltageHigh,
            deviceType: deviceType,
          },
        });
      }
    }
  }
  
  return events;
}

/**
 * Analyze cross-feature anomalies
 */
function analyzeCrossFeatureAnomalies(deviceId, deviceType, deviceConfig, timeseries) {
  const events = [];
  
  // Door + Temperature correlation
  if (deviceConfig.sensors.includes('door') && deviceConfig.sensors.includes('temperature')) {
    let doorOpenWithTempIssue = false;
    
    for (let i = 0; i < timeseries.length; i++) {
      const sample = timeseries[i];
      const doorStatus = sample.doorStatus || (sample.door === 1 ? 'closed' : sample.door === 0 ? 'open' : null);
      const temp = extractTemp(sample);
      
      if (doorStatus === 'open' && temp != null) {
        const thresholds = deviceConfig.thresholds || {};
        const normalRange = deviceConfig.normalTempRange || deviceConfig.temperatureRange;
        
        if (normalRange) {
          const isOutOfRange = temp > normalRange.max || temp < normalRange.min;
          if (isOutOfRange) {
            doorOpenWithTempIssue = true;
            break;
          }
        }
      }
    }
    
    if (doorOpenWithTempIssue) {
      events.push({
        type: 'door_temp_correlation',
        severity: 'warning',
        message: 'Door open events correlated with temperature out of range. Hardware may be weakening.',
        timestamp: Date.now(),
        meta: {
          deviceType: deviceType,
        },
      });
    }
  }
  
  // Temperature + Humidity correlation (incubator)
  if (deviceType === 'incubator' && deviceConfig.sensors.includes('temperature') && deviceConfig.sensors.includes('humidity')) {
    const temps = timeseries
      .map(s => extractTemp(s))
      .filter(t => t != null);
    const humidities = timeseries
      .map(s => {
        const raw = s.humidity;
        return typeof raw === 'number' && !Number.isNaN(raw) ? raw : null;
      })
      .filter(h => h != null);
    
    if (temps.length > 10 && humidities.length > 10) {
      // Check if humidity drops when temp is high
      let correlationIssues = 0;
      const thresholds = deviceConfig.thresholds || {};
      const tempWarn = thresholds.tempWarning ?? thresholds.tempHigh ?? 38.0;
      const humidityLow = thresholds.humidityLow ?? 80;
      
      for (let i = 0; i < Math.min(temps.length, humidities.length); i++) {
        const temp = temps[i];
        const humidity = humidities[i];
        
        if (temp > tempWarn && humidity < humidityLow) {
          correlationIssues++;
        }
      }
      
      if (correlationIssues > 5) {
        events.push({
          type: 'temp_humidity_correlation',
          severity: 'warning',
          message: 'Temperature and humidity correlation issues detected. Control system may be degrading.',
          timestamp: Date.now(),
          meta: {
            deviceType: deviceType,
            correlationIssues: correlationIssues,
          },
        });
      }
    }
  }
  
  return events;
}

/**
 * Analyze recovery time after disturbances
 */
function analyzeRecoveryTime(deviceId, deviceType, deviceConfig, timeseries) {
  const events = [];
  const thresholds = deviceConfig.thresholds || {};
  const baseline = deviceConfig.analysis?.recoveryTimeBaseline || 10;
  
  if (!deviceConfig.sensors.includes('temperature') || !deviceConfig.sensors.includes('door')) {
    return events;
  }
  
  const normalRange = deviceConfig.normalTempRange || deviceConfig.temperatureRange;
  if (!normalRange) return events;
  
  // Find door open events and measure recovery time
  const recoveryTimes = [];
  let doorOpenTime = null;
  let worstTemp = null;
  
  for (let i = 0; i < timeseries.length; i++) {
    const sample = timeseries[i];
    const doorStatus = sample.doorStatus || (sample.door === 1 ? 'closed' : sample.door === 0 ? 'open' : null);
    const temp = extractTemp(sample);
    
    if (doorStatus === 'open') {
      if (!doorOpenTime) {
        doorOpenTime = sample.timestamp;
        worstTemp = temp;
      } else if (temp != null) {
        // Track worst temperature during door open
        if (worstTemp == null || (temp > worstTemp && deviceType === 'freezer') || (temp < worstTemp && deviceType === 'incubator')) {
          worstTemp = temp;
        }
      }
    } else if (doorStatus === 'closed' && doorOpenTime) {
      // Door closed - measure recovery time
      if (worstTemp != null) {
        let recoveryTime = null;
        for (let j = i; j < timeseries.length; j++) {
          const laterSample = timeseries[j];
          const laterTemp = extractTemp(laterSample);
          
          if (laterTemp != null) {
            const isInRange = laterTemp >= normalRange.min && laterTemp <= normalRange.max;
            if (isInRange) {
              recoveryTime = (laterSample.timestamp - doorOpenTime) / (1000 * 60); // minutes
              recoveryTimes.push(recoveryTime);
              break;
            }
          }
        }
      }
      doorOpenTime = null;
      worstTemp = null;
    }
  }
  
  if (recoveryTimes.length > 0) {
    const avgRecoveryTime = recoveryTimes.reduce((a, b) => a + b, 0) / recoveryTimes.length;
    const maxRecoveryTime = Math.max(...recoveryTimes);
    
    if (avgRecoveryTime > baseline * 1.4) {
      const increasePercent = ((avgRecoveryTime - baseline) / baseline * 100).toFixed(0);
      events.push({
        type: 'recovery_time_increased',
        severity: 'warning',
        message: `Recovery time after door opening has increased by ${increasePercent}% (avg: ${avgRecoveryTime.toFixed(1)} min, baseline: ${baseline} min). Cooling/heating performance may be degrading.`,
        timestamp: Date.now(),
        meta: {
          averageRecoveryTime: avgRecoveryTime,
          maxRecoveryTime: maxRecoveryTime,
          baseline: baseline,
          increasePercent: parseFloat(increasePercent),
          deviceType: deviceType,
        },
      });
    }
  }
  
  return events;
}

/**
 * Analyze temperature variance trends
 */
function analyzeVarianceTrends(deviceId, deviceType, deviceConfig, timeseries) {
  const events = [];
  
  if (!deviceConfig.sensors.includes('temperature')) return events;
  
  const temps = timeseries
    .map(s => extractTemp(s))
    .filter(t => t != null);
  
  if (temps.length < 20) return events; // Need enough data
  
  // Calculate standard deviation
  const avg = temps.reduce((a, b) => a + b, 0) / temps.length;
  const variance = temps.reduce((sum, t) => sum + Math.pow(t - avg, 2), 0) / temps.length;
  const stdDev = Math.sqrt(variance);
  
  const baseline = deviceConfig.analysis?.varianceBaseline || 1.0;
  
  // If variance is significantly higher than baseline, it's a sign of instability
  if (stdDev > baseline * 1.5) {
    events.push({
      type: 'temperature_variance_high',
      severity: 'warning',
      message: `Temperature variance is high (std dev: ${stdDev.toFixed(2)}°C, baseline: ${baseline}°C). This may indicate early instability.`,
      timestamp: Date.now(),
      meta: {
        stdDev: stdDev,
        baseline: baseline,
        deviceType: deviceType,
      },
    });
  }
  
  return events;
}

/**
 * Analyze sensor aging / stuck behavior
 */
function analyzeSensorAging(deviceId, deviceType, deviceConfig, timeseries) {
  const events = [];
  
  // Check each sensor for flatline or quantization
  const sensorsToCheck = ['temperature', 'humidity', 'co2', 'o2', 'vibration', 'voltage'];
  
  sensorsToCheck.forEach(sensor => {
    if (!deviceConfig.sensors.includes(sensor)) return;
    
    const values = timeseries
      .map(s => {
        let raw;
        if (sensor === 'temperature') {
          raw = extractTemp(s);
          if (raw == null) return null; // extractTemp returns null for invalid, so return early
        } else if (sensor === 'vibration') {
          raw = (typeof s.vibration === 'number' ? s.vibration : s.vibRms);
        } else {
          raw = s[sensor] ?? s[`${sensor}Percent`]; // Use ?? so 0 values are treated as valid
        }
        return typeof raw === 'number' && !Number.isNaN(raw) ? raw : null;
      })
      .filter(v => v != null);
    
    if (values.length < 50) return; // Need enough data
    
    // Check for flatline (value barely moves)
    const uniqueValues = new Set(values.map(v => Math.round(v * 100) / 100)); // Round to 2 decimals
    const valueRange = Math.max(...values) - Math.min(...values);
    
    // If we have many samples but very few unique values, sensor might be stuck
    if (uniqueValues.size < values.length * 0.1 && valueRange < 0.1) {
      events.push({
        type: 'sensor_stuck',
        severity: 'warning',
        message: `${sensor.charAt(0).toUpperCase() + sensor.slice(1)} sensor readings have been nearly constant for ${ANALYSIS_DAYS} days. Sensor may be aging or stuck.`,
        timestamp: Date.now(),
        meta: {
          sensor: sensor,
          uniqueValues: uniqueValues.size,
          totalSamples: values.length,
          valueRange: valueRange,
          deviceType: deviceType,
        },
      });
    }
    
    // Check for quantization (jumps only between specific values - ADC issues)
    if (uniqueValues.size > 5 && uniqueValues.size < 20) {
      const sortedValues = Array.from(uniqueValues).sort((a, b) => a - b);
      const differences = [];
      for (let i = 1; i < sortedValues.length; i++) {
        differences.push(sortedValues[i] - sortedValues[i - 1]);
      }
      
      // If differences are very regular, it's likely quantization
      const avgDiff = differences.reduce((a, b) => a + b, 0) / differences.length;
      const isRegular = differences.every(d => Math.abs(d - avgDiff) < avgDiff * 0.1);
      
      if (isRegular && avgDiff > 0.01) {
        events.push({
          type: 'sensor_quantization',
          severity: 'info',
          message: `${sensor.charAt(0).toUpperCase() + sensor.slice(1)} sensor shows quantization patterns. ADC may be degrading.`,
          timestamp: Date.now(),
          meta: {
            sensor: sensor,
            quantizationStep: avgDiff,
            deviceType: deviceType,
          },
        });
      }
    }
  });
  
  return events;
}

/**
 * Analyze probable failures
 * Returns health index, RUL, risk level, predictions
 */
function analyzeProbableFailures(deviceId, deviceType, deviceConfig, timeseries, alerts, abnormalEvents, previousAnalytics) {
  const now = Date.now();
  const last48h = now - (48 * 60 * 60 * 1000);
  const last24h = now - (24 * 60 * 60 * 1000);
  
  // ========================================
  // 1. DATA QUALITY CHECK (Strict "unknown" handling)
  // ========================================
  const minSamplesRequired = 20;
  const maxDataAge = 48 * 60 * 60 * 1000; // 48 hours
  
  const recentSamples = timeseries.filter(s => s.timestamp >= (now - maxDataAge));
  const lastSampleTime = timeseries.length > 0 ? Math.max(...timeseries.map(s => s.timestamp)) : 0;
  const dataAge = now - lastSampleTime;
  
  if (timeseries.length < minSamplesRequired || dataAge > maxDataAge) {
    // Note: This is a "strict unknown" - we actively invalidate predictions when data quality is insufficient
    // Compare with analyzeDevice which uses "soft unknown" (HI=0.5, RUL=180) when there's no data at all
    return {
      healthIndex: 0.0,
      rulDays: 0,
      confidence: 0.0,
      riskLevel: 'unknown',
      predictions: ['Not enough recent data for reliable analysis'],
      lastAnalysis: Date.now(),
      modelVer: {
        anomaly: 'v2.0',
        rul: 'v2.0',
      },
      hiHistory: {},
      degradationRate: 0,
    };
  }
  
  // ========================================
  // 2. COUNT ANOMALIES (with recency weighting)
  // ========================================
  let nCriticalAlerts = 0;
  let nWarningAlerts = 0;
  let nTempOutOfRange = 0;
  let nDoorIssues = 0;
  let nVibrationHigh = 0;
  let nSensorFailures = 0;
  let nHumidityIssues = 0;
  let nCo2Issues = 0;
  let nVoltageIssues = 0;
  
  // Count alerts with recency weighting
  alerts.forEach(alert => {
    const isRecent = alert.timestamp >= last48h;
    const weight = isRecent ? 2 : 1; // Double-weight recent alerts
    
    if (alert.severity === 'critical') {
      nCriticalAlerts += weight;
    } else if (alert.severity === 'warning') {
      nWarningAlerts += weight;
    }
  });
  
  // Count abnormal events with recency weighting
  abnormalEvents.forEach(event => {
    const isRecent = event.timestamp >= last48h;
    const weight = isRecent ? 2 : 1;
    
    if (event.type.includes('temperature') && (event.type.includes('high') || event.type.includes('low'))) {
      nTempOutOfRange += weight;
    } else if (event.type.includes('door')) {
      nDoorIssues += weight;
    } else if (event.type.includes('vibration')) {
      nVibrationHigh += weight;
    } else if (event.type.includes('humidity')) {
      nHumidityIssues += weight;
    } else if (event.type.includes('co2') || event.type.includes('o2')) {
      nCo2Issues += weight;
    } else if (event.type.includes('voltage')) {
      nVoltageIssues += weight;
    } else if (event.type.includes('sensor') && (event.type.includes('stuck') || event.type.includes('aging'))) {
      nSensorFailures += weight;
    }
  });
  
  // ========================================
  // 3. CALCULATE HEALTH INDEX (from counts)
  // ========================================
  let healthIndex = 1.0;
  
  // Apply penalties with caps to avoid dropping to 0 too aggressively
  healthIndex -= 0.15 * Math.min(nCriticalAlerts, 5);
  healthIndex -= 0.08 * Math.min(nWarningAlerts, 10);
  healthIndex -= 0.05 * Math.min(nTempOutOfRange, 10);
  healthIndex -= 0.05 * Math.min(nDoorIssues, 10);
  healthIndex -= 0.08 * Math.min(nSensorFailures, 5);
  healthIndex -= 0.03 * Math.min(nVibrationHigh, 5);
  healthIndex -= 0.03 * Math.min(nHumidityIssues, 5);
  healthIndex -= 0.03 * Math.min(nCo2Issues, 5);
  healthIndex -= 0.03 * Math.min(nVoltageIssues, 5);
  
  // Cap at [0.0, 1.0]
  healthIndex = Math.max(0.0, Math.min(1.0, healthIndex));
  
  // ========================================
  // 4. CALCULATE DEGRADATION RATE (from hiHistory)
  // ========================================
  let degradationRate = 0;
  
  if (previousAnalytics && previousAnalytics.hiHistory) {
    const hiHistory = previousAnalytics.hiHistory;
    const dates = Object.keys(hiHistory).sort();
    
    if (dates.length >= 2) {
      // Calculate slope from last 2-4 weeks
      const recentDates = dates.slice(-4); // Last 4 weeks
      const his = recentDates.map(d => hiHistory[d]).filter(h => h !== null && h !== undefined);
      
      if (his.length >= 2) {
        // Simple linear regression: slope = (y2 - y1) / (x2 - x1)
        // x is week number, y is health index
        const n = his.length;
        let sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0;
        
        his.forEach((hi, idx) => {
          const x = idx + 1; // Week number (1, 2, 3, ...)
          sumX += x;
          sumY += hi;
          sumXY += x * hi;
          sumX2 += x * x;
        });
        
        const slope = (n * sumXY - sumX * sumY) / (n * sumX2 - sumX * sumX);
        degradationRate = slope; // Per week (negative = degrading)
      }
    }
  }
  
  // ========================================
  // 5. CALCULATE RUL (combine current HI + trend)
  // ========================================
  const BASE_RUL = 180;
  let rulDays = healthIndex * BASE_RUL;
  
  // If we have degradation rate, adjust RUL based on trend
  if (degradationRate < 0) {
    // Health is going down - calculate when it will hit critical (0.3)
    const weeksToCritical = (healthIndex - 0.3) / Math.abs(degradationRate || 0.01);
    const trendRul = Math.max(30, weeksToCritical * 7); // Convert weeks to days
    rulDays = Math.min(rulDays, trendRul);
  }
  
  // Clamp RUL to reasonable range
  rulDays = Math.max(30, Math.min(365, Math.round(rulDays)));
  
  // ========================================
  // 6. DETERMINE RISK LEVEL (HI + RUL)
  // ========================================
  const hasCriticalAnomalies = nCriticalAlerts > 0 || abnormalEvents.some(e => e.severity === 'critical');
  const manyWarnings = nWarningAlerts > 5 || abnormalEvents.filter(e => e.severity === 'warning').length > 5;
  
  let riskLevel = 'low';
  if (rulDays < 30 || healthIndex < 0.4 || hasCriticalAnomalies) {
    riskLevel = 'critical';
  } else if (rulDays < 60 || healthIndex < 0.6 || manyWarnings) {
    riskLevel = 'high';
  } else if (healthIndex < 0.8) {
    riskLevel = 'medium';
  } else {
    riskLevel = 'low';
  }
  
  // ========================================
  // 7. GENERATE STRUCTURED PREDICTIONS
  // ========================================
  const predictions = [];
  
  // Temperature issues
  if (nTempOutOfRange > 0) {
    if (deviceType === 'freezer') {
      predictions.push('Temperature instability detected: possible compressor performance degradation');
    } else if (deviceType === 'incubator') {
      predictions.push('Temperature control issues: heating/cooling system may need calibration');
    } else {
      predictions.push('Temperature out of normal range: check environmental controls');
    }
  }
  
  // Door issues
  if (nDoorIssues > 0) {
    if (abnormalEvents.some(e => e.type.includes('excessive'))) {
      predictions.push('Excessive door openings: loading/unloading behavior may affect stability');
    } else if (abnormalEvents.some(e => e.type.includes('open_long'))) {
      predictions.push('Door open duration exceeds normal limits: check door mechanism and seals');
    } else {
      predictions.push('Door sensor anomalies detected: verify door status reporting');
    }
  }
  
  // Sensor failures
  if (nSensorFailures > 0) {
    predictions.push('Sensor degradation detected: readings may be unreliable');
  }
  
  // Vibration issues
  if (nVibrationHigh > 0 && deviceType === 'centrifuge') {
    predictions.push('High vibration levels: mechanical components may need inspection');
  }
  
  // Humidity/CO2 issues (incubator)
  if (deviceType === 'incubator') {
    if (nHumidityIssues > 0) {
      predictions.push('Humidity control issues: water reservoir or humidity sensor may need attention');
    }
    if (nCo2Issues > 0) {
      predictions.push('CO₂ concentration anomalies: gas control system may need calibration');
    }
  }
  
  // Voltage issues (microscope)
  if (nVoltageIssues > 0 && deviceType === 'microscope') {
    predictions.push('Voltage fluctuations detected: power supply stability may be compromised');
  }
  
  // Recovery time issues
  if (abnormalEvents.some(e => e.type.includes('recovery'))) {
    if (deviceType === 'freezer') {
      predictions.push('Extended recovery time after door opening: cooling performance may be degrading');
    } else if (deviceType === 'incubator') {
      predictions.push('Extended recovery time after door opening: heating/cooling system efficiency may be reduced');
    }
  }
  
  // Temperature variance
  if (abnormalEvents.some(e => e.type.includes('variance') || e.type.includes('instability'))) {
    predictions.push('Temperature variance above baseline: control system stability may be declining');
  }
  
  // Critical alerts
  if (hasCriticalAnomalies) {
    predictions.push('Critical issues detected: immediate attention required');
  }
  
  // Multiple warnings
  if (manyWarnings && !hasCriticalAnomalies) {
    predictions.push('Multiple warnings detected: device performance may be degrading');
  }
  
  // Good health
  if (healthIndex >= 0.8 && predictions.length === 0) {
    predictions.push('All systems normal');
  }
  
  // Fallback if no predictions
  if (predictions.length === 0) {
    predictions.push('Device operating within normal parameters');
  }
  
  // ========================================
  // 8. UPDATE HEALTH INDEX HISTORY
  // ========================================
  const today = new Date().toISOString().split('T')[0];
  let hiHistory = {};
  
  // Preserve previous history (keep last 8 weeks)
  if (previousAnalytics && previousAnalytics.hiHistory) {
    const oldHistory = previousAnalytics.hiHistory;
    const dates = Object.keys(oldHistory).sort();
    const recentDates = dates.slice(-8); // Keep last 8 weeks
    
    recentDates.forEach(date => {
      hiHistory[date] = oldHistory[date];
    });
  }
  
  // Add today's health index
  hiHistory[today] = healthIndex;
  
  // Calculate confidence based on data quality
  let confidence = 0.5;
  if (timeseries.length >= 100 && recentSamples.length >= 20) {
    confidence = 0.9;
  } else if (timeseries.length >= 50 && recentSamples.length >= 10) {
    confidence = 0.7;
  } else if (timeseries.length >= 20) {
    confidence = 0.5;
  }
  
  return {
    healthIndex: parseFloat(healthIndex.toFixed(2)),
    rulDays: rulDays,
    confidence: parseFloat(confidence.toFixed(2)),
    riskLevel: riskLevel,
    predictions: predictions,
    lastAnalysis: Date.now(),
    modelVer: {
      anomaly: 'v2.0',
      rul: 'v2.0',
    },
    hiHistory: hiHistory,
    degradationRate: parseFloat(degradationRate.toFixed(4)),
  };
}

/**
 * Write analytics results to Firebase
 * Idempotent: overwrites probable, cleans old abnormal events
 */
async function writeAnalytics(deviceId, abnormalEvents, probableData, organizationId) {
  try {
    const analyticsRef = db.ref(`organizations/${organizationId}/analytics/${deviceId}`);
    
    // 1. Write probable failures (overwrite - last run wins)
    await analyticsRef.child('probable').set(probableData);
    
    // 2. Clean old abnormal events
    // Strategy: Keep events older than analysis period (7 days), but replace all events from the last 7 days
    // This preserves historical context while avoiding duplicates within the current analysis window
    // Alternative: await abnormalRef.remove() to delete all and only keep latest run's events
    const abnormalRef = analyticsRef.child('abnormal');
    const oldSnapshot = await abnormalRef.once('value');
    const oldEvents = oldSnapshot.val() || {};
    
    // Delete old events from this analysis period (last 7 days)
    const cutoffTime = Date.now() - ANALYSIS_MS;
    const eventsToDelete = [];
    Object.keys(oldEvents).forEach(eventId => {
      const event = oldEvents[eventId];
      const eventTime = normalizeTimestamp(event.timestamp);
      if (eventTime >= cutoffTime) {
        eventsToDelete.push(eventId);
      }
    });
    
    // Delete old events from the analysis period
    const deletePromises = eventsToDelete.map(eventId => abnormalRef.child(eventId).remove());
    await Promise.all(deletePromises);
    
    // 3. Write new abnormal events with deterministic IDs
    const writePromises = abnormalEvents.map(event => {
      // Deterministic ID: date + type + hash of message
      const date = new Date(event.timestamp).toISOString().split('T')[0];
      const typeHash = event.type.substring(0, 10);
      const messageHash = event.message.substring(0, 20).replace(/[^a-zA-Z0-9]/g, '');
      const eventId = `${date}_${typeHash}_${messageHash}`.toLowerCase();
      
      return abnormalRef.child(eventId).set(event);
    });
    
    await Promise.all(writePromises);
    
    console.log(`   ✅ Analytics written for ${deviceId}`);
    
  } catch (error) {
    console.error(`   ❌ Error writing analytics for ${deviceId}:`, error.message);
  }
}

// Run the main function
main()
  .then(() => {
    console.log('✅ Script completed successfully');
    process.exit(0);
  })
  .catch((error) => {
    console.error('❌ Script failed:', error);
    console.error('Error stack:', error.stack);
    process.exit(1);
  });

