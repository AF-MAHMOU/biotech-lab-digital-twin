import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:cloud_functions/cloud_functions.dart';

/// Service to manage device authentication users
/// Handles creation and deletion of Firebase Auth users for devices
class DeviceAuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  /// Delete a device's Firebase Authentication user
  /// Device email format: {deviceId}@lab.local
  /// 
  /// IMPORTANT: This requires a Cloud Function with Admin SDK privileges.
  /// The Cloud Function should be deployed at: deleteDeviceAuthUser
  /// 
  /// Cloud Function example (Node.js):
  /// ```javascript
  /// exports.deleteDeviceAuthUser = functions.https.onCall(async (data, context) => {
  ///   const email = data.email;
  ///   if (!email || !email.endsWith('@lab.local')) {
  ///     throw new functions.https.HttpsError('invalid-argument', 'Invalid device email');
  ///   }
  ///   
  ///   // Verify user has admin/owner role
  ///   const userRole = await admin.database().ref(`users/${context.auth.uid}/role`).once('value');
  ///   if (!['admin', 'owner'].includes(userRole.val())) {
  ///     throw new functions.https.HttpsError('permission-denied', 'Only admins can delete device users');
  ///   }
  ///   
  ///   // Get user by email and delete
  ///   const userRecord = await admin.auth().getUserByEmail(email);
  ///   await admin.auth().deleteUser(userRecord.uid);
  ///   return { success: true, email: email };
  /// });
  /// ```
  Future<void> deleteDeviceAuthUser(String deviceId) async {
    try {
      final deviceEmail = '$deviceId@lab.local';
      print('🔄 DeviceAuthService: Attempting to delete auth user: $deviceEmail');

      // Try to delete via Cloud Function (if available)
      try {
        await _deleteUserViaCloudFunction(deviceEmail);
        print('✅ DeviceAuthService: Device auth user deleted successfully: $deviceEmail');
        return;
      } catch (e) {
        print('⚠️ DeviceAuthService: Cloud Function not available or failed: $e');
        print('⚠️ DeviceAuthService: Error details: ${e.toString()}');
      }

      // Fallback: Log critical warning that manual deletion is needed
      print('⚠️ DeviceAuthService: CRITICAL - Device auth user NOT deleted automatically!');
      print('⚠️ DeviceAuthService: Please manually delete user from Firebase Console:');
      print('⚠️ DeviceAuthService: Email: $deviceEmail');
      print('⚠️ DeviceAuthService: Or deploy Cloud Function: deleteDeviceAuthUser');
      
      // Store in database for admin notification
      try {
        await _database.child('admin_notifications').child('pending_auth_deletions').child(deviceId).set({
          'deviceId': deviceId,
          'email': deviceEmail,
          'createdAt': DateTime.now().toIso8601String(),
          'status': 'pending',
        });
        print('✅ DeviceAuthService: Added to pending deletions queue');
      } catch (e) {
        print('❌ DeviceAuthService: Failed to queue deletion: $e');
      }
      
    } catch (e) {
      print('❌ DeviceAuthService: Failed to delete device auth user: $e');
      // Don't throw - device deletion should continue even if auth deletion fails
      // This is a non-critical operation for the device deletion flow
    }
  }

  /// Delete device auth user via Cloud Function
  /// This method calls a Cloud Function that uses Admin SDK to delete the user
  Future<void> _deleteUserViaCloudFunction(String deviceEmail) async {
    try {
      print('🔄 DeviceAuthService: Calling Cloud Function: deleteDeviceAuthUser');
      print('🔄 DeviceAuthService: Email: $deviceEmail');
      
      // Use Firebase Cloud Functions SDK for callable functions
      final callable = FirebaseFunctions.instance.httpsCallable('deleteDeviceAuthUser');
      
      final result = await callable.call({
        'email': deviceEmail,
      }).timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          throw Exception('Cloud Function timeout');
        },
      );
      
      print('📡 DeviceAuthService: Cloud Function response: ${result.data}');
      
      if (result.data != null && result.data['success'] == true) {
        print('✅ DeviceAuthService: Cloud Function deleted user successfully');
        return;
      } else {
        final error = result.data?['error'] ?? 'Unknown error';
        throw Exception('Cloud Function returned error: $error');
      }
    } on FirebaseFunctionsException catch (e) {
      print('❌ DeviceAuthService: Firebase Functions error: ${e.code} - ${e.message}');
      print('❌ DeviceAuthService: Details: ${e.details}');
      
      if (e.code == 'not-found' || e.code == 'unavailable') {
        print('⚠️ DeviceAuthService: Cloud Function not found or unavailable (may not be deployed yet)');
        print('⚠️ DeviceAuthService: Please deploy the Cloud Function: deleteDeviceAuthUser');
      }
      rethrow;
    } catch (e) {
      print('❌ DeviceAuthService: Cloud Function call failed: $e');
      // If it's a 404 or connection error, the function might not be deployed yet
      if (e.toString().contains('404') || e.toString().contains('Connection') || e.toString().contains('timeout')) {
        print('⚠️ DeviceAuthService: Cloud Function not found or unreachable (may not be deployed yet)');
        print('⚠️ DeviceAuthService: Please deploy the Cloud Function: deleteDeviceAuthUser');
      }
      rethrow;
    }
  }

  /// Get device email from device ID
  static String getDeviceEmail(String deviceId) {
    return '$deviceId@lab.local';
  }
}

