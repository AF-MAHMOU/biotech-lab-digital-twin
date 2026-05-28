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
    console.error('   Make sure LOGS_GENERATION_BOT secret is configured in GitHub');
  }
  process.exit(1);
}

const db = admin.database();

/**
 * Get device type from timeseries data structure
 */
function getDeviceTypeFromTimeseries(data) {
  if (data.humidity != null || data.co2Percent != null) {
    return 'incubator';
  } else if (data.temperatureC && typeof data.temperatureC === 'object' || data.vibRms != null) {
    return 'freezer';
  }
  return 'unknown';
}

/**
 * Detect temperature change between two readings
 */
function detectTemperatureChange(current, previous, deviceType) {
  let currentTemp, previousTemp;
  
  if (deviceType === 'freezer' && current.temperatureC && typeof current.temperatureC === 'object') {
    currentTemp = current.temperatureC.air || 0.0;
    previousTemp = previous.temperatureC && typeof previous.temperatureC === 'object' 
      ? (previous.temperatureC.air || 0.0)
      : (previous.temperatureC || 0.0);
  } else {
    currentTemp = current.temperatureC || 0.0;
    previousTemp = previous.temperatureC || 0.0;
  }
  
  const change = currentTemp - previousTemp;
  const absChange = Math.abs(change);
  
  if (absChange >= 2.0) { // Significant temperature change
    return `Temperature ${change > 0 ? 'increased' : 'decreased'} by ${absChange.toFixed(1)}°C`;
  }
  
  return null;
}

/**
 * Detect humidity change (incubator only)
 */
function detectHumidityChange(current, previous) {
  const currentHumidity = current.humidity;
  const previousHumidity = previous.humidity;
  
  if (currentHumidity == null || previousHumidity == null) return null;
  
  const change = currentHumidity - previousHumidity;
  const absChange = Math.abs(change);
  
  if (absChange >= 10.0) { // Major humidity change
    return `Humidity ${change > 0 ? 'increased' : 'decreased'} by ${absChange.toFixed(1)}%`;
  }
  
  return null;
}

/**
 * Detect CO2 change (incubator only)
 */
function detectCO2Change(current, previous) {
  const currentCO2 = current.co2Percent;
  const previousCO2 = previous.co2Percent;
  
  if (currentCO2 == null || previousCO2 == null) return null;
  
  const change = currentCO2 - previousCO2;
  const absChange = Math.abs(change);
  
  if (absChange >= 2.0) { // Major CO2 change
    return `CO₂ ${change > 0 ? 'increased' : 'decreased'} by ${absChange.toFixed(1)}%`;
  }
  
  return null;
}

/**
 * Detect vibration change (freezer only)
 */
function detectVibrationChange(current, previous) {
  const currentVib = current.vibRms;
  const previousVib = previous.vibRms;
  
  if (currentVib == null || previousVib == null) return null;
  
  const change = currentVib - previousVib;
  const absChange = Math.abs(change);
  
  if (absChange >= 0.050) { // Major vibration change (0.05g)
    return `Vibration ${change > 0 ? 'increased' : 'decreased'} by ${(absChange * 1000).toFixed(0)}mg`;
  }
  
  return null;
}

/**
 * Generate logs from device timeseries data
 */
async function generateLogsFromDevice(deviceId, deviceName, timeseriesData) {
  const logs = [];
  
  if (timeseriesData.length < 2) {
    return logs; // Need at least 2 entries to detect changes
  }
  
  const deviceType = getDeviceTypeFromTimeseries(timeseriesData[0]);
  
  // Analyze consecutive readings for major changes
  for (let i = 1; i < timeseriesData.length; i++) {
    const current = timeseriesData[i];
    const previous = timeseriesData[i - 1];
    
    const timestamp = current.timestamp || Date.now();
    
    // Door state changes
    if (current.door !== undefined && previous.door !== undefined && current.door !== previous.door) {
      logs.push({
        id: `door_action_${deviceId}_${timestamp}`,
        timestamp: timestamp,
        message: current.door === 1 ? 'Door closed' : 'Door opened',
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: deviceName,
      });
    }
    
    // Temperature changes
    const tempChange = detectTemperatureChange(current, previous, deviceType);
    if (tempChange) {
      logs.push({
        id: `temp_action_${deviceId}_${timestamp}`,
        timestamp: timestamp,
        message: tempChange,
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: deviceName,
      });
    }
    
    // Humidity changes (incubator only)
    const humidityChange = detectHumidityChange(current, previous);
    if (humidityChange) {
      logs.push({
        id: `humidity_action_${deviceId}_${timestamp}`,
        timestamp: timestamp,
        message: humidityChange,
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: deviceName,
      });
    }
    
    // CO2 changes (incubator only)
    const co2Change = detectCO2Change(current, previous);
    if (co2Change) {
      logs.push({
        id: `co2_action_${deviceId}_${timestamp}`,
        timestamp: timestamp,
        message: co2Change,
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: deviceName,
      });
    }
    
    // Vibration changes (freezer only)
    const vibrationChange = detectVibrationChange(current, previous);
    if (vibrationChange) {
      logs.push({
        id: `vibration_action_${deviceId}_${timestamp}`,
        timestamp: timestamp,
        message: vibrationChange,
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: deviceName,
      });
    }
    
    // Status changes (online/offline)
    if (current.status && previous.status && current.status !== previous.status) {
      const statusMessage = current.status === 'online' ? 'Device came online' : 'Device went offline';
      logs.push({
        id: `status_${deviceId}_${timestamp}`,
        timestamp: timestamp,
        message: statusMessage,
        type: 'system_action',
        userId: 'system',
        userName: 'System',
        deviceId: deviceName,
      });
    }
  }
  
  return logs;
}

/**
 * Get timeseries data for a device
 */
async function getTimeseriesData(deviceId, startTime, endTime, organizationId) {
  try {
    const timeseriesRef = db.ref(`organizations/${organizationId}/timeseries/${deviceId}`);
    const snapshot = await timeseriesRef.once('value');
    
    if (!snapshot.exists()) {
      return [];
    }
    
    const data = snapshot.val();
    const entries = [];
    
    // Flatten the nested structure: timeseries/{deviceId}/{YYYYMMDD}/{HHmm}/...
    // Example: timeseries/{deviceId}/{YYYYMMDD}/{HHmm}/...
    for (const dateKey in data) {
      // dateKey is in format "YYYYMMDD" (e.g., "20251116")
      const dateData = data[dateKey];
      
      for (const minuteKey in dateData) {
        // minuteKey is in format "HHmm" (e.g., "0751" = 07:51)
        const entry = dateData[minuteKey];
        
        if (!entry || typeof entry !== 'object') {
          continue;
        }
        
        // Normalize timestamp (handle both seconds and milliseconds)
        let entryTime = entry.timestamp;
        if (entryTime) {
          // If timestamp is in seconds (less than year 2001 in ms), convert to milliseconds
          if (entryTime < 946684800000) {
            entryTime = entryTime * 1000;
          }
        } else {
          // Parse from dateKey and minuteKey if no timestamp
          // dateKey: "20251116", minuteKey: "0751"
          const year = parseInt(dateKey.substring(0, 4));
          const month = parseInt(dateKey.substring(4, 6)) - 1; // JS months are 0-indexed
          const day = parseInt(dateKey.substring(6, 8));
          const hour = parseInt(minuteKey.substring(0, 2));
          const minute = parseInt(minuteKey.substring(2, 4));
          entryTime = new Date(year, month, day, hour, minute).getTime();
        }
        
        // Filter by time range (convert to milliseconds if needed)
        const startMs = startTime < 946684800000 ? startTime * 1000 : startTime;
        const endMs = endTime < 946684800000 ? endTime * 1000 : endTime;
        
        if (entryTime >= startMs && entryTime <= endMs) {
          entries.push({
            ...entry,
            timestamp: entryTime,
          });
        }
      }
    }
    
    // Sort by timestamp
    entries.sort((a, b) => a.timestamp - b.timestamp);
    
    return entries;
  } catch (error) {
    console.error(`❌ Error getting timeseries data for ${deviceId}:`, error.message);
    return [];
  }
}

/**
 * Check if log already exists
 */
async function logExists(logId, organizationId) {
  try {
    const logRef = db.ref(`organizations/${organizationId}/logs/${logId}`);
    const snapshot = await logRef.once('value');
    return snapshot.exists();
  } catch (error) {
    console.error(`❌ Error checking if log exists ${logId}:`, error.message);
    return false;
  }
}

/**
 * Save log to Firebase
 */
async function saveLog(log, organizationId) {
  try {
    // Check if log already exists to avoid duplicates
    const exists = await logExists(log.id, organizationId);
    if (exists) {
      return false; // Skip duplicate
    }
    
    const logRef = db.ref(`organizations/${organizationId}/logs/${log.id}`);
    await logRef.set(log);
    return true;
  } catch (error) {
    console.error(`❌ Error saving log ${log.id}:`, error.message);
    return false;
  }
}

/**
 * Main function
 */
async function main() {
  console.log('🚀 Starting logs generation...');
  
  try {
    // Get all organizations
    const orgsRef = db.ref('organizations');
    const orgsSnapshot = await orgsRef.once('value');
    
    if (!orgsSnapshot.exists()) {
      console.log('⚠️ No organizations found');
      return;
    }
    
    const organizations = orgsSnapshot.val();
    const orgIds = Object.keys(organizations);
    console.log(`🏢 Found ${orgIds.length} organizations`);
    
    // Get timeseries data for last 24 hours (to catch all recent changes)
    // This ensures we don't miss data even if the script runs less frequently
    const now = Date.now();
    const twentyFourHoursAgo = now - (24 * 60 * 60 * 1000);
    
    let totalLogsGenerated = 0;
    let totalLogsSaved = 0;
    
    // Process each organization
    for (const orgId of orgIds) {
      try {
        const orgProfileRef = db.ref(`organizations/${orgId}/profile`);
        const orgProfileSnapshot = await orgProfileRef.once('value');
        const orgProfile = orgProfileSnapshot.val();
        const orgName = orgProfile?.name || 'Unknown Organization';
        
        console.log(`\n📊 Processing organization: ${orgName} (${orgId})`);
        
        // Get devices for this organization
        const devicesRef = db.ref(`organizations/${orgId}/devices`);
        const devicesSnapshot = await devicesRef.once('value');
        
        if (!devicesSnapshot.exists()) {
          console.log(`   ⚠️ No devices found for ${orgName}`);
          continue;
        }
        
        const devices = devicesSnapshot.val();
        const deviceIds = Object.keys(devices);
        
        console.log(`   📱 Found ${deviceIds.length} devices in ${orgName}`);
        
        for (const deviceId of deviceIds) {
      try {
        const device = devices[deviceId];
        const deviceName = device.profile?.name || device.profile?.model || `Device ${deviceId}`;
        
          console.log(`   🔍 Processing ${deviceName} (${deviceId})...`);
          
          // Get recent timeseries data (last 24 hours)
          const timeseriesData = await getTimeseriesData(deviceId, twentyFourHoursAgo, now, orgId);
        
          if (timeseriesData.length < 2) {
            console.log(`      ⏭️  Not enough timeseries data (${timeseriesData.length} entries)`);
            continue;
          }
          
          console.log(`      📊 Found ${timeseriesData.length} timeseries entries`);
          
          // Generate logs from timeseries changes
          const logs = await generateLogsFromDevice(deviceId, deviceName, timeseriesData);
          
          console.log(`      📝 Generated ${logs.length} logs`);
          totalLogsGenerated += logs.length;
          
          // Save logs to Firebase (organization-scoped)
          for (const log of logs) {
            const saved = await saveLog(log, orgId);
            if (saved) {
              totalLogsSaved++;
            }
          }
          
          if (logs.length > 0) {
            console.log(`      ✅ Saved ${logs.length} new logs`);
          }
        } catch (error) {
          console.error(`   ❌ Error processing device ${deviceId}:`, error.message);
        }
      }
      
      console.log(`   ✅ Finished processing ${orgName}`);
    } catch (error) {
      console.error(`❌ Error processing organization ${orgId}:`, error);
    }
  }
    
    console.log(`\n✅ Logs generation complete!`);
    console.log(`   Generated: ${totalLogsGenerated} logs`);
    console.log(`   Saved: ${totalLogsSaved} new logs`);
    
  } catch (error) {
    console.error('❌ Fatal error:', error.message);
    process.exit(1);
  }
}

// Run the script
main()
  .then(() => {
    console.log('✨ Script completed successfully');
    process.exit(0);
  })
  .catch((error) => {
    console.error('💥 Script failed:', error);
    process.exit(1);
  });

