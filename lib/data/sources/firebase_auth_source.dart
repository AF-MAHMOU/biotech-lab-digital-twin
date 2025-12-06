import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/debug_logger.dart';
import '../models/user_model.dart';

class FirebaseAuthSource {
  FirebaseAuth? _auth;
  DatabaseReference? _database;

  FirebaseAuthSource() {
    DebugLogger.log('🔥 FirebaseAuthSource constructor called - NEW VERSION');
    _initializeFirebase();
  }

  void _initializeFirebase() {
    try {
      _auth = FirebaseAuth.instance;
      _database = FirebaseDatabase.instance.ref();
    } catch (e) {
      DebugLogger.error('Failed to initialize Firebase in AuthSource', e);
      // Retry after a delay
      Future.delayed(const Duration(seconds: 1), () {
        _initializeFirebase();
      });
    }
  }

  Stream<User?> get authStateChanges {
    if (_auth == null) {
      return Stream.value(null);
    }
    return _auth!.authStateChanges();
  }

  User? get currentUser => _auth?.currentUser;

  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    if (_auth == null) {
      throw Exception('Firebase Auth not initialized');
    }
    return await _auth!.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    if (_auth == null) {
      throw Exception('Firebase Auth not initialized');
    }
    return await _auth!.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signOut() async {
    if (_auth == null) {
      throw Exception('Firebase Auth not initialized');
    }
    await _auth!.signOut();
  }

  Future<UserModel?> getUserData(String uid) async {
    if (_database == null) {
      throw Exception('Firebase Database not initialized');
    }
    try {
      final snapshot = await _database!.child('users/$uid').get();
      
      if (snapshot.exists) {
        final userData = Map<String, dynamic>.from(snapshot.value as Map);
        return UserModel.fromMap(userData, uid);
      }
      return null;
    } catch (e) {
      throw Exception('Failed to get user data: $e');
    }
  }

  Future<void> createUserData(UserModel user) async {
    if (_database == null) {
      throw Exception('Firebase Database not initialized');
    }
    try {
      await _database!.child('users/${user.uid}').set(user.toMap());
    } catch (e) {
      throw Exception('Failed to create user data: $e');
    }
  }

  Future<void> updateUserData(String uid, Map<String, dynamic> data) async {
    if (_database == null) {
      throw Exception('Firebase Database not initialized');
    }
    try {
      await _database!.child('users/$uid').update(data);
    } catch (e) {
      throw Exception('Failed to update user data: $e');
    }
  }

  Future<void> updateLastLogin(String uid) async {
    if (_database == null) {
      throw Exception('Firebase Database not initialized');
    }
    try {
      await _database!.child('users/$uid/lastLogin').set(DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      throw Exception('Failed to update last login: $e');
    }
  }

  Future<void> updateUserRole(String uid, String newRole) async {
    if (_database == null) {
      throw Exception('Firebase Database not initialized');
    }
    try {
      await _database!.child('users/$uid').update({
        'role': newRole,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      throw Exception('Failed to update user role: $e');
    }
  }

  Future<List<UserModel>> getAllUsers() async {
    if (_database == null) {
      throw Exception('Firebase Database not initialized');
    }
    try {
      final snapshot = await _database!.child('users').get();
      
      if (snapshot.exists) {
        final usersData = Map<String, dynamic>.from(snapshot.value as Map);
        return usersData.entries.map((entry) {
          return UserModel.fromMap(entry.value, entry.key);
        }).toList();
      }
      return [];
    } catch (e) {
      throw Exception('Failed to get all users: $e');
    }
  }
}
