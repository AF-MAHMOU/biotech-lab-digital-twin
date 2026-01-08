import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/utils/debug_logger.dart';
import '../../data/models/device_model.dart';
import '../../data/models/alert_model.dart';
import '../../data/models/log_model.dart';
import '../../data/sources/rtdb_source.dart';
import '../../services/real_notification_service.dart';
import '../../services/alert_state_service.dart';
import '../../services/global_interval_service.dart';
import '../../services/alert_audio_service.dart';
import '../../state/auth/auth_provider.dart' as app_auth;

class DeviceProvider with ChangeNotifier {
  RTDBSource _rtdbSource;
  final GlobalIntervalService _globalIntervalService = GlobalIntervalService();

  List<DeviceModel> _devices = [];
  List<AlertModel> _alerts = [];
  List<Map<String, dynamic>> _setupRequests = [];
  final bool _isLoading = false;
  String? _error;
  Timer? _notificationTimer;
  final Set<String> _notifiedAlerts = {}; // Track which alerts we've already notified about
  DateTime? _lastNotificationCheck; // Track last notification check time
  String? _organizationId;
  app_auth.AuthProvider? _authProvider; // Reference to AuthProvider for checking login time and active org

  List<DeviceModel> get devices => _devices;
  List<AlertModel> get alerts => _alerts;
  List<Map<String, dynamic>> get setupRequests => _setupRequests;
  int get pendingSetupRequestsCount => _setupRequests.length;
  bool get isLoading => _isLoading;
  String? get error => _error;

  DeviceProvider({String? organizationId}) 
      : _organizationId = organizationId,
        _rtdbSource = RTDBSource(organizationId: organizationId) {
    _init();
  }

  /// Set AuthProvider reference for checking login time and active organization
  void setAuthProvider(app_auth.AuthProvider? authProvider) {
    _authProvider = authProvider;
  }

  /// Update organization ID and recreate RTDBSource
  void updateOrganizationId(String? organizationId) {
    if (_organizationId != organizationId) {
      _organizationId = organizationId;
      _rtdbSource = RTDBSource(organizationId: organizationId);
      // Update GlobalIntervalService with new organization context
      _globalIntervalService.setOrganizationId(organizationId);
      // Restart services with new organization context
      restartServices();
      notifyListeners();
    }
  }
  
  /// Check if alert sound should be played
  /// Returns true only if:
  /// 1. User has an active organization (not on OrganizationsHomepage)
  /// 2. Alert was created AFTER user logged in (not old alerts)
  bool _shouldPlayAlertSound(AlertModel alert) {
    // Check if user has an active organization (not on OrganizationsHomepage)
    if (_authProvider == null || !_authProvider!.hasActiveOrganization) {
      DebugLogger.log('🔇 Skipping alert sound - user not inside an organization');
      return false;
    }
    
    // Check if alert was created after login time
    final loginTime = _authProvider!.loginTimestamp;
    if (loginTime == null) {
      DebugLogger.log('🔇 Skipping alert sound - no login timestamp available');
      return false;
    }
    
    // Only play sound if alert was created AFTER login
    final alertCreatedAfterLogin = alert.timestamp.isAfter(loginTime);
    if (!alertCreatedAfterLogin) {
      DebugLogger.log('🔇 Skipping alert sound - alert is old (created: ${alert.timestamp}, login: $loginTime)');
      return false;
    }
    
    return true;
  }

  void _init() {
    // Check if user is authenticated before starting services
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      DebugLogger.warning('⚠️ DeviceProvider: No authenticated user - skipping initialization');
      return;
    }
    
    // Check if organizationId is set
    if (_organizationId == null || _organizationId!.isEmpty) {
      DebugLogger.warning('⚠️ DeviceProvider: No organizationId set - skipping initialization');
      return;
    }
    
    DebugLogger.log('✅ DeviceProvider: User authenticated (${user.email}) with org: $_organizationId - starting services');
    _listenToDevices();
    _listenToAlerts();
    _listenToSetupRequests();
    _startNotificationTimer();
  }

  /// Restart services when user logs in
  void restartServices() {
    // Check if user is authenticated
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot restart services - user not authenticated');
      return;
    }
    
    // Check if organizationId is set
    if (_organizationId == null || _organizationId!.isEmpty) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot restart services - no organizationId set');
      return;
    }
    
    DebugLogger.log('🔄 DeviceProvider: Restarting services for authenticated user with org: $_organizationId');
    _listenToDevices();
    _listenToAlerts();
    _listenToSetupRequests();
    _startNotificationTimer();
    // Logical alert service now runs via GitHub Actions (removed local service)
  }

  /// Stop services when user logs out
  void stopServices() {
    DebugLogger.log('🛑 DeviceProvider: Stopping services - user logged out');
    _notificationTimer?.cancel();
    _notificationTimer = null;
    _devices.clear();
    _alerts.clear();
    _setupRequests.clear();
    _notifiedAlerts.clear();
    // Logical alert service now runs via GitHub Actions (removed local service)
    notifyListeners();
  }

  void _startNotificationTimer() async {
    // Check if user is authenticated and organizationId is set
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot start notification timer - user not authenticated');
      return;
    }
    
    if (_organizationId == null || _organizationId!.isEmpty) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot start notification timer - no organizationId set');
      return;
    }
    
    // Use global interval service (device config overrides personal settings)
    final alertThresholdSeconds = await _globalIntervalService.getEffectiveAlertThreshold();
    _notificationTimer = Timer.periodic(Duration(seconds: alertThresholdSeconds), (timer) {
      _checkAndTriggerNotificationsInBackground();
    });
  }

  void _checkAndTriggerNotificationsInBackground() {
    // Check if user is still authenticated before checking notifications
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      DebugLogger.log('⚠️ DeviceProvider: User not authenticated - stopping notification timer');
      _notificationTimer?.cancel();
      _notificationTimer = null;
      return;
    }
    
    // Debounce: Only check if at least 30 seconds have passed since last check
    final now = DateTime.now();
    if (_lastNotificationCheck != null && 
        now.difference(_lastNotificationCheck!).inSeconds < 30) {
      return; // Skip this check
    }
    
    _lastNotificationCheck = now;
    
    // Only check if we have alerts and there might be new ones
    if (_alerts.isNotEmpty) {
      // Run notification check in background isolate
      Future.microtask(() => _checkAndTriggerNotifications());
    }
  }

  void _checkAndTriggerNotifications() async {
    // Only check if we have alerts
    if (_alerts.isNotEmpty) {
      final notificationService = RealNotificationService();
      final alertStateService = AlertStateService();
      
      // Check for critical alerts and trigger notifications (only once per alert)
      for (AlertModel alert in _alerts) {
        if (alert.severity == 'critical' && !_notifiedAlerts.contains(alert.id)) {
          // Check if alert has been viewed before showing notification
          final isViewed = await alertStateService.isAlertViewed(alert.id);
          
          if (!isViewed) {
            DebugLogger.log('🚨 TIMER TRIGGERED ALERT: ${alert.deviceName}: ${alert.message}');
            
            // Mark this alert as notified
            _notifiedAlerts.add(alert.id);
            
          // Trigger background notification
          notificationService.triggerBackgroundAlert(
            title: '🚨 Critical Alert',
            body: '${alert.deviceName}: ${alert.message}',
            alertId: alert.id,
          );
          } else {
            DebugLogger.log('✅ Alert ${alert.id} already viewed - skipping timer notification');
          }
        }
      }
    }
  }

  void _listenToDevices() {
    // Check if user is authenticated and organizationId is set
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot listen to devices - user not authenticated');
      return;
    }
    
    if (_organizationId == null || _organizationId!.isEmpty) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot listen to devices - no organizationId set');
      return;
    }
    
    _rtdbSource.getDevicesStream().listen((devices) {
      DebugLogger.log('DeviceProvider: Received ${devices.length} devices');
      DebugLogger.log('DeviceProvider: Device IDs: ${devices.map((d) => d.id).toList()}');
      
      // Update devices immediately for UI responsiveness
      _devices = devices;
      
      // Run heavy operations in background to prevent UI blocking
      Future.microtask(() async {
        try {
          // Check for devices that are online but not sending telemetry
          // Local alert checking disabled - alerts are now generated by GitHub Actions only
          // _checkForOnlineDevicesWithoutTelemetry(devices);
          
          // Refresh global interval service cache when devices change
          await _globalIntervalService.refreshDeviceIntervals();
          
          // Restart timer with new global intervals
          DebugLogger.log('🔄 DeviceProvider: Device configuration changed - restarting timer with global intervals');
          _restartNotificationTimer();
          
          // Clear any previous errors when data loads successfully
          if (_error != null) {
            _error = null;
            DebugLogger.log('✅ DeviceProvider: Cleared previous error - data loading successfully');
          }
          notifyListeners();
        } catch (e) {
          DebugLogger.log('❌ Error in device processing: $e');
          _error = e.toString();
          notifyListeners();
        }
      });
    }, onError: (error) {
      DebugLogger.log('DeviceProvider: Device stream error: $error');
      _error = error.toString();
      notifyListeners();
    });
  }

  /// Check for devices that show as online but aren't sending telemetry data
  void _checkForOnlineDevicesWithoutTelemetry(List<DeviceModel> devices) async {
    try {
      final now = DateTime.now();
      
      for (final device in devices) {
        if (device.isOnlineButNotSendingData) {
          // Check if we already have an active alert for this issue
          final existingAlert = _alerts.firstWhere(
            (alert) => alert.deviceId == device.id && 
                      alert.message.contains('No telemetry data') &&
                      alert.severity == 'warning' &&
                      alert.status == 'active',
            orElse: () => AlertModel(
              id: '',
              deviceId: '',
              deviceName: '',
              message: '',
              severity: 'warning',
              timestamp: DateTime.now(),
              status: 'active',
            ),
          );
          
          // Only create new alert if one doesn't exist
          if (existingAlert.id.isEmpty) {
            final lastSeenText = device.lastSeen != null
                ? _formatTimeSince(device.lastSeen!)
                : 'unknown';
            
            final expectedInterval = device.dataIntervalSeconds ?? 30;
            final timeSinceLastData = device.lastSeen != null
                ? now.difference(device.lastSeen!).inSeconds
                : 999999;
            
            DebugLogger.log('⚠️ Device ${device.id} (${device.displayName}) is online but not sending telemetry');
            DebugLogger.log('   Last data received: $lastSeenText');
            DebugLogger.log('   Expected interval: ${expectedInterval}s, Time since: ${timeSinceLastData}s');
            
            // Local alert creation disabled - alerts are now generated by GitHub Actions only
            // Create alert for this issue
            // final alertData = {
            //   'deviceId': device.id,
            //   'deviceName': device.displayName,
            //   'message': 'Device shows online but no telemetry data received. Last update: $lastSeenText',
            //   'severity': 'warning',
            //   'timestamp': now.millisecondsSinceEpoch, // Store in milliseconds (consistent format)
            //   'status': 'active',
            //   'type': 'telemetry_failure',
            //   'source': 'telemetry', // Mark as telemetry alert
            // };
            // 
            // await _rtdbSource.createAlert(alertData);
            
            // Note: Abnormal behavior records are created by GitHub Actions (predictive-maintenance-bot)
            // Client app should not write to /analytics/{deviceId}/abnormal due to Firebase rules
            // Only owner or predictive-maintenance-bot can write there
            // await _recordAbnormalBehavior(device, 'No telemetry data while device shows online', now);
          }
        }
      }
    } catch (e) {
      DebugLogger.log('❌ Error checking for telemetry failures: $e');
    }
  }

  /// Record abnormal behavior for analytics
  Future<void> _recordAbnormalBehavior(DeviceModel device, String reason, DateTime timestamp) async {
    try {
      final abnormalData = {
        'deviceId': device.id,
        'deviceName': device.displayName,
        'deviceType': device.type ?? 'unknown',
        'reason': reason,
        'timestamp': timestamp.millisecondsSinceEpoch, // Store in milliseconds
        'severity': 'warning',
      };
      
      await _rtdbSource.createAbnormalBehaviorRecord(device.id, abnormalData);
    } catch (e) {
      DebugLogger.log('❌ Error recording abnormal behavior: $e');
    }
  }

  /// Format time since timestamp
  String _formatTimeSince(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    if (difference.isNegative) return 'unknown';
    
    if (difference.inMinutes < 1) {
      return '${difference.inSeconds}s ago';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  void _listenToSetupRequests() {
    // Check if user is authenticated and organizationId is set
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot listen to setup requests - user not authenticated');
      return;
    }
    
    if (_organizationId == null || _organizationId!.isEmpty) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot listen to setup requests - no organizationId set');
      return;
    }
    
    DebugLogger.log('🔗 DeviceProvider: Starting setup requests listener...');
    _rtdbSource.getDeviceSetupRequestsStream().listen((requests) {
      DebugLogger.log('📡 DeviceProvider: Received ${requests.length} setup requests from Firebase');
      
      _setupRequests = requests;
      
      // Clear any previous errors when requests load successfully
      if (_error != null) {
        _error = null;
        DebugLogger.log('✅ DeviceProvider: Cleared previous error - setup requests loading successfully');
      }
      notifyListeners();
      DebugLogger.log('✅ DeviceProvider: Setup requests updated, UI notified');
    }, onError: (error) {
      DebugLogger.log('❌ DeviceProvider: Setup requests stream error: $error');
      _error = error.toString();
      notifyListeners();
    });
  }

  /// Delete a device setup request (mark as complete)
  Future<bool> completeSetupRequest(String deviceId) async {
    try {
      await _rtdbSource.deleteDeviceSetupRequest(deviceId);
      // Remove from local list
      _setupRequests.removeWhere((req) => req['deviceId'] == deviceId);
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  void _restartNotificationTimer() {
    _notificationTimer?.cancel();
    _startNotificationTimer();
  }

  void _listenToAlerts() {
    // Check if user is authenticated and organizationId is set
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot listen to alerts - user not authenticated');
      return;
    }
    
    if (_organizationId == null || _organizationId!.isEmpty) {
      DebugLogger.warning('⚠️ DeviceProvider: Cannot listen to alerts - no organizationId set');
      return;
    }
    
    DebugLogger.log('🔗 DeviceProvider: Starting alerts listener...');
    _rtdbSource.getAlertsStream().listen((alerts) async {
      DebugLogger.log('📡 DeviceProvider: Received ${alerts.length} alerts from Firebase');
      DebugLogger.log('📡 DeviceProvider: Previous alerts count: ${_alerts.length}');
      
      // Check if there are actually new alerts
      final hasNewAlerts = alerts.length > _alerts.length || 
          alerts.any((newAlert) => !_alerts.any((oldAlert) => oldAlert.id == newAlert.id));
      
      if (hasNewAlerts) {
        DebugLogger.log('🆕 DeviceProvider: New alerts detected, processing notifications...');
        // Debug: Print alert details
        for (AlertModel alert in alerts) {
          DebugLogger.log('📋 Alert: ${alert.id} - ${alert.severity} - ${alert.deviceName}: ${alert.message}');
        }
        
        // Handle alert state properly
        await _handleAlertStateUpdate(alerts);
        
        // Trigger notifications for new alerts
        _checkAndTriggerNotifications();
      } else {
        DebugLogger.log('📊 DeviceProvider: No new alerts, skipping notification processing');
      }
      
      _alerts = alerts;
      // Clear any previous errors when alerts load successfully
      if (_error != null) {
        _error = null;
        DebugLogger.log('✅ DeviceProvider: Cleared previous error - alerts loading successfully');
      }
      notifyListeners();
      DebugLogger.log('✅ DeviceProvider: Alerts updated, UI notified');
    }, onError: (error) {
      DebugLogger.log('❌ DeviceProvider: Alert stream error: $error');
      _error = error.toString();
      notifyListeners();
    });
  }

  Future<void> _handleAlertStateUpdate(List<AlertModel> newAlerts) async {
    final alertStateService = AlertStateService();
    
    // Set last app launch if not already set (but DON'T mark alerts as viewed)
    final lastLaunch = await alertStateService.getLastAppLaunch();
    if (lastLaunch == null) {
      await alertStateService.setLastAppLaunch(DateTime.now());
      DebugLogger.log('🆕 First app launch detected - NOT marking alerts as viewed yet');
    }
    
    if (newAlerts.isNotEmpty) {
      // Always check for new alerts that need notification
      DebugLogger.log('🔍 Checking alerts for notifications...');
      await _checkForNewAlertsWithState(newAlerts);
    } else {
      DebugLogger.log('🧹 No alerts currently active');
    }
  }

  Future<void> _checkForNewAlertsWithState(List<AlertModel> newAlerts) async {
    final alertStateService = AlertStateService();
    final notificationService = RealNotificationService();
    
    // Batch check viewed status for all alerts at once to reduce database calls
    final alertIds = newAlerts.map((a) => a.id).toList();
    final viewedStatusMap = await alertStateService.areAlertsViewed(alertIds);
    
    // Find alerts that are truly new (not viewed before)
    for (AlertModel newAlert in newAlerts) {
      // Skip if we already notified about this alert
      if (_notifiedAlerts.contains(newAlert.id)) {
        continue;
      }
      
      final isViewed = viewedStatusMap[newAlert.id] ?? false;
      final isNewInCurrentSession = !_alerts.any((existingAlert) => existingAlert.id == newAlert.id);
      
      // Only notify if alert is truly new AND not viewed before
      if (!isViewed && isNewInCurrentSession) {
        DebugLogger.log('🚨 NEW ALERT DETECTED - SHOWING NOTIFICATION: ${newAlert.deviceName}: ${newAlert.message}');
        
        // Mark as notified (but NOT as viewed - that happens when user sees it)
        _notifiedAlerts.add(newAlert.id);
        
        // Play in-app alert sound only if conditions are met (inside org + alert is new)
        if (_shouldPlayAlertSound(newAlert)) {
          final audioService = AlertAudioService();
          if (newAlert.severity == 'critical') {
            await audioService.playCriticalAlert();
          } else {
            await audioService.playWarningAlert();
          }
        }
        
        // Show notification (visual only, sound is handled by audio service)
        await notificationService.triggerBackgroundAlert(
          title: newAlert.severity == 'critical' ? '🚨 Critical Lab Alert' : '⚠️ Lab Warning',
          body: '${newAlert.deviceName}: ${newAlert.message}',
          alertId: newAlert.id,
        );
      }
    }
  }

  void _checkForNewAlerts(List<AlertModel> newAlerts) async {
    // Find new alerts that weren't in the previous list
    for (AlertModel newAlert in newAlerts) {
      bool isNew = !_alerts.any((existingAlert) => existingAlert.id == newAlert.id);
      
      DebugLogger.log('🔍 Alert ${newAlert.id}: isNew=$isNew, severity=${newAlert.severity}');
      
      if (isNew && (newAlert.severity == 'critical' || newAlert.severity == 'warning')) {
        // Check if alert has been viewed before showing notification
        final alertStateService = AlertStateService();
        final isViewed = await alertStateService.isAlertViewed(newAlert.id);
        
        if (!isViewed) {
          DebugLogger.log('🚨 NEW ALERT FOUND: ${newAlert.deviceName}: ${newAlert.message} (${newAlert.severity})');
          _triggerAlertNotification(newAlert);
        } else {
          DebugLogger.log('✅ Alert ${newAlert.id} already viewed - skipping new alert notification');
        }
      }
    }
  }

  void _showNotificationsForCriticalAlerts(List<AlertModel> alerts) async {
    final notificationService = RealNotificationService();
    final alertStateService = AlertStateService();
    
    // Show notifications for all critical and warning alerts (only once per alert)
    for (AlertModel alert in alerts) {
      if ((alert.severity == 'critical' || alert.severity == 'warning') && !_notifiedAlerts.contains(alert.id)) {
        // Check if alert has been viewed before showing notification
        final isViewed = await alertStateService.isAlertViewed(alert.id);
        
        if (!isViewed) {
          DebugLogger.log('🚨 SHOWING ALERT: ${alert.deviceName}: ${alert.message} (${alert.severity})');
          
          // Mark this alert as notified
          _notifiedAlerts.add(alert.id);
          
          // Play in-app alert sound only if conditions are met (inside org + alert is new)
          if (_shouldPlayAlertSound(alert)) {
            final audioService = AlertAudioService();
            if (alert.severity == 'critical') {
              await audioService.playCriticalAlert();
            } else {
              await audioService.playWarningAlert();
            }
          }
          
          // Show alert notification using background method (visual only)
          notificationService.triggerBackgroundAlert(
            title: alert.severity == 'critical' ? '🚨 Critical Alert' : '⚠️ Warning Alert',
            body: '${alert.deviceName}: ${alert.message}',
            alertId: alert.id,
          );
        } else {
          DebugLogger.log('✅ Alert ${alert.id} already viewed - skipping critical alert notification');
        }
      }
    }
  }

  void _triggerAlertNotification(AlertModel alert) async {
    final notificationService = RealNotificationService();
    final alertStateService = AlertStateService();
    
    // Print the alert
    DebugLogger.log('🚨 ALERT: ${alert.deviceName}: ${alert.message} (${alert.severity})');
    
    // Only notify if we haven't notified about this alert before
    if (!_notifiedAlerts.contains(alert.id)) {
      // Check if alert has been viewed before showing notification
      final isViewed = await alertStateService.isAlertViewed(alert.id);
      
      if (!isViewed) {
        DebugLogger.log('📱 TRIGGERING NOTIFICATION for alert ${alert.id}');
        
        // Mark this alert as notified
        _notifiedAlerts.add(alert.id);
        
        // Play in-app alert sound only if conditions are met (inside org + alert is new)
        if (_shouldPlayAlertSound(alert)) {
          final audioService = AlertAudioService();
          if (alert.severity == 'critical') {
            await audioService.playCriticalAlert();
          } else {
            await audioService.playWarningAlert();
          }
        }
        
        // Show alert notification using background method (visual only)
        notificationService.triggerBackgroundAlert(
          title: alert.severity == 'critical' ? '🚨 Critical Alert' : '⚠️ Warning Alert',
          body: '${alert.deviceName}: ${alert.message}',
          alertId: alert.id,
        );
        
        DebugLogger.log('✅ Notification triggered successfully');
      } else {
        DebugLogger.log('✅ Alert ${alert.id} already viewed - skipping trigger notification');
      }
    } else {
      DebugLogger.log('⏭️ Alert ${alert.id} already notified, skipping');
    }
  }

  DeviceModel? getDeviceById(String deviceId) {
    try {
      return _devices.firstWhere((device) => device.id == deviceId);
    } catch (e) {
      return null;
    }
  }

  List<AlertModel> getAlertsByDevice(String deviceId) {
    return _alerts.where((alert) => alert.deviceId == deviceId).toList();
  }

  Future<bool> updateDeviceConfig(String deviceId, Map<String, dynamic> config) async {
    try {
      await _rtdbSource.updateDeviceConfig(deviceId, config);
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> acknowledgeAlert(String alertId, String userId) async {
    try {
      await _rtdbSource.acknowledgeAlert(alertId, userId);
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> resolveAlert(String alertId, String userId) async {
    try {
      await _rtdbSource.resolveAlert(alertId, userId);
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteAlert(String alertId) async {
    try {
      await _rtdbSource.deleteAlert(alertId);
      // Remove from local list immediately for better UX
      _alerts.removeWhere((alert) => alert.id == alertId);
      _notifiedAlerts.remove(alertId);
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> clearAllLogs() async {
    try {
      // Clear all alerts
      await _rtdbSource.clearAllAlerts();
      _alerts.clear();
      _notifiedAlerts.clear();
      
      // Clear all timeseries data
      await _rtdbSource.clearAllTimeseriesData();
      
      // Clear all maintenance logs
      await _rtdbSource.clearAllMaintenanceLogs();
      
      // Clear all logs
      await _rtdbSource.clearAllLogs();
      
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> saveLog(LogModel log) async {
    try {
      await _rtdbSource.saveLog(log.toMap());
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<List<LogModel>> getLogs() async {
    try {
      print('🔄 DeviceProvider: Fetching logs from Firebase...');
      final logsData = await _rtdbSource.getLogs();
      print('✅ DeviceProvider: Received ${logsData.length} log entries from Firebase');
      
      final logs = logsData.map((data) {
        try {
          return LogModel.fromMap(data);
        } catch (e) {
          print('⚠️ DeviceProvider: Error parsing log entry: $e, data: $data');
          return null;
        }
      }).where((log) => log != null).cast<LogModel>().toList();
      
      print('✅ DeviceProvider: Converted ${logs.length} logs to LogModel');
      if (logs.isNotEmpty) {
        print('📋 DeviceProvider: First log: ${logs.first.id} - ${logs.first.message}');
      }
      
      return logs;
    } catch (e, stackTrace) {
      print('❌ DeviceProvider: Failed to get logs: $e');
      print('❌ DeviceProvider: Stack trace: $stackTrace');
      _error = e.toString();
      notifyListeners();
      return [];
    }
  }

  Future<List<LogModel>> getLogsByType(String type) async {
    try {
      final logsData = await _rtdbSource.getLogsByType(type);
      return logsData.map((data) => LogModel.fromMap(data)).toList();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return [];
    }
  }

  Future<bool> clearLogsByType(String type) async {
    try {
      await _rtdbSource.clearLogsByType(type);
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> createMaintenanceLog(Map<String, dynamic> logData) async {
    try {
      await _rtdbSource.createMaintenanceLog(logData);
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getMaintenanceLogs() async {
    try {
      return await _rtdbSource.getMaintenanceLogs();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getMaintenanceLogsByDevice(String deviceId) async {
    try {
      return await _rtdbSource.getMaintenanceLogsByDevice(deviceId);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return [];
    }
  }

  /// Mark an alert as viewed by the user
  Future<void> markAlertAsViewed(String alertId) async {
    final alertStateService = AlertStateService();
    await alertStateService.markAlertAsViewed(alertId);
  }

  /// Mark multiple alerts as viewed
  Future<void> markAlertsAsViewed(List<String> alertIds) async {
    final alertStateService = AlertStateService();
    await alertStateService.markAlertsAsViewed(alertIds);
  }

  /// Check if an alert has been viewed
  Future<bool> isAlertViewed(String alertId) async {
    final alertStateService = AlertStateService();
    return await alertStateService.isAlertViewed(alertId);
  }

  /// Get alert state summary for debugging
  Future<Map<String, dynamic>> getAlertStateSummary() async {
    final alertStateService = AlertStateService();
    return await alertStateService.getAlertStateSummary();
  }

  Future<List<Map<String, dynamic>>> getTimeseriesData(
    String deviceId,
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      return await _rtdbSource.getTimeseriesData(deviceId, startDate, endDate);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return [];
    }
  }

  /// Get recent timeseries data for all devices (last 24 hours)
  Future<List<Map<String, dynamic>>> getRecentTimeseriesData() async {
    try {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(hours: 24));
      
      List<Map<String, dynamic>> allTimeseriesData = [];
      
      print('📊 DeviceProvider.getRecentTimeseriesData: Checking ${_devices.length} devices');
      
      // Get timeseries data for each device
      for (final device in _devices) {
        if (device.id == null || device.id!.isEmpty) {
          print('⚠️ DeviceProvider: Skipping device with null/empty ID: ${device.name}');
          continue;
        }
        
        try {
          print('📊 DeviceProvider: Fetching timeseries for device ${device.id} (${device.name})');
          final deviceData = await _rtdbSource.getTimeseriesData(device.id!, yesterday, now);
          print('📊 DeviceProvider: Got ${deviceData.length} timeseries entries for device ${device.id}');
          allTimeseriesData.addAll(deviceData);
        } catch (e) {
          print('❌ DeviceProvider: Error fetching timeseries for device ${device.id}: $e');
        }
      }
      
      // Sort by timestamp (newest first)
      allTimeseriesData.sort((a, b) => (b['timestamp'] as int).compareTo(a['timestamp'] as int));
      
      print('✅ DeviceProvider.getRecentTimeseriesData: Returning ${allTimeseriesData.length} total entries');
      return allTimeseriesData;
    } catch (e, stackTrace) {
      print('❌ DeviceProvider.getRecentTimeseriesData error: $e');
      print('❌ Stack trace: $stackTrace');
      _error = e.toString();
      notifyListeners();
      return [];
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // Force refresh alerts from Firebase
  Future<void> refreshAlerts() async {
    try {
      DebugLogger.log('🔄 DeviceProvider: Force refreshing alerts...');
      final alerts = await _rtdbSource.getAlerts();
      DebugLogger.log('🔄 DeviceProvider: Refreshed ${alerts.length} alerts');
      
      _alerts = alerts;
      notifyListeners();
      DebugLogger.log('✅ DeviceProvider: Alerts refreshed and UI updated');
    } catch (e) {
      DebugLogger.log('❌ DeviceProvider: Failed to refresh alerts: $e');
      _error = e.toString();
      notifyListeners();
    }
  }

  /// Update a specific field of a device
  Future<void> updateDeviceField(String deviceId, String field, dynamic value) async {
    try {
      DebugLogger.log('🔄 DeviceProvider: Updating device $deviceId field $field to $value');
      
      // Update in Firebase
      await _rtdbSource.updateDeviceField(deviceId, field, value);
      
      // Update local device
      final deviceIndex = _devices.indexWhere((device) => device.id == deviceId);
      if (deviceIndex != -1) {
        final device = _devices[deviceIndex];
        final updatedDevice = device.copyWith(
          name: field == 'name' ? value : device.name,
          location: field == 'location' ? value : device.location,
          description: field == 'description' ? value : device.description,
          status: field == 'status' ? value : device.status,
          dataSource: field == 'dataSource' ? value : device.dataSource,
          timeseriesSource: field == 'timeseriesSource' ? value : device.timeseriesSource,
          alertsSource: field == 'alertsSource' ? value : device.alertsSource,
          configSource: field == 'configSource' ? value : device.configSource,
          imageUrl: field == 'imageUrl' ? value : device.imageUrl,
        );
        _devices[deviceIndex] = updatedDevice;
        notifyListeners();
      }
      
      DebugLogger.log('✅ DeviceProvider: Device field updated successfully');
    } catch (e) {
      DebugLogger.log('❌ DeviceProvider: Failed to update device field: $e');
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Update multiple fields of a device
  Future<void> updateDevice(String deviceId, Map<String, dynamic> updateData) async {
    try {
      DebugLogger.log('🔄 DeviceProvider: Updating device $deviceId with data: $updateData');
      
      // Update in Firebase
      await _rtdbSource.updateDevice(deviceId, updateData);
      
      // Update local device
      final deviceIndex = _devices.indexWhere((device) => device.id == deviceId);
      if (deviceIndex != -1) {
        final device = _devices[deviceIndex];
        final updatedDevice = device.copyWith(
          name: updateData['name'] ?? device.name,
          model: updateData['model'] ?? device.model,
          location: updateData['location'] ?? device.location,
          description: updateData['description'] ?? device.description,
          type: updateData['type'] ?? device.type,
          status: updateData['status'] ?? device.status,
          isOnline: updateData['isOnline'] ?? device.isOnline,
          enableAlerts: updateData['enableAlerts'] ?? device.enableAlerts,
          enableTimeseries: updateData['enableTimeseries'] ?? device.enableTimeseries,
          enableLiveData: updateData['enableLiveData'] ?? device.enableLiveData,
          dataIntervalSeconds: updateData['dataIntervalSeconds'] ?? device.dataIntervalSeconds,
          heartbeatIntervalMinutes: updateData['heartbeatIntervalMinutes'] ?? device.heartbeatIntervalMinutes,
          alertThresholdMinutes: updateData['alertThresholdMinutes'] ?? device.alertThresholdMinutes,
          dataSource: updateData['dataSource'] ?? device.dataSource,
          timeseriesSource: updateData['timeseriesSource'] ?? device.timeseriesSource,
          alertsSource: updateData['alertsSource'] ?? device.alertsSource,
          configSource: updateData['configSource'] ?? device.configSource,
          imageUrl: updateData['imageUrl'] ?? device.imageUrl,
        );
        _devices[deviceIndex] = updatedDevice;
        notifyListeners();
      }
      
      DebugLogger.log('✅ DeviceProvider: Device updated successfully');
    } catch (e) {
      DebugLogger.log('❌ DeviceProvider: Failed to update device: $e');
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Delete a device
  Future<void> deleteDevice(String deviceId) async {
    try {
      DebugLogger.log('🔄 DeviceProvider: Deleting device $deviceId');
      
      // Delete from Firebase
      await _rtdbSource.deleteDevice(deviceId);
      
      // Remove from local list
      _devices.removeWhere((device) => device.id == deviceId);
      notifyListeners();
      
      DebugLogger.log('✅ DeviceProvider: Device deleted successfully');
    } catch (e) {
      DebugLogger.log('❌ DeviceProvider: Failed to delete device: $e');
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  @override
  void dispose() {
    _notificationTimer?.cancel();
    super.dispose();
  }
}
