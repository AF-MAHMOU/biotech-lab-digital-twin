import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../services/theme_service.dart';
import '../../../state/auth/auth_provider.dart' as app_auth;
import '../../../services/auth_storage_service.dart';
import '../../widgets/tutorial_video_overlay.dart';
import '../organization/organizations_homepage.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _organizationNameController = TextEditingController();
  
  bool _isSignUp = true; // Default to registration
  bool _rememberMe = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _createOrganization = false; // Checkbox for creating organization

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _organizationNameController.dispose();
    super.dispose();
  }

  void _showCreateOrgDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            Icon(Icons.business, color: AppColors.primary, size: 24),
            const SizedBox(width: 12),
            Text(
              'Create Your Organization',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: context.themeTextPrimary,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'When to create an organization:',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: context.themeTextPrimary,
              ),
            ),
            const SizedBox(height: 12),
            _buildDialogBulletPoint(
              context,
              Icons.person_add,
              'You\'re setting up your own lab or facility',
              'Create an organization to manage your devices and team.',
            ),
            const SizedBox(height: 12),
            _buildDialogBulletPoint(
              context,
              Icons.group_add,
              'You\'re an independent researcher or lab manager',
              'Start your own organization to have full control.',
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.primary.withOpacity(0.3),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'If you\'re joining an existing organization, wait for an invitation instead.',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.themeTextPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: context.themeTextSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              setState(() {
                _createOrganization = true;
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Create Organization',
              style: TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogBulletPoint(
    BuildContext context,
    IconData icon,
    String title,
    String description,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          color: AppColors.primary,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: context.themeTextPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(
                  fontSize: 13,
                  color: context.themeTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _loadSavedCredentials() async {
    // Always clear auto-login flag first to prevent unwanted auto-login
    await AuthStorageService.setAutoLogin(false);
    
    final credentials = await AuthStorageService.getSavedCredentials();
    if (credentials['rememberMe'] && credentials['email'].isNotEmpty) {
      setState(() {
        _emailController.text = credentials['email'];
        _passwordController.text = credentials['password'];
        _rememberMe = true;
      });
      // Only set auto-login to true if rememberMe was explicitly true
      await AuthStorageService.setAutoLogin(true);
    } else {
      // If rememberMe was false, ensure auto-login is also disabled
      await AuthStorageService.setAutoLogin(false);
    }
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
    bool success;

    if (_isSignUp) {
      final fullName = '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'.trim();
      // Only pass organization name if checkbox is checked and name is provided
      final organizationName = _createOrganization ? _organizationNameController.text.trim() : null;
      success = await authProvider.signUp(
        _emailController.text.trim(),
        _passwordController.text,
        fullName,
        organizationName: organizationName,
      );
    } else {
      // If "Remember Me" is unchecked, clear any existing auto-login flag first
      if (!_rememberMe) {
        await AuthStorageService.setAutoLogin(false);
      }
      
      success = await authProvider.signIn(
        _emailController.text.trim(),
        _passwordController.text,
        rememberMe: _rememberMe,
      );
    }

    if (success && mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const OrganizationsHomepage()),
      );
    } else if (mounted) {
      // Get the error message from AuthProvider (should be user-friendly)
      final errorMessage = authProvider.error ?? 'Email or password is incorrect.';
      print('🔐 Login failed: $errorMessage');
      
      // Check if it's a network/reCAPTCHA error and offer retry
      final isNetworkError = errorMessage.contains('network') || 
                            errorMessage.contains('reCAPTCHA') || 
                            errorMessage.contains('timeout') ||
                            errorMessage.contains('SocketException');

      if (isNetworkError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Network error occurred. Tap to retry with fresh state'),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: () => _retryAuthentication(),
            ),
          ),
        );
      } else {
        // Show the user-friendly error message from AuthProvider
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _retryAuthentication() async {
    final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
    
    // Show retry message
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🔄 Retrying authentication with fresh state...'),
        backgroundColor: Colors.blue,
        duration: Duration(seconds: 2),
      ),
    );

    // If "Remember Me" is unchecked, clear any existing auto-login flag first
    if (!_rememberMe) {
      await AuthStorageService.setAutoLogin(false);
    }

    // Retry authentication
    final success = await authProvider.retryAuthentication(
      _emailController.text.trim(),
      _passwordController.text,
      rememberMe: _rememberMe,
    );

    if (success && mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const OrganizationsHomepage()),
      );
    } else if (mounted) {
      // Get the error message from AuthProvider (should be user-friendly)
      final retryError = authProvider.error ?? 'Email or password is incorrect.';
      print('🔄 Retry authentication failed: $retryError');
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(retryError),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          // Dark mode toggle button
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Consumer<ThemeService>(
                  builder: (context, themeService, child) {
                    return IconButton(
                      icon: Icon(
                        themeService.isDarkMode ? FeatherIcons.sun : FeatherIcons.moon,
                        size: 24,
                      ),
                      onPressed: () => themeService.toggleTheme(),
                      tooltip: themeService.isDarkMode ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                    );
                  },
                ),
              ),
            ),
          ),
          // Login form content
          SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),
                
                // App Icon and Title with better styling
                Center(
                  child: Column(
                    children: [
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppColors.primary,
                              AppColors.primary.withOpacity(0.8),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withOpacity(0.3),
                              blurRadius: 15,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.science_outlined,
                          size: 50,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        AppText.appName,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: context.themeTextPrimary,
                          letterSpacing: 0.5,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        AppText.appSubtitle,
                        style: TextStyle(
                          fontSize: 16,
                          color: context.themeTextSecondary,
                          fontWeight: FontWeight.w400,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      // Watch Tutorial Button
                      TextButton.icon(
                        onPressed: () => _showTutorialVideo(context),
                        icon: const Icon(Icons.play_circle_outline, size: 18),
                        label: const Text('Watch Tutorial'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 40),
                
                // Enhanced Form Card
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 20,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _isSignUp ? AppText.createAccount : AppText.signIn,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: context.themeTextPrimary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _isSignUp 
                                ? 'Create your account to get started'
                                : 'Welcome back! Please sign in to continue',
                            style: TextStyle(
                              fontSize: 14,
                              color: context.themeTextSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 32),
                          
                          // Email Field with enhanced styling
                          _buildTextField(
                            controller: _emailController,
                            label: AppText.email,
                            prefixIcon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Please enter your email';
                              }
                              if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
                                return 'Please enter a valid email';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 20),
                          
                          // Name Fields (Sign Up only)
                          if (_isSignUp) ...[
                            // Use Column for small screens, Row for larger screens
                            LayoutBuilder(
                              builder: (context, constraints) {
                                if (constraints.maxWidth > 400) {
                                  // Horizontal layout for wider screens
                                  return Row(
                                    children: [
                                      Expanded(
                                        child: _buildTextField(
                                          controller: _firstNameController,
                                          label: 'First Name',
                                          prefixIcon: Icons.person_outline,
                                          validator: (value) {
                                            if (value == null || value.isEmpty) {
                                              return 'Please enter your first name';
                                            }
                                            if (value.length < 2) {
                                              return 'First name must be at least 2 characters';
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: _buildTextField(
                                          controller: _lastNameController,
                                          label: 'Last Name',
                                          prefixIcon: Icons.person_outline,
                                          validator: (value) {
                                            if (value == null || value.isEmpty) {
                                              return 'Please enter your last name';
                                            }
                                            if (value.length < 2) {
                                              return 'Last name must be at least 2 characters';
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                    ],
                                  );
                                } else {
                                  // Vertical layout for narrow screens
                                  return Column(
                                    children: [
                                      _buildTextField(
                                        controller: _firstNameController,
                                        label: 'First Name',
                                        prefixIcon: Icons.person_outline,
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return 'Please enter your first name';
                                          }
                                          if (value.length < 2) {
                                            return 'First name must be at least 2 characters';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 20),
                                      _buildTextField(
                                        controller: _lastNameController,
                                        label: 'Last Name',
                                        prefixIcon: Icons.person_outline,
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return 'Please enter your last name';
                                          }
                                          if (value.length < 2) {
                                            return 'Last name must be at least 2 characters';
                                          }
                                          return null;
                                        },
                                      ),
                                    ],
                                  );
                                }
                              },
                            ),
                            const SizedBox(height: 20),
                          ],
                          
                          // Password Field with toggle visibility
                          _buildPasswordField(
                            controller: _passwordController,
                            label: AppText.password,
                            obscureText: _obscurePassword,
                            onToggleVisibility: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Please enter your password';
                              }
                              if (value.length < 6) {
                                return 'Password must be at least 6 characters';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 20),
                          
                            // Remember Me Checkbox (Sign In only)
                            if (!_isSignUp) ...[
                              Row(
                                children: [
                                  Checkbox(
                                    value: _rememberMe,
                                    onChanged: (value) async {
                                      setState(() {
                                        _rememberMe = value ?? false;
                                      });
                                      
                                      // Immediately clear auto-login if unchecked
                                      if (!_rememberMe) {
                                        await AuthStorageService.setAutoLogin(false);
                                      }
                                    },
                                    activeColor: AppColors.primary,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Remember Me',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: context.themeTextSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            const SizedBox(height: 20),
                          ],
                          
                          // Confirm Password Field (Sign Up only)
                          if (_isSignUp) ...[
                            _buildPasswordField(
                              controller: _confirmPasswordController,
                              label: 'Confirm Password',
                              obscureText: _obscureConfirmPassword,
                              onToggleVisibility: () {
                                setState(() {
                                  _obscureConfirmPassword = !_obscureConfirmPassword;
                                });
                              },
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Please confirm your password';
                                }
                                if (value != _passwordController.text) {
                                  return 'Passwords do not match';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 20),
                            
                            // Create Organization Checkbox (Sign Up only)
                            Row(
                              children: [
                                Checkbox(
                                  value: _createOrganization,
                                  onChanged: (value) {
                                    if (value == true) {
                                      // Show dialog when checking
                                      _showCreateOrgDialog(context);
                                    } else {
                                      setState(() {
                                        _createOrganization = false;
                                        _organizationNameController.clear();
                                      });
                                    }
                                  },
                                  activeColor: AppColors.primary,
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      if (!_createOrganization) {
                                        // Show dialog when clicking to check
                                        _showCreateOrgDialog(context);
                                      } else {
                                        // Uncheck directly
                                        setState(() {
                                          _createOrganization = false;
                                          _organizationNameController.clear();
                                        });
                                      }
                                    },
                                    child: Text(
                                      'Create an organization',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: context.themeTextPrimary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            // Organization Name Field (only shown when checkbox is checked)
                            if (_createOrganization) ...[
                              const SizedBox(height: 12),
                              _buildTextField(
                                controller: _organizationNameController,
                                label: 'Organization Name',
                                prefixIcon: Icons.business_outlined,
                                validator: (value) {
                                  // Required if checkbox is checked
                                  if (_createOrganization && (value == null || value.trim().isEmpty)) {
                                    return 'Please enter an organization name';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 20),
                            ] else
                              const SizedBox(height: 20),
                          ],
                          
                          // Enhanced Submit Button
        Consumer<app_auth.AuthProvider>(
          builder: (context, authProvider, child) {
                              return Container(
                                height: 56,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  gradient: LinearGradient(
                                    colors: [
                                      AppColors.primary,
                                      AppColors.primary.withOpacity(0.9),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary.withOpacity(0.3),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ElevatedButton(
                                  onPressed: authProvider.isLoading ? null : _handleSubmit,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    elevation: 0,
                                  ),
                                  child: authProvider.isLoading
                                      ? const SizedBox(
                                          height: 24,
                                          width: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                          ),
                                        )
                                      : Text(
                                          _isSignUp ? AppText.createAccount : AppText.signIn,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 24),
                          
                          // Forgot Password Button (Sign In only)
                          if (!_isSignUp) ...[
                            Center(
                              child: TextButton(
                                onPressed: () {
                                  _showForgotPasswordDialog(context);
                                },
                                child: const Text(
                                  'Forgot Password?',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          
                          // Enhanced Toggle Button
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: context.themeCardBackground,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    _isSignUp
                                        ? 'Already have an account?'
                                        : "Don't have an account?",
                                    style: TextStyle(
                                      color: context.themeTextPrimary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _isSignUp = !_isSignUp;
                                      // Reset organization checkbox when switching modes
                                      _createOrganization = false;
                                      _organizationNameController.clear();
                                    });
                                  },
                                  child: Text(
                                    _isSignUp ? 'Sign In' : 'Sign Up',
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                
                const SizedBox(height: 30),
                
                // Additional Info
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'By continuing, you agree to our Terms of Service and Privacy Policy',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.themeTextSecondary.withOpacity(0.8),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
          ), // Closes SafeArea
          // Tutorial Video Overlay (on top of login screen)
          TutorialVideoOverlay(
            videoUrl: 'https://www.youtube.com/watch?v=rWnG_lsKEm0',
            onSkip: () {
              setState(() {});
            },
            onComplete: () {
              setState(() {});
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData prefixIcon,
    required String? Function(String?) validator,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: context.isDarkMode ? Colors.black87 : AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: context.themeTextSecondary,
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: Icon(
          prefixIcon,
          color: context.themeTextSecondary.withOpacity(0.7),
        ),
        filled: true,
        fillColor: context.isDarkMode ? Colors.white : AppColors.background.withOpacity(0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: context.themeTextSecondary.withOpacity(0.1),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.primary,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.error,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.error,
            width: 2,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      validator: validator,
    );
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    required String label,
    required bool obscureText,
    required VoidCallback onToggleVisibility,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: context.isDarkMode ? Colors.black87 : AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: context.themeTextSecondary,
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: Icon(
          Icons.lock_outline,
          color: context.themeTextSecondary.withOpacity(0.7),
        ),
        suffixIcon: IconButton(
          onPressed: onToggleVisibility,
          icon: Icon(
            obscureText ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: context.themeTextSecondary.withOpacity(0.7),
          ),
        ),
        filled: true,
        fillColor: context.isDarkMode ? Colors.white : AppColors.background.withOpacity(0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: context.themeTextSecondary.withOpacity(0.1),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.primary,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.error,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.error,
            width: 2,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      validator: validator,
    );
  }

  // Forgot Password Dialog
  void _showForgotPasswordDialog(BuildContext context) {
    final TextEditingController emailController = TextEditingController();
    bool isLoading = false;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Reset Password'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Enter your email address and we\'ll send you a link to reset your password.',
                    style: TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: emailController,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email),
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.emailAddress,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isLoading ? null : () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isLoading ? null : () async {
                    if (emailController.text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter your email address'),
                          backgroundColor: AppColors.error,
                        ),
                      );
                      return;
                    }

                    setState(() {
                      isLoading = true;
                    });

                    try {
                      await FirebaseAuth.instance.sendPasswordResetEmail(
                        email: emailController.text.trim(),
                      );
                      
                      if (context.mounted) {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Password reset email sent! Check your inbox.'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        setState(() {
                          isLoading = false;
                        });
                        
                        String errorMessage = 'Failed to send reset email';
                        if (e is FirebaseAuthException) {
                          switch (e.code) {
                            case 'user-not-found':
                              errorMessage = 'No account found with this email address';
                              break;
                            case 'invalid-email':
                              errorMessage = 'Please enter a valid email address';
                              break;
                            case 'too-many-requests':
                              errorMessage = 'Too many requests. Please try again later';
                              break;
                            default:
                              errorMessage = 'Error: ${e.message}';
                          }
                        }
                        
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(errorMessage),
                            backgroundColor: AppColors.error,
                          ),
                        );
                      }
                    }
                  },
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Send Reset Email'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showTutorialVideo(BuildContext context) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      barrierDismissible: false,
      builder: (context) => const _TutorialVideoDialog(),
    );
  }
}

// Tutorial Video Dialog
class _TutorialVideoDialog extends StatefulWidget {
  const _TutorialVideoDialog();

  @override
  State<_TutorialVideoDialog> createState() => _TutorialVideoDialogState();
}

class _TutorialVideoDialogState extends State<_TutorialVideoDialog> {
  YoutubePlayerController? _controller;
  bool _isLoading = true;
  static const String _youtubeVideoUrl = 'https://www.youtube.com/watch?v=rWnG_lsKEm0';

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      // Extract video ID from YouTube URL
      final videoId = YoutubePlayer.convertUrlToId(_youtubeVideoUrl);
      
      if (videoId == null) {
        throw Exception('Invalid YouTube URL: $_youtubeVideoUrl');
      }
      
      print('🎬 Initializing YouTube video: $videoId');
      
      _controller = YoutubePlayerController(
        initialVideoId: videoId,
        flags: const YoutubePlayerFlags(
          autoPlay: true,
          mute: false,
          enableCaption: false,
          loop: false,
        ),
      );
      
      print('✅ YouTube player initialized');
      
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        
        // Listen for video completion
        _controller!.addListener(_videoListener);
      }
    } catch (e) {
      print('❌ Error initializing YouTube video: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading video: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _videoListener() {
    if (_controller != null) {
      final playerState = _controller!.value.playerState;
      // Video completed
      if (playerState == PlayerState.ended) {
        _closeDialog();
      }
    }
  }

  void _closeDialog() {
    if (_controller != null) {
      _controller!.removeListener(_videoListener);
      _controller!.pause();
      _controller!.dispose();
      _controller = null;
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: EdgeInsets.zero,
      child: Stack(
        children: [
          // YouTube video player
          if (_isLoading)
            Container(
              color: Colors.black,
              child: const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              ),
            )
          else if (_controller != null)
            Container(
              color: Colors.black,
              width: double.infinity,
              height: double.infinity,
              child: Center(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Use full width, maintain aspect ratio
                    final screenWidth = constraints.maxWidth;
                    final screenHeight = constraints.maxHeight;
                    
                    // Calculate aspect ratio - prefer 16:9 for landscape, but fill width
                    double aspectRatio = 16 / 9; // Default YouTube aspect ratio
                    
                    // If screen is portrait, use portrait-friendly aspect ratio
                    if (screenHeight > screenWidth) {
                      // Portrait mode - use wider aspect ratio to fill more screen
                      aspectRatio = screenWidth / (screenHeight * 0.8); // Fill 80% of height
                    }
                    
                    return SizedBox(
                      width: screenWidth,
                      child: AspectRatio(
                        aspectRatio: aspectRatio,
                        child: YoutubePlayer(
                          controller: _controller!,
                          showVideoProgressIndicator: true,
                          progressIndicatorColor: AppColors.primary,
                          progressColors: ProgressBarColors(
                            playedColor: AppColors.primary,
                            handleColor: AppColors.primary,
                            bufferedColor: AppColors.primary.withOpacity(0.3),
                            backgroundColor: Colors.grey.withOpacity(0.3),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          
          // Close button
          Positioned(
            top: MediaQuery.of(context).padding.top + 16,
            right: 16,
            child: SafeArea(
              child: Material(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: _closeDialog,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Close',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          
          // YouTube player has built-in controls, no need for custom controls
        ],
      ),
    );
  }
}