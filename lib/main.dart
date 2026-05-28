import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'core/constants/app_constants.dart';
import 'core/utils/debug_logger.dart';
import 'services/real_notification_service.dart';
import 'services/background_monitoring_service.dart';
import 'services/network_service.dart';
import 'services/alert_audio_service.dart';
import 'app.dart';

class _BootstrapResult {
  final bool firebaseReady;
  final String? errorMessage;

  const _BootstrapResult({
    required this.firebaseReady,
    this.errorMessage,
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase synchronously first
  final bootstrapResult = await _initializeFirebaseSync();
  
  // Run other initialization in background only if Firebase is available
  if (bootstrapResult.firebaseReady) {
    _initializeAppInBackground();
  }
  
  // Start the app
  runApp(BiotechLabApp(
    firebaseReady: bootstrapResult.firebaseReady,
    bootstrapError: bootstrapResult.errorMessage,
  ));
}

Future<_BootstrapResult> _initializeFirebaseSync() async {
  try {
    DebugLogger.log('🔥 Initializing Firebase synchronously...');
    _validateFirebaseConfiguration();
    
    // Check if Firebase is already initialized
    try {
      Firebase.app();
      DebugLogger.success('Firebase already initialized');
      return const _BootstrapResult(firebaseReady: true);
    } catch (e) {
      DebugLogger.log('Firebase not initialized, proceeding...');
    }
    
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: AppConstants.firebaseApiKey,
        authDomain: AppConstants.firebaseAuthDomain,
        databaseURL: AppConstants.firebaseDatabaseUrl,
        projectId: AppConstants.firebaseProjectId,
        storageBucket: AppConstants.firebaseStorageBucket,
        messagingSenderId: AppConstants.firebaseMessagingSenderId,
        appId: AppConstants.firebaseAppId,
        measurementId: AppConstants.firebaseMeasurementId,
      ),
    );

    // Configure Firebase Auth to handle reCAPTCHA issues
    try {
      await FirebaseAuth.instance.setSettings(
        appVerificationDisabledForTesting: true,
      );
      DebugLogger.success('App verification disabled for testing');
    } catch (e) {
      DebugLogger.warning('Could not disable app verification: $e');
    }
    
    DebugLogger.success('Firebase initialized successfully');
    return const _BootstrapResult(firebaseReady: true);
  } catch (e) {
    DebugLogger.error('Firebase initialization failed', e);
    return _BootstrapResult(
      firebaseReady: false,
      errorMessage: e.toString(),
    );
  }
}

void _validateFirebaseConfiguration() {
  final required = <String, String>{
    'FIREBASE_API_KEY': AppConstants.firebaseApiKey,
    'FIREBASE_AUTH_DOMAIN': AppConstants.firebaseAuthDomain,
    'FIREBASE_DATABASE_URL': AppConstants.firebaseDatabaseUrl,
    'FIREBASE_PROJECT_ID': AppConstants.firebaseProjectId,
    'FIREBASE_STORAGE_BUCKET': AppConstants.firebaseStorageBucket,
    'FIREBASE_MESSAGING_SENDER_ID': AppConstants.firebaseMessagingSenderId,
    'FIREBASE_APP_ID': AppConstants.firebaseAppId,
  };

  final missingKeys = required.entries
      .where((entry) => entry.value.trim().isEmpty)
      .map((entry) => entry.key)
      .toList();

  if (missingKeys.isNotEmpty) {
    throw StateError(
      'Missing Firebase configuration. Provide values with --dart-define for: ${missingKeys.join(', ')}',
    );
  }
}

Future<void> _initializeAppInBackground() async {
  try {
    DebugLogger.log('🚀 Starting background initialization...');
    
    // Initialize services in background
    await _initializeServicesInBackground();
    
    DebugLogger.success('Background initialization completed');
  } catch (e) {
    DebugLogger.error('Background initialization failed', e);
  }
}

Future<void> _initializeServicesInBackground() async {
  try {
    // Initialize notification service
    await RealNotificationService().initialize();
    
    // Initialize alert audio service (for in-app alert sounds)
    await AlertAudioService().initialize();
    
    // Initialize network service
    NetworkService().initialize();
    
    // Start background monitoring service - only reads alerts from Firebase, doesn't create any
    // Alert generation is handled by GitHub Actions only
    await BackgroundMonitoringService().startBackgroundMonitoring();
    
    DebugLogger.success('Services initialized in background');
  } catch (e) {
    DebugLogger.error('Service initialization failed', e);
  }
}