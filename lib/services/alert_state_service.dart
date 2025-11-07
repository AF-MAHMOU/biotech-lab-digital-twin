import 'package:shared_preferences/shared_preferences.dart';

class AlertStateService {
  static final AlertStateService _instance = AlertStateService._internal();
  factory AlertStateService() => _instance;
  AlertStateService._internal();

  static const String _viewedAlertsKey = 'viewed_alerts';
  static const String _lastAppLaunchKey = 'last_app_launch';
  static const String _lastAlertCheckKey = 'last_alert_check';

  /// Get all viewed alert IDs
  Future<Set<String>> getViewedAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    final viewedAlerts = prefs.getStringList(_viewedAlertsKey) ?? [];
    return viewedAlerts.toSet();
  }

  /// Mark an alert as viewed
  Future<void> markAlertAsViewed(String alertId) async {
    final prefs = await SharedPreferences.getInstance();
    final viewedAlerts = await getViewedAlerts();
    viewedAlerts.add(alertId);
    await prefs.setStringList(_viewedAlertsKey, viewedAlerts.toList());
  }

  /// Mark multiple alerts as viewed
  Future<void> markAlertsAsViewed(List<String> alertIds) async {
    final prefs = await SharedPreferences.getInstance();
    final viewedAlerts = await getViewedAlerts();
    viewedAlerts.addAll(alertIds);
    await prefs.setStringList(_viewedAlertsKey, viewedAlerts.toList());
  }

  /// Check if an alert has been viewed
  Future<bool> isAlertViewed(String alertId) async {
    final viewedAlerts = await getViewedAlerts();
    return viewedAlerts.contains(alertId);
  }

  /// Batch check if multiple alerts have been viewed (more efficient than individual calls)
  Future<Map<String, bool>> areAlertsViewed(List<String> alertIds) async {
    final viewedAlerts = await getViewedAlerts();
    final result = <String, bool>{};
    for (final alertId in alertIds) {
      result[alertId] = viewedAlerts.contains(alertId);
    }
    return result;
  }

  /// Get the last app launch timestamp
  Future<DateTime?> getLastAppLaunch() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_lastAppLaunchKey);
    return timestamp != null ? DateTime.fromMillisecondsSinceEpoch(timestamp) : null;
  }

  /// Set the last app launch timestamp
  Future<void> setLastAppLaunch(DateTime timestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastAppLaunchKey, timestamp.millisecondsSinceEpoch);
  }

  /// Get the last alert check timestamp
  Future<DateTime?> getLastAlertCheck() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_lastAlertCheckKey);
    return timestamp != null ? DateTime.fromMillisecondsSinceEpoch(timestamp) : null;
  }

  /// Set the last alert check timestamp
  Future<void> setLastAlertCheck(DateTime timestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastAlertCheckKey, timestamp.millisecondsSinceEpoch);
  }

  /// Get alerts that are new since last app launch
  Future<List<String>> getNewAlertsSinceLastLaunch(List<String> currentAlertIds) async {
    final lastLaunch = await getLastAppLaunch();
    if (lastLaunch == null) {
      // First time launching app - mark all as viewed but keep this for backwards compatibility
      await markAlertsAsViewed(currentAlertIds);
      await setLastAppLaunch(DateTime.now());
      print('🚫 DEPRECATED: Auto-marking alerts as viewed (first launch)');
      return [];
    }

    // Return alerts that weren't viewed in previous session
    final viewedAlerts = await getViewedAlerts();
    return currentAlertIds.where((id) => !viewedAlerts.contains(id)).toList();
  }

  /// Clear all viewed alerts (useful for testing)
  Future<void> clearViewedAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_viewedAlertsKey);
  }

  /// Clear all alert state data
  Future<void> clearAllAlertState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_viewedAlertsKey);
    await prefs.remove(_lastAppLaunchKey);
    await prefs.remove(_lastAlertCheckKey);
  }

  /// Get alert state summary
  Future<Map<String, dynamic>> getAlertStateSummary() async {
    final viewedAlerts = await getViewedAlerts();
    final lastLaunch = await getLastAppLaunch();
    final lastCheck = await getLastAlertCheck();

    return {
      'viewedAlertsCount': viewedAlerts.length,
      'viewedAlerts': viewedAlerts.toList(),
      'lastAppLaunch': lastLaunch?.toIso8601String(),
      'lastAlertCheck': lastCheck?.toIso8601String(),
    };
  }
}
