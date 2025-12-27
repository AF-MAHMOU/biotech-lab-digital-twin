import 'package:firebase_database/firebase_database.dart';
import '../models/user_model.dart';

class UserRoleSource {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  /// Get user role from database
  /// Reads directly from /users/{userId}/role (not a query)
  Future<String?> getUserRole(String userId) async {
    try {
      print('🔍 Getting user role for: $userId');
      // Read directly from /users/{userId}/role - this uses the $userId read rule
      final snapshot = await _database.child('users').child(userId).child('role').get();
      if (snapshot.exists) {
        final role = snapshot.value as String;
        print('✅ User role found: $role');
        return role;
      }
      print('⚠️ No role found for user: $userId');
      return null; // Return null to indicate no role exists yet
    } catch (e) {
      // If reading /users/{userId}/role fails (e.g., profile doesn't exist),
      // try reading the full profile as fallback
      print('❌ Error getting user role from /role path: $e');
      try {
        // Read full profile - user should always be able to read their own profile
        final userSnapshot = await _database.child('users').child(userId).get();
        if (userSnapshot.exists) {
          final userData = Map<String, dynamic>.from(userSnapshot.value as Map);
          final role = userData['role'] as String?;
          if (role != null) {
            print('✅ Found role in user profile: $role');
            return role;
          }
        }
        print('⚠️ User profile does not exist yet for: $userId');
      } catch (e2) {
        print('❌ Error getting full user profile: $e2');
      }
      return null; // Return null to indicate no role exists (new user)
    }
  }

  /// Set user role in database
  Future<bool> setUserRole(String userId, String role) async {
    try {
      await _database.child('users').child(userId).child('role').set(role);
      return true;
    } catch (e) {
      print('Error setting user role: $e');
      return false;
    }
  }

  /// Get all users (DEPRECATED: Roles are now per-organization)
  /// This method is kept for backward compatibility but does not include roles
  @Deprecated('Use OrganizationSource methods instead. Roles are now per-organization.')
  Future<List<UserModel>> getAllUsers() async {
    try {
      final snapshot = await _database.child('users').get();
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return data.entries.map<UserModel>((entry) {
          final userData = Map<String, dynamic>.from(entry.value);
          return UserModel(
            uid: entry.key,
            email: userData['email'] ?? '',
            displayName: userData['displayName'] ?? '',
            createdAt: userData['createdAt'] != null 
                ? DateTime.fromMillisecondsSinceEpoch(userData['createdAt'])
                : DateTime.now(),
            lastLogin: userData['lastLogin'] != null 
                ? DateTime.fromMillisecondsSinceEpoch(userData['lastLogin'])
                : DateTime.now(),
          );
        }).toList();
      }
      return [];
    } catch (e) {
      print('Error getting all users: $e');
      return [];
    }
  }

  /// Create or update user profile (DEPRECATED: Roles are now per-organization)
  /// This method is kept for backward compatibility but does not handle roles
  @Deprecated('Use OrganizationSource.createOrUpdateUser instead. Roles are now per-organization.')
  Future<bool> createOrUpdateUser(UserModel user, {bool preserveExistingRole = true}) async {
    try {
      // Normal update (no role field - roles are now per-organization)
      await _database.child('users').child(user.uid).set({
        'email': user.email,
        'displayName': user.displayName,
        'createdAt': user.createdAt.millisecondsSinceEpoch,
        'lastLogin': user.lastLogin.millisecondsSinceEpoch,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });
      return true;
    } catch (e) {
      print('❌ Error creating/updating user: $e');
      return false;
    }
  }

  /// Delete user profile
  Future<bool> deleteUser(String userId) async {
    try {
      await _database.child('users').child(userId).remove();
      return true;
    } catch (e) {
      print('Error deleting user: $e');
      return false;
    }
  }

  /// Listen to user role changes
  Stream<String> listenToUserRole(String userId) {
    return _database.child('users').child(userId).child('role').onValue.map((event) {
      if (event.snapshot.exists) {
        return event.snapshot.value as String;
      }
      return 'viewer';
    });
  }
}
