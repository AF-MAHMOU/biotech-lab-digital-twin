import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../data/models/user_model.dart';
import '../../data/sources/firebase_auth_source.dart';
import '../../data/sources/user_role_source.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/debug_logger.dart';
import '../../services/auth_storage_service.dart';
import '../../services/real_notification_service.dart';

class AuthProvider with ChangeNotifier {
  FirebaseAuthSource? _authSource;
  final UserRoleSource _userRoleSource = UserRoleSource();
  
  UserModel? _user;
  bool _isLoading = false;
  String? _error;
  bool _isInitialized = false;
  bool _isManualLogin = false; // Track if current login was manual (not auto-login)

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _user != null;
  bool get isInitialized => _isInitialized;

  AuthProvider() {
    DebugLogger.log('🚀 AuthProvider: Constructor called');
    // Don't auto-initialize, let the app call initialize() explicitly
  }

  /// Initialize the auth provider - should be called from app startup
  Future<void> initialize() async {
    if (_isInitialized) {
      DebugLogger.info('AuthProvider already initialized');
      return;
    }

    try {
      DebugLogger.log('🔧 AuthProvider: Initializing...');
      _initializeAuthSource(); // Sync initialization - no await needed
      await _checkAutoLogin();
      _isInitialized = true;
      DebugLogger.success('AuthProvider: Initialization complete');
    } catch (e) {
      DebugLogger.error('AuthProvider initialization failed', e);
      // Don't block app startup on auth init failure
      _isInitialized = true;
    }
  }

  void _initializeAuthSource() {
    try {
      _authSource = FirebaseAuthSource();
      _authSource!.authStateChanges.listen(_onAuthStateChanged);
    } catch (e) {
      print('âŒ Failed to initialize AuthSource: $e');
      // Retry after a delay
      Future.delayed(const Duration(seconds: 2), () {
        _initializeAuthSource();
      });
    }
  }

  Future<void> _checkAutoLogin() async {
    // Run auto-login check in background with a delay to allow login screen to load
    Future.delayed(const Duration(milliseconds: 500), () async {
      try {
        final shouldAutoLogin = await AuthStorageService.shouldAutoLogin();
        final credentials = await AuthStorageService.getSavedCredentials();
        
        DebugLogger.log('🔍 Auto-login check: shouldAutoLogin=$shouldAutoLogin, rememberMe=${credentials['rememberMe']}, email=${credentials['email']}');
        
        // Only auto-login if:
        // 1. shouldAutoLogin is true
        // 2. rememberMe was explicitly set to true in saved credentials
        // 3. We have valid credentials
        if (shouldAutoLogin && 
            credentials['rememberMe'] == true && 
            credentials['email']?.isNotEmpty == true && 
            credentials['password']?.isNotEmpty == true) {
            print('🔄 Attempting auto-login for ${credentials['email']} (rememberMe was true)');
            
            // Actually sign in the user automatically
            final success = await signIn(
              credentials['email']!,
              credentials['password']!,
              rememberMe: true,
            );
            
            if (success) {
              print('✅ Auto-login successful');
            } else {
              print('âŒ Auto-login failed: $_error');
            }
        } else {
          DebugLogger.info('Skipping auto-login - shouldAutoLogin: $shouldAutoLogin, rememberMe: ${credentials['rememberMe']}');
        }
      } catch (e) {
        debugPrint('❌ Auto-login failed: $e');
        // Clear auto-login flag on error
        await AuthStorageService.setAutoLogin(false);
      }
    });
  }

  Future<void> _onAuthStateChanged(User? firebaseUser) async {
    if (_authSource == null) return;
    
    if (firebaseUser != null) {
      print('🔍 Firebase auth state changed: User detected (${firebaseUser.email})');
      
      // If this is a manual login, always load user data (don't check rememberMe)
      if (_isManualLogin) {
        print('✅ Manual login detected, loading user data');
        _isManualLogin = false; // Reset flag
        // Run heavy operations in background to prevent UI blocking
        Future.microtask(() async {
          try {
            await _loadUserData(firebaseUser.uid);
          } catch (e) {
            print('❌ Error loading user data: $e');
            _user = null;
            notifyListeners();
          }
        });
        return;
      }
      
      // For auto-login (Firebase persistence), check "Remember Me"
      final credentials = await AuthStorageService.getSavedCredentials();
      final shouldAutoLogin = await AuthStorageService.shouldAutoLogin();
      
      print('🔍 Firebase persistence check: shouldAutoLogin=$shouldAutoLogin, rememberMe=${credentials['rememberMe']}');
      
      // Only load user data if "Remember Me" was enabled
      if (shouldAutoLogin && credentials['rememberMe'] == true) {
        print('✅ Firebase persistence: Remember Me was enabled, loading user data');
        // Run heavy operations in background to prevent UI blocking
        Future.microtask(() async {
          try {
            await _loadUserData(firebaseUser.uid);
          } catch (e) {
            print('❌ Error loading user data: $e');
            _user = null;
            notifyListeners();
          }
        });
      } else {
        print('❌ Firebase persistence: Remember Me was disabled, signing out');
        // Sign out the user since "Remember Me" was not enabled (only for auto-login)
        await _authSource!.signOut();
        // Clear the user state immediately to prevent further Firebase calls
        _user = null;
        notifyListeners();
      }
    } else {
      DebugLogger.log('🔍 Firebase auth state changed: No user');
      _user = null;
      _isManualLogin = false; // Reset flag on logout
      notifyListeners();
    }
  }

  Future<void> _loadUserData(String uid) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      // Run heavy operations in background to prevent UI blocking
      await Future.microtask(() async {
        try {
          // Get user role from database
          String? role = await _userRoleSource.getUserRole(uid);
          
          // Default to 'viewer' if no role found (new user)
          role ??= 'viewer';
          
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
            
            // Update user data in database (preserve existing role if it was 'viewer' by default)
            final dbSuccess = await _userRoleSource.createOrUpdateUser(userModel, preserveExistingRole: true);
            
            if (!dbSuccess) {
              // If database operation fails, sign out the user
              try {
                await _authSource?.signOut();
              } catch (signOutError) {
                print('❌ Error signing out user after DB failure: $signOutError');
              }
              
              _error = 'Failed to load user profile. Please try again.';
              _user = null;
              return;
            }
            
            // Reload the user to get the correct role (in case it was preserved)
            final finalRole = await _userRoleSource.getUserRole(uid);
            _user = UserModel(
              uid: userModel.uid,
              email: userModel.email,
              displayName: userModel.displayName,
              role: finalRole ?? role, // Use final role from DB
              createdAt: userModel.createdAt,
              lastLogin: userModel.lastLogin,
            );            
            // Register FCM token for background notifications
            await _registerFCMTokenForUser(userModel);
          } else {
            _user = null;
          }
          
          _isLoading = false;
          notifyListeners();
        } catch (e) {
          _error = e.toString();
          debugPrint('Error loading user data: $e');
          _isLoading = false;
          notifyListeners();
        }
      });
    } catch (e) {
      _error = e.toString();
      debugPrint('Error in _loadUserData: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _registerFCMTokenForUser(UserModel user) async {
    try {
      // Initialize notification service
      final notificationService = RealNotificationService();
      await notificationService.initialize();
      
      // Subscribe to lab alerts topic
      await notificationService.subscribeToAlerts();
      
      print('📱 FCM token registered for user: ${user.email}');
    } catch (e) {
      print('❌ Error registering FCM token: $e');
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

      try {
        await _authSource?.createUserData(newUser);
        _user = newUser;
      } catch (e) {
        // If database operation fails, sign out the user
        try {
          await _authSource?.signOut();
        } catch (signOutError) {
          print('❌ Error signing out user after DB failure: $signOutError');
        }
        
        _error = 'Failed to create user profile. Please try again.';
        debugPrint('Error creating user data: $e');
      }
    } catch (e) {
      _error = e.toString();
      debugPrint('Error creating new user: $e');
    }
  }  Future<bool> signIn(String email, String password, {bool rememberMe = false}) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      print('ðŸ” Attempting sign in for: $email');

      if (_authSource == null) {
        _error = 'Authentication service not available';
        print('âŒ Auth source not available');
        return false;
      }
      
      // Mark this as a manual login BEFORE signing in
      // This prevents _onAuthStateChanged from signing out the user
      _isManualLogin = true;
      
      final userCredential = await _authSource!.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (userCredential.user != null) {
        final firebaseUser = userCredential.user!;
        print('âœ… Firebase authentication successful for: ${firebaseUser.email}');
        
        // Get user role from database
        String? role = await _userRoleSource.getUserRole(firebaseUser.uid);
        print('👤 User role from database: $role');
        
        // Default to 'viewer' if no role found (new user)
        role ??= 'viewer';
        
        // Special case: If this is the owner account and no role exists, create it
        if (firebaseUser.uid == AppConstants.ownerUuid && role == 'viewer') {
          role = 'owner';
          print('🔑 Owner account detected, setting role to owner');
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
        
        final dbSuccess = await _userRoleSource.createOrUpdateUser(userModel, preserveExistingRole: true);
        
        if (!dbSuccess) {
          // If database operation fails, sign out the user
          try {
            await _authSource!.signOut();
          } catch (signOutError) {
            print('❌ Error signing out user after DB failure: $signOutError');
          }
          
          _error = 'Failed to load user profile. Please try again.';
          return false;
        }        
        // Reload the user to get the correct role (in case it was preserved)
        final finalRole = await _userRoleSource.getUserRole(firebaseUser.uid);
        _user = UserModel(
          uid: userModel.uid,
          email: userModel.email,
          displayName: userModel.displayName,
          role: finalRole ?? role, // Use final role from DB
          createdAt: userModel.createdAt,
          lastLogin: userModel.lastLogin,
        );
        print('✅ User profile updated in database');
        
        // Save credentials if remember me is enabled
        if (rememberMe) {
          await AuthStorageService.saveCredentials(
            email: email,
            password: password,
            rememberMe: true,
          );
          print('💾 Credentials saved for remember me');
        } else {
          // If rememberMe is false, clear any existing saved credentials
          await AuthStorageService.clearCredentials();
        }
      }
      
      print('ðŸŽ‰ Sign in completed successfully');
      return true;
    } on FirebaseAuthException catch (e) {
      print('âŒ Firebase auth error: ${e.code} - ${e.message}');
      final userFriendlyError = _getAuthErrorMessage(e.code);
      _error = userFriendlyError;
      
      // Handle specific auth errors that require clearing state (only critical ones)
      if (e.code == 'user-disabled' || e.code == 'invalid-credential') {
        await _handleAuthError();
        // Restore the user-friendly error message after clearing state
        _error = userFriendlyError;
      }
      
      return false;
    } catch (e) {
      print('âŒ General auth error: $e');
      final userFriendlyError = 'Email or password is incorrect.';
      _error = userFriendlyError;
      
      // Handle only critical errors that require clearing state
      if (e.toString().contains('reCAPTCHA') && e.toString().contains('empty')) {
        await _handleAuthError();
        // Restore the user-friendly error message after clearing state
        _error = userFriendlyError;
      }
      
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sign up a new user (internal method - accepts role parameter)
  /// For normal self-signup, use signUpViewer() instead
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
        // Note: Firebase rules will enforce that only 'viewer' can be set on first creation
        // unless called by owner/admin
        final dbSuccess = await _userRoleSource.createOrUpdateUser(newUser);
        
        if (!dbSuccess) {
          // If database operation fails, delete the Firebase Auth user to maintain consistency
          try {
            await firebaseUser.delete();
          } catch (deleteError) {
            print('❌ Error deleting Firebase user after DB failure: $deleteError');
          }
          
          _error = 'Failed to create user profile. Please try again.';
          return false;
        }
        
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
  /// Sign up a new user with 'viewer' role (for public self-registration)
  /// Use this from the public signup screen - Firebase rules enforce viewer-only on first creation
  Future<bool> signUpViewer(String email, String password, String displayName) async {
    return signUp(email, password, displayName, AppConstants.roleViewer);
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
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email or password is incorrect.';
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
        return 'Email or password is incorrect.';
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // Handle authentication errors by clearing state and resetting
  Future<void> _handleAuthError() async {
    try {
      print('ðŸ”„ Handling auth error - clearing state and resetting...');
      
      // Clear current user state
      _user = null;
      _error = null;
      
      // Clear saved credentials
      await AuthStorageService.clearCredentials();
      
      // Sign out from Firebase
      await _authSource?.signOut();
      
      // Clear any cached data
      await _clearCachedData();
      
      print('âœ… Auth state cleared successfully');
    } catch (e) {
      print('âŒ Error clearing auth state: $e');
    }
  }

  // Clear cached data and reset app state
  Future<void> _clearCachedData() async {
    try {
      // Clear any cached user data
      // Add any other cached data clearing here
      print('ðŸ§¹ Cached data cleared');
    } catch (e) {
      print('âŒ Error clearing cached data: $e');
    }
  }

  // Handle unexpected logout or crash
  Future<void> handleUnexpectedLogout() async {
    try {
      print('ðŸš¨ Unexpected logout detected - resetting auth state...');
      await _handleAuthError();
    } catch (e) {
      print('âŒ Error handling unexpected logout: $e');
    }
  }

  // Retry authentication with fresh state
  Future<bool> retryAuthentication(String email, String password, {bool rememberMe = false}) async {
    try {
      print('ðŸ”„ Retrying authentication with fresh state...');
      
      // Clear any existing state first
      await _handleAuthError();
      
      // Wait a moment for state to clear
      await Future.delayed(const Duration(milliseconds: 500));
      
      // Retry sign in
      return await signIn(email, password, rememberMe: rememberMe);
    } catch (e) {
      print('âŒ Retry authentication failed: $e');
      return false;
    }
  }
}
