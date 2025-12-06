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
const serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
const databaseURL = process.env.FIREBASE_DATABASE_URL;

admin.initializeApp({
  credential: admin.credential.cert(serviceAccount),
  databaseURL: databaseURL
});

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
 */
async function processPendingDeletions() {
  console.log('🔄 Checking for pending auth user deletions...');
  
  try {
    const pendingRef = db.ref('admin_notifications/pending_auth_deletions');
    const snapshot = await pendingRef.once('value');
    
    if (!snapshot.exists()) {
      console.log('✅ No pending deletions found');
      process.exit(0);
    }
    
    const pending = snapshot.val();
    const deviceIds = Object.keys(pending);
    console.log(`📋 Found ${deviceIds.length} pending deletions`);
    
    let successCount = 0;
    let failCount = 0;
    const updates = {};
    
    for (const deviceId of deviceIds) {
      try {
        const pendingData = pending[deviceId];
        const deviceEmail = pendingData.email || `${deviceId}@lab.local`;
        
        console.log(`🔄 Processing: ${deviceEmail}`);
        
        const deleted = await deleteDeviceAuthUser(deviceEmail, false);
        
        if (deleted) {
          // Mark as completed
          updates[`admin_notifications/pending_auth_deletions/${deviceId}/status`] = 'completed';
          updates[`admin_notifications/pending_auth_deletions/${deviceId}/completedAt`] = new Date().toISOString();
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
    
    console.log(`✅ Processed ${deviceIds.length} pending deletions: ${successCount} successful, ${failCount} failed`);
    process.exit(0);
  } catch (error) {
    console.error('❌ Error processing pending deletions:', error);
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

