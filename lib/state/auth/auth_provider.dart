import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../data/models/user_model.dart';
import '../../data/models/membership_model.dart';
import '../../data/sources/firebase_auth_source.dart';
import '../../data/sources/organization_source.dart';
import '../../core/utils/debug_logger.dart';
import '../../services/auth_storage_service.dart';
import '../../services/real_notification_service.dart';

class AuthProvider with ChangeNotifier {
  FirebaseAuthSource? _authSource;
  final OrganizationSource _organizationSource = OrganizationSource();
  
  UserModel? _user;
  String? _activeOrgId; // Currently active organization ID
  Map<String, Membership> _userOrganizations = {}; // All organizations user belongs to
  StreamSubscription? _userOrgsSubscription;
  
  bool _isLoading = false;
  String? _error;
  bool _isInitialized = false;
  bool _isManualLogin = false; // Track if current login was manual (not auto-login)
  DateTime? _loginTimestamp; // Track when user logged in (for alert filtering)

  UserModel? get user => _user;
  String? get activeOrgId => _activeOrgId;
  Map<String, Membership> get userOrganizations => _userOrganizations;
  Membership? get activeMembership => _activeOrgId != null ? _userOrganizations[_activeOrgId] : null;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _user != null;
  bool get isInitialized => _isInitialized;
  bool get hasActiveOrganization => _activeOrgId != null && _userOrganizations.containsKey(_activeOrgId);
  DateTime? get loginTimestamp => _loginTimestamp; // Get login timestamp for alert filtering
  
  /// Check if the current user's email is verified
  bool get isEmailVerified {
    final firebaseUser = _authSource?.currentUser;
    return firebaseUser?.emailVerified ?? false;
  }
  
  // Role helpers (for backward compatibility and convenience)
  String? get activeRole => activeMembership?.role;
  bool get isOwner => activeMembership?.isOwner ?? false;
  bool get isAdmin => activeMembership?.isAdmin ?? false;
  bool get isTech => activeMembership?.isTech ?? false;
  bool get isViewer => activeMembership?.isViewer ?? false;
  String get roleDisplayName => activeMembership?.roleDisplayName ?? 'No Role';
  
  bool hasRole(String role) => activeMembership?.role == role;
  
  /// Get the count of organizations the user OWNS (not just is a member of)
  int get ownedOrganizationsCount {
    if (_user == null) return 0;
    return _userOrganizations.values.where((membership) => membership.role == 'owner').length;
  }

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
          // Get Firebase user data
          final firebaseUser = _authSource?.currentUser;
          if (firebaseUser != null) {
            // Create/update user profile (without role - roles are now per-org)
            final userModel = UserModel(
              uid: firebaseUser.uid,
              email: firebaseUser.email ?? '',
              displayName: firebaseUser.displayName ?? firebaseUser.email?.split('@')[0] ?? 'User',
              createdAt: firebaseUser.metadata.creationTime ?? DateTime.now(),
              lastLogin: firebaseUser.metadata.lastSignInTime ?? DateTime.now(),
            );
            
            // Update user profile in database (using compatibility method for transition period)
            final dbSuccess = await _createOrUpdateUserProfile(userModel);
            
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
            
            _user = userModel;
            _loginTimestamp = DateTime.now(); // Set login timestamp for alert filtering
            
            // Load user's organizations
            await _loadUserOrganizations(uid);
            
            // Register FCM token for background notifications
            await _registerFCMTokenForUser(userModel);
          } else {
            _user = null;
            _activeOrgId = null;
            _userOrganizations = {};
            _loginTimestamp = null; // Reset login timestamp on sign out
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

  /// Create user profile in database (using OrganizationSource for global users)
  Future<bool> _createOrUpdateUserProfile(UserModel user) async {
    try {
      await _organizationSource.createOrUpdateUser(user);
      print('✅ Successfully created/updated user profile in RTDB: ${user.uid}');
      return true;
    } catch (e, stackTrace) {
      print('❌ Error creating/updating user profile: $e');
      print('Stack trace: $stackTrace');
      // Store error for debugging
      _error = 'Database error: ${e.toString()}';
      return false;
    }
  }

  Future<bool> signIn(String email, String password, {bool rememberMe = false}) async {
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
        print('✅ Firebase authentication successful for: ${firebaseUser.email}');
        
        // Check if email is verified
        await firebaseUser.reload(); // Reload to get latest verification status
        final currentUser = FirebaseAuth.instance.currentUser;
        
        if (currentUser != null && !currentUser.emailVerified) {
          print('⚠️ Email not verified for: ${currentUser.email} - user will see verification screen');
          // Don't sign out - user stays signed in but will see verification waiting screen
        }
        
        // Create or update user profile in database (without role - roles are per-org now)
        final userModel = UserModel(
          uid: firebaseUser.uid,
          email: firebaseUser.email ?? '',
          displayName: firebaseUser.displayName ?? firebaseUser.email?.split('@')[0] ?? 'User',
          createdAt: firebaseUser.metadata.creationTime ?? DateTime.now(),
          lastLogin: firebaseUser.metadata.lastSignInTime ?? DateTime.now(),
        );
        
        final dbSuccess = await _createOrUpdateUserProfile(userModel);
        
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
        
        _user = userModel;
        _loginTimestamp = DateTime.now(); // Set login timestamp for alert filtering
        
        // Load user's organizations
        await _loadUserOrganizations(firebaseUser.uid);
        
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

  /// Sign up a new user with optional organization creation
  /// If organizationName is provided, creates organization and sets user as owner
  /// If organizationName is null, user can create/join organization later
  Future<bool> signUp(String email, String password, String displayName, {String? organizationName}) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      if (_authSource == null) {
        _error = 'Authentication service not available';
        return false;
      }
      
      // Mark this as a manual login BEFORE creating user
      // This prevents _onAuthStateChanged from signing out the user during registration
      _isManualLogin = true;
      
      final userCredential = await _authSource!.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (userCredential.user != null) {
        final firebaseUser = userCredential.user!;
        
        // Create user profile (without role - roles are per-organization)
        final newUser = UserModel(
          uid: firebaseUser.uid,
          email: email,
          displayName: displayName.isNotEmpty ? displayName : email.split('@')[0],
          createdAt: DateTime.now(),
          lastLogin: DateTime.now(),
        );

        // Store user data in database
        final dbSuccess = await _createOrUpdateUserProfile(newUser);
        
        if (!dbSuccess) {
          // If database operation fails, delete the Firebase Auth user to maintain consistency
          print('⚠️ RTDB write failed, attempting to delete Firebase Auth user to maintain consistency...');
          try {
            await firebaseUser.delete();
            print('✅ Firebase Auth user deleted successfully');
            _error = 'Failed to create user profile. Please try again.';
          } catch (deleteError) {
            print('❌ Error deleting Firebase user after DB failure: $deleteError');
            // User might need to manually delete their account or contact support
            _error = 'Account created but profile setup failed. Please try logging in or contact support.';
          }
          
          return false;
        }
        
        // Set the user as current user
        _user = newUser;
        
        // Reset manual login flag AFTER successful profile creation
        // This allows the auth state listener to work normally for subsequent logins
        _isManualLogin = false;
        
        // Create organization if organizationName is provided
        if (organizationName != null && organizationName.trim().isNotEmpty) {
          try {
            // Generate slug from organization name
            final slug = _generateSlug(organizationName.trim());
            
            // Create organization
            final orgId = await _organizationSource.createOrganization(
              name: organizationName.trim(),
              slug: slug,
              createdBy: firebaseUser.uid,
            );
            
            if (orgId != null) {
              print('✅ Organization created during signup: $orgId');
              // Load user's organizations (will include the new org)
              await _loadUserOrganizations(firebaseUser.uid);
              // Set the new organization as active
              _activeOrgId = orgId;
            } else {
              print('⚠️ Failed to create organization, but user account created');
              // Load user's organizations (will be empty)
              await _loadUserOrganizations(firebaseUser.uid);
            }
          } catch (orgError) {
            print('❌ Error creating organization during signup: $orgError');
            // User account is created, but org creation failed
            // Load user's organizations (will be empty)
            await _loadUserOrganizations(firebaseUser.uid);
            // Don't fail the signup - user can create org later
          }
        } else {
          // No organization provided - load empty organizations
          await _loadUserOrganizations(firebaseUser.uid);
        }
        
        // Update Firebase user display name
        await firebaseUser.updateDisplayName(displayName.isNotEmpty ? displayName : email.split('@')[0]);
        
        // Send email verification
        try {
          await firebaseUser.sendEmailVerification();
          print('✅ Email verification sent to: $email');
        } catch (verificationError) {
          print('⚠️ Failed to send email verification: $verificationError');
          // Don't fail the signup if email verification fails - user can request it later
        }
        
        notifyListeners();
        return true;
      }
      return false;
    } on FirebaseAuthException catch (e) {
      // If email already exists, try to sign in and complete profile setup
      if (e.code == 'email-already-in-use') {
        print('⚠️ Email already in use, attempting to sign in and complete profile setup...');
        
        try {
          // Try to sign in with the provided credentials
          final signInCredential = await _authSource!.signInWithEmailAndPassword(
            email: email,
            password: password,
          );
          
          if (signInCredential.user != null) {
            final firebaseUser = signInCredential.user!;
            
            // Check if RTDB profile exists
            final existingProfile = await _organizationSource.getUserProfile(firebaseUser.uid);
            
            if (existingProfile == null) {
              // Profile doesn't exist - create it now (recovery)
              print('📝 RTDB profile missing, creating it now...');
              final newUser = UserModel(
                uid: firebaseUser.uid,
                email: email,
                displayName: displayName.isNotEmpty ? displayName : email.split('@')[0],
                createdAt: firebaseUser.metadata.creationTime ?? DateTime.now(),
                lastLogin: DateTime.now(),
              );
              
              final dbSuccess = await _createOrUpdateUserProfile(newUser);
              if (dbSuccess) {
                print('✅ RTDB profile created successfully (recovery)');
                _user = newUser;
                
                // Load organizations
                await _loadUserOrganizations(firebaseUser.uid);
                
                // Update display name if needed
                await firebaseUser.updateDisplayName(displayName.isNotEmpty ? displayName : email.split('@')[0]);
                
                notifyListeners();
                return true;
              } else {
                _error = 'Account exists but profile setup failed. Please try logging in or contact support.';
                return false;
              }
            } else {
              // Profile exists - just sign them in
              print('✅ RTDB profile exists, signing in...');
              _user = existingProfile;
              await _loadUserOrganizations(firebaseUser.uid);
              
              // Update last login
              await _organizationSource.createOrUpdateUser(UserModel(
                uid: existingProfile.uid,
                email: existingProfile.email,
                displayName: existingProfile.displayName,
                createdAt: existingProfile.createdAt,
                lastLogin: DateTime.now(),
              ));
              
              notifyListeners();
              return true;
            }
          }
        } on FirebaseAuthException catch (signInError) {
          print('❌ Failed to sign in with existing account: ${signInError.code}');
          if (signInError.code == 'wrong-password' || signInError.code == 'invalid-credential') {
            _error = 'An account with this email already exists, but the password is incorrect. Please sign in with the correct password or use password reset.';
          } else {
            _error = 'An account with this email already exists. Please sign in instead, or use a different email.';
          }
          return false;
        } catch (signInError) {
          print('❌ Failed to sign in with existing account: $signInError');
          _error = 'An account with this email already exists. Please sign in instead, or use a different email.';
          return false;
        }
      }
      
      _error = _getAuthErrorMessage(e.code);
      return false;
    } catch (e) {
      print('❌ Unexpected error during signup: $e');
      _error = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sign up a new user (alias for signUp - kept for backward compatibility)
  /// Note: Roles are now per-organization, not per-user
  @Deprecated('Use signUp instead. Roles are now per-organization.')
  Future<bool> signUpViewer(String email, String password, String displayName) async {
    return signUp(email, password, displayName);
  }

  Future<void> signOut() async {
    try {
      await _userOrgsSubscription?.cancel();
      _userOrgsSubscription = null;
      
      await _authSource?.signOut();
      _user = null;
      _activeOrgId = null;
      _userOrganizations = {};
      _loginTimestamp = null; // Reset login timestamp on sign out
      _error = null;
      
      // Clear saved credentials
      await AuthStorageService.clearCredentials();
      
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  /// Switch to a different organization
  Future<bool> switchOrganization(String orgId) async {
    if (_user == null) return false;
    if (!_userOrganizations.containsKey(orgId)) {
      _error = 'You are not a member of this organization';
      notifyListeners();
      return false;
    }
    
    _activeOrgId = orgId;
    notifyListeners();
    return true;
  }

  /// Load user's organizations from database
  Future<void> _loadUserOrganizations(String userId) async {
    try {
      final orgs = await _organizationSource.getUserOrganizations(userId);
      _userOrganizations = orgs;
      
      // Auto-select first organization if none is selected
      if (_activeOrgId == null && orgs.isNotEmpty) {
        _activeOrgId = orgs.keys.first;
      }
      
      // Subscribe to changes in user's organizations
      await _userOrgsSubscription?.cancel();
      _userOrgsSubscription = _organizationSource
          .watchUserOrganizations(userId)
          .listen((orgs) {
        _userOrganizations = orgs;
        
        // If current active org was removed, switch to first available
        if (_activeOrgId != null && !orgs.containsKey(_activeOrgId)) {
          _activeOrgId = orgs.isEmpty ? null : orgs.keys.first;
        } else if (_activeOrgId == null && orgs.isNotEmpty) {
          _activeOrgId = orgs.keys.first;
        }
        
        notifyListeners();
      });
      
      notifyListeners();
    } catch (e) {
      print('❌ Error loading user organizations: $e');
      _userOrganizations = {};
    }
  }

  /// Refresh user's organizations (public method)
  Future<void> refreshUserOrganizations() async {
    if (_user != null) {
      await _loadUserOrganizations(_user!.uid);
    }
  }

  /// Check and refresh email verification status
  /// This should be called when the user verifies their email
  Future<void> checkAndRefreshVerificationStatus() async {
    final firebaseUser = _authSource?.currentUser;
    if (firebaseUser != null) {
      await firebaseUser.reload();
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null && currentUser.emailVerified) {
        // Email is now verified, reload user data if needed
        if (_user != null) {
          await _loadUserData(_user!.uid);
        }
        notifyListeners();
      }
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

  /// Generate a URL-friendly slug from organization name
  String _generateSlug(String name) {
    // Convert to lowercase
    String slug = name.toLowerCase();
    
    // Replace spaces and special characters with hyphens
    slug = slug.replaceAll(RegExp(r'[^\w\s-]'), ''); // Remove special chars
    slug = slug.replaceAll(RegExp(r'\s+'), '-'); // Replace spaces with hyphens
    slug = slug.replaceAll(RegExp(r'-+'), '-'); // Replace multiple hyphens with single
    slug = slug.replaceAll(RegExp(r'^-|-$'), ''); // Remove leading/trailing hyphens
    
    // Ensure slug is not empty
    if (slug.isEmpty) {
      slug = 'org-${DateTime.now().millisecondsSinceEpoch}';
    }
    
    return slug;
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
