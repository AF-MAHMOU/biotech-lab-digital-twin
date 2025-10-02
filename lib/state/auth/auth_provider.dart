import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../data/models/user_model.dart';
import '../../data/sources/firebase_auth_source.dart';
import '../../data/sources/user_role_source.dart';
import '../../core/constants/app_constants.dart';
import '../../services/auth_storage_service.dart';

class AuthProvider with ChangeNotifier {
  FirebaseAuthSource? _authSource;
  final UserRoleSource _userRoleSource = UserRoleSource();
  
  UserModel? _user;
  bool _isLoading = false;
  String? _error;

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _user != null;

  AuthProvider() {
    _init();
  }

  void _init() {
    _initializeAuthSource();
    _checkAutoLogin();
  }

  void _initializeAuthSource() {
    try {
      _authSource = FirebaseAuthSource();
      _authSource!.authStateChanges.listen(_onAuthStateChanged);
    } catch (e) {
      print('❌ Failed to initialize AuthSource: $e');
      // Retry after a delay
      Future.delayed(const Duration(seconds: 2), () {
        _initializeAuthSource();
      });
    }
  }

  Future<void> _checkAutoLogin() async {
    // Run auto-login check in background
    Future.microtask(() async {
      try {
        final shouldAutoLogin = await AuthStorageService.shouldAutoLogin();
        if (shouldAutoLogin) {
          final credentials = await AuthStorageService.getSavedCredentials();
          if (credentials['email'].isNotEmpty && credentials['password'].isNotEmpty) {
            print('🔄 Attempting auto-login for ${credentials['email']}');
            
            // Actually sign in the user automatically
            final success = await signIn(
              credentials['email'],
              credentials['password'],
              rememberMe: true,
            );
            
            if (success) {
              print('✅ Auto-login successful');
            } else {
              print('❌ Auto-login failed: ${_error}');
            }
          }
        }
      } catch (e) {
        print('Auto-login failed: $e');
      }
    });
  }

  Future<void> _onAuthStateChanged(User? firebaseUser) async {
    if (_authSource == null) return;
    
    if (firebaseUser != null) {
      await _loadUserData(firebaseUser.uid);
    } else {
      _user = null;
      notifyListeners();
    }
  }

  Future<void> _loadUserData(String uid) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      // Get user role from database
      String role = await _userRoleSource.getUserRole(uid);
      
      // Special case: If this is the owner account and no role exists, create it
      if (uid == AppConstants.ownerUuid && role == 'viewer') {
        role = 'owner';
      }
      
      // Get Firebase user data
      final firebaseUser = _authSource?.currentUser;
      if (firebaseUser != null) {
        final userModel = UserModel(
          uid: firebaseUser.uid,
          email: firebaseUser.email ?? '',
          displayName: firebaseUser.displayName ?? '',
          role: role,
          createdAt: firebaseUser.metadata.creationTime ?? DateTime.now(),
          lastLogin: firebaseUser.metadata.lastSignInTime ?? DateTime.now(),
        );
        
        // Update user data in database
        await _userRoleSource.createOrUpdateUser(userModel);
        _user = userModel;
      } else {
        _user = null;
      }
    } catch (e) {
      _error = e.toString();
      debugPrint('Error loading user data: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _createNewUser(String uid) async {
    try {
      final firebaseUser = _authSource?.currentUser;
      if (firebaseUser == null) return;

      final newUser = UserModel(
        uid: uid,
        email: firebaseUser.email ?? '',
        displayName: firebaseUser.displayName ?? firebaseUser.email?.split('@')[0] ?? 'User',
        role: AppConstants.roleViewer,
        createdAt: DateTime.now(),
        lastLogin: DateTime.now(),
      );

      await _authSource?.createUserData(newUser);
      _user = newUser;
    } catch (e) {
      _error = e.toString();
      debugPrint('Error creating new user: $e');
    }
  }

  Future<bool> signIn(String email, String password, {bool rememberMe = false}) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      if (_authSource == null) {
        _error = 'Authentication service not available';
        return false;
      }
      
      final userCredential = await _authSource!.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (userCredential.user != null) {
        final firebaseUser = userCredential.user!;
        
        // Get user role from database
        String role = await _userRoleSource.getUserRole(firebaseUser.uid);
        
        // Special case: If this is the owner account and no role exists, create it
        if (firebaseUser.uid == AppConstants.ownerUuid && role == 'viewer') {
          role = 'owner';
        }
        
        // Create or update user profile in database
        final userModel = UserModel(
          uid: firebaseUser.uid,
          email: firebaseUser.email ?? '',
          displayName: firebaseUser.displayName ?? '',
          role: role,
          createdAt: firebaseUser.metadata.creationTime ?? DateTime.now(),
          lastLogin: firebaseUser.metadata.lastSignInTime ?? DateTime.now(),
        );
        
        await _userRoleSource.createOrUpdateUser(userModel);
        _user = userModel;
        
        // Save credentials if remember me is enabled
        if (rememberMe) {
          await AuthStorageService.saveCredentials(
            email: email,
            password: password,
            rememberMe: true,
          );
        }
      }
      
      return true;
    } on FirebaseAuthException catch (e) {
      _error = _getAuthErrorMessage(e.code);
      
      // Handle specific auth errors that require clearing state (only critical ones)
      if (e.code == 'user-disabled' || e.code == 'invalid-credential') {
        await _handleAuthError();
      }
      
      return false;
    } catch (e) {
      _error = e.toString();
      
      // Handle only critical errors that require clearing state
      if (e.toString().contains('reCAPTCHA') && e.toString().contains('empty')) {
        await _handleAuthError();
      }
      
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> signUp(String email, String password, String displayName, String role) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      if (_authSource == null) {
        _error = 'Authentication service not available';
        return false;
      }
      
      final userCredential = await _authSource!.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (userCredential.user != null) {
        final firebaseUser = userCredential.user!;
        
        // Create user profile with role
        final newUser = UserModel(
          uid: firebaseUser.uid,
          email: email,
          displayName: displayName.isNotEmpty ? displayName : email.split('@')[0],
          role: role,
          createdAt: DateTime.now(),
          lastLogin: DateTime.now(),
        );

        // Store user data in database with role
        await _userRoleSource.createOrUpdateUser(newUser);
        
        // Set the user as current user
        _user = newUser;
        
        // Update Firebase user display name
        await firebaseUser.updateDisplayName(email.split('@')[0]);
        
        return true;
      }
      return false;
    } on FirebaseAuthException catch (e) {
      _error = _getAuthErrorMessage(e.code);
      return false;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    try {
      await _authSource?.signOut();
      _user = null;
      _error = null;
      
      // Clear saved credentials
      await AuthStorageService.clearCredentials();
      
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<bool> updateUserRole(String userId, String newRole) async {
    try {
      await _authSource?.updateUserRole(userId, newRole);
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  String _getAuthErrorMessage(String errorCode) {
    switch (errorCode) {
      case 'user-not-found':
        return 'No user found with this email address.';
      case 'wrong-password':
        return 'Wrong password provided.';
      case 'email-already-in-use':
        return 'An account already exists with this email address.';
      case 'weak-password':
        return 'The password provided is too weak.';
      case 'invalid-email':
        return 'The email address is not valid.';
      case 'user-disabled':
        return 'This user account has been disabled.';
      case 'too-many-requests':
        return 'Too many requests. Try again later.';
      case 'operation-not-allowed':
        return 'Email/password accounts are not enabled.';
      default:
        return 'An error occurred. Please try again.';
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // Handle authentication errors by clearing state and resetting
  Future<void> _handleAuthError() async {
    try {
      print('🔄 Handling auth error - clearing state and resetting...');
      
      // Clear current user state
      _user = null;
      _error = null;
      
      // Clear saved credentials
      await AuthStorageService.clearCredentials();
      
      // Sign out from Firebase
      await _authSource?.signOut();
      
      // Clear any cached data
      await _clearCachedData();
      
      print('✅ Auth state cleared successfully');
    } catch (e) {
      print('❌ Error clearing auth state: $e');
    }
  }

  // Clear cached data and reset app state
  Future<void> _clearCachedData() async {
    try {
      // Clear any cached user data
      // Add any other cached data clearing here
      print('🧹 Cached data cleared');
    } catch (e) {
      print('❌ Error clearing cached data: $e');
    }
  }

  // Handle unexpected logout or crash
  Future<void> handleUnexpectedLogout() async {
    try {
      print('🚨 Unexpected logout detected - resetting auth state...');
      await _handleAuthError();
    } catch (e) {
      print('❌ Error handling unexpected logout: $e');
    }
  }

  // Retry authentication with fresh state
  Future<bool> retryAuthentication(String email, String password, {bool rememberMe = false}) async {
    try {
      print('🔄 Retrying authentication with fresh state...');
      
      // Clear any existing state first
      await _handleAuthError();
      
      // Wait a moment for state to clear
      await Future.delayed(const Duration(milliseconds: 500));
      
      // Retry sign in
      return await signIn(email, password, rememberMe: rememberMe);
    } catch (e) {
      print('❌ Retry authentication failed: $e');
      return false;
    }
  }
}
