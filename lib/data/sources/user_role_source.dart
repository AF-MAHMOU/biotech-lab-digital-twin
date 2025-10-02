import 'package:firebase_database/firebase_database.dart';
import '../models/user_model.dart';

class UserRoleSource {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  /// Get user role from database
  Future<String> getUserRole(String userId) async {
    try {
      print('Getting user role for: $userId');
      final snapshot = await _database.child('users').child(userId).child('role').get();
      if (snapshot.exists) {
        final role = snapshot.value as String;
        print('User role found: $role');
        return role;
      }
      print('No role found, returning viewer');
      return 'viewer'; // Default role
    } catch (e) {
      print('Error getting user role: $e');
      return 'viewer';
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

  /// Create or update user profile
  Future<bool> createOrUpdateUser(UserModel user) async {
    try {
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
      print('Error creating/updating user: $e');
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
