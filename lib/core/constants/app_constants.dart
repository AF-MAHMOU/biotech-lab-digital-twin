class AppConstants {
  // Firebase Configuration - MOVED TO ENVIRONMENT VARIABLES
  // These should be loaded from environment variables or secure config files
  // NEVER hardcode API keys in source code!
  static const String firebaseApiKey = "YOUR_FIREBASE_API_KEY_HERE";
  static const String firebaseAuthDomain = "your-project.firebaseapp.com";
  static const String firebaseDatabaseUrl = "https://your-project-default-rtdb.region.firebasedatabase.app";
  static const String firebaseProjectId = "your-project-id";
  static const String firebaseStorageBucket = "your-project.firebasestorage.app";
  static const String firebaseMessagingSenderId = "YOUR_SENDER_ID";
  static const String firebaseAppId = "YOUR_APP_ID";
  static const String firebaseMeasurementId = "YOUR_MEASUREMENT_ID";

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
