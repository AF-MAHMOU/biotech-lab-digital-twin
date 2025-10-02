import 'package:firebase_core/firebase_core.dart';

class FirebaseConfig {
  static const String apiKey = "YOUR_FIREBASE_API_KEY_HERE";
  static const String authDomain = "biotech-lab-digital-twin.firebaseapp.com";
  static const String databaseURL = "https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app";
  static const String projectId = "biotech-lab-digital-twin";
  static const String storageBucket = "biotech-lab-digital-twin.firebasestorage.app";
  static const String messagingSenderId = "487853760647";
  static const String appId = "1:487853760647:web:7bcb72ad0bc360ac535822";
  static const String measurementId = "G-6K4EM038GJ";

  // Device IDs
  static const String freezerDeviceId = "9xlWS3FcbndS8B9SPrrka3dweD12";
  static const String incubatorDeviceId = "SXL90OgtnvVaySjf0uZAmxDN7503";
  
  // Owner UUID
  static const String ownerUuid = "MI9BTPUws8W6opDLnbo2SA0PcO73";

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
