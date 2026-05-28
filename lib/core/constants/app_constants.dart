class AppConstants {
  // Firebase configuration (set via --dart-define)
  static const String firebaseApiKey =
      String.fromEnvironment('FIREBASE_API_KEY', defaultValue: '');
  static const String firebaseAuthDomain =
      String.fromEnvironment('FIREBASE_AUTH_DOMAIN', defaultValue: '');
  static const String firebaseDatabaseUrl =
      String.fromEnvironment('FIREBASE_DATABASE_URL', defaultValue: '');
  static const String firebaseProjectId =
      String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: '');
  static const String firebaseStorageBucket =
      String.fromEnvironment('FIREBASE_STORAGE_BUCKET', defaultValue: '');
  static const String firebaseMessagingSenderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID', defaultValue: '');
  static const String firebaseAppId =
      String.fromEnvironment('FIREBASE_APP_ID', defaultValue: '');
  static const String firebaseMeasurementId =
      String.fromEnvironment('FIREBASE_MEASUREMENT_ID', defaultValue: '');

  // Optional app-specific identifiers (also configurable via --dart-define)
  static const String freezerDeviceId =
      String.fromEnvironment('DEFAULT_FREEZER_DEVICE_ID', defaultValue: '');
  static const String incubatorDeviceId =
      String.fromEnvironment('DEFAULT_INCUBATOR_DEVICE_ID', defaultValue: '');
  static const String ownerUuid =
      String.fromEnvironment('DEFAULT_OWNER_UUID', defaultValue: '');
  static const String cloudFunctionsBaseUrl =
      String.fromEnvironment('CLOUD_FUNCTIONS_BASE_URL', defaultValue: '');
  static const String adminServiceAccountEmail =
      String.fromEnvironment('ADMIN_SERVICE_ACCOUNT_EMAIL', defaultValue: '');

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
