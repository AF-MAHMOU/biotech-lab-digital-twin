/**
 * GitHub Actions script to delete device authentication users
 * 
 * This script can be manually triggered via GitHub Actions workflow_dispatch
 * to test or manually delete a device's Firebase Auth user.
 * 
 * Note: In production, this is handled by the Cloud Function `deleteDeviceAuthUser`
 * which is called automatically when a device is deleted from the app.
 */

const admin = require('firebase-admin');

// Initialize Firebase Admin SDK from service account
const serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
const databaseURL = process.env.FIREBASE_DATABASE_URL;

admin.initializeApp({
  credential: admin.credential.cert(serviceAccount),
  databaseURL: databaseURL
});

/**
 * Delete a device's Firebase Authentication user
 */
async function deleteDeviceAuthUser() {
  const deviceEmail = process.env.DEVICE_EMAIL;
  
  if (!deviceEmail) {
    console.error('❌ DEVICE_EMAIL environment variable is required');
    process.exit(1);
  }
  
  // Validate email format
  if (!deviceEmail.endsWith('@lab.local')) {
    console.error(`❌ Invalid device email format. Must end with @lab.local. Got: ${deviceEmail}`);
    process.exit(1);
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
        console.log('✅ No action needed');
        process.exit(0);
      }
      throw error;
    }
    
    // Delete the user
    await admin.auth().deleteUser(userRecord.uid);
    
    console.log(`✅ Successfully deleted auth user: ${deviceEmail} (UID: ${userRecord.uid})`);
    process.exit(0);
  } catch (error) {
    console.error(`❌ Error deleting auth user ${deviceEmail}:`, error);
    process.exit(1);
  }
}

// Run the deletion
deleteDeviceAuthUser();

