const functions = require('firebase-functions');
const admin = require('firebase-admin');

// Initialize Firebase Admin SDK
admin.initializeApp();

// Change user role function
exports.changeUserRole = functions.https.onCall(async (data, context) => {
  // Verify the caller is authenticated and has owner role
  if (!context.auth || context.auth.token.role !== 'owner') {
    throw new functions.https.HttpsError(
      'permission-denied',
      'Only owners can change user roles'
    );
  }

  const { userId, role } = data;

  if (!userId || !role) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'userId and role are required'
    );
  }

  const validRoles = ['owner', 'admin', 'tech', 'viewer'];
  if (!validRoles.includes(role)) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'Invalid role. Must be one of: owner, admin, tech, viewer'
    );
  }

  try {
    // Set custom claims for the user
    await admin.auth().setCustomUserClaims(userId, { role: role });
    
    return { success: true, message: `User role changed to ${role}` };
  } catch (error) {
    console.error('Error changing user role:', error);
    throw new functions.https.HttpsError(
      'internal',
      'Failed to change user role'
    );
  }
});

// Get all users function (for owner management)
exports.getAllUsers = functions.https.onCall(async (data, context) => {
  // Verify the caller is authenticated and has owner role
  if (!context.auth || context.auth.token.role !== 'owner') {
    throw new functions.https.HttpsError(
      'permission-denied',
      'Only owners can view all users'
    );
  }

  try {
    const listUsersResult = await admin.auth().listUsers();
    const users = listUsersResult.users.map(userRecord => ({
      uid: userRecord.uid,
      email: userRecord.email,
      displayName: userRecord.displayName,
      role: userRecord.customClaims?.role || 'viewer',
      createdAt: userRecord.metadata.creationTime,
      lastSignIn: userRecord.metadata.lastSignInTime,
    }));

    return { users };
  } catch (error) {
    console.error('Error getting users:', error);
    throw new functions.https.HttpsError(
      'internal',
      'Failed to get users'
    );
  }
});

// Create user function (for owner to create new accounts)
exports.createUser = functions.https.onCall(async (data, context) => {
  // Verify the caller is authenticated and has owner role
  if (!context.auth || context.auth.token.role !== 'owner') {
    throw new functions.https.HttpsError(
      'permission-denied',
      'Only owners can create users'
    );
  }

  const { email, password, role, displayName } = data;

  if (!email || !password || !role) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'email, password, and role are required'
    );
  }

  const validRoles = ['owner', 'admin', 'tech', 'viewer'];
  if (!validRoles.includes(role)) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'Invalid role. Must be one of: owner, admin, tech, viewer'
    );
  }

  try {
    // Create the user
    const userRecord = await admin.auth().createUser({
      email: email,
      password: password,
      displayName: displayName || email.split('@')[0],
    });

    // Set custom claims
    await admin.auth().setCustomUserClaims(userRecord.uid, { role: role });

    return { 
      success: true, 
      message: `User created successfully`,
      uid: userRecord.uid 
    };
  } catch (error) {
    console.error('Error creating user:', error);
    throw new functions.https.HttpsError(
      'internal',
      'Failed to create user'
    );
  }
});
