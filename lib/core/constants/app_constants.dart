class AppConstants {
  // Firebase Configuration
  static const String firebaseApiKey = "REMOVED_FIREBASE_API_KEY";
  static const String firebaseAuthDomain = "biotech-lab-digital-twin.firebaseapp.com";
  static const String firebaseDatabaseUrl = "https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app";
  static const String firebaseProjectId = "biotech-lab-digital-twin";
  static const String firebaseStorageBucket = "biotech-lab-digital-twin.firebasestorage.app";
  static const String firebaseMessagingSenderId = "487853760647";
  static const String firebaseAppId = "1:487853760647:web:7bcb72ad0bc360ac535822";
  static const String firebaseMeasurementId = "G-6K4EM038GJ";

  // Device IDs
  static const String freezerDeviceId = "9xlWS3FcbndS8B9SPrrka3dweD12";
  static const String incubatorDeviceId = "SXL90OgtnvVaySjf0uZAmxDN7503";
  
  // Owner UUID
  static const String ownerUuid = "MI9BTPUws8W6opDLnbo2SA0PcO73";

  // User Roles
  static const String roleOwner = 'owner';
  static const String roleAdmin = 'admin';
  static const String roleTech = 'tech';
  static const String roleViewer = 'viewer';
  
  // All roles list
  static const List<String> roles = [roleOwner, roleAdmin, roleTech, roleViewer];

  // Device Types
  static const String deviceTypeFreezer = 'freezer';
  static const String deviceTypeIncubator = 'incubator';

  // Alert Severities
  static const String alertSeverityCritical = 'critical';
  static const String alertSeverityWarning = 'warning';
  static const String alertSeverityInfo = 'info';

  // Alert Status
  static const String alertStatusActive = 'active';
  static const String alertStatusAcknowledged = 'acknowledged';
  static const String alertStatusResolved = 'resolved';

  // Door Status
  static const String doorStatusOpen = 'open';
  static const String doorStatusClosed = 'closed';

  // Maintenance Types
  static const String maintenanceTypeService = 'service';
  static const String maintenanceTypeCalibration = 'calibration';
  static const String maintenanceTypeCleaning = 'cleaning';
  static const String maintenanceTypeRepair = 'repair';
}
