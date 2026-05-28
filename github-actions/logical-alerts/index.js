const admin = require('firebase-admin');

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
  
  // Validate URL format - must be a valid Firebase Realtime Database URL
  if (!databaseURL.startsWith('https://')) {
    throw new Error(`Invalid database URL: must start with https://. Got: ${databaseURL}`);
  }
  
  if (!databaseURL.includes('.firebasedatabase.app')) {
    throw new Error(`Invalid database URL: must contain .firebasedatabase.app. Got: ${databaseURL}`);
  }
  
  // Extract the path portion (after .app) and check for invalid characters there
  // Dots are allowed in domain names, but not in paths
  const urlParts = databaseURL.split('.firebasedatabase.app');
  if (urlParts.length > 1 && urlParts[1]) {
    const pathPortion = urlParts[1];
    // Check for invalid characters in the path portion only
    if (/[#\$\[\]]/.test(pathPortion)) {
      throw new Error(`Invalid database URL: path contains invalid characters (#, $, [, ]). URL should be just the base URL without paths. Got: ${databaseURL}`);
    }
  }
  
  // Validate it's a proper URL format
  try {
    new URL(databaseURL);
  } catch (e) {
    throw new Error(`Invalid database URL format: ${databaseURL}. Error: ${e.message}`);
  }
  
  console.log(`📡 Using database URL: ${databaseURL}`);

  if (!admin.apps.length) {
    // Initialize Admin SDK - it should automatically bypass security rules
    // when using service account credentials with proper IAM permissions
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
      databaseURL: databaseURL,
    });
    console.log('✅ Firebase Admin initialized with service account credentials');
    console.log('   Admin SDK should bypass security rules with service account credentials');
  }
} catch (error) {
  console.error('❌ Failed to initialize Firebase Admin:', error.message);
  if (error.message.includes('JSON')) {
    console.error('   Make sure FIREBASE_SERVICE_ACCOUNT is valid JSON');
  }
  if (error.message.includes('not set')) {
    console.error('   Make sure LOGICAL_ALERTS_BOT secret is configured in GitHub');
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

/**
 * Main function - runs logical alert checks
 */
async function main() {
  console.log('🔍 Logical alerts cron started');
  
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
    
    console.log('✅ Logical alerts cron finished');
  } catch (error) {
    console.error('❌ Error in logical alert checks:', error);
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
    
    // Check each device (pass orgId for alert creation)
    const checkPromises = deviceIds.map((deviceId) =>
      checkDeviceConditions(db, deviceId, devices[deviceId], orgId)
    );
    
    await Promise.all(checkPromises);
    console.log(`   ✅ Finished processing ${orgName}`);
  } catch (error) {
    console.error(`❌ Error processing organization ${orgId}:`, error);
  }
}

/**
 * Check all logical conditions for a specific device
 */
async function checkDeviceConditions(db, deviceId, deviceData, organizationId) {
  try {
    const liveData = deviceData?.liveData;
    if (!liveData) {
      return; // No live data available
    }
    
    // 1. Check door conditions
    await checkDoorConditions(db, deviceId, deviceData, liveData, organizationId);
    
    // 2. Check temperature conditions
    await checkTemperatureConditions(db, deviceId, deviceData, liveData, organizationId);
    
    // 3. Check for missing data
    await checkMissingData(db, deviceId, deviceData, liveData, organizationId);
    
    // 4. Check device type specific conditions
    await checkDeviceTypeSpecificConditions(db, deviceId, deviceData, liveData, organizationId);
    
    // 5. Check if device has never sent telemetry
    await checkNeverSeenDevices(db, deviceId, deviceData, organizationId);
    
    // 6. Check clock drift
    await checkClockDrift(db, deviceId, deviceData, liveData, organizationId);
    
    // 7. Check for stuck sensors
    await checkSensorStuck(db, deviceId, deviceData, organizationId);
    
    // 8. Check door sensor consistency
    await checkDoorSensorConsistency(db, deviceId, deviceData, organizationId);
    
    // 9. Check telemetry rate anomalies
    await checkTelemetryRateAnomalies(db, deviceId, deviceData, liveData, organizationId);
    
    // 10. Check if liveData exists but no timeseries (pipeline bug)
    await checkLiveDataWithoutTimeseries(db, deviceId, deviceData, liveData, organizationId);
    
  } catch (error) {
    console.error(`❌ Error checking device ${deviceId}:`, error);
  }
}

/**
 * Check door-related conditions
 */
async function checkDoorConditions(db, deviceId, deviceData, liveData, organizationId) {
  const doorStatus = liveData.doorStatus;
  const timestamp = liveData.timestamp;
  
  if (!doorStatus || !timestamp) return;
  
  // Normalize timestamp - handle both seconds and milliseconds
  const timestampMs = timestamp < 1000000000000 ? timestamp * 1000 : timestamp;
  const now = Date.now(); // Current time in milliseconds
  const timeSinceUpdate = Math.floor((now - timestampMs) / 1000); // Convert to seconds for comparison
  
  const doorOpenThreshold = 30 * 60; // 30 minutes in seconds
  const doorClosedThreshold = 4 * 24 * 60 * 60; // 4 days in seconds
  
  // Check if door is open too long
  if (doorStatus.toLowerCase() === 'open' && timeSinceUpdate >= doorOpenThreshold) {
    const minutes = Math.floor(timeSinceUpdate / 60);
    await createAlert(db, deviceId, deviceData, {
      type: 'door_open_too_long',
      severity: 'warning',
      message: `Door has been open for ${minutes} minutes. This may affect device performance.`,
    }, organizationId);
  }
  
  // Check if door closed too long
  if (doorStatus.toLowerCase() === 'closed' && timeSinceUpdate >= doorClosedThreshold) {
    const days = Math.floor(timeSinceUpdate / 86400);
    await createAlert(db, deviceId, deviceData, {
      type: 'door_closed_too_long',
      severity: 'warning',
      message: `Door has been closed for ${days} days. Device may not be in use or sensor may be faulty.`,
    }, organizationId);
  }
}

/**
 * Check temperature conditions
 */
async function checkTemperatureConditions(db, deviceId, deviceData, liveData, organizationId) {
  const temperature = liveData.temperatureC;
  if (temperature === undefined || temperature === null) return;
  
  const config = deviceData?.config;
  const deviceType = deviceData?.profile?.type?.toLowerCase() || deviceData?.type?.toLowerCase();
  
  // Get temperature range from config or defaults
  let minTemp;
  let maxTemp;
  
  if (config?.tMin && config?.tMax && config.tMin !== 0 && config.tMax !== 0) {
    minTemp = config.tMin;
    maxTemp = config.tMax;
  } else {
    // Use device type defaults
    switch (deviceType) {
      case 'freezer':
        minTemp = -86.0;
        maxTemp = -60.0;
        break;
      case 'incubator':
        minTemp = 35.0;
        maxTemp = 42.0;
        break;
      case 'centrifuge':
        minTemp = 0.0;
        maxTemp = 40.0;
        break;
      case 'microscope':
        minTemp = 15.0;
        maxTemp = 35.0;
        break;
      default:
        minTemp = -50.0;
        maxTemp = 50.0;
    }
  }
  
  // Check if temperature is out of range
  if (temperature < minTemp || temperature > maxTemp) {
    await createAlert(db, deviceId, deviceData, {
      type: 'temperature_out_of_range',
      severity: 'critical',
      message: `Temperature (${temperature.toFixed(1)}°C) is outside range (${minTemp}°C - ${maxTemp}°C).`,
    }, organizationId);
  }
  
  // Freezer-specific: Check if temperature too high
  if (deviceType === 'freezer' && temperature > -20) {
    await createAlert(db, deviceId, deviceData, {
      type: 'freezer_temperature_high',
      severity: 'critical',
      message: `Freezer temperature (${temperature.toFixed(1)}°C) is critically high. Contents may be compromised.`,
    }, organizationId);
  }
}

/**
 * Check for missing data
 */
async function checkMissingData(db, deviceId, deviceData, liveData, organizationId) {
  const timestamp = liveData.timestamp;
  if (!timestamp) {
    await createAlert(db, deviceId, deviceData, {
      type: 'no_data',
      severity: 'critical',
      message: 'No telemetry data received from device. Device may be offline or malfunctioning.',
    }, organizationId);
    return;
  }
  
  // Normalize timestamp - handle both seconds and milliseconds
  const timestampMs = timestamp < 1000000000000 ? timestamp * 1000 : timestamp;
  const now = Date.now(); // Current time in milliseconds
  const timeSinceLastData = Math.floor((now - timestampMs) / 1000); // Convert to seconds for comparison
  const expectedInterval = deviceData?.config?.dataIntervalSeconds || 30;
  const noDataThreshold = 60 * 60; // 1 hour
  
  // If no data for longer than expected interval + threshold
  if (timeSinceLastData >= (expectedInterval * 2 + noDataThreshold)) {
    const hours = Math.floor(timeSinceLastData / 3600);
    await createAlert(db, deviceId, deviceData, {
      type: 'data_missing',
      severity: 'warning',
      message: `No telemetry data received for ${hours} hours. Expected interval: ${expectedInterval}s.`,
    }, organizationId);
  }
}

/**
 * Check device type specific conditions
 */
async function checkDeviceTypeSpecificConditions(db, deviceId, deviceData, liveData, organizationId) {
  const deviceType = deviceData?.profile?.type?.toLowerCase() || deviceData?.type?.toLowerCase();
  
  switch (deviceType) {
    case 'incubator':
      await checkIncubatorConditions(db, deviceId, deviceData, liveData, organizationId);
      break;
    case 'centrifuge':
      await checkCentrifugeConditions(db, deviceId, deviceData, liveData, organizationId);
      break;
    // Add more device types as needed
  }
}

/**
 * Check incubator-specific conditions
 */
async function checkIncubatorConditions(db, deviceId, deviceData, liveData, organizationId) {
  // Check CO2 levels
  if (liveData.co2Percent !== undefined && liveData.co2Percent !== null) {
    const co2 = liveData.co2Percent;
    if (co2 < 3.0 || co2 > 7.0) {
      await createAlert(db, deviceId, deviceData, {
        type: 'incubator_co2_out_of_range',
        severity: 'warning',
        message: `CO₂ level (${co2.toFixed(1)}%) is outside optimal range (3-7%). Cell culture may be affected.`,
      }, organizationId);
    }
  }
  
  // Check humidity
  if (liveData.humidity !== undefined && liveData.humidity !== null) {
    const humidity = liveData.humidity;
    if (humidity < 80 || humidity > 95) {
      await createAlert(db, deviceId, deviceData, {
        type: 'incubator_humidity_out_of_range',
        severity: 'warning',
        message: `Humidity (${humidity.toFixed(1)}%) is outside optimal range (80-95%).`,
      }, organizationId);
    }
  }
}

/**
 * Check centrifuge-specific conditions
 */
async function checkCentrifugeConditions(db, deviceId, deviceData, liveData, organizationId) {
  // Check vibration
  if (liveData.vibRms !== undefined && liveData.vibRms !== null) {
    const vibration = liveData.vibRms;
    if (vibration > 50) {
      await createAlert(db, deviceId, deviceData, {
        type: 'centrifuge_high_vibration',
        severity: 'warning',
        message: `Centrifuge vibration (${vibration.toFixed(1)}) is unusually high. Device may need maintenance.`,
      }, organizationId);
    }
  }
}

/**
 * Create an alert if it doesn't already exist
 */
async function createAlert(db, deviceId, deviceData, alertData, organizationId) {
  try {
    // Check if alert already exists (organization-scoped)
    const alertsRef = db.ref(`organizations/${organizationId}/alerts`);
    const existingAlertsSnapshot = await alertsRef
      .orderByChild('deviceId')
      .equalTo(deviceId)
      .once('value');
    
    const existingAlerts = existingAlertsSnapshot.val() || {};
    const typeKeyword = alertData.type.split('_').join(' ').toLowerCase();
    
    // Check if similar alert already exists
    const existingAlert = Object.values(existingAlerts).find((alert) => 
      alert.status === 'active' && 
      (alert.message.toLowerCase().includes(typeKeyword) || 
       alert.message.toLowerCase().includes(alertData.type.split('_')[0].toLowerCase()))
    );
    
    if (existingAlert) {
      return; // Alert already exists
    }
    
    // Create new alert
    const newAlertRef = alertsRef.push();
    await newAlertRef.set({
      deviceId: deviceId,
      deviceName: deviceData?.profile?.name || deviceData?.name || deviceId,
      message: alertData.message,
      severity: alertData.severity,
      timestamp: Date.now(), // Current time in milliseconds (consistent with telemetry)
      status: 'active',
      type: alertData.type,
      source: 'logical', // Distinguish from telemetry alerts
    });
    
    console.log(`✅ Created alert for ${deviceId}: ${alertData.type}`);
  } catch (error) {
    console.error(`❌ Error creating alert for ${deviceId}:`, error);
  }
}

/**
 * Check if device has never sent any telemetry
 */
async function checkNeverSeenDevices(db, deviceId, deviceData, organizationId) {
  try {
    const tsRef = db.ref(`organizations/${organizationId}/timeseries/${deviceId}`).limitToFirst(1);
    const snap = await tsRef.once('value');
    
    if (!snap.exists()) {
      await createAlert(db, deviceId, deviceData, {
        type: 'device_never_seen',
        severity: 'warning',
        message: 'Device is registered but has never sent any telemetry. Check ESP configuration / network.',
      }, organizationId);
    }
  } catch (error) {
    console.error(`❌ Error checking never seen device ${deviceId}:`, error);
  }
}

/**
 * Check for clock drift - device timestamp differs significantly from server time
 */
async function checkClockDrift(db, deviceId, deviceData, liveData, organizationId) {
  try {
    if (!liveData.timestamp) return;
    
    // Normalize timestamp
    const tsMs = liveData.timestamp < 1000000000000
      ? liveData.timestamp * 1000
      : liveData.timestamp;
    
    const now = Date.now();
    const diffMs = tsMs - now; // positive → device ahead
    const toleranceMs = 5 * 60 * 1000; // 5 minutes
    
    if (Math.abs(diffMs) > toleranceMs) {
      const mins = Math.round(Math.abs(diffMs) / 60000);
      await createAlert(db, deviceId, deviceData, {
        type: 'device_clock_drift',
        severity: 'warning',
        message: `Device clock differs from server time by ~${mins} minutes. Device timestamping may be incorrect (check RTC / NTP).`,
      }, organizationId);
    }
  } catch (error) {
    console.error(`❌ Error checking clock drift for ${deviceId}:`, error);
  }
}

/**
 * Check for stuck sensors - readings that haven't changed for a long time
 */
async function checkSensorStuck(db, deviceId, deviceData, organizationId) {
  try {
    const tsRef = db.ref(`organizations/${organizationId}/timeseries/${deviceId}`);
    const snap = await tsRef
      .orderByChild('timestamp')
      .limitToLast(200)
      .once('value');
    
    const ts = snap.val();
    if (!ts) return;
    
    const points = Object.values(ts);
    
    const sensors = [
      { key: 'temperatureC', label: 'Temperature' },
      { key: 'humidity', label: 'Humidity' },
      { key: 'co2Percent', label: 'CO₂' },
      { key: 'o2Percent', label: 'O₂' },
      { key: 'vibRms', label: 'Vibration' },
    ];
    
    for (const sensor of sensors) {
      const values = points
        .map(p => p[sensor.key])
        .filter(v => typeof v === 'number');
      
      if (values.length < 10) continue;
      
      const avg = values.reduce((a, b) => a + b, 0) / values.length;
      const variance = values.reduce((s, v) => s + Math.pow(v - avg, 2), 0) / values.length;
      
      // If variance is very low, sensor is likely stuck
      if (variance < 0.01) {
        await createAlert(db, deviceId, deviceData, {
          type: 'sensor_stuck',
          severity: 'warning',
          message: `${sensor.label} readings have been basically unchanged (variance: ${variance.toFixed(4)}). Sensor or ESP firmware may be stuck.`,
        }, organizationId);
        break; // Only alert once per device
      }
    }
  } catch (error) {
    console.error(`❌ Error checking stuck sensors for ${deviceId}:`, error);
  }
}

/**
 * Check door sensor consistency - if door always says closed but temperature fluctuates
 */
async function checkDoorSensorConsistency(db, deviceId, deviceData, organizationId) {
  try {
    const now = Date.now();
    const sinceSeconds = Math.floor((now - 60 * 60 * 1000) / 1000); // last 1 hour in seconds
    
    const tsRef = db.ref(`organizations/${organizationId}/timeseries/${deviceId}`);
    const snap = await tsRef
      .orderByChild('timestamp')
      .startAt(sinceSeconds)
      .once('value');
    
    const ts = snap.val();
    if (!ts) return;
    
    const points = Object.values(ts).sort((a, b) => {
      // Timeseries timestamps are in seconds
      const aTs = a.timestamp || 0;
      const bTs = b.timestamp || 0;
      return aTs - bTs;
    });
    
    const doorStatuses = points
      .map(p => (p.doorStatus || '').toLowerCase())
      .filter(Boolean);
    
    if (doorStatuses.length === 0) return;
    
    const allClosed = doorStatuses.every(s => s === 'closed');
    if (!allClosed) return; // Door has been open, so sensor is working
    
    const temps = points
      .map(p => p.temperatureC)
      .filter(v => typeof v === 'number');
    
    if (temps.length < 5) return;
    
    const minT = Math.min(...temps);
    const maxT = Math.max(...temps);
    const range = maxT - minT;
    
    // If temperature fluctuates significantly but door always closed, sensor may be faulty
    if (range > 5) {
      await createAlert(db, deviceId, deviceData, {
        type: 'door_sensor_inconsistent',
        severity: 'warning',
        message: `Door sensor reports always closed, but temperature fluctuates by ${range.toFixed(1)}°C as if the door is being opened. Door sensor or wiring may be faulty.`,
      }, organizationId);
    }
  } catch (error) {
    console.error(`❌ Error checking door sensor consistency for ${deviceId}:`, error);
  }
}

/**
 * Check telemetry rate anomalies - too fast (spam) or too slow vs config
 */
async function checkTelemetryRateAnomalies(db, deviceId, deviceData, liveData, organizationId) {
  try {
    const config = deviceData?.config;
    const expectedInterval = config?.dataIntervalSeconds || 30;
    
    if (!liveData.timestamp) return;
    
    // Get last 10-20 points to calculate average interval
    const tsRef = db.ref(`organizations/${organizationId}/timeseries/${deviceId}`);
    const snap = await tsRef
      .orderByChild('timestamp')
      .limitToLast(20)
      .once('value');
    
    const ts = snap.val();
    if (!ts) return;
    
    // Timeseries timestamps are stored in seconds
    const points = Object.values(ts)
      .map(p => ({
        timestamp: (p.timestamp || 0) * 1000, // Convert to milliseconds for comparison
      }))
      .sort((a, b) => a.timestamp - b.timestamp);
    
    if (points.length < 5) return;
    
    // Calculate average interval between points
    const intervals = [];
    for (let i = 1; i < points.length; i++) {
      intervals.push(points[i].timestamp - points[i - 1].timestamp);
    }
    
    const avgInterval = intervals.reduce((a, b) => a + b, 0) / intervals.length / 1000; // Convert to seconds
    
    // Check if too fast (spam) - less than 50% of expected interval
    if (avgInterval < expectedInterval * 0.5) {
      await createAlert(db, deviceId, deviceData, {
        type: 'telemetry_spam',
        severity: 'warning',
        message: `Telemetry rate is too high (avg: ${avgInterval.toFixed(1)}s, expected: ${expectedInterval}s). Firmware may be stuck in a tight loop.`,
      }, organizationId);
    }
    
    // Check if too slow but not fully offline - more than 3x expected interval
    if (avgInterval > expectedInterval * 3 && avgInterval < 3600) { // Less than 1 hour (otherwise it's just offline)
      await createAlert(db, deviceId, deviceData, {
        type: 'telemetry_rate_low',
        severity: 'warning',
        message: `Telemetry rate is lower than expected (avg: ${avgInterval.toFixed(1)}s, expected: ${expectedInterval}s). ESP may be skipping sends.`,
      }, organizationId);
    }
  } catch (error) {
    console.error(`❌ Error checking telemetry rate for ${deviceId}:`, error);
  }
}

/**
 * Check if device has liveData but no recent timeseries (pipeline bug)
 */
async function checkLiveDataWithoutTimeseries(db, deviceId, deviceData, liveData, organizationId) {
  try {
    if (!liveData.timestamp) return;
    
    // Normalize timestamp
    const liveDataTs = liveData.timestamp < 1000000000000
      ? liveData.timestamp * 1000
      : liveData.timestamp;
    
    const now = Date.now();
    const timeSinceLiveData = now - liveDataTs;
    
    // If liveData is recent (within last hour)
    if (timeSinceLiveData < 60 * 60 * 1000) {
      // Check if timeseries has data in the same time window
      // Timeseries timestamps are in seconds
      const tsRef = db.ref(`organizations/${organizationId}/timeseries/${deviceId}`);
      const liveDataTsSeconds = Math.floor(liveDataTs / 1000);
      const snap = await tsRef
        .orderByChild('timestamp')
        .startAt(liveDataTsSeconds - 60) // Last minute in seconds
        .once('value');
      
      if (!snap.exists()) {
        await createAlert(db, deviceId, deviceData, {
          type: 'pipeline_bug',
          severity: 'warning',
          message: 'Device has recent liveData but no corresponding timeseries entries. Firmware or backend pipeline may have a bug.',
        }, organizationId);
      }
    }
  } catch (error) {
    console.error(`❌ Error checking liveData vs timeseries for ${deviceId}:`, error);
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

