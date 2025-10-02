import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../state/auth/auth_provider.dart' as app_auth;

class AppErrorHandler {
  static final AppErrorHandler _instance = AppErrorHandler._internal();
  factory AppErrorHandler() => _instance;
  AppErrorHandler._internal();

  app_auth.AuthProvider? _authProvider;

  void initialize(app_auth.AuthProvider authProvider) {
    _authProvider = authProvider;
    _setupErrorHandling();
  }

  void _setupErrorHandling() {
    // Handle Flutter framework errors
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      _handleError('Flutter Error', details.exception, details.stack);
    };

    // Handle platform errors
    PlatformDispatcher.instance.onError = (error, stack) {
      _handleError('Platform Error', error, stack);
      return true;
    };
  }

  void _handleError(String type, dynamic error, StackTrace? stack) {
    print('🚨 $type: $error');
    print('Stack trace: $stack');

    // Check if it's an authentication-related error
    if (error.toString().contains('reCAPTCHA') ||
        error.toString().contains('network') ||
        error.toString().contains('auth') ||
        error.toString().contains('FirebaseAuth')) {
      _handleAuthError();
    }
  }

  Future<void> _handleAuthError() async {
    try {
      print('🔄 Handling auth error from global handler...');
      if (_authProvider != null) {
        await _authProvider!.handleUnexpectedLogout();
      }
    } catch (e) {
      print('❌ Error in global auth handler: $e');
    }
  }

  // Handle network connectivity issues
  Future<void> handleNetworkError() async {
    try {
      print('🌐 Extended network outage - clearing auth state...');
      if (_authProvider != null) {
        await _authProvider!.handleUnexpectedLogout();
      }
    } catch (e) {
      print('❌ Error handling network issue: $e');
    }
  }

  // Handle Firebase connection issues
  Future<void> handleFirebaseError() async {
    try {
      print('🔥 Firebase error detected - resetting auth state...');
      if (_authProvider != null) {
        await _authProvider!.handleUnexpectedLogout();
      }
    } catch (e) {
      print('❌ Error handling Firebase issue: $e');
    }
  }
}
