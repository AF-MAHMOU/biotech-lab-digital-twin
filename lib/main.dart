import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'core/constants/app_constants.dart';
import 'services/real_notification_service.dart';
import 'services/background_monitoring_service.dart';
import 'services/app_error_handler.dart';
import 'services/network_service.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase synchronously first
  await _initializeFirebaseSync();
  
  // Run other initialization in background
  _initializeAppInBackground();
  
  // Start the app
  runApp(const BiotechLabApp());
}

Future<void> _initializeFirebaseSync() async {
  try {
    print('🔥 Initializing Firebase synchronously...');
    
    // Check if Firebase is already initialized
    try {
      Firebase.app();
      print('✅ Firebase already initialized');
      return;
    } catch (e) {
      print('Firebase not initialized, proceeding...');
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
      print('✅ App verification disabled for testing');
    } catch (e) {
      print('Could not disable app verification: $e');
    }
    
    print('✅ Firebase initialized successfully');
  } catch (e) {
    print('❌ Firebase initialization failed: $e');
  }
}

Future<void> _initializeAppInBackground() async {
  try {
    print('🚀 Starting background initialization...');
    
    // Initialize services in background
    await _initializeServicesInBackground();
    
    print('✅ Background initialization completed');
  } catch (e) {
    print('❌ Background initialization failed: $e');
  }
}

Future<void> _initializeServicesInBackground() async {
  try {
    // Initialize notification service
    await RealNotificationService().initialize();
    
    // Initialize network service
    NetworkService().initialize();
    
    // Start background monitoring service - only reads alerts from Firebase, doesn't create any
    // Alert generation is handled by GitHub Actions only
    await BackgroundMonitoringService().startBackgroundMonitoring();
    
    print('✅ Services initialized in background');
  } catch (e) {
    print('❌ Service initialization failed: $e');
  }
}