import 'dart:async';
import 'dart:isolate';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/utils/debug_logger.dart';
import 'real_notification_service.dart';
import 'alert_state_service.dart';
import '../data/models/alert_model.dart';

class BackgroundMonitoringService {
  static final BackgroundMonitoringService _instance = BackgroundMonitoringService._internal();
  factory BackgroundMonitoringService() => _instance;
  BackgroundMonitoringService._internal();

  Timer? _monitoringTimer;
  bool _isMonitoring = false;
  final Set<String> _notifiedAlerts = {};
  final RealNotificationService _notificationService = RealNotificationService();
  String? _organizationId;

  bool get isMonitoring => _isMonitoring;

  /// Helper method to build organization-scoped paths
  DatabaseReference _orgPath(FirebaseDatabase database, String path) {
    final orgId = _organizationId;
    if (orgId != null && orgId.isNotEmpty) {
      return database.ref('organizations/$orgId/$path');
    }
    // Fallback to root-level path if no orgId (backward compatibility)
    print('⚠️ BackgroundMonitoringService: No organizationId set, using root-level path for $path');
    return database.ref(path);
  }

  /// Set the active organization ID for monitoring
  void setOrganizationId(String? organizationId) {
    _organizationId = organizationId;
    print('📋 BackgroundMonitoringService: Organization ID set to $organizationId');
  }

  /// Start background monitoring like Outlook
  Future<void> startBackgroundMonitoring({String? organizationId}) async {
    if (_isMonitoring) return;

    DebugLogger.log('🔄 Starting background monitoring service...');
    
    try {
      // Initialize Firebase if not already done
      await Firebase.initializeApp();
      
      // Check if user is authenticated before starting monitoring
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        DebugLogger.warning('No authenticated user - skipping background monitoring');
        return;
      }
      
      // Set organization ID if provided, otherwise try to fetch from user data
      if (organizationId != null) {
        _organizationId = organizationId;
      } else {
        // Try to fetch user's active organization from database
        try {
          final database = FirebaseDatabase.instance;
          final userOrgsSnapshot = await database.ref('userOrgs/${user.uid}').get();
          if (userOrgsSnapshot.exists) {
            final userOrgs = userOrgsSnapshot.value as Map<dynamic, dynamic>?;
            if (userOrgs != null && userOrgs.isNotEmpty) {
              // Get the first organization ID (could be enhanced to get "active" org)
              _organizationId = userOrgs.keys.first.toString();
              DebugLogger.log('Found organization ID from userOrgs: $_organizationId');
            }
          }
        } catch (e) {
          DebugLogger.warning('Could not fetch organization ID: $e');
        }
      }
      
      DebugLogger.success('User authenticated (${user.email}) - starting background monitoring for org: $_organizationId');
      
      // Initialize notification service
      await _notificationService.initialize();
      
      // Start monitoring timer - use device-specific heartbeat interval or default to 30 seconds
      final heartbeatInterval = await _getDeviceHeartbeatInterval();
      _monitoringTimer = Timer.periodic(Duration(seconds: heartbeatInterval), (timer) {
        _checkForNewAlerts();
      });
      
      _isMonitoring = true;
      DebugLogger.success('Background monitoring started successfully');
      
      // Do an immediate check
      _checkForNewAlerts();
      
    } catch (e) {
      DebugLogger.error('Failed to start background monitoring', e);
    }
  }

  /// Stop background monitoring
  void stopBackgroundMonitoring() {
    if (!_isMonitoring) return;

    print('🛑 Stopping background monitoring service...');
    
    _monitoringTimer?.cancel();
    _monitoringTimer = null;
    _isMonitoring = false;
    
    print('✅ Background monitoring stopped');
  }

  /// Check for new alerts in background
  Future<void> _checkForNewAlerts() async {
    try {
      // Check if user is still authenticated before checking alerts
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        DebugLogger.warning('User not authenticated - stopping background monitoring');
        stopBackgroundMonitoring();
        return;
      }
      
      DebugLogger.log('🔍 Checking for new alerts in background...');
      
      // Get alerts from Firebase
      final database = FirebaseDatabase.instance;
      final alertsSnapshot = await _orgPath(database, 'alerts').get();
      
      if (alertsSnapshot.exists) {
        final alertsData = alertsSnapshot.value as Map<dynamic, dynamic>;
        final alerts = <AlertModel>[];
        
        // Parse alerts
        alertsData.forEach((key, value) {
          try {
            final alertData = value as Map<dynamic, dynamic>;
            final alert = AlertModel.fromMap(key.toString(), Map<String, dynamic>.from(alertData));
            alerts.add(alert);
          } catch (e) {
            print('Error parsing alert $key: $e');
          }
        });
        
        // Check for new alerts
        for (final alert in alerts) {
          if (!_notifiedAlerts.contains(alert.id)) {
            // Check if alert has been viewed before showing notification
            final alertStateService = AlertStateService();
            final isViewed = await alertStateService.isAlertViewed(alert.id);
            
            if (!isViewed) {
              print('🚨 NEW ALERT DETECTED: ${alert.deviceName}: ${alert.message}');
              
              // Mark as notified
              _notifiedAlerts.add(alert.id);
              
              // Show notification
              await _notificationService.triggerBackgroundAlert(
                title: alert.severity == 'critical' ? '🚨 Critical Lab Alert' : '⚠️ Lab Warning',
                body: '${alert.deviceName}: ${alert.message}',
                alertId: alert.id,
              );
            } else {
              print('✅ Alert ${alert.id} already viewed - skipping background notification');
            }
          }
        }
        
        print('✅ Background alert check completed - ${alerts.length} total alerts');
      } else {
        print('ℹ️ No alerts found in database');
      }
      
    } catch (e) {
      print('❌ Error checking alerts in background: $e');
    }
  }

  /// Clear notified alerts (useful for testing)
  void clearNotifiedAlerts() {
    _notifiedAlerts.clear();
    print('🧹 Cleared notified alerts cache');
  }

  /// Get device-specific heartbeat interval
  Future<int> _getDeviceHeartbeatInterval() async {
    try {
      final database = FirebaseDatabase.instance;
      final devicesSnapshot = await _orgPath(database, 'devices').get();
      
      if (devicesSnapshot.exists) {
        final devicesData = devicesSnapshot.value as Map<dynamic, dynamic>;
        final intervals = <int>[];
        
        devicesData.forEach((deviceId, deviceData) {
          try {
            final profile = deviceData['profile'];
            if (profile != null && profile['heartbeatIntervalMinutes'] != null) {
              intervals.add(profile['heartbeatIntervalMinutes'] * 60); // Convert minutes to seconds
            }
          } catch (e) {
            print('Error parsing device $deviceId: $e');
          }
        });
        
        // Return minimum interval or default to 30 seconds
        return intervals.isEmpty ? 30 : intervals.reduce((a, b) => a < b ? a : b);
      }
    } catch (e) {
      print('Error getting device heartbeat interval: $e');
    }
    
    return 30; // Default fallback
  }

  /// Get monitoring status info
  Map<String, dynamic> getMonitoringStatus() {
    return {
      'isMonitoring': _isMonitoring,
      'notifiedAlertsCount': _notifiedAlerts.length,
      'notifiedAlerts': _notifiedAlerts.toList(),
    };
  }
}

/// Get device heartbeat interval in isolate context
/// Note: Isolate doesn't have organization context, so this uses root path
Future<int> _getDeviceHeartbeatIntervalInIsolate() async {
  try {
    final database = FirebaseDatabase.instance;
    // Note: Isolate doesn't have access to organizationId, using root path
    final devicesSnapshot = await database.ref('devices').get();
    
    if (devicesSnapshot.exists) {
      final devicesData = devicesSnapshot.value as Map<dynamic, dynamic>;
      final intervals = <int>[];
      
      devicesData.forEach((deviceId, deviceData) {
        try {
          final profile = deviceData['profile'];
          if (profile != null && profile['heartbeatIntervalMinutes'] != null) {
            intervals.add(profile['heartbeatIntervalMinutes'] * 60); // Convert minutes to seconds
          }
        } catch (e) {
          print('Error parsing device $deviceId in isolate: $e');
        }
      });
      
      // Return minimum interval or default to 30 seconds
      return intervals.isEmpty ? 30 : intervals.reduce((a, b) => a < b ? a : b);
    }
  } catch (e) {
    print('Error getting device heartbeat interval in isolate: $e');
  }
  
  return 30; // Default fallback
}

/// Background isolate entry point for heavy monitoring tasks
void backgroundMonitoringIsolate(SendPort sendPort) async {
  try {
    // Initialize Firebase in isolate
    await Firebase.initializeApp();
    
    final database = FirebaseDatabase.instance;
    final notificationService = RealNotificationService();
    await notificationService.initialize();
    
    // Monitor alerts in background isolate - use device-specific heartbeat interval
    // Note: Isolate doesn't have access to organizationId, using root path
    final heartbeatInterval = await _getDeviceHeartbeatIntervalInIsolate();
    Timer.periodic(Duration(seconds: heartbeatInterval), (timer) async {
      try {
        // Note: Isolate doesn't have organization context, using root path
        final alertsSnapshot = await database.ref('alerts').get();
        
        if (alertsSnapshot.exists) {
          final alertsData = alertsSnapshot.value as Map<dynamic, dynamic>;
          
          alertsData.forEach((key, value) {
            try {
              final alertData = value as Map<dynamic, dynamic>;
              final alert = AlertModel.fromMap(key.toString(), Map<String, dynamic>.from(alertData));
              
              // Send alert to main isolate
              sendPort.send({
                'type': 'new_alert',
                'alert': {
                  'id': alert.id,
                  'deviceName': alert.deviceName,
                  'message': alert.message,
                  'severity': alert.severity,
                  'timestamp': alert.timestamp.toIso8601String(),
                }
              });
            } catch (e) {
              print('Error parsing alert in isolate: $e');
            }
          });
        }
      } catch (e) {
        print('Error in background isolate: $e');
      }
    });
    
  } catch (e) {
    print('Failed to start background isolate: $e');
  }
}
