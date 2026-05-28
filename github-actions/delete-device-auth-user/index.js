/**
 * GitHub Actions script to delete device authentication users
 * 
 * This script runs every 4 hours to clean up pending auth user deletions
 * from the queue at /admin_notifications/pending_auth_deletions/
 * 
 * It can also be manually triggered with a specific device email.
 * 
 * Note: In production, this is handled by the Cloud Function `deleteDeviceAuthUser`
 * which is called automatically when a device is deleted from the app.
 * This workflow serves as a backup cleanup mechanism.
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
    console.log('✅ Firebase Admin initialized with service account: DEVICE_AUTH_BOT');
  }
} catch (error) {
  console.error('❌ Failed to initialize Firebase Admin:', error.message);
  if (error.message.includes('JSON') || error.name === 'SyntaxError') {
    console.error('   Make sure FIREBASE_SERVICE_ACCOUNT is valid JSON');
    console.error('   The secret DEVICE_AUTH_BOT must contain the full service account JSON');
  }
  if (error.message.includes('not set') || error.message.includes('empty')) {
    console.error('   Make sure DEVICE_AUTH_BOT secret is configured in GitHub');
    console.error('   Go to: Settings → Secrets and variables → Actions → New repository secret');
    console.error('   Name: DEVICE_AUTH_BOT');
    console.error('   Value: Paste your service account JSON file content');
  }
  process.exit(1);
}

const db = admin.database();

/**
 * Main function - processes pending deletions or deletes specific email
 */
async function processDeletions() {
  const deviceEmail = process.env.DEVICE_EMAIL;
  
  if (deviceEmail) {
    // Manual deletion of specific email
    await deleteDeviceAuthUser(deviceEmail);
  } else {
    // Scheduled run - process pending queue
    await processPendingDeletions();
  }
}

/**
 * Process pending auth user deletions from the queue
 * Also checks for deleted devices (in device_backup) that still have auth users
 */
async function processPendingDeletions() {
  console.log('🔄 Checking for pending auth user deletions and deleted devices...');
  
  try {
    const deviceIdsToDelete = new Set();
    
    // 1. Check pending deletions queue
    const pendingRef = db.ref('admin_notifications/pending_auth_deletions');
    const pendingSnapshot = await pendingRef.once('value');
    
    if (pendingSnapshot.exists()) {
      const pending = pendingSnapshot.val();
      const pendingIds = Object.keys(pending);
      console.log(`📋 Found ${pendingIds.length} pending deletions in queue`);
      pendingIds.forEach(id => deviceIdsToDelete.add(id));
    } else {
      console.log('📋 No pending deletions in queue');
    }
    
    // 2. Check for deleted devices (in device_backup) that still have auth users
    console.log('🔄 Checking for deleted devices that still have auth users...');
    const backupRef = db.ref('device_backup');
    const backupSnapshot = await backupRef.once('value');
    
    if (backupSnapshot.exists()) {
      const backups = backupSnapshot.val();
      const backupDeviceIds = Object.keys(backups);
      console.log(`📋 Found ${backupDeviceIds.length} deleted devices in backup`);
      
      // Check which ones still have auth users
      for (const deviceId of backupDeviceIds) {
        const deviceEmail = `${deviceId}@lab.local`;
        try {
          // Try to get the auth user - if it exists, add to deletion list
          await admin.auth().getUserByEmail(deviceEmail);
          console.log(`⚠️ Found deleted device ${deviceId} that still has auth user`);
          deviceIdsToDelete.add(deviceId);
        } catch (error) {
          if (error.code !== 'auth/user-not-found') {
            console.error(`❌ Error checking auth user for ${deviceId}:`, error);
          }
          // If user not found, it's already deleted - skip
        }
      }
    } else {
      console.log('📋 No deleted devices in backup');
    }
    
    if (deviceIdsToDelete.size === 0) {
      console.log('✅ No auth users to delete');
      process.exit(0);
    }
    
    console.log(`📋 Processing ${deviceIdsToDelete.size} auth user deletions...`);
    
    let successCount = 0;
    let failCount = 0;
    const updates = {};
    
    for (const deviceId of deviceIdsToDelete) {
      try {
        const deviceEmail = `${deviceId}@lab.local`;
        console.log(`🔄 Processing: ${deviceEmail}`);
        
        const deleted = await deleteDeviceAuthUser(deviceEmail, false);
        
        if (deleted) {
          // Mark as completed in pending queue (if it exists there)
          if (pendingSnapshot.exists() && pendingSnapshot.val()[deviceId]) {
            updates[`admin_notifications/pending_auth_deletions/${deviceId}/status`] = 'completed';
            updates[`admin_notifications/pending_auth_deletions/${deviceId}/completedAt`] = new Date().toISOString();
          }
          successCount++;
        } else {
          failCount++;
        }
      } catch (error) {
        console.error(`❌ Error processing ${deviceId}:`, error);
        failCount++;
      }
    }
    
    // Update statuses
    if (Object.keys(updates).length > 0) {
      await db.ref().update(updates);
    }
    
    console.log(`✅ Processed ${deviceIdsToDelete.size} auth user deletions: ${successCount} successful, ${failCount} failed`);
    process.exit(0);
  } catch (error) {
    console.error('❌ Error processing deletions:', error);
    process.exit(1);
  }
}

/**
 * Delete a device's Firebase Authentication user
 */
async function deleteDeviceAuthUser(deviceEmail, exitOnError = true) {
  // Validate email format
  if (!deviceEmail.endsWith('@lab.local')) {
    console.error(`❌ Invalid device email format. Must end with @lab.local. Got: ${deviceEmail}`);
    if (exitOnError) process.exit(1);
    return false;
  }
  
  console.log(`🔄 Attempting to delete auth user: ${deviceEmail}`);
  
  try {
    // Get user by email
    let userRecord;
    try {
      userRecord = await admin.auth().getUserByEmail(deviceEmail);
      console.log(`📋 Found user: ${userRecord.uid} (${userRecord.email})`);
    } catch (error) {
      if (error.code === 'auth/user-not-found') {
        console.log(`⚠️ User ${deviceEmail} not found in Auth (may have been already deleted)`);
        return true; // Consider it successful (already deleted)
      }
      throw error;
    }
    
    // Delete the user
    await admin.auth().deleteUser(userRecord.uid);
    
    console.log(`✅ Successfully deleted auth user: ${deviceEmail} (UID: ${userRecord.uid})`);
    return true;
  } catch (error) {
    console.error(`❌ Error deleting auth user ${deviceEmail}:`, error);
    if (exitOnError) process.exit(1);
    return false;
  }
}

// Run the processing
processDeletions();

