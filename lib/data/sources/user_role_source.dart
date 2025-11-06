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

  /// Get all users with their roles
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
            role: userData['role'] ?? 'viewer',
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

  /// Create or update user profile (preserves existing role if new role is 'viewer' and user already exists)
  Future<bool> createOrUpdateUser(UserModel user, {bool preserveExistingRole = true}) async {
    try {
      // If preserveExistingRole is true and role is 'viewer', check if user exists with a different role
      if (preserveExistingRole && user.role == 'viewer') {
        try {
          final existingUser = await _database.child('users').child(user.uid).get();
          if (existingUser.exists) {
            final existingData = Map<String, dynamic>.from(existingUser.value as Map);
            final existingRole = existingData['role'] as String?;
            if (existingRole != null && existingRole != 'viewer') {
              print('⚠️ Preserving existing role "$existingRole" instead of overwriting with "viewer"');
              // Update with existing role preserved
              await _database.child('users').child(user.uid).update({
                'email': user.email,
                'displayName': user.displayName,
                'role': existingRole, // Preserve existing role
                'lastLogin': user.lastLogin.millisecondsSinceEpoch,
                'updatedAt': DateTime.now().millisecondsSinceEpoch,
              });
              return true;
            }
          }
        } catch (e) {
          print('⚠️ Could not check existing role, proceeding with update: $e');
        }
      }
      
      // Normal update (new user or role is not 'viewer')
      await _database.child('users').child(user.uid).set({
        'email': user.email,
        'displayName': user.displayName,
        'role': user.role,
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
