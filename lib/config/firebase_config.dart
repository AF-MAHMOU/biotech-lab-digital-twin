import 'package:firebase_core/firebase_core.dart';
import '../core/constants/app_constants.dart';

class FirebaseConfig {
  static const String apiKey = AppConstants.firebaseApiKey;
  static const String authDomain = AppConstants.firebaseAuthDomain;
  static const String databaseURL = AppConstants.firebaseDatabaseUrl;
  static const String projectId = AppConstants.firebaseProjectId;
  static const String storageBucket = AppConstants.firebaseStorageBucket;
  static const String messagingSenderId = AppConstants.firebaseMessagingSenderId;
  static const String appId = AppConstants.firebaseAppId;
  static const String measurementId = AppConstants.firebaseMeasurementId;

  // Device IDs
  static const String freezerDeviceId = AppConstants.freezerDeviceId;
  static const String incubatorDeviceId = AppConstants.incubatorDeviceId;

  // Owner UUID
  static const String ownerUuid = AppConstants.ownerUuid;

  static FirebaseOptions get firebaseOptions => const FirebaseOptions(
    apiKey: apiKey,
    authDomain: authDomain,
    databaseURL: databaseURL,
    projectId: projectId,
    storageBucket: storageBucket,
    messagingSenderId: messagingSenderId,
    appId: appId,
    measurementId: measurementId,
  );
}
