import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static final SettingsService _instance = SettingsService._internal();
  factory SettingsService() => _instance;
  SettingsService._internal();

  static const String _notificationsKey = 'notifications_enabled';
  static const String _autoRefreshKey = 'auto_refresh_enabled';
  static const String _refreshIntervalKey = 'refresh_interval';
  static const String _backgroundMonitoringKey = 'background_monitoring_enabled';
  static const String _customNotificationIntervalKey = 'custom_notification_interval';

  // Default values
  static const bool _defaultNotifications = true;
  static const bool _defaultAutoRefresh = true;
  static const int _defaultRefreshInterval = 30; // seconds
  static const bool _defaultBackgroundMonitoring = true;

  // Getters
  Future<bool> get notificationsEnabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_notificationsKey) ?? _defaultNotifications;
  }

  Future<bool> get autoRefreshEnabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoRefreshKey) ?? _defaultAutoRefresh;
  }


  Future<int> get refreshInterval async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_refreshIntervalKey) ?? _defaultRefreshInterval;
  }

  Future<bool> get backgroundMonitoringEnabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_backgroundMonitoringKey) ?? _defaultBackgroundMonitoring;
  }

  /// Get custom notification interval (null means use device default)
  Future<int?> getCustomNotificationInterval() async {
    final prefs = await SharedPreferences.getInstance();
    final interval = prefs.getInt(_customNotificationIntervalKey);
    return interval; // null means use device default
  }

  // Setters
  Future<void> setNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationsKey, enabled);
  }

  Future<void> setAutoRefreshEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoRefreshKey, enabled);
  }


  Future<void> setRefreshInterval(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_refreshIntervalKey, seconds);
  }

  Future<void> setBackgroundMonitoringEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_backgroundMonitoringKey, enabled);
  }

  /// Set custom notification interval (null means use device default)
  Future<void> setCustomNotificationInterval(int? interval) async {
    final prefs = await SharedPreferences.getInstance();
    if (interval != null) {
      await prefs.setInt(_customNotificationIntervalKey, interval);
    } else {
      await prefs.remove(_customNotificationIntervalKey); // Remove to use device default
    }
  }

  // Export data functionality
  Future<String> exportUserData(Map<String, dynamic> userData) async {
    // Create a JSON-like string representation of user data
    final StringBuffer buffer = StringBuffer();
    buffer.writeln('Biotech Lab App - User Data Export');
    buffer.writeln('Generated: ${DateTime.now().toIso8601String()}');
    buffer.writeln('=' * 50);
    buffer.writeln();
    
    buffer.writeln('USER PROFILE:');
    buffer.writeln('Name: ${userData['displayName'] ?? 'N/A'}');
    buffer.writeln('Email: ${userData['email'] ?? 'N/A'}');
    buffer.writeln('Role: ${userData['role'] ?? 'N/A'}');
    buffer.writeln('Created: ${userData['createdAt'] ?? 'N/A'}');
    buffer.writeln('Last Login: ${userData['lastLogin'] ?? 'N/A'}');
    buffer.writeln();
    
    buffer.writeln('APP SETTINGS:');
    buffer.writeln('Notifications: ${await notificationsEnabled ? 'Enabled' : 'Disabled'}');
    buffer.writeln('Auto Refresh: ${await autoRefreshEnabled ? 'Enabled' : 'Disabled'}');
    buffer.writeln('Refresh Interval: ${await refreshInterval} seconds');
    buffer.writeln('Background Monitoring: ${await backgroundMonitoringEnabled ? 'Enabled' : 'Disabled'}');
    buffer.writeln();
    
    buffer.writeln('EXPORT COMPLETE');
    
    return buffer.toString();
  }

  // Reset all settings to defaults
  Future<void> resetToDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_notificationsKey);
    await prefs.remove(_autoRefreshKey);
    await prefs.remove(_refreshIntervalKey);
    await prefs.remove(_backgroundMonitoringKey);
  }
}
