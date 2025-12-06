import 'package:flutter/foundation.dart';

/// Debug logger that only prints in debug mode
/// In production builds, all logs are suppressed
class DebugLogger {
  static void log(String message) {
    if (kDebugMode) {
      print(message);
    }
  }
  
  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    if (kDebugMode) {
      print('❌ $message');
      if (error != null) {
        print('   Error: $error');
      }
      if (stackTrace != null) {
        print('   Stack: $stackTrace');
      }
    }
  }
  
  static void success(String message) {
    if (kDebugMode) {
      print('✅ $message');
    }
  }
  
  static void warning(String message) {
    if (kDebugMode) {
      print('⚠️ $message');
    }
  }
  
  static void info(String message) {
    if (kDebugMode) {
      print('ℹ️ $message');
    }
  }
}

