/**
 * GitHub Actions script to check and update device online/offline status
 * 
 * This script runs every 5 minutes via GitHub Actions and checks if devices
 * are actually sending data. If a device hasn't sent data for a certain period,
 * it marks the device as offline.
 * 
 * This is an alternative to the Cloud Function approach - runs via GitHub Actions
 * instead of Firebase Cloud Functions.
 */

const admin = require('firebase-admin');

// Initialize Firebase Admin SDK from service account
try {
  if (!process.env.FIREBASE_SERVICE_ACCOUNT || process.env.FIREBASE_SERVICE_ACCOUNT.trim() === '') {
    throw new Error('FIREBASE_SERVICE_ACCOUNT environment variable is not set or is empty');
  }

  const serviceAccountJson = process.env.FIREBASE_SERVICE_ACCOUNT.trim();
  const serviceAccount = JSON.parse(serviceAccountJson);
  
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
    console.log('✅ Firebase Admin initialized with service account: DEVICE_STATUS_BOT');
  }
} catch (error) {
  console.error('❌ Failed to initialize Firebase Admin:', error.message);
  if (error.message.includes('JSON') || error.name === 'SyntaxError') {
    console.error('   Make sure FIREBASE_SERVICE_ACCOUNT is valid JSON');
    console.error('   The secret DEVICE_STATUS_BOT must contain the full service account JSON');
  }
  if (error.message.includes('not set') || error.message.includes('empty')) {
    console.error('   Make sure DEVICE_STATUS_BOT secret is configured in GitHub');
    console.error('   Go to: Settings → Secrets and variables → Actions → New repository secret');
    console.error('   Name: DEVICE_STATUS_BOT');
    console.error('   Value: Paste your service account JSON file content');
  }
  process.exit(1);
}

const db = admin.database();

/**
 * Main function to check device online status
 */
async function checkDeviceOnlineStatus() {
  console.log('🔄 Starting device online status check...');
  
  try {
    // Get all organizations
    const orgsRef = db.ref('organizations');
    const orgsSnapshot = await orgsRef.once('value');
    
    if (!orgsSnapshot.exists()) {
      console.log('⚠️ No organizations found in database');
      return;
    }
    
    const organizations = orgsSnapshot.val();
    const orgIds = Object.keys(organizations);
    console.log(`🏢 Found ${orgIds.length} organizations`);
    
    let totalOfflineCount = 0;
    let totalOnlineCount = 0;
    
    // Process each organization
    for (const orgId of orgIds) {
      try {
        const orgProfileRef = db.ref(`organizations/${orgId}/profile`);
        const orgProfileSnapshot = await orgProfileRef.once('value');
        const orgProfile = orgProfileSnapshot.val();
        const orgName = orgProfile?.name || 'Unknown Organization';
        
        console.log(`\n📊 Processing organization: ${orgName} (${orgId})`);
        
        // Get devices for this organization
        const devicesSnapshot = await db.ref(`organizations/${orgId}/devices`).once('value');
        
        if (!devicesSnapshot.exists()) {
          console.log(`   ⚠️ No devices found for ${orgName}`);
          continue;
        }
        
        const devices = devicesSnapshot.val();
        const deviceIds = Object.keys(devices);
        console.log(`   📊 Found ${deviceIds.length} devices to check`);
        
        const now = Date.now();
        let offlineCount = 0;
        let onlineCount = 0;
        const updates = {};
        
        // Check each device
        for (const deviceId of deviceIds) {
      try {
        const device = devices[deviceId];
        const profile = device.profile || {};
        const liveData = device.liveData || {};
        const config = device.config || {};
        
        // Get device configuration
        const dataIntervalSeconds = config.dataIntervalSeconds || profile.dataIntervalSeconds || 30;
        const heartbeatIntervalMinutes = config.heartbeatIntervalMinutes || profile.heartbeatIntervalMinutes || 5;
        
        // Calculate threshold: 3x the data interval, or 5 minutes, whichever is longer
        // This accounts for network delays and occasional missed transmissions
        const thresholdMs = Math.max(dataIntervalSeconds * 3 * 1000, heartbeatIntervalMinutes * 60 * 1000);
        
        // Check liveData timestamp
        const liveDataTimestamp = liveData.timestamp || 0;
        const timeSinceLiveData = now - liveDataTimestamp;
        
        // Check timeseries for recent data (last hour)
        const timeseriesTimestamp = await getLatestTimeseriesTimestamp(deviceId, orgId);
        const timeSinceTimeseries = timeseriesTimestamp ? now - timeseriesTimestamp : Infinity;
        
        // Use the most recent timestamp (either liveData or timeseries)
        const mostRecentTimestamp = Math.max(liveDataTimestamp, timeseriesTimestamp || 0);
        const timeSinceLastData = now - mostRecentTimestamp;
        
        const currentStatus = liveData.status || 'offline';
        const isCurrentlyOnline = currentStatus === 'online';
        
        // Determine if device should be offline
        const shouldBeOffline = timeSinceLastData > thresholdMs;
        
        if (shouldBeOffline && isCurrentlyOnline) {
          // Device was online but hasn't sent data - mark as offline
          console.log(`⚠️ Device ${deviceId} (${profile.name || 'Unknown'}) marked OFFLINE - No data for ${Math.round(timeSinceLastData / 1000)}s (threshold: ${Math.round(thresholdMs / 1000)}s)`);
          
          // Update liveData status to offline (organization-scoped)
          updates[`organizations/${orgId}/devices/${deviceId}/liveData/status`] = 'offline';
          updates[`organizations/${orgId}/devices/${deviceId}/liveData/timestamp`] = now;
          
          // Update profile isOnline flag
          updates[`organizations/${orgId}/devices/${deviceId}/profile/isOnline`] = false;
          
          offlineCount++;
        } else if (!shouldBeOffline && !isCurrentlyOnline && mostRecentTimestamp > 0) {
          // Device was offline but is now sending data - mark as online
          console.log(`✅ Device ${deviceId} (${profile.name || 'Unknown'}) marked ONLINE - Data received ${Math.round(timeSinceLastData / 1000)}s ago`);
          
          // Update liveData status to online (if liveData exists) (organization-scoped)
          if (liveDataTimestamp > 0) {
            updates[`organizations/${orgId}/devices/${deviceId}/liveData/status`] = 'online';
          }
          
          // Update profile isOnline flag
          updates[`organizations/${orgId}/devices/${deviceId}/profile/isOnline`] = true;
          
          onlineCount++;
        } else {
          // Status is correct, no update needed
          if (isCurrentlyOnline) {
            onlineCount++;
          } else {
            offlineCount++;
          }
        }
      } catch (error) {
        console.error(`❌ Error checking device ${deviceId}:`, error);
      }
    }
    
        // Apply all updates for this organization
        if (Object.keys(updates).length > 0) {
          console.log(`   📝 Updating ${Object.keys(updates).length} device status changes for ${orgName}...`);
          await db.ref().update(updates);
          console.log(`   ✅ Updated device statuses for ${orgName}: ${onlineCount} online, ${offlineCount} offline`);
        } else {
          console.log(`   ✅ No status changes needed for ${orgName}: ${onlineCount} online, ${offlineCount} offline`);
        }
        
        totalOnlineCount += onlineCount;
        totalOfflineCount += offlineCount;
      } catch (error) {
        console.error(`❌ Error processing organization ${orgId}:`, error);
      }
    }
    
    console.log(`\n✅ Device status check complete! Total: ${totalOnlineCount} online, ${totalOfflineCount} offline`);
    process.exit(0);
  } catch (error) {
    console.error('❌ Error in checkDeviceOnlineStatus:', error);
    process.exit(1);
  }
}

/**
 * Get the most recent timeseries timestamp for a device
 * Checks the last hour of timeseries data
 */
async function getLatestTimeseriesTimestamp(deviceId, organizationId) {
  try {
    const now = new Date();
    const timeseriesRef = db.ref(`organizations/${organizationId}/timeseries/${deviceId}`);
    
    // Check today's date
    const today = now.toISOString().slice(0, 10).replace(/-/g, '');
    const todayRef = timeseriesRef.child(today);
    
    // Get all minute keys for today
    const todaySnapshot = await todayRef.once('value');
    
    if (!todaySnapshot.exists()) {
      // Check yesterday as fallback
      const yesterday = new Date(now);
      yesterday.setDate(yesterday.getDate() - 1);
      const yesterdayStr = yesterday.toISOString().slice(0, 10).replace(/-/g, '');
      const yesterdayRef = timeseriesRef.child(yesterdayStr);
      const yesterdaySnapshot = await yesterdayRef.once('value');
      
      if (!yesterdaySnapshot.exists()) {
        return null;
      }
      
      return getLatestTimestampFromDate(yesterdaySnapshot.val());
    }
    
    return getLatestTimestampFromDate(todaySnapshot.val());
  } catch (error) {
    console.error(`Error getting timeseries timestamp for ${deviceId}:`, error);
    return null;
  }
}

/**
 * Extract the latest timestamp from a date's timeseries data
 */
function getLatestTimestampFromDate(dateData) {
  if (!dateData) return null;
  
  let latestTimestamp = 0;
  
  // Iterate through all minute keys (HHMM format)
  for (const minuteKey in dateData) {
    const minuteData = dateData[minuteKey];
    
    // Handle both formats:
    // 1. Direct object: {timestamp: ..., ...}
    // 2. Push-generated keys: {entryId: {timestamp: ..., ...}}
    if (minuteData.timestamp) {
      // Direct format
      const ts = minuteData.timestamp;
      if (ts > latestTimestamp) {
        latestTimestamp = ts;
      }
    } else if (typeof minuteData === 'object') {
      // Push-generated keys format
      for (const entryKey in minuteData) {
        const entry = minuteData[entryKey];
        if (entry && entry.timestamp) {
          const ts = entry.timestamp;
          if (ts > latestTimestamp) {
            latestTimestamp = ts;
          }
        }
      }
    }
  }
  
  return latestTimestamp > 0 ? latestTimestamp : null;
}

// Run the check
checkDeviceOnlineStatus();

