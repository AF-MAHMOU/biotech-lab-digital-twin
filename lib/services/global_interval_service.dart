import 'package:firebase_database/firebase_database.dart';
import 'settings_service.dart';

/// Service that provides global device-aware intervals
/// Device configuration overrides personal settings for lab consistency
class GlobalIntervalService {
  static final GlobalIntervalService _instance = GlobalIntervalService._internal();
  factory GlobalIntervalService() => _instance;
  GlobalIntervalService._internal();

  final SettingsService _settingsService = SettingsService();
  final FirebaseDatabase _database = FirebaseDatabase.instance;
  
  // Cache for device intervals to avoid repeated Firebase calls (keyed by organizationId)
  final Map<String, Map<String, int?>> _deviceIntervalsCache = {};
  final Map<String, DateTime?> _lastCacheUpdate = {};
  String? _organizationId;
  static const Duration _cacheExpiry = Duration(minutes: 5);

  /// Set the active organization ID
  void setOrganizationId(String? organizationId) {
    _organizationId = organizationId;
    print('📋 GlobalIntervalService: Organization ID set to $organizationId');
  }

  /// Helper method to get organization-scoped path
  DatabaseReference _orgPath(String path) {
    final orgId = _organizationId;
    if (orgId != null && orgId.isNotEmpty) {
      return _database.ref('organizations/$orgId/$path');
    }
    // Fallback to root-level path if no orgId (backward compatibility)
    print('⚠️ GlobalIntervalService: No organizationId set, using root-level path for $path');
    return _database.ref(path);
  }

  /// Get the effective refresh interval (personal settings can override device config)
  /// This is for app refresh frequency - users can choose their own refresh rate
  Future<int> getEffectiveRefreshInterval() async {
    // Always use personal settings first - user can override device config
    final personalInterval = await _settingsService.refreshInterval;
    print('🌐 GlobalInterval: Using personal refresh interval: ${personalInterval}s (user preference)');
    return personalInterval;
  }

  /// Get the effective heartbeat interval (device config ALWAYS overrides personal settings)
  /// This is for background monitoring - users cannot override
  Future<int> getEffectiveHeartbeatInterval() async {
    final deviceHeartbeatInterval = await _getDeviceHeartbeatInterval();
    if (deviceHeartbeatInterval != null) {
      print('🌐 GlobalInterval: Using device heartbeat interval: ${deviceHeartbeatInterval}s (user cannot override)');
      return deviceHeartbeatInterval;
    }

    // Fallback to default
    print('🌐 GlobalInterval: Using default heartbeat interval: 30s (no device config)');
    return 30;
  }

  /// Get the effective alert threshold (personal settings CAN override device config)
  /// This is for notifications - users can choose their own notification frequency
  Future<int> getEffectiveAlertThreshold() async {
    // Check if user has customized their notification settings
    final personalNotificationInterval = await _getPersonalNotificationInterval();
    
    if (personalNotificationInterval != null) {
      print('🌐 GlobalInterval: Using personal notification interval: ${personalNotificationInterval}s (user override)');
      return personalNotificationInterval;
    }

    // Use device config if user hasn't customized
    final deviceAlertThreshold = await _getDeviceAlertThreshold();
    if (deviceAlertThreshold != null) {
      print('🌐 GlobalInterval: Using device alert threshold: ${deviceAlertThreshold}s (default)');
      return deviceAlertThreshold;
    }

    // Fallback to default
    print('🌐 GlobalInterval: Using default alert threshold: 60s (no config)');
    return 60;
  }

  /// Get personal notification interval from settings
  /// Returns null if user hasn't customized (meaning use device default)
  Future<int?> _getPersonalNotificationInterval() async {
    try {
      // Check if user has a custom notification interval setting
      // This would be a new setting in SettingsService
      final customInterval = await _settingsService.getCustomNotificationInterval();
      return customInterval;
    } catch (e) {
      print('Error getting personal notification interval: $e');
      return null;
    }
  }

  /// Get device data interval from Firebase
  Future<int?> _getDeviceDataInterval() async {
    if (_organizationId == null || _organizationId!.isEmpty) {
      return null;
    }
    await _updateDeviceIntervalsCache();
    final orgId = _organizationId!;
    return _deviceIntervalsCache[orgId]?['dataInterval'];
  }

  /// Get device heartbeat interval from Firebase
  Future<int?> _getDeviceHeartbeatInterval() async {
    if (_organizationId == null || _organizationId!.isEmpty) {
      return null;
    }
    await _updateDeviceIntervalsCache();
    final orgId = _organizationId!;
    return _deviceIntervalsCache[orgId]?['heartbeatInterval'];
  }

  /// Get device alert threshold from Firebase
  Future<int?> _getDeviceAlertThreshold() async {
    if (_organizationId == null || _organizationId!.isEmpty) {
      return null;
    }
    await _updateDeviceIntervalsCache();
    final orgId = _organizationId!;
    return _deviceIntervalsCache[orgId]?['alertThreshold'];
  }

  /// Update device intervals cache from Firebase
  Future<void> _updateDeviceIntervalsCache() async {
    // Check if organizationId is set
    if (_organizationId == null || _organizationId!.isEmpty) {
      print('⚠️ GlobalIntervalService: Cannot update cache - no organizationId set');
      return;
    }
    
    final orgId = _organizationId!;
    
    // Check if cache is still valid
    final lastUpdate = _lastCacheUpdate[orgId];
    if (lastUpdate != null && 
        DateTime.now().difference(lastUpdate) < _cacheExpiry) {
      return; // Cache is still valid
    }

    try {
      print('🔄 GlobalInterval: Updating device intervals cache from Firebase for org: $orgId...');
      
      final devicesSnapshot = await _orgPath('devices').get();
      
      if (devicesSnapshot.exists) {
        final devicesData = devicesSnapshot.value as Map<dynamic, dynamic>;
        final intervals = <String, List<int>>{
          'dataInterval': [],
          'heartbeatInterval': [],
          'alertThreshold': [],
        };

        // Collect intervals from all devices
        devicesData.forEach((deviceId, deviceData) {
          try {
            final profile = deviceData['profile'];
            if (profile != null) {
              // Data interval (seconds)
              if (profile['dataIntervalSeconds'] != null) {
                intervals['dataInterval']!.add(profile['dataIntervalSeconds']);
              }
              
              // Heartbeat interval (convert minutes to seconds)
              if (profile['heartbeatIntervalMinutes'] != null) {
                intervals['heartbeatInterval']!.add(profile['heartbeatIntervalMinutes'] * 60);
              }
              
              // Alert threshold (convert minutes to seconds)
              if (profile['alertThresholdMinutes'] != null) {
                intervals['alertThreshold']!.add(profile['alertThresholdMinutes'] * 60);
              }
            }
          } catch (e) {
            print('Error parsing device $deviceId intervals: $e');
          }
        });

        // Use minimum intervals across all devices (most responsive)
        final deviceIntervals = <String, int?>{};
        deviceIntervals['dataInterval'] = intervals['dataInterval']!.isEmpty 
            ? null 
            : intervals['dataInterval']!.reduce((a, b) => a < b ? a : b);
        deviceIntervals['heartbeatInterval'] = intervals['heartbeatInterval']!.isEmpty 
            ? null 
            : intervals['heartbeatInterval']!.reduce((a, b) => a < b ? a : b);
        deviceIntervals['alertThreshold'] = intervals['alertThreshold']!.isEmpty 
            ? null 
            : intervals['alertThreshold']!.reduce((a, b) => a < b ? a : b);

        _deviceIntervalsCache[orgId] = deviceIntervals;
        _lastCacheUpdate[orgId] = DateTime.now();
        
        print('✅ GlobalInterval: Cache updated for org $orgId - Data: ${deviceIntervals['dataInterval']}s, '
              'Heartbeat: ${deviceIntervals['heartbeatInterval']}s, '
              'Alert: ${deviceIntervals['alertThreshold']}s');
      } else {
        print('ℹ️ GlobalInterval: No devices found in Firebase for org $orgId');
        _deviceIntervalsCache[orgId] = {};
        _lastCacheUpdate[orgId] = DateTime.now();
      }
    } catch (e) {
      print('❌ GlobalInterval: Error updating cache: $e');
      // Keep existing cache on error
    }
  }

  /// Force refresh the device intervals cache
  Future<void> refreshDeviceIntervals() async {
    final orgId = _organizationId ?? 'default';
    _lastCacheUpdate[orgId] = null; // Force cache refresh
    await _updateDeviceIntervalsCache();
  }

  /// Get current device intervals (for debugging/info)
  Map<String, int?> getCurrentDeviceIntervals() {
    final orgId = _organizationId ?? 'default';
    final intervals = _deviceIntervalsCache[orgId];
    return intervals != null ? Map.from(intervals) : {};
  }

  /// Check if device intervals are being used (vs personal settings)
  bool isUsingDeviceIntervals() {
    final orgId = _organizationId ?? 'default';
    final intervals = _deviceIntervalsCache[orgId];
    return intervals != null && 
           intervals.isNotEmpty && 
           intervals.values.any((interval) => interval != null);
  }

  /// Get interval source info for UI display
  Map<String, String> getIntervalSourceInfo() {
    final orgId = _organizationId ?? 'default';
    final intervals = _deviceIntervalsCache[orgId] ?? {};
    return {
      'dataInterval': intervals['dataInterval'] != null 
          ? 'Device Config (${intervals['dataInterval']}s)' 
          : 'Personal Settings',
      'heartbeatInterval': intervals['heartbeatInterval'] != null 
          ? 'Device Config (${intervals['heartbeatInterval']}s)' 
          : 'Default (30s)',
      'alertThreshold': intervals['alertThreshold'] != null 
          ? 'Device Config (${intervals['alertThreshold']}s)' 
          : 'Default (60s)',
    };
  }
}
