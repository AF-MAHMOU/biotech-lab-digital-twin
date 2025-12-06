/**
 * Cloud Function to delete device authentication users
 * 
 * This function must be deployed to Firebase Functions with Admin SDK privileges.
 * 
 * Deployment:
 * 1. Install Firebase CLI: npm install -g firebase-tools
 * 2. Login: firebase login
 * 3. Initialize (if not done): firebase init functions
 * 4. Deploy: firebase deploy --only functions:deleteDeviceAuthUser
 * 
 * Requirements:
 * - Firebase Admin SDK must be initialized
 * - Function must have authentication enabled
 * - Only admin/owner users can call this function
 */

const functions = require('firebase-functions');
const admin = require('firebase-admin');

// Initialize Admin SDK (if not already initialized)
if (!admin.apps.length) {
  admin.initializeApp();
}

exports.deleteDeviceAuthUser = functions.https.onCall(async (data, context) => {
  // Verify user is authenticated
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'User must be authenticated to delete device auth users'
    );
  }

  const email = data.email;
  
  // Validate email format
  if (!email || typeof email !== 'string' || !email.endsWith('@lab.local')) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'Invalid device email. Must end with @lab.local'
    );
  }

  try {
    // Verify user has admin or owner role
    const userRoleSnapshot = await admin.database()
      .ref(`users/${context.auth.uid}/role`)
      .once('value');
    
    const userRole = userRoleSnapshot.val();
    
    if (!userRole || !['admin', 'owner'].includes(userRole)) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'Only admins and owners can delete device auth users'
      );
    }

    // Get user by email
    let userRecord;
    try {
      userRecord = await admin.auth().getUserByEmail(email);
    } catch (error) {
      if (error.code === 'auth/user-not-found') {
        // User doesn't exist, which is fine - return success
        console.log(`User ${email} not found in Auth (may have been already deleted)`);
        return {
          success: true,
          email: email,
          message: 'User not found (may have been already deleted)'
        };
      }
      throw error;
    }

    // Delete the user
    await admin.auth().deleteUser(userRecord.uid);
    
    console.log(`Successfully deleted auth user: ${email} (UID: ${userRecord.uid})`);
    
    return {
      success: true,
      email: email,
      uid: userRecord.uid
    };
  } catch (error) {
    console.error(`Error deleting auth user ${email}:`, error);
    
    if (error instanceof functions.https.HttpsError) {
      throw error;
    }
    
    throw new functions.https.HttpsError(
      'internal',
      `Failed to delete auth user: ${error.message}`
    );
  }
});

