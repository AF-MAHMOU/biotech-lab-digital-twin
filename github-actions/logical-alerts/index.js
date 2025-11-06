const admin = require('firebase-admin');

// Initialize Firebase Admin SDK from GitHub secrets
try {
  if (!process.env.FIREBASE_SERVICE_ACCOUNT) {
    throw new Error('FIREBASE_SERVICE_ACCOUNT environment variable is not set');
  }

  const serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
  
  // Get database URL from environment or use default
  let databaseURL = process.env.FIREBASE_DATABASE_URL || 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app';
  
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
    // Initialize with databaseAuthVariableOverride to ensure Admin SDK bypasses rules
    // This allows the service account to write to the database regardless of security rules
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
      databaseURL: databaseURL,
      databaseAuthVariableOverride: {
        uid: 'service-account-logical-alerts',
      },
    });
    console.log('✅ Firebase Admin initialized with service account: logical-alerts-bot');
    console.log('   Using databaseAuthVariableOverride to bypass security rules');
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
    const devicesRef = db.ref('devices');
    const devicesSnapshot = await devicesRef.once('value');
    const devices = devicesSnapshot.val();
    
    if (!devices) {
      console.log('ℹ️ No devices found - this is normal if no devices are registered yet');
      return;
    }
    
    const deviceIds = Object.keys(devices);
    console.log(`📊 Found ${deviceIds.length} devices`);
    
    // Check each device
    const checkPromises = deviceIds.map((deviceId) =>
      checkDeviceConditions(db, deviceId, devices[deviceId])
    );
    
    await Promise.all(checkPromises);
    
    console.log('✅ Logical alerts cron finished');
  } catch (error) {
    console.error('❌ Error in logical alert checks:', error);
    process.exit(1);
  }
}

/**
 * Check all logical conditions for a specific device
 */
async function checkDeviceConditions(db, deviceId, deviceData) {
  try {
    const liveData = deviceData?.liveData;
    if (!liveData) {
      return; // No live data available
    }
    
    // 1. Check door conditions
    await checkDoorConditions(db, deviceId, deviceData, liveData);
    
    // 2. Check temperature conditions
    await checkTemperatureConditions(db, deviceId, deviceData, liveData);
    
    // 3. Check for missing data
    await checkMissingData(db, deviceId, deviceData, liveData);
    
    // 4. Check device type specific conditions
    await checkDeviceTypeSpecificConditions(db, deviceId, deviceData, liveData);
    
  } catch (error) {
    console.error(`❌ Error checking device ${deviceId}:`, error);
  }
}

/**
 * Check door-related conditions
 */
async function checkDoorConditions(db, deviceId, deviceData, liveData) {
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
    });
  }
  
  // Check if door closed too long
  if (doorStatus.toLowerCase() === 'closed' && timeSinceUpdate >= doorClosedThreshold) {
    const days = Math.floor(timeSinceUpdate / 86400);
    await createAlert(db, deviceId, deviceData, {
      type: 'door_closed_too_long',
      severity: 'warning',
      message: `Door has been closed for ${days} days. Device may not be in use or sensor may be faulty.`,
    });
  }
}

/**
 * Check temperature conditions
 */
async function checkTemperatureConditions(db, deviceId, deviceData, liveData) {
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
    });
  }
  
  // Freezer-specific: Check if temperature too high
  if (deviceType === 'freezer' && temperature > -20) {
    await createAlert(db, deviceId, deviceData, {
      type: 'freezer_temperature_high',
      severity: 'critical',
      message: `Freezer temperature (${temperature.toFixed(1)}°C) is critically high. Contents may be compromised.`,
    });
  }
}

/**
 * Check for missing data
 */
async function checkMissingData(db, deviceId, deviceData, liveData) {
  const timestamp = liveData.timestamp;
  if (!timestamp) {
    await createAlert(db, deviceId, deviceData, {
      type: 'no_data',
      severity: 'critical',
      message: 'No telemetry data received from device. Device may be offline or malfunctioning.',
    });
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
    });
  }
}

/**
 * Check device type specific conditions
 */
async function checkDeviceTypeSpecificConditions(db, deviceId, deviceData, liveData) {
  const deviceType = deviceData?.profile?.type?.toLowerCase() || deviceData?.type?.toLowerCase();
  
  switch (deviceType) {
    case 'incubator':
      await checkIncubatorConditions(db, deviceId, deviceData, liveData);
      break;
    case 'centrifuge':
      await checkCentrifugeConditions(db, deviceId, deviceData, liveData);
      break;
    // Add more device types as needed
  }
}

/**
 * Check incubator-specific conditions
 */
async function checkIncubatorConditions(db, deviceId, deviceData, liveData) {
  // Check CO2 levels
  if (liveData.co2Percent !== undefined && liveData.co2Percent !== null) {
    const co2 = liveData.co2Percent;
    if (co2 < 3.0 || co2 > 7.0) {
      await createAlert(db, deviceId, deviceData, {
        type: 'incubator_co2_out_of_range',
        severity: 'warning',
        message: `CO₂ level (${co2.toFixed(1)}%) is outside optimal range (3-7%). Cell culture may be affected.`,
      });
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
      });
    }
  }
}

/**
 * Check centrifuge-specific conditions
 */
async function checkCentrifugeConditions(db, deviceId, deviceData, liveData) {
  // Check vibration
  if (liveData.vibRms !== undefined && liveData.vibRms !== null) {
    const vibration = liveData.vibRms;
    if (vibration > 50) {
      await createAlert(db, deviceId, deviceData, {
        type: 'centrifuge_high_vibration',
        severity: 'warning',
        message: `Centrifuge vibration (${vibration.toFixed(1)}) is unusually high. Device may need maintenance.`,
      });
    }
  }
}

/**
 * Create an alert if it doesn't already exist
 */
async function createAlert(db, deviceId, deviceData, alertData) {
  try {
    // Check if alert already exists
    const alertsRef = db.ref('alerts');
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

