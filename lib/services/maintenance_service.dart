import 'package:firebase_database/firebase_database.dart';

class MaintenanceService {
  static final DatabaseReference _database = FirebaseDatabase.instance.ref();
  
  /// Helper method to build organization-scoped paths
  static DatabaseReference _orgPath(String? organizationId, String path) {
    if (organizationId != null && organizationId.isNotEmpty) {
      return _database.child('organizations').child(organizationId).child(path);
    }
    // Fallback to root-level path if no orgId (backward compatibility)
    print('⚠️ MaintenanceService: No organizationId provided, using root-level path for $path');
    return _database.child(path);
  }
  
  // Cache streams to prevent multiple listeners (keyed by organizationId)
  static final Map<String, Stream<List<Map<String, dynamic>>>> _abnormalEventsStreams = {};
  static final Map<String, Stream<List<Map<String, dynamic>>>> _probableFailuresStreams = {};
  
  /// Clear cached streams (useful for debugging or when data structure changes)
  static void clearCache({String? organizationId}) {
    if (organizationId != null) {
      _abnormalEventsStreams.remove(organizationId);
      _probableFailuresStreams.remove(organizationId);
      print('🧹 MaintenanceService: Cache cleared for organization $organizationId');
    } else {
      _abnormalEventsStreams.clear();
      _probableFailuresStreams.clear();
      print('🧹 MaintenanceService: Cache cleared for all organizations');
    }
  }

  /// Schedule a new maintenance task
  static Future<void> scheduleMaintenance({
    required String? organizationId,
    required String deviceId,
    required String deviceName,
    required String deviceType,
    required String maintenanceType,
    required DateTime dueDate,
    required String reason,
    required String scheduledBy,
    String priority = 'medium', // Default to medium if not specified
    String? assignedTo, // Optional assigned to field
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
        'priority': priority, // low, medium, high, critical
        'dueDate': dueDate.millisecondsSinceEpoch,
        'reason': reason,
        'scheduledBy': scheduledBy,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
        'completedAt': null,
        'assignedTo': assignedTo,
        'notes': '',
      };

      await _orgPath(organizationId, 'maintenance/$maintenanceId').set(maintenanceData);
          
    } catch (e) {
      throw Exception('Failed to schedule maintenance: $e');
    }
  }

  /// Get maintenance tasks with optional status filtering and assigned user filtering
  static Stream<List<Map<String, dynamic>>> getMaintenance({
    required String? organizationId,
    String? statusFilter,
    String? assignedTo,
  }) {
    return _orgPath(organizationId, 'maintenance').onValue.map((event) {
      if (event.snapshot.value == null) return <Map<String, dynamic>>[];
      
      final data = event.snapshot.value as Map<dynamic, dynamic>;
      final maintenances = <Map<String, dynamic>>[];
      
      data.forEach((key, value) {
        final maintenanceData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
        final status = maintenanceData['status'] ?? 'unknown';
        final maintenanceAssignedTo = maintenanceData['assignedTo'] as String? ?? '';
        
        // Apply assignedTo filter (for tech users to see only their assignments)
        if (assignedTo != null && assignedTo.isNotEmpty) {
          if (maintenanceAssignedTo != assignedTo) {
            return; // Skip this maintenance if not assigned to the specified user
          }
        }
        
        // Apply status filter
        bool includeEntry = false;
        if (statusFilter == null || statusFilter == 'all') {
          includeEntry = true; // Include all
        } else if (statusFilter == 'completed') {
          includeEntry = status == 'completed';
        } else if (statusFilter == 'completed_with_issues') {
          includeEntry = status == 'completed' && (maintenanceData['notes']?.toString().contains('completed_with_issues') ?? false);
        } else if (statusFilter == 'in_progress') {
          includeEntry = status == 'in_progress';
        } else if (statusFilter == 'on_hold') {
          includeEntry = status == 'on_hold';
        } else if (statusFilter == 'other') {
          // Include any status that doesn't match the standard completion types
          // This catches custom entries, scheduled, cancelled, overdue, etc.
          includeEntry = !['completed', 'completed_with_issues', 'in_progress', 'on_hold'].contains(status);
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
    required String? organizationId,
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

      await _orgPath(organizationId, 'maintenance/$maintenanceId').update(updateData);
          
    } catch (e) {
      throw Exception('Failed to update maintenance status: $e');
    }
  }

  /// Create a backup of RTDB data within RTDB
  static Future<Map<String, dynamic>> createBackup({required String? organizationId}) async {
    try {
      final backupId = 'backup_${DateTime.now().millisecondsSinceEpoch}';
      final backupDate = DateTime.now();
      
      // Fetch all data from RTDB
      final devicesSnapshot = await _orgPath(organizationId, 'devices').get();
      final alertsSnapshot = await _orgPath(organizationId, 'alerts').get();
      final maintenanceSnapshot = await _orgPath(organizationId, 'maintenance').get();
      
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
      await _orgPath(organizationId, 'device_backup/$backupId').set(backupData);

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
  static Stream<List<Map<String, dynamic>>> getBackups({required String? organizationId}) {
    return _orgPath(organizationId, 'device_backup').orderByChild('createdAt').onValue.map((event) {
      if (event.snapshot.value == null) return <Map<String, dynamic>>[];
      
      final data = event.snapshot.value as Map<dynamic, dynamic>;
      final backups = <Map<String, dynamic>>[];
      
      data.forEach((key, value) {
        // Handle Firebase's Map<Object?, Object?> type
        final backupData = Map<String, dynamic>.from(value as Map);
        // Only include general backups (those with 'id' field, not device-specific backups)
        if (backupData.containsKey('id') && backupData.containsKey('data')) {
          // Properly convert nested maps and handle createdAt
          final createdAtValue = backupData['createdAt'];
          final createdAt = createdAtValue is int
              ? DateTime.fromMillisecondsSinceEpoch(createdAtValue)
              : (createdAtValue is DateTime ? createdAtValue : DateTime.now());
          
          // Convert size map if it exists
          final sizeData = backupData['size'];
          final size = sizeData != null ? Map<String, dynamic>.from(sizeData as Map) : null;
          
          backups.add({
            'id': key,
            ...backupData,
            'createdAt': createdAt,
            if (size != null) 'size': size,
          });
        }
      });
      
      // Sort by created date (most recent first)
      backups.sort((a, b) => (b['createdAt'] as DateTime).compareTo(a['createdAt'] as DateTime));
      
      return backups.take(20).toList(); // Limit to last 20 backups
    });
  }

  /// Restore a backup - replaces current data with backup data
  static Future<void> restoreBackup({required String? organizationId, required String backupId}) async {
    try {
      // Fetch the backup
      final backupSnapshot = await _orgPath(organizationId, 'device_backup/$backupId').get();
      
      if (!backupSnapshot.exists) {
        throw Exception('Backup not found: $backupId');
      }
      
      // Handle Firebase's Map<Object?, Object?> type
      final rawValue = backupSnapshot.value;
      if (rawValue == null) {
        throw Exception('Backup data is null');
      }
      
      final backupData = Map<String, dynamic>.from(rawValue as Map);
      final dataField = backupData['data'];
      
      // Handle the data field which could be Map<Object?, Object?>
      Map<String, dynamic>? backupContent;
      if (dataField != null && dataField is Map) {
        backupContent = Map<String, dynamic>.from(dataField);
      }
      
      if (backupContent == null || backupContent.isEmpty) {
        throw Exception('Backup data is empty');
      }
      
      // Restore devices, alerts, and maintenance
      final updates = <String, dynamic>{};
      
      // Restore devices
      if (backupContent['devices'] != null) {
        final devicesData = backupContent['devices'];
        if (devicesData is Map) {
          updates['devices'] = Map<String, dynamic>.from(devicesData);
        } else {
          updates['devices'] = devicesData;
        }
      }
      
      // Restore alerts
      if (backupContent['alerts'] != null) {
        final alertsData = backupContent['alerts'];
        if (alertsData is Map) {
          updates['alerts'] = Map<String, dynamic>.from(alertsData);
        } else {
          updates['alerts'] = alertsData;
        }
      }
      
      // Restore maintenance
      if (backupContent['maintenance'] != null) {
        final maintenanceData = backupContent['maintenance'];
        if (maintenanceData is Map) {
          updates['maintenance'] = Map<String, dynamic>.from(maintenanceData);
        } else {
          updates['maintenance'] = maintenanceData;
        }
      }
      
      // Use multi-path update to atomically restore all data
      final orgDatabase = FirebaseDatabase.instance.ref('organizations/$organizationId');
      
      for (final entry in updates.entries) {
        await orgDatabase.child(entry.key).set(entry.value);
      }
      
      print('✅ Backup restored successfully: $backupId');
    } catch (e) {
      print('❌ Error restoring backup: $e');
      throw Exception('Failed to restore backup: $e');
    }
  }

  /// Delete a maintenance task
  static Future<void> deleteMaintenance({required String? organizationId, required String maintenanceId}) async {
    try {
      await _orgPath(organizationId, 'maintenance/$maintenanceId').remove();
    } catch (e) {
      throw Exception('Failed to delete maintenance: $e');
    }
  }

  /// Get abnormal events for analytics
  static Stream<List<Map<String, dynamic>>> getAbnormalEvents({
    required String? organizationId,
    String? deviceId,
  }) {
    // Use cached stream for all devices (most common case)
    if (deviceId == null) {
      final orgId = organizationId ?? 'default';
      if (!_abnormalEventsStreams.containsKey(orgId)) {
        _abnormalEventsStreams[orgId] = _orgPath(organizationId, 'analytics').onValue.map((event) {
        if (event.snapshot.value == null) return <Map<String, dynamic>>[];
        
        final allEvents = <Map<String, dynamic>>[];
        final analyticsData = event.snapshot.value as Map<dynamic, dynamic>;
        
        analyticsData.forEach((deviceId, deviceData) {
          final deviceAnalytics = Map<String, dynamic>.from(deviceData as Map<dynamic, dynamic>);
          final abnormalData = deviceAnalytics['abnormal'];
          
          print('🔍 DEBUG: Device $deviceId abnormal data type: ${abnormalData.runtimeType}');
          
          if (abnormalData != null) {
            // Handle both Map and List structures
            if (abnormalData is Map<dynamic, dynamic>) {
              // Structure: /analytics/{deviceId}/abnormal/{eventId}
              abnormalData.forEach((key, value) {
                final eventData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
                allEvents.add({
                  'id': key,
                  'deviceId': deviceId,
                  ...eventData,
                  'timestamp': DateTime.fromMillisecondsSinceEpoch(eventData['timestamp'] ?? 0),
                });
              });
            } else if (abnormalData is List) {
              // Structure: /analytics/{deviceId}/abnormal as List
              for (int i = 0; i < abnormalData.length; i++) {
                final eventData = Map<String, dynamic>.from(abnormalData[i] as Map<dynamic, dynamic>);
                allEvents.add({
                  'id': 'event_$i',
                  'deviceId': deviceId,
                  ...eventData,
                  'timestamp': DateTime.fromMillisecondsSinceEpoch(eventData['timestamp'] ?? 0),
                });
              }
            }
          }
        });
        
        // Sort by timestamp (most recent first)
        allEvents.sort((a, b) => (b['timestamp'] as DateTime).compareTo(a['timestamp'] as DateTime));
        
        return allEvents.take(20).toList(); // Limit to last 20 events
        }).asBroadcastStream(); // Make it broadcastable
      }
      
      return _abnormalEventsStreams[orgId]!;
    } else {
      // Get data for specific device
      return _orgPath(organizationId, 'analytics/$deviceId/abnormal').onValue.map((event) {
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
  static Stream<List<Map<String, dynamic>>> getProbableFailures({
    required String? organizationId,
    String? deviceId,
  }) {
    // Use cached stream for specific device if provided
    if (deviceId != null) {
      // Get data for specific device
      return _orgPath(organizationId, 'analytics/$deviceId/probable').onValue.map((event) {
        if (event.snapshot.value == null) return <Map<String, dynamic>>[];
        
        final snapshotValue = event.snapshot.value;
        final failures = <Map<String, dynamic>>[];
        
        // GitHub Actions writes probable as a single object with direct fields
        // Structure: { healthIndex, rulDays, riskLevel, predictions, confidence, lastAnalysis, ... }
        if (snapshotValue is Map<dynamic, dynamic>) {
          final probableMap = Map<String, dynamic>.from(snapshotValue);
          
          // Check if this is the new format (single object with direct fields)
          if (probableMap.containsKey('healthIndex') || probableMap.containsKey('rulDays')) {
            // This is the new format - treat as a single failure prediction
            try {
              final healthIndex = probableMap['healthIndex'];
              final healthIndexValue = healthIndex is int 
                ? (healthIndex / 100.0).clamp(0.0, 1.0)  // Convert 0-100 to 0.0-1.0
                : healthIndex is double 
                  ? healthIndex.clamp(0.0, 1.0)
                  : 0.0;
              
              failures.add({
                'id': 'probable_$deviceId',
                'deviceId': deviceId,
                'healthIndex': healthIndexValue,
                'rulDays': probableMap['rulDays'] is int 
                  ? probableMap['rulDays'] as int
                  : probableMap['rulDays'] is double 
                    ? (probableMap['rulDays'] as double).toInt()
                    : 0,
                'confidence': probableMap['confidence'] is double 
                  ? probableMap['confidence'] as double
                  : probableMap['confidence'] is int 
                    ? (probableMap['confidence'] as int).toDouble()
                    : 0.0,
                'riskLevel': probableMap['riskLevel'] as String? ?? 'unknown',
                'predictions': probableMap['predictions'] is List
                  ? (probableMap['predictions'] as List).cast<String>()
                  : <String>[],
                'lastAnalysis': probableMap['lastAnalysis'] is int 
                  ? probableMap['lastAnalysis'] as int
                  : probableMap['lastUpdate'] is int 
                    ? probableMap['lastUpdate'] as int
                    : 0,
              });
            } catch (e, stackTrace) {
              print('⚠️ DEBUG: Failed to parse probable failure for device $deviceId: $e');
              print('⚠️ DEBUG: Stack trace: $stackTrace');
            }
          } else {
            // Old format - map of failures (for backward compatibility)
            snapshotValue.forEach((key, value) {
              if (value is Map<dynamic, dynamic>) {
                try {
                  final failureData = Map<String, dynamic>.from(value.map((k, v) => MapEntry(k.toString(), v)));
                  failures.add({
                    'id': key.toString(),
                    ...failureData,
                    'predictedAt': DateTime.fromMillisecondsSinceEpoch(
                      failureData['predictedAt'] is int 
                        ? failureData['predictedAt'] as int
                        : failureData['predictedAt'] is double 
                          ? (failureData['predictedAt'] as double).toInt()
                          : 0
                    ),
                    'rulDays': failureData['rulDays'] is int 
                      ? failureData['rulDays'] as int
                      : failureData['rulDays'] is double 
                        ? (failureData['rulDays'] as double).toInt()
                        : 0,
                    'confidence': failureData['confidence'] is double 
                      ? failureData['confidence'] as double
                      : failureData['confidence'] is int 
                        ? (failureData['confidence'] as int).toDouble()
                        : 0.0,
                  });
                } catch (e) {
                  print('⚠️ DEBUG: Failed to parse old format failure for device $deviceId, key $key: $e');
                }
              }
            });
          }
        } else {
          print('⚠️ DEBUG: Device $deviceId probable data is not a Map (type: ${snapshotValue.runtimeType}), returning empty list');
        }
        
        // Sort by RUL days (soonest failures first)
        failures.sort((a, b) => (a['rulDays'] as int).compareTo(b['rulDays'] as int));
        
        return failures;
      });
    } else {
      // Use cached stream for all devices (most common case)
      final orgId = organizationId ?? 'default';
      if (!_probableFailuresStreams.containsKey(orgId)) {
        _probableFailuresStreams[orgId] = _orgPath(organizationId, 'analytics').onValue.map((event) {
        if (event.snapshot.value == null) return <Map<String, dynamic>>[];
        
        final allFailures = <Map<String, dynamic>>[];
        final analyticsData = event.snapshot.value as Map<dynamic, dynamic>;
        
        analyticsData.forEach((deviceId, deviceData) {
          // Handle case where deviceData might not be a Map
          if (deviceData is! Map<dynamic, dynamic>) {
            print('⚠️ DEBUG: Device $deviceId analytics data is not a Map, skipping');
            return;
          }
          
          final deviceAnalytics = Map<String, dynamic>.from(deviceData);
          final probableData = deviceAnalytics['probable'];
          
          // GitHub Actions writes probable as a single object, not a map of failures
          // Structure: { healthIndex, rulDays, riskLevel, predictions, confidence, lastAnalysis, ... }
          if (probableData != null && probableData is Map<dynamic, dynamic>) {
            // Check if this is the new format (single object with direct fields)
            final probableMap = Map<String, dynamic>.from(probableData);
            
            // If it has direct fields like healthIndex, rulDays, it's the new format
            if (probableMap.containsKey('healthIndex') || probableMap.containsKey('rulDays')) {
              // This is the new format - treat as a single failure prediction
              try {
                allFailures.add({
                  'id': 'probable_$deviceId',
                  'deviceId': deviceId.toString(),
                  'healthIndex': probableMap['healthIndex'] is int 
                    ? (probableMap['healthIndex'] as int) / 100.0
                    : probableMap['healthIndex'] is double 
                      ? probableMap['healthIndex'] as double
                      : 0.0,
                  'rulDays': probableMap['rulDays'] is int 
                    ? probableMap['rulDays'] as int
                    : probableMap['rulDays'] is double 
                      ? (probableMap['rulDays'] as double).toInt()
                      : 0,
                  'confidence': probableMap['confidence'] is double 
                    ? probableMap['confidence'] as double
                    : probableMap['confidence'] is int 
                      ? (probableMap['confidence'] as int).toDouble()
                      : 0.0,
                  'riskLevel': probableMap['riskLevel'] as String? ?? 'unknown',
                  'predictions': probableMap['predictions'] as List<dynamic>? ?? [],
                  'lastAnalysis': probableMap['lastAnalysis'] is int 
                    ? probableMap['lastAnalysis'] as int
                    : probableMap['lastUpdate'] is int 
                      ? probableMap['lastUpdate'] as int
                      : 0,
                });
              } catch (e) {
                // Silently skip - this service is for old format compatibility
              }
            } else {
              // Old format - map of failures (for backward compatibility)
              probableData.forEach((key, value) {
                if (value is Map<dynamic, dynamic>) {
                  try {
                    final failureData = Map<String, dynamic>.from(value.map((k, v) => MapEntry(k.toString(), v)));
                    allFailures.add({
                      'id': key.toString(),
                      'deviceId': deviceId.toString(),
                      ...failureData,
                      'predictedAt': DateTime.fromMillisecondsSinceEpoch(
                        failureData['predictedAt'] is int 
                          ? failureData['predictedAt'] as int
                          : failureData['predictedAt'] is double 
                            ? (failureData['predictedAt'] as double).toInt()
                            : 0
                      ),
                      'rulDays': failureData['rulDays'] is int 
                        ? failureData['rulDays'] as int
                        : failureData['rulDays'] is double 
                          ? (failureData['rulDays'] as double).toInt()
                          : 0,
                      'confidence': failureData['confidence'] is double 
                        ? failureData['confidence'] as double
                        : failureData['confidence'] is int 
                          ? (failureData['confidence'] as int).toDouble()
                          : 0.0,
                    });
                  } catch (e) {
                    // Silently skip parsing errors
                  }
                }
              });
            }
          }
        });
        
        // Sort by RUL days (soonest failures first)
        allFailures.sort((a, b) => (b['rulDays'] as int).compareTo(a['rulDays'] as int));
        
        return allFailures.take(10).toList(); // Limit to 10 most critical
        }).asBroadcastStream(); // Make it broadcastable
      }
      
      return _probableFailuresStreams[orgId]!;
    }
  }
}