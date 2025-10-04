import 'package:firebase_database/firebase_database.dart';

class MaintenanceService {
  static final DatabaseReference _database = FirebaseDatabase.instance.ref();
  
  // Cache streams to prevent multiple listeners
  static Stream<List<Map<String, dynamic>>>? _abnormalEventsStream;
  static Stream<List<Map<String, dynamic>>>? _probableFailuresStream;

  /// Schedule a new maintenance task
  static Future<void> scheduleMaintenance({
    required String deviceId,
    required String deviceName,
    required String deviceType,
    required String maintenanceType,
    required DateTime dueDate,
    required String reason,
    required String scheduledBy,
  }) async {
    try {
      final maintenanceId = 'mnt_${DateTime.now().millisecondsSinceEpoch}';
      
      final maintenanceData = {
        'id': maintenanceId,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'deviceType': deviceType,
        'type': maintenanceType,
        'status': 'scheduled', // scheduled, in_progress, completed, cancelled
        'priority': 'medium', // low, medium, high, critical
        'dueDate': dueDate.millisecondsSinceEpoch,
        'reason': reason,
        'scheduledBy': scheduledBy,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
        'completedAt': null,
        'assignedTo': null,
        'notes': '',
      };

      await _database.child('/maintenance/$maintenanceId').set(maintenanceData);
          
    } catch (e) {
      throw Exception('Failed to schedule maintenance: $e');
    }
  }

  /// Get maintenance tasks with optional status filtering
  static Stream<List<Map<String, dynamic>>> getMaintenance({String? statusFilter}) {
    return _database.child('/maintenance').onValue.map((event) {
      if (event.snapshot.value == null) return <Map<String, dynamic>>[];
      
      final data = event.snapshot.value as Map<dynamic, dynamic>;
      final maintenances = <Map<String, dynamic>>[];
      
      data.forEach((key, value) {
        final maintenanceData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
        final status = maintenanceData['status'] ?? 'unknown';
        
        // Apply status filter
        bool includeEntry = false;
        if (statusFilter == null || statusFilter == 'all') {
          includeEntry = true; // Include all
        } else if (statusFilter == 'scheduled') {
          includeEntry = status == 'scheduled' || status == 'in_progress';
        } else if (statusFilter == 'completed') {
          includeEntry = status == 'completed';
        }
        
        if (includeEntry) {
          maintenances.add({
            'id': key,
            ...maintenanceData,
            'dueDate': DateTime.fromMillisecondsSinceEpoch(maintenanceData['dueDate'] ?? 0),
            'createdAt': DateTime.fromMillisecondsSinceEpoch(maintenanceData['createdAt'] ?? 0),
            'updatedAt': DateTime.fromMillisecondsSinceEpoch(maintenanceData['updatedAt'] ?? 0),
          });
        }
      });
      
      // Sort by due date (earliest first)
      maintenances.sort((a, b) => (a['dueDate'] as DateTime).compareTo(b['dueDate'] as DateTime));
      
      return maintenances;
    });
  }

  /// Update maintenance task status
  static Future<void> updateMaintenanceStatus({
    required String maintenanceId,
    required String status,
    String? assignedTo,
    String? notes,
  }) async {
    try {
      final updateData = <String, dynamic>{
        'status': status,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      };

      if (assignedTo != null) updateData['assignedTo'] = assignedTo;
      if (notes != null) updateData['notes'] = notes;
      
      if (status == 'completed') {
        updateData['completedAt'] = DateTime.now().millisecondsSinceEpoch;
      }

      await _database.child('/maintenance/$maintenanceId').update(updateData);
          
    } catch (e) {
      throw Exception('Failed to update maintenance status: $e');
    }
  }

  /// Create a backup of RTDB data within RTDB
  static Future<Map<String, dynamic>> createBackup() async {
    try {
      final backupId = 'backup_${DateTime.now().millisecondsSinceEpoch}';
      final backupDate = DateTime.now();
      
      // Fetch all data from RTDB
      final devicesSnapshot = await _database.child('/devices').get();
      final alertsSnapshot = await _database.child('/alerts').get();
      final maintenanceSnapshot = await _database.child('/maintenance').get();
      
      // Prepare backup data
      final backupData = {
        'id': backupId,
        'createdAt': backupDate.millisecondsSinceEpoch,
        'status': 'completed',
        'size': {
          'devices': devicesSnapshot.exists ? devicesSnapshot.children.length : 0,
          'alerts': alertsSnapshot.exists ? alertsSnapshot.children.length : 0,
          'maintenance': maintenanceSnapshot.exists ? maintenanceSnapshot.children.length : 0,
        },
        'data': {
          'devices': devicesSnapshot.exists ? devicesSnapshot.value : null,
          'alerts': alertsSnapshot.exists ? alertsSnapshot.value : null,
          'maintenance': maintenanceSnapshot.exists ? maintenanceSnapshot.value : null,
        },
        'metadata': {
          'source': 'realtime_database',
          'tablesBackedUp': ['devices', 'alerts', 'maintenance'],
          'backupType': 'full',
          'backupLocation': '/backups/$backupId',
        }
      };

      // Store backup in RTDB under /backups path
      await _database.child('/backups/$backupId').set(backupData);

      return {
        'success': true,
        'backupId': backupId,
        'createdAt': backupDate,
        'size': backupData['size'],
      };
        
    } catch (e) {
      throw Exception('Failed to create backup: $e');
    }
  }

  /// Get all backups from RTDB
  static Stream<List<Map<String, dynamic>>> getBackups() {
    return _database.child('/backups').orderByChild('createdAt').onValue.map((event) {
      if (event.snapshot.value == null) return <Map<String, dynamic>>[];
      
      final data = event.snapshot.value as Map<dynamic, dynamic>;
      final backups = <Map<String, dynamic>>[];
      
      data.forEach((key, value) {
        final backupData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
        backups.add({
          'id': key,
          ...backupData,
          'createdAt': DateTime.fromMillisecondsSinceEpoch(backupData['createdAt'] ?? 0),
        });
      });
      
      // Sort by created date (most recent first)
      backups.sort((a, b) => (b['createdAt'] as DateTime).compareTo(a['createdAt'] as DateTime));
      
      return backups.take(20).toList(); // Limit to last 20 backups
    });
  }

  /// Delete a maintenance task
  static Future<void> deleteMaintenance(String maintenanceId) async {
    try {
      await _database.child('/maintenance/$maintenanceId').remove();
    } catch (e) {
      throw Exception('Failed to delete maintenance: $e');
    }
  }

  /// Get abnormal events for analytics
  static Stream<List<Map<String, dynamic>>> getAbnormalEvents({String? deviceId}) {
    // Use cached stream for all devices (most common case)
    if (deviceId == null) {
      _abnormalEventsStream ??= _database.child('/analytics').onValue.map((event) {
        if (event.snapshot.value == null) return <Map<String, dynamic>>[];
        
        final allEvents = <Map<String, dynamic>>[];
        final analyticsData = event.snapshot.value as Map<dynamic, dynamic>;
        
        analyticsData.forEach((deviceId, deviceData) {
          final deviceAnalytics = Map<String, dynamic>.from(deviceData as Map<dynamic, dynamic>);
          final abnormalData = deviceAnalytics['abnormal'] as Map<dynamic, dynamic>?;
          
          if (abnormalData != null) {
            abnormalData.forEach((key, value) {
              final eventData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
              allEvents.add({
                'id': key,
                'deviceId': deviceId,
                ...eventData,
                'timestamp': DateTime.fromMillisecondsSinceEpoch(eventData['timestamp'] ?? 0),
              });
            });
          }
        });
        
        // Sort by timestamp (most recent first)
        allEvents.sort((a, b) => (b['timestamp'] as DateTime).compareTo(a['timestamp'] as DateTime));
        
        return allEvents.take(20).toList(); // Limit to last 20 events
      }).asBroadcastStream(); // Make it broadcastable
      
      return _abnormalEventsStream!;
    } else {
      // Get data for specific device
      return _database.child('/analytics/$deviceId/abnormal').onValue.map((event) {
        if (event.snapshot.value == null) return <Map<String, dynamic>>[];
        
        final data = event.snapshot.value as Map<dynamic, dynamic>;
        final events = <Map<String, dynamic>>[];
        
        data.forEach((key, value) {
          final eventData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
          events.add({
            'id': key,
            ...eventData,
            'timestamp': DateTime.fromMillisecondsSinceEpoch(eventData['timestamp'] ?? 0),
          });
        });
        
        // Sort by timestamp (most recent first)
        events.sort((a, b) => (b['timestamp'] as DateTime).compareTo(a['timestamp'] as DateTime));
        
        return events;
      });
    }
  }

  /// Get probable failures for analytics
  static Stream<List<Map<String, dynamic>>> getProbableFailures({String? deviceId}) {
    // Use cached stream for specific device if provided
    if (deviceId != null) {
      // Get data for specific device
      return _database.child('/analytics/$deviceId/probable').onValue.map((event) {
        if (event.snapshot.value == null) return <Map<String, dynamic>>[];
        
        final data = event.snapshot.value as Map<dynamic, dynamic>;
        final failures = <Map<String, dynamic>>[];
        
        data.forEach((key, value) {
          final failureData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
          failures.add({
            'id': key,
            ...failureData,
            'predictedAt': DateTime.fromMillisecondsSinceEpoch(failureData['predictedAt'] ?? 0),
            'rulDays': failureData['rulDays'] ?? 0,
            'confidence': failureData['confidence'] ?? 0.0,
          });
        });
        
        // Sort by RUL days (soonest failures first)
        failures.sort((a, b) => (a['rulDays'] as int).compareTo(b['rulDays'] as int));
        
        return failures;
      });
    } else {
      // Use cached stream for all devices (most common case)
      _probableFailuresStream ??= _database.child('/analytics').onValue.map((event) {
        if (event.snapshot.value == null) return <Map<String, dynamic>>[];
        
        final allFailures = <Map<String, dynamic>>[];
        final analyticsData = event.snapshot.value as Map<dynamic, dynamic>;
        
        analyticsData.forEach((deviceId, deviceData) {
          final deviceAnalytics = Map<String, dynamic>.from(deviceData as Map<dynamic, dynamic>);
          final probableData = deviceAnalytics['probable'] as Map<dynamic, dynamic>?;
          
          if (probableData != null) {
            probableData.forEach((key, value) {
              final failureData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
              allFailures.add({
                'id': key,
                'deviceId': deviceId,
                ...failureData,
                'predictedAt': DateTime.fromMillisecondsSinceEpoch(failureData['predictedAt'] ?? 0),
                'rulDays': failureData['rulDays'] ?? 0,
                'confidence': failureData['confidence'] ?? 0.0,
              });
            });
          }
        });
        
        // Sort by RUL days (soonest failures first)
        allFailures.sort((a, b) => (b['rulDays'] as int).compareTo(a['rulDays'] as int));
        
        return allFailures.take(10).toList(); // Limit to 10 most critical
      }).asBroadcastStream(); // Make it broadcastable
      
      return _probableFailuresStream!;
    }
  }
}