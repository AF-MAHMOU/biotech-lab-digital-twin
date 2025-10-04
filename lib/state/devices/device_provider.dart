import 'package:flutter/foundation.dart';
import 'dart:async';
import '../../data/models/device_model.dart';
import '../../data/models/alert_model.dart';
import '../../data/sources/rtdb_source.dart';
import '../../services/real_notification_service.dart';
import '../../services/alert_state_service.dart';

class DeviceProvider with ChangeNotifier {
  final RTDBSource _rtdbSource = RTDBSource();

  List<DeviceModel> _devices = [];
  List<AlertModel> _alerts = [];
  bool _isLoading = false;
  String? _error;
  Timer? _notificationTimer;
  Set<String> _notifiedAlerts = {}; // Track which alerts we've already notified about

  List<DeviceModel> get devices => _devices;
  List<AlertModel> get alerts => _alerts;
  bool get isLoading => _isLoading;
  String? get error => _error;

  DeviceProvider() {
    _init();
  }

  void _init() {
    _listenToDevices();
    _listenToAlerts();
    _startNotificationTimer();
  }

  void _startNotificationTimer() {
    // Check for new alerts every 10 seconds in background for faster notifications
    _notificationTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _checkAndTriggerNotificationsInBackground();
    });
  }

  void _checkAndTriggerNotificationsInBackground() {
    // Run notification check in background isolate
    Future.microtask(() => _checkAndTriggerNotifications());
  }

  void _checkAndTriggerNotifications() {
    // Only check if we have alerts
    if (_alerts.isNotEmpty) {
      final notificationService = RealNotificationService();
      
      // Check for critical alerts and trigger notifications (only once per alert)
      for (AlertModel alert in _alerts) {
        if (alert.severity == 'critical' && !_notifiedAlerts.contains(alert.id)) {
          print('🚨 TIMER TRIGGERED ALERT: ${alert.deviceName}: ${alert.message}');
          
          // Mark this alert as notified
          _notifiedAlerts.add(alert.id);
          
          // Trigger background notification
          notificationService.triggerBackgroundAlert(
            title: '🚨 Critical Alert',
            body: '${alert.deviceName}: ${alert.message}',
          );
        }
      }
    }
  }

  void _listenToDevices() {
    _rtdbSource.getDevicesStream().listen((devices) {
      print('DeviceProvider: Received ${devices.length} devices');
      print('DeviceProvider: Device IDs: ${devices.map((d) => d.id).toList()}');
      _devices = devices;
      notifyListeners();
    }, onError: (error) {
      print('DeviceProvider: Device stream error: $error');
      _error = error.toString();
      notifyListeners();
    });
  }

  void _listenToAlerts() {
    print('🔗 DeviceProvider: Starting alerts listener...');
    _rtdbSource.getAlertsStream().listen((alerts) async {
      print('📡 DeviceProvider: Received ${alerts.length} alerts from Firebase');
      print('📡 DeviceProvider: Previous alerts count: ${_alerts.length}');
      
      // Debug: Print alert details
      for (AlertModel alert in alerts) {
        print('📋 Alert: ${alert.id} - ${alert.severity} - ${alert.deviceName}: ${alert.message}');
      }
      
      // Handle alert state properly
      await _handleAlertStateUpdate(alerts);
      
      _alerts = alerts;
      notifyListeners();
      print('✅ DeviceProvider: Alerts updated, UI notified');
    }, onError: (error) {
      print('❌ DeviceProvider: Alert stream error: $error');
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
      print('🆕 First app launch detected - NOT marking alerts as viewed yet');
    }
    
    if (newAlerts.isNotEmpty) {
      // Always check for new alerts that need notification
      print('🔍 Checking alerts for notifications...');
      await _checkForNewAlertsWithState(newAlerts);
    } else {
      print('🧹 No alerts currently active');
    }
  }

  Future<void> _checkForNewAlertsWithState(List<AlertModel> newAlerts) async {
    final alertStateService = AlertStateService();
    final notificationService = RealNotificationService();
    
    // Find alerts that are truly new (not viewed before)
    for (AlertModel newAlert in newAlerts) {
      final isViewed = await alertStateService.isAlertViewed(newAlert.id);
      final isNewInCurrentSession = !_alerts.any((existingAlert) => existingAlert.id == newAlert.id);
      
      print('🔍 Alert ${newAlert.id}: isViewed=$isViewed, isNewInCurrentSession=$isNewInCurrentSession, severity=${newAlert.severity}');
      
      // Only notify if alert is truly new AND not viewed before
      if (!isViewed && isNewInCurrentSession) {
        print('🚨 NEW ALERT DETECTED - SHOWING NOTIFICATION: ${newAlert.deviceName}: ${newAlert.message}');
        
        // Mark as notified (but NOT as viewed - that happens when user sees it)
        _notifiedAlerts.add(newAlert.id);
        
        // Show notification
        await notificationService.triggerBackgroundAlert(
          title: newAlert.severity == 'critical' ? '🚨 Critical Lab Alert' : '⚠️ Lab Warning',
          body: '${newAlert.deviceName}: ${newAlert.message}',
        );
      } else if (isViewed) {
        print('✅ Alert ${newAlert.id} already viewed - skipping notification');
      } else if (!isNewInCurrentSession) {
        print('📋 Alert ${newAlert.id} already present in current session - skipping notification');
      }
    }
  }

  void _checkForNewAlerts(List<AlertModel> newAlerts) {
    // Find new alerts that weren't in the previous list
    for (AlertModel newAlert in newAlerts) {
      bool isNew = !_alerts.any((existingAlert) => existingAlert.id == newAlert.id);
      
      print('🔍 Alert ${newAlert.id}: isNew=$isNew, severity=${newAlert.severity}');
      
      if (isNew && (newAlert.severity == 'critical' || newAlert.severity == 'warning')) {
        print('🚨 NEW ALERT FOUND: ${newAlert.deviceName}: ${newAlert.message} (${newAlert.severity})');
        _triggerAlertNotification(newAlert);
      }
    }
  }

  void _showNotificationsForCriticalAlerts(List<AlertModel> alerts) {
    final notificationService = RealNotificationService();
    
    // Show notifications for all critical and warning alerts (only once per alert)
    for (AlertModel alert in alerts) {
      if ((alert.severity == 'critical' || alert.severity == 'warning') && !_notifiedAlerts.contains(alert.id)) {
        print('🚨 SHOWING ALERT: ${alert.deviceName}: ${alert.message} (${alert.severity})');
        
        // Mark this alert as notified
        _notifiedAlerts.add(alert.id);
        
        // Show alert notification using background method
        notificationService.triggerBackgroundAlert(
          title: alert.severity == 'critical' ? '🚨 Critical Alert' : '⚠️ Warning Alert',
          body: '${alert.deviceName}: ${alert.message}',
        );
      }
    }
  }

  void _triggerAlertNotification(AlertModel alert) {
    final notificationService = RealNotificationService();
    
    // Print the alert
    print('🚨 ALERT: ${alert.deviceName}: ${alert.message} (${alert.severity})');
    
    // Only notify if we haven't notified about this alert before
    if (!_notifiedAlerts.contains(alert.id)) {
      print('📱 TRIGGERING NOTIFICATION for alert ${alert.id}');
      
      // Mark this alert as notified
      _notifiedAlerts.add(alert.id);
      
      // Show alert notification using background method
      notificationService.triggerBackgroundAlert(
        title: alert.severity == 'critical' ? '🚨 Critical Alert' : '⚠️ Warning Alert',
        body: '${alert.deviceName}: ${alert.message}',
      );
      
      print('✅ Notification triggered successfully');
    } else {
      print('⏭️ Alert ${alert.id} already notified, skipping');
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
    print('✅ Alert $alertId marked as viewed');
  }

  /// Mark multiple alerts as viewed
  Future<void> markAlertsAsViewed(List<String> alertIds) async {
    final alertStateService = AlertStateService();
    await alertStateService.markAlertsAsViewed(alertIds);
    print('✅ ${alertIds.length} alerts marked as viewed');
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
      
      // Get timeseries data for each device
      for (final device in _devices) {
        final deviceData = await _rtdbSource.getTimeseriesData(device.id, yesterday, now);
        allTimeseriesData.addAll(deviceData);
      }
      
      // Sort by timestamp (newest first)
      allTimeseriesData.sort((a, b) => (b['timestamp'] as int).compareTo(a['timestamp'] as int));
      
      return allTimeseriesData;
    } catch (e) {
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
      print('🔄 DeviceProvider: Force refreshing alerts...');
      final alerts = await _rtdbSource.getAlerts();
      print('🔄 DeviceProvider: Refreshed ${alerts.length} alerts');
      
      _alerts = alerts;
      notifyListeners();
      print('✅ DeviceProvider: Alerts refreshed and UI updated');
    } catch (e) {
      print('❌ DeviceProvider: Failed to refresh alerts: $e');
      _error = e.toString();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _notificationTimer?.cancel();
    super.dispose();
  }
}
