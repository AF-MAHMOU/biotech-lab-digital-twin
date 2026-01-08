import 'package:firebase_database/firebase_database.dart';
import '../models/device_model.dart';
import '../models/alert_model.dart';
import '../models/device_snapshot_model.dart';
import '../../services/device_auth_service.dart';

class RTDBSource {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  final String? _organizationId; // Organization ID for scoped paths

  RTDBSource({String? organizationId}) : _organizationId = organizationId;

  /// Helper method to build organization-scoped paths
  /// Returns path under /organizations/{orgId}/ if orgId is provided
  /// Otherwise returns root-level path (for backward compatibility during migration)
  DatabaseReference _orgPath(String path) {
    final orgId = _organizationId;
    if (orgId != null && orgId.isNotEmpty) {
      return _database.child('organizations').child(orgId).child(path);
    }
    // Fallback to root-level path if no orgId (backward compatibility)
    // TODO: Remove this fallback after migration is complete
    print('⚠️ RTDBSource: No organizationId provided, using root-level path for $path');
    return _database.child(path);
  }

  // Device operations
  Stream<List<DeviceModel>> getDevicesStream() {
    return _orgPath('devices').onValue.map((event) {
      if (event.snapshot.exists) {
        final rawData = event.snapshot.value;
        if (rawData is Map) {
          final data = Map<String, dynamic>.from(rawData);
          
          final devices = data.entries.map((entry) {
            try {
              // Fix type casting issue with Firebase data
              final deviceData = entry.value as Map<Object?, Object?>;
              return DeviceModel.fromMap(entry.key, Map<String, dynamic>.from(deviceData));
            } catch (e) {
              print('RTDBSource: Error parsing device ${entry.key}: $e');
              return null;
            }
          }).where((device) => device != null).cast<DeviceModel>().toList();
          
          return devices;
        }
      }
      return <DeviceModel>[];
    });
  }

  Future<List<DeviceModel>> getDevices() async {
    try {
      final snapshot = await _orgPath('devices').get();
      
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return data.entries.map((entry) {
          // Fix type casting issue with Firebase data
          final deviceData = entry.value as Map<Object?, Object?>;
          return DeviceModel.fromMap(entry.key, Map<String, dynamic>.from(deviceData));
        }).toList();
      }
      return [];
    } catch (e) {
      throw Exception('Failed to get devices: $e');
    }
  }

  // Alias for getAllDevices (used by owner management screen)
  Future<List<DeviceModel>> getAllDevices() async {
    return getDevices();
  }

  Stream<DeviceModel?> getDeviceStream(String deviceId) {
    return _orgPath('devices').child(deviceId).child('profile').onValue.map((event) {
      if (event.snapshot.exists) {
        try {
          final profileData = Map<String, dynamic>.from(event.snapshot.value as Map);
          return DeviceModel.fromMap(deviceId, {'profile': profileData});
        } catch (e) {
          print('RTDBSource: Error parsing device $deviceId: $e');
          return null;
        }
      }
      return null;
    });
  }

  Future<DeviceModel?> getDeviceById(String deviceId) async {
    try {
      final snapshot = await _orgPath('devices').child(deviceId).get();
      
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return DeviceModel.fromMap(deviceId, data);
      }
      return null;
    } catch (e) {
      throw Exception('Failed to get device: $e');
    }
  }

  Future<void> updateDeviceConfig(String deviceId, Map<String, dynamic> config) async {
    try {
      await _orgPath('devices').child(deviceId).child('config').update(config);
    } catch (e) {
      throw Exception('Failed to update device config: $e');
    }
  }

  Future<void> updateDeviceLiveData(String deviceId, Map<String, dynamic> liveData) async {
    try {
      await _orgPath('devices').child(deviceId).child('liveData').set(liveData);
    } catch (e) {
      throw Exception('Failed to update device live data: $e');
    }
  }

  // Alert operations
  Stream<List<AlertModel>> getAlertsStream() {
    return _orgPath('alerts').onValue.map((event) {
      if (event.snapshot.exists) {
        final rawData = event.snapshot.value;
        if (rawData is Map) {
          final data = Map<String, dynamic>.from(rawData);
          final alerts = data.entries.map((entry) {
            try {
              // Fix type casting issue with Firebase data
              final alertData = entry.value as Map<Object?, Object?>;
              return AlertModel.fromMap(entry.key, Map<String, dynamic>.from(alertData));
            } catch (e) {
              print('RTDBSource: Error parsing alert ${entry.key}: $e');
              return null;
            }
          }).where((alert) => alert != null).cast<AlertModel>().toList();
          return alerts;
        }
      }
      return <AlertModel>[];
    });
  }

  Future<List<AlertModel>> getAlerts() async {
    try {
      final snapshot = await _orgPath('alerts').get();
      
      if (snapshot.exists) {
        final rawData = snapshot.value;
        if (rawData is Map) {
          final data = Map<String, dynamic>.from(rawData);
          return data.entries.map((entry) {
            try {
              // Fix type casting issue with Firebase data
              final alertData = entry.value as Map<Object?, Object?>;
              return AlertModel.fromMap(entry.key, Map<String, dynamic>.from(alertData));
            } catch (e) {
              print('RTDBSource: Error parsing alert ${entry.key}: $e');
              return null;
            }
          }).where((alert) => alert != null).cast<AlertModel>().toList();
        }
      }
      return [];
    } catch (e) {
      throw Exception('Failed to get alerts: $e');
    }
  }

  Future<List<AlertModel>> getAlertsByDevice(String deviceId) async {
    try {
      final snapshot = await _orgPath('alerts').get();
      
      if (snapshot.exists) {
        final rawData = snapshot.value;
        if (rawData is Map) {
          final data = Map<String, dynamic>.from(rawData);
          return data.entries
              .where((entry) {
                try {
                  final alertData = entry.value as Map<Object?, Object?>;
                  return Map<String, dynamic>.from(alertData)['deviceId'] == deviceId;
                } catch (e) {
                  return false;
                }
              })
              .map((entry) {
                try {
                  final alertData = entry.value as Map<Object?, Object?>;
                  return AlertModel.fromMap(entry.key, Map<String, dynamic>.from(alertData));
                } catch (e) {
                  print('RTDBSource: Error parsing alert ${entry.key}: $e');
                  return null;
                }
              })
              .where((alert) => alert != null)
              .cast<AlertModel>()
              .toList();
        }
      }
      return [];
    } catch (e) {
      throw Exception('Failed to get alerts by device: $e');
    }
  }

  Future<void> acknowledgeAlert(String alertId, String userId) async {
    try {
      await _orgPath('alerts').child(alertId).update({
        'status': 'acknowledged',
        'acknowledgedBy': userId,
        'acknowledgedAt': DateTime.now().millisecondsSinceEpoch ~/ 1000, // Convert to seconds
      });
    } catch (e) {
      throw Exception('Failed to acknowledge alert: $e');
    }
  }

  Future<void> resolveAlert(String alertId, String userId) async {
    try {
      await _orgPath('alerts').child(alertId).update({
        'status': 'resolved',
        'resolvedBy': userId,
        'resolvedAt': DateTime.now().millisecondsSinceEpoch ~/ 1000, // Convert to seconds
      });
    } catch (e) {
      throw Exception('Failed to resolve alert: $e');
    }
  }

  Future<void> deleteAlert(String alertId) async {
    try {
      await _orgPath('alerts').child(alertId).remove();
    } catch (e) {
      throw Exception('Failed to delete alert: $e');
    }
  }

  Future<void> clearAllAlerts() async {
    try {
      await _orgPath('alerts').remove();
    } catch (e) {
      throw Exception('Failed to clear all alerts: $e');
    }
  }

  Future<void> clearAllTimeseriesData() async {
    try {
      await _orgPath('timeseries').remove();
    } catch (e) {
      throw Exception('Failed to clear all timeseries data: $e');
    }
  }

  Future<void> clearAllMaintenanceLogs() async {
    try {
      await _orgPath('maintenance').remove();
    } catch (e) {
      throw Exception('Failed to clear all maintenance logs: $e');
    }
  }

  // Log operations
  Future<void> saveLog(Map<String, dynamic> logData) async {
    try {
      final logRef = _orgPath('logs').push();
      await logRef.set({
        ...logData,
        'id': logRef.key,
      });
    } catch (e) {
      throw Exception('Failed to save log: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getLogs() async {
    try {
      print('📋 RTDBSource: Fetching logs from organization-scoped path...');
      final snapshot = await _orgPath('logs').get();
      
      if (snapshot.exists) {
        final rawData = snapshot.value;
        print('📋 RTDBSource: Logs snapshot exists, type: ${rawData.runtimeType}');
        
        if (rawData is Map) {
          final data = Map<String, dynamic>.from(rawData);
          print('📋 RTDBSource: Found ${data.length} log entries in /logs');
          
          final logs = data.entries.map<Map<String, dynamic>>((entry) {
            final logData = Map<String, dynamic>.from(entry.value);
            return {
              'id': entry.key,
              ...logData,
            };
          }).toList();
          
          print('📋 RTDBSource: Returning ${logs.length} logs');
          if (logs.isNotEmpty) {
            print('📋 RTDBSource: First log example: ${logs.first['id']} - ${logs.first['message']}');
          }
          
          return logs;
        } else {
          print('⚠️ RTDBSource: Logs data is not a Map, type: ${rawData.runtimeType}');
          return [];
        }
      } else {
        print('⚠️ RTDBSource: /logs path does not exist in Firebase');
        return [];
      }
    } catch (e, stackTrace) {
      print('❌ RTDBSource: Error fetching logs: $e');
      print('❌ RTDBSource: Stack trace: $stackTrace');
      throw Exception('Failed to get logs: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getLogsByType(String type) async {
    try {
      final snapshot = await _orgPath('logs').get();
      
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return data.entries
            .where((entry) => entry.value['type'] == type)
            .map<Map<String, dynamic>>((entry) => {
              'id': entry.key,
              ...Map<String, dynamic>.from(entry.value),
            })
            .toList();
      }
      return [];
    } catch (e) {
      throw Exception('Failed to get logs by type: $e');
    }
  }

  Future<void> clearLogsByType(String type) async {
    try {
      final snapshot = await _orgPath('logs').get();
      
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        final updates = <String, dynamic>{};
        
        // Remove all logs of the specified type
        for (final entry in data.entries) {
          if (entry.value['type'] == type) {
            updates[entry.key] = null;
          }
        }
        
        if (updates.isNotEmpty) {
          await _orgPath('logs').update(updates);
        }
      }
    } catch (e) {
      throw Exception('Failed to clear logs by type: $e');
    }
  }

  Future<void> clearAllLogs() async {
    try {
      await _orgPath('logs').remove();
    } catch (e) {
      throw Exception('Failed to clear all logs: $e');
    }
  }

  Future<void> createAlert(Map<String, dynamic> alertData) async {
    try {
      final alertRef = _orgPath('alerts').push();
      await alertRef.set(alertData);
    } catch (e) {
      throw Exception('Failed to create alert: $e');
    }
  }

  /// Create an abnormal behavior record in analytics
  Future<void> createAbnormalBehaviorRecord(String deviceId, Map<String, dynamic> abnormalData) async {
    try {
      final abnormalRef = _orgPath('analytics').child(deviceId).child('abnormal').push();
      await abnormalRef.set({
        ...abnormalData,
        'id': abnormalRef.key,
        'status': 'active',
      });
      print('✅ RTDBSource: Abnormal behavior record created for device $deviceId');
    } catch (e) {
      print('❌ RTDBSource: Failed to create abnormal behavior record: $e');
      // Don't throw - this is a monitoring feature, shouldn't break the app
    }
  }

  // Maintenance operations
  Future<void> createMaintenanceLog(Map<String, dynamic> logData) async {
    try {
      final maintenanceRef = _orgPath('maintenance').push();
      await maintenanceRef.set(logData);
    } catch (e) {
      throw Exception('Failed to create maintenance log: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getMaintenanceLogs() async {
    try {
      final snapshot = await _orgPath('maintenance').get();
      
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return data.entries.map<Map<String, dynamic>>((entry) {
          return {
            'id': entry.key,
            ...Map<String, dynamic>.from(entry.value),
          };
        }).toList();
      }
      return [];
    } catch (e) {
      throw Exception('Failed to get maintenance logs: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getMaintenanceLogsByDevice(String deviceId) async {
    try {
      final snapshot = await _orgPath('maintenance').get();
      
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return data.entries
            .where((entry) => entry.value['deviceId'] == deviceId)
            .map<Map<String, dynamic>>((entry) => {
              'id': entry.key,
              ...Map<String, dynamic>.from(entry.value),
            })
            .toList();
      }
      return [];
    } catch (e) {
      throw Exception('Failed to get maintenance logs by device: $e');
    }
  }

  // Timeseries operations
  Future<void> addTimeseriesData(String deviceId, Map<String, dynamic> data) async {
    try {
      final now = DateTime.now();
      final dateKey = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final minuteKey = '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
      
      await _orgPath('timeseries').child(deviceId).child(dateKey).child(minuteKey).set(data);
    } catch (e) {
      throw Exception('Failed to add timeseries data: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getTimeseriesData(String deviceId, DateTime startDate, DateTime endDate) async {
    try {
      final List<Map<String, dynamic>> data = [];
      
      // Log organization ID and path being used
      print('📊 RTDBSource.getTimeseriesData: organizationId=$_organizationId, deviceId=$deviceId');
      print('📊 RTDBSource.getTimeseriesData: Query range: $startDate to $endDate');
      
      // NEW STRUCTURE: /timeseries/{serial}/{YYYYMMDD}/{HHMM}/
      // Generate date keys for the range
      final List<String> dateKeys = [];
      DateTime currentDate = DateTime(startDate.year, startDate.month, startDate.day);
      final endDateOnly = DateTime(endDate.year, endDate.month, endDate.day);
      
      while (!currentDate.isAfter(endDateOnly)) {
        final dateKey = '${currentDate.year}${currentDate.month.toString().padLeft(2, '0')}${currentDate.day.toString().padLeft(2, '0')}';
        dateKeys.add(dateKey);
        currentDate = currentDate.add(const Duration(days: 1));
      }
      
      print('📊 RTDBSource.getTimeseriesData: Generated ${dateKeys.length} date keys: $dateKeys');
      
      // Build the full path for logging
      final orgPath = _organizationId != null && _organizationId.isNotEmpty
          ? 'organizations/$_organizationId/timeseries/$deviceId'
          : 'timeseries/$deviceId';
      print('📊 RTDBSource.getTimeseriesData: Using path: $orgPath');
      
      // Warn if organizationId is missing
      if (_organizationId == null || _organizationId.isEmpty) {
        print('⚠️ RTDBSource.getTimeseriesData: WARNING - No organizationId! This may cause permission errors.');
      }
      
      // First, check if device has any timeseries data at all
      final deviceSnapshot = await _orgPath('timeseries').child(deviceId).get();
      print('📊 RTDBSource.getTimeseriesData: Device timeseries node exists: ${deviceSnapshot.exists}');
      
      List<String> availableDateKeys = [];
      if (deviceSnapshot.exists) {
        final deviceData = deviceSnapshot.value;
        if (deviceData is Map) {
          availableDateKeys = Map<String, dynamic>.from(deviceData).keys.cast<String>().toList();
          print('📊 RTDBSource.getTimeseriesData: Available date keys in database: $availableDateKeys');
        }
      }
      
      // If requested date keys don't overlap with available keys, use all available keys and filter by timestamp
      // Otherwise, use the intersection of requested and available keys for efficiency
      final keysToFetch = <String>{};
      if (availableDateKeys.isEmpty) {
        // No data available, just check requested keys (will return empty)
        keysToFetch.addAll(dateKeys);
      } else {
        // Check intersection first (more efficient)
        final intersection = dateKeys.where((k) => availableDateKeys.contains(k)).toList();
        if (intersection.isNotEmpty) {
          keysToFetch.addAll(intersection);
          print('📊 RTDBSource.getTimeseriesData: Using intersection of requested and available dates: $intersection');
        } else {
          // No overlap - check all available dates and filter by timestamp
          keysToFetch.addAll(availableDateKeys);
          print('📊 RTDBSource.getTimeseriesData: No overlap with requested dates, checking all ${availableDateKeys.length} available dates and filtering by timestamp');
        }
      }
      
      // Fetch data for each date
      for (final dateKey in keysToFetch) {
        try {
          final fullPath = '$orgPath/$dateKey';
          print('📊 RTDBSource.getTimeseriesData: Fetching from path: $fullPath');
          final snapshot = await _orgPath('timeseries').child(deviceId).child(dateKey).get();
          
          print('📊 RTDBSource.getTimeseriesData: Snapshot exists for $dateKey: ${snapshot.exists}');
          
          if (snapshot.exists) {
            final dayData = Map<String, dynamic>.from(snapshot.value as Map);
            print('📊 RTDBSource: Found data for date $dateKey, ${dayData.length} time entries');
            
            dayData.forEach((timeKey, timeEntries) {
              if (timeEntries is Map) {
                final timeData = Map<String, dynamic>.from(timeEntries);
                
                // Check if timeData has a 'timestamp' field directly (data is at timeKey level)
                // OR if it contains nested entries (from push() - multiple entries per timeKey)
                final hasDirectTimestamp = timeData.containsKey('timestamp') && 
                                          timeData['timestamp'] is num;
                
                if (hasDirectTimestamp) {
                  // Data is directly at the timeKey level: /timeseries/{deviceId}/{date}/{time}/
                  final entry = timeData;
                  final timestamp = entry['timestamp'] as int?;
                  print('📊 RTDBSource: Found direct entry at $dateKey/$timeKey with timestamp $timestamp');
                  
                  if (timestamp != null) {
                    // Check if timestamp is in seconds or milliseconds by looking at its magnitude
                    int msTimestamp;
                    bool isInSeconds = timestamp < 1000000000000; // Less than 1 trillion = seconds
                    
                    if (isInSeconds) {
                      // In seconds, convert to milliseconds
                      msTimestamp = timestamp * 1000;
                    } else {
                      // Already in milliseconds
                      msTimestamp = timestamp;
                    }
                    
                    final entryDate = DateTime.fromMillisecondsSinceEpoch(msTimestamp);
                    
                    // Check if entry is within the date range
                    if (entryDate.isAfter(startDate.subtract(const Duration(minutes: 1))) && 
                        entryDate.isBefore(endDate.add(const Duration(minutes: 1)))) {
                      // Remove timestamp from entry before spreading to avoid duplicate key
                      final entryWithoutTimestamp = Map<String, dynamic>.from(entry);
                      entryWithoutTimestamp.remove('timestamp');
                      
                      data.add({
                        'id': '${dateKey}_$timeKey',
                        'deviceId': deviceId,
                        'timestamp': msTimestamp,
                        'dateKey': dateKey,
                        'timeKey': timeKey,
                        ...entryWithoutTimestamp,
                      });
                    }
                  }
                } else {
                  // timeData contains multiple entries (from push() - nested structure)
                  timeData.forEach((entryId, entryData) {
                    if (entryData is Map) {
                      final entry = Map<String, dynamic>.from(entryData);
                      final timestamp = entry['timestamp'] as int?;
                      
                      if (timestamp != null) {
                        // Check if timestamp is in seconds or milliseconds by looking at its magnitude
                        int msTimestamp;
                        bool isInSeconds = timestamp < 1000000000000; // Less than 1 trillion = seconds
                        
                        if (isInSeconds) {
                          // In seconds, convert to milliseconds
                          msTimestamp = timestamp * 1000;
                        } else {
                          // Already in milliseconds
                          msTimestamp = timestamp;
                        }
                        
                        final entryDate = DateTime.fromMillisecondsSinceEpoch(msTimestamp);
                        
                        // Check if entry is within the date range
                        if (entryDate.isAfter(startDate.subtract(const Duration(minutes: 1))) && 
                            entryDate.isBefore(endDate.add(const Duration(minutes: 1)))) {
                          // Remove timestamp from entry before spreading to avoid duplicate key
                          final entryWithoutTimestamp = Map<String, dynamic>.from(entry);
                          entryWithoutTimestamp.remove('timestamp');
                          
                          data.add({
                            'id': entryId,
                            'deviceId': deviceId,
                            'timestamp': msTimestamp, // Already converted to milliseconds
                            'dateKey': dateKey,
                            'timeKey': timeKey,
                            ...entryWithoutTimestamp,
                          });
                        }
                      }
                    }
                  });
                }
              }
            });
          }
        } catch (dateError) {
          print('⚠️ Error fetching date $dateKey: $dateError');
          // Continue with other dates
        }
      }
      
      // Sort by timestamp (newest first) - ensure all timestamps are in milliseconds
      data.sort((a, b) => (b['timestamp'] as int).compareTo(a['timestamp'] as int));
      
      print('📊 RTDBSource: Returning ${data.length} timeseries entries for device $deviceId (range: $startDate to $endDate)');
      
      return data;
    } catch (e) {
      print('❌ Error in getTimeseriesData: $e');
      throw Exception('Failed to get timeseries data: $e');
    }
  }

  /// Get the latest timeseries entry for a device (most recent data point)
  /// This is useful for displaying "live" data when liveData is not available
  Future<Map<String, dynamic>?> getLatestTimeseriesEntry(String deviceId) async {
    try {
      // Get data from the last 1 hour to find the most recent entry
      final now = DateTime.now();
      final oneHourAgo = now.subtract(const Duration(hours: 1));
      
      final data = await getTimeseriesData(deviceId, oneHourAgo, now);
      
      if (data.isEmpty) {
        // Try last 24 hours if no recent data
        final yesterday = now.subtract(const Duration(hours: 24));
        final extendedData = await getTimeseriesData(deviceId, yesterday, now);
        if (extendedData.isNotEmpty) {
          return extendedData.first; // Most recent (already sorted)
        }
        return null;
      }
      
      // Data is already sorted by timestamp (newest first)
      return data.first;
    } catch (e) {
      print('❌ Error in getLatestTimeseriesEntry: $e');
      return null;
    }
  }

  // Device Registration Management
  Future<void> registerDevice({
    required String serial,
    required String deviceType,
    required String registeredName,
    required String description,
    required String location,
    required String registeredBy,
    required String userRole,
  }) async {
    try {
      print('🔧 Registering device $serial...');
      
      final deviceRef = _orgPath('devices').child(serial);
      
      // Get current device data to preserve profile and liveData
      final snapshot = await deviceRef.get();
      Map<String, dynamic> currentData = {};
      
      if (snapshot.exists) {
        currentData = Map<String, dynamic>.from(snapshot.value as Map<Object?, Object?>);
      }
      
      // Create registration data
      final registrationData = {
        'isRegistered': true,
        'registeredName': registeredName,
        'description': description,
        'location': location,
        'registeredBy': registeredBy,
        'registeredAt': DateTime.now().millisecondsSinceEpoch,
        'assignments': {
          'owner': [],
          'admin': [],
          'tech': [registeredBy]  // Registering user gets tech access by default
        }
      };
      
      // Merge registration data with existing device data
      currentData['registration'] = registrationData;
      
      // Update the device in Firebase
      await deviceRef.update(currentData);
      
      print('✅ Device $serial registered successfully');
      
      // Optional: Update device registry for tracking (global, not org-scoped)
      final registryRef = _database.child('deviceRegistry').child('registrations').child(serial);
      await registryRef.set({
        'serial': serial,
        'deviceType': deviceType,
        'registeredName': registeredName,
        'registeredBy': registeredBy,
        'registeredAt': DateTime.now().millisecondsSinceEpoch,
        'status': 'registered'
      });
      
    } catch (e) {
      print('❌ Error registering device $serial: $e');
      throw Exception('Failed to register device: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getUnregisteredDevices() async {
    try {
      final devicesRef = _orgPath('devices');
      final snapshot = await devicesRef.get();
      
      List<Map<String, dynamic>> unregisteredDevices = [];
      
      if (snapshot.exists) {
        final devicesData = Map<String, dynamic>.from(snapshot.value as Map<Object?, Object?>);
        
        for (final entry in devicesData.entries) {
          final serial = entry.key;
          final deviceData = entry.value as Map<Object?, Object?>;
          final registrationData = deviceData['registration'];
          
          final isRegistered = registrationData is Map && 
            (registrationData['isRegistered'] == true);
            
          if (!isRegistered && deviceData['profile'] != null) {
            // Device exists but not registered
            final profileData = deviceData['profile'] as Map<Object?, Object?>? ?? {};
            unregisteredDevices.add({
              'serial': serial,
              'type': profileData['type'],
              'model': profileData['model'],
              'built': profileData['built'],
              'hasLiveData': deviceData['liveData'] != null,
            });
          }
        }
      }
      
      print('📋 Found ${unregisteredDevices.length} unregistered devices');
      return unregisteredDevices;
      
    } catch (e) {
      print('❌ Error getting unregistered devices: $e');
      throw Exception('Failed to get unregistered devices: $e');
    }
  }

  /// Update a specific field of a device
  Future<void> updateDeviceField(String deviceId, String field, dynamic value) async {
    try {
      print('🔄 RTDBSource: Updating device $deviceId field $field to $value');
      
      final deviceRef = _orgPath('devices').child(deviceId);
      
      // Update the field in the profile section
      await deviceRef.child('profile').child(field).set(value);
      
      print('✅ RTDBSource: Device field updated successfully');
    } catch (e) {
      print('❌ RTDBSource: Failed to update device field: $e');
      throw Exception('Failed to update device field: $e');
    }
  }

  /// Update multiple fields of a device
  Future<void> updateDevice(String deviceId, Map<String, dynamic> updateData) async {
    try {
      print('🔄 RTDBSource: Updating device $deviceId with data: $updateData');
      
      final deviceRef = _orgPath('devices').child(deviceId);
      
      // Prepare profile update data
      final profileUpdateData = <String, dynamic>{};
      
      // Map update data to profile fields
      // Note: dataSource, configSource, timeseriesSource, alertsSource are auto-generated from orgId
      // and stored in config, not profile. isOnline is managed automatically by device heartbeats.
      final profileFields = {
        'name', 'model', 'location', 'description', 'type', 'status',
        'enableAlerts', 'enableTimeseries', 'enableLiveData',
        'dataIntervalSeconds', 'heartbeatIntervalMinutes', 'alertThresholdMinutes',
        'imageUrl'
      };
      
      for (final field in profileFields) {
        if (updateData.containsKey(field)) {
          profileUpdateData[field] = updateData[field];
        }
      }
      
      // Update profile data
      if (profileUpdateData.isNotEmpty) {
        await deviceRef.child('profile').update(profileUpdateData);
      }
      
      // Check if we need to create/update config section
      final configFields = {
        'dataIntervalSeconds', 'heartbeatIntervalMinutes', 'alertThresholdMinutes',
        't_max', 't_min', 'co2_max', 'co2_min', 'humidity_max', 'humidity_min',
        'doorAlertDelay', 'recoveryTimeout'
      };
      
      final configUpdateData = <String, dynamic>{};
      for (final field in configFields) {
        if (updateData.containsKey(field)) {
          configUpdateData[field] = updateData[field];
        }
      }
      
      // Update config section if there are config fields
      if (configUpdateData.isNotEmpty) {
        configUpdateData['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
        await deviceRef.child('config').update(configUpdateData);
        print('✅ RTDBSource: Device config updated successfully');
      }
      
      print('✅ RTDBSource: Device updated successfully');
    } catch (e) {
      print('❌ RTDBSource: Failed to update device: $e');
      throw Exception('Failed to update device: $e');
    }
  }

  /// Backup and soft-delete a device
  Future<void> deleteDevice(String deviceId, {bool deleteTimeseries = false}) async {
    try {
      print('🔄 RTDBSource: Soft-deleting device $deviceId');
      
      final deviceRef = _orgPath('devices').child(deviceId);
      final snapshot = await deviceRef.get();
      
      if (!snapshot.exists) {
        throw Exception('Device not found');
      }
      
      // Get the device data
      final deviceData = snapshot.value as Map;
      
      // Create backup with timestamp
      final backupData = {
        'deviceId': deviceId,
        'deviceData': deviceData,
        'deletedAt': DateTime.now().toIso8601String(),
        'deleteTimeseries': deleteTimeseries,
        'restored': false,
      };
      
      // Store backup (organization-scoped)
      await _orgPath('device_backup').child(deviceId).set(backupData);
      
      // Soft delete from devices (remove from main collection)
      await deviceRef.remove();
      
      // Optionally delete timeseries data
      if (deleteTimeseries) {
        await _orgPath('timeseries').child(deviceId).remove();
        print('⚠️ RTDBSource: Timeseries data deleted (cannot be restored)');
      }
      
      // CRITICAL: Delete the device's Firebase Authentication user
      // This prevents stale auth entries when device is re-added with different password
      try {
        final deviceAuthService = DeviceAuthService();
        await deviceAuthService.deleteDeviceAuthUser(deviceId);
        print('✅ RTDBSource: Device auth user deletion attempted');
      } catch (e) {
        // Log but don't fail device deletion if auth deletion fails
        print('⚠️ RTDBSource: Failed to delete device auth user (non-critical): $e');
        print('⚠️ RTDBSource: Please manually delete user with deviceId $deviceId from Firebase Console (email format: {deviceId}@{orgId}.com)');
      }
      
      print('✅ RTDBSource: Device soft-deleted successfully (backed up)');
    } catch (e) {
      print('❌ RTDBSource: Failed to delete device: $e');
      throw Exception('Failed to delete device: $e');
    }
  }
  
  /// Restore a deleted device from backup
  Future<void> restoreDevice(String deviceId) async {
    try {
      print('🔄 RTDBSource: Restoring device $deviceId');
      
      final backupRef = _orgPath('device_backup').child(deviceId);
      final snapshot = await backupRef.get();
      
      if (!snapshot.exists) {
        throw Exception('Backup not found');
      }
      
      final backupData = snapshot.value as Map;
      final deviceData = backupData['deviceData'] as Map;
      
      // Restore device to main devices collection
      await _orgPath('devices').child(deviceId).set(deviceData);
      
      // Mark backup as restored
      await backupRef.update({'restored': true});
      
      print('✅ RTDBSource: Device restored successfully');
    } catch (e) {
      print('❌ RTDBSource: Failed to restore device: $e');
      throw Exception('Failed to restore device: $e');
    }
  }
  
  /// Permanently delete a device backup
  Future<void> permanentlyDeleteDevice(String deviceId) async {
    try {
      print('🔄 RTDBSource: Permanently deleting device backup $deviceId');
      
      // Delete backup
      await _orgPath('device_backup').child(deviceId).remove();
      
      // Delete timeseries data if it exists
      await _orgPath('timeseries').child(deviceId).remove();
      
      print('✅ RTDBSource: Device permanently deleted');
    } catch (e) {
      print('❌ RTDBSource: Failed to permanently delete device: $e');
      throw Exception('Failed to permanently delete device: $e');
    }
  }
  
  /// Get list of deleted devices (backups)
  Stream<List<Map<String, dynamic>>> getDeletedDevicesStream() {
    return _orgPath('device_backup').onValue.map((event) {
      if (event.snapshot.exists) {
        final rawData = event.snapshot.value;
        if (rawData is Map) {
          return rawData.entries.map((entry) {
            final backupData = entry.value as Map<Object?, Object?>;
            return {
              'deviceId': entry.key,
              ...Map<String, dynamic>.from(backupData),
            };
          }).toList();
        }
      }
      return <Map<String, dynamic>>[];
    });
  }
  
  /// Create a new device in Firebase
  Future<void> createDevice(String deviceId, Map<String, dynamic> profileData, Map<String, dynamic> configData) async {
    try {
      print('🔄 RTDBSource: Creating device $deviceId');
      
      // CRITICAL: Ensure deviceEmail is present in profileData for Firebase security rules
      if (!profileData.containsKey('deviceEmail') || profileData['deviceEmail'] == null || (profileData['deviceEmail'] as String).isEmpty) {
        throw Exception('Device email (deviceEmail) is required in profileData but is missing or empty');
      }
      
      final deviceEmail = profileData['deviceEmail'] as String;
      print('📧 RTDBSource: Device email in profile: $deviceEmail');
      
      // Create device profile
      await _orgPath('devices').child(deviceId).child('profile').set({
        ...profileData,
        'createdAt': DateTime.now().toIso8601String(),
        'updatedAt': DateTime.now().toIso8601String(),
        'status': 'active',
        'isOnline': false,
      });
      
      // Verify deviceEmail was saved correctly
      final savedProfile = await _orgPath('devices').child(deviceId).child('profile').child('deviceEmail').get();
      if (savedProfile.exists && savedProfile.value == deviceEmail) {
        print('✅ RTDBSource: Device email verified in profile: ${savedProfile.value}');
      } else {
        print('⚠️ RTDBSource: Device email verification failed. Expected: $deviceEmail, Got: ${savedProfile.value}');
      }
      
      // Create device config
      await _orgPath('devices').child(deviceId).child('config').set({
        ...configData,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });
      
      // Initialize live data
      await _orgPath('devices').child(deviceId).child('liveData').set({
        'status': 'offline',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      
      print('✅ RTDBSource: Device created successfully');
    } catch (e) {
      print('❌ RTDBSource: Failed to create device: $e');
      throw Exception('Failed to create device: $e');
    }
  }

  // Device Setup Requests (Tech)
  
  /// Get all device setup requests
  Future<List<Map<String, dynamic>>> getDeviceSetupRequests() async {
    try {
      // device_setup is organization-scoped
      final snapshot = await _orgPath('device_setup').get();
      
      if (!snapshot.exists) {
        return [];
      }
      
      final data = Map<String, dynamic>.from(snapshot.value as Map);
      final requests = <Map<String, dynamic>>[];
      
      data.forEach((deviceId, requestData) {
        final request = Map<String, dynamic>.from(requestData as Map);
        request['deviceId'] = deviceId;
        request['id'] = deviceId;
        requests.add(request);
      });
      
      // Sort by creation date (newest first)
      requests.sort((a, b) {
        final aTime = a['createdAt'] ?? 0;
        final bTime = b['createdAt'] ?? 0;
        return bTime.compareTo(aTime);
      });
      
      return requests;
    } catch (e) {
      print('❌ Error getting device setup requests: $e');
      return [];
    }
  }

  /// Get stream of device setup requests
  Stream<List<Map<String, dynamic>>> getDeviceSetupRequestsStream() {
    return _orgPath('device_setup').onValue.map((event) {
      if (!event.snapshot.exists) {
        return <Map<String, dynamic>>[];
      }
      
      final data = Map<String, dynamic>.from(event.snapshot.value as Map);
      final requests = <Map<String, dynamic>>[];
      
      data.forEach((deviceId, requestData) {
        final request = Map<String, dynamic>.from(requestData as Map);
        request['deviceId'] = deviceId;
        request['id'] = deviceId;
        requests.add(request);
      });
      
      // Sort by creation date (newest first)
      requests.sort((a, b) {
        final aTime = a['createdAt'] ?? 0;
        final bTime = b['createdAt'] ?? 0;
        return bTime.compareTo(aTime);
      });
      
      return requests;
    });
  }

  /// Delete a device setup request (mark as complete)
  Future<void> deleteDeviceSetupRequest(String deviceId) async {
    try {
      await _orgPath('device_setup').child(deviceId).remove();
      print('✅ Device setup request deleted: $deviceId');
    } catch (e) {
      print('❌ Error deleting device setup request: $e');
      throw Exception('Failed to delete device setup request: $e');
    }
  }

  // ============================================
  // Device Snapshot Operations (ESP32-CAM)
  // ============================================

  /// Get all snapshots for a device
  /// 
  /// Returns snapshots sorted by timestamp (newest first)
  /// RTDB Path: /organizations/{orgId}/devices/{deviceId}/snapshots/{timestamp}
  Future<List<DeviceSnapshot>> getSnapshots(String deviceId, {int? limit}) async {
    try {
      final snapshotRef = _orgPath('devices').child(deviceId).child('snapshots');
      final snapshot = await snapshotRef.get();
      
      if (!snapshot.exists) {
        return [];
      }

      final data = snapshot.value;
      if (data is! Map) {
        return [];
      }

      final snapshots = <DeviceSnapshot>[];
      
      for (final entry in data.entries) {
        try {
          final timestamp = int.tryParse(entry.key.toString());
          if (timestamp == null) continue;

          final snapshotData = entry.value;
          if (snapshotData is! Map) continue;

          final deviceSnapshot = DeviceSnapshot.fromMap(
            Map<String, dynamic>.from(snapshotData as Map<Object?, Object?>),
          );
          snapshots.add(deviceSnapshot);
        } catch (e) {
          print('⚠️ Error parsing snapshot ${entry.key}: $e');
        }
      }

      // Sort by timestamp (newest first)
      snapshots.sort((a, b) => b.timestamp.compareTo(a.timestamp));

      // Apply limit if specified
      if (limit != null && limit > 0) {
        return snapshots.take(limit).toList();
      }

      return snapshots;
    } catch (e) {
      throw Exception('Failed to get snapshots: $e');
    }
  }

  /// Get the latest snapshot for a device
  /// 
  /// Uses convenience node: /organizations/{orgId}/devices/{deviceId}/latestSnapshot
  /// Falls back to querying snapshots if latestSnapshot doesn't exist
  Future<DeviceSnapshot?> getLatestSnapshot(String deviceId) async {
    try {
      // First, try the convenience node
      final latestRef = _orgPath('devices').child(deviceId).child('latestSnapshot');
      final latestSnapshot = await latestRef.get();
      
      if (latestSnapshot.exists) {
        final data = latestSnapshot.value;
        if (data is Map) {
          return DeviceSnapshot.fromMap(
            Map<String, dynamic>.from(data as Map<Object?, Object?>),
          );
        }
      }

      // Fallback: get most recent from snapshots collection
      final allSnapshots = await getSnapshots(deviceId, limit: 1);
      return allSnapshots.isNotEmpty ? allSnapshots.first : null;
    } catch (e) {
      print('⚠️ Error getting latest snapshot: $e');
      return null;
    }
  }

  /// Stream of all snapshots for a device (real-time updates)
  /// 
  /// Emits a new list whenever snapshots are added/updated/removed
  Stream<List<DeviceSnapshot>> getSnapshotsStream(String deviceId, {int? limit}) {
    final snapshotRef = _orgPath('devices').child(deviceId).child('snapshots');
    
    return snapshotRef.onValue.map((event) {
      if (!event.snapshot.exists) {
        return <DeviceSnapshot>[];
      }

      final data = event.snapshot.value;
      if (data is! Map) {
        return <DeviceSnapshot>[];
      }

      final snapshots = <DeviceSnapshot>[];
      
      for (final entry in data.entries) {
        try {
          final timestamp = int.tryParse(entry.key.toString());
          if (timestamp == null) continue;

          final snapshotData = entry.value;
          if (snapshotData is! Map) continue;

          final deviceSnapshot = DeviceSnapshot.fromMap(
            Map<String, dynamic>.from(snapshotData as Map<Object?, Object?>),
          );
          snapshots.add(deviceSnapshot);
        } catch (e) {
          print('⚠️ Error parsing snapshot ${entry.key}: $e');
        }
      }

      // Sort by timestamp (newest first)
      snapshots.sort((a, b) => b.timestamp.compareTo(a.timestamp));

      // Apply limit if specified
      if (limit != null && limit > 0) {
        return snapshots.take(limit).toList();
      }

      return snapshots;
    });
  }

  /// Stream of latest snapshot for a device (real-time updates)
  Stream<DeviceSnapshot?> getLatestSnapshotStream(String deviceId) {
    final latestRef = _orgPath('devices').child(deviceId).child('latestSnapshot');
    
    return latestRef.onValue.map((event) {
      if (!event.snapshot.exists) {
        return null;
      }

      final data = event.snapshot.value;
      if (data is! Map) {
        return null;
      }

      try {
        return DeviceSnapshot.fromMap(
          Map<String, dynamic>.from(data as Map<Object?, Object?>),
        );
      } catch (e) {
        print('⚠️ Error parsing latest snapshot: $e');
        return null;
      }
    });
  }

  /// Save a snapshot (called by ESP32 after Cloudinary upload)
  /// 
  /// Saves to both:
  /// 1. /organizations/{orgId}/devices/{deviceId}/snapshots/{timestamp}
  /// 2. /organizations/{orgId}/devices/{deviceId}/latestSnapshot (convenience node)
  /// 
  /// This method is typically called by the ESP32 device after successful Cloudinary upload.
  /// The ESP32 should extract from Cloudinary response:
  /// - secure_url → snapshot.url
  /// - public_id → snapshot.publicId
  /// - device timestamp → snapshot.timestamp
  Future<void> saveSnapshot(String deviceId, DeviceSnapshot snapshot) async {
    try {
      final deviceRef = _orgPath('devices').child(deviceId);
      final timestampStr = snapshot.timestamp.toString();

      // Save to snapshots collection
      await deviceRef
          .child('snapshots')
          .child(timestampStr)
          .set(snapshot.toMap());

      // Update latestSnapshot convenience node
      await deviceRef
          .child('latestSnapshot')
          .set(snapshot.toMap());

      print('✅ Snapshot saved: device=$deviceId, timestamp=$timestampStr');
    } catch (e) {
      print('❌ Error saving snapshot: $e');
      throw Exception('Failed to save snapshot: $e');
    }
  }

  /// Delete a specific snapshot by timestamp
  /// 
  /// Also updates latestSnapshot if the deleted snapshot was the latest one
  Future<void> deleteSnapshot(String deviceId, int timestamp) async {
    try {
      final timestampStr = timestamp.toString();
      final deviceRef = _orgPath('devices').child(deviceId);

      // Delete from snapshots collection
      await deviceRef
          .child('snapshots')
          .child(timestampStr)
          .remove();

      // Check if this was the latest snapshot
      final latest = await getLatestSnapshot(deviceId);
      if (latest != null && latest.timestamp == timestamp) {
        // Update latestSnapshot to the next most recent
        final allSnapshots = await getSnapshots(deviceId, limit: 1);
        if (allSnapshots.isNotEmpty) {
          await deviceRef
              .child('latestSnapshot')
              .set(allSnapshots.first.toMap());
        } else {
          // No snapshots left, remove latestSnapshot node
          await deviceRef.child('latestSnapshot').remove();
        }
      }

      print('✅ Snapshot deleted: device=$deviceId, timestamp=$timestampStr');
    } catch (e) {
      print('❌ Error deleting snapshot: $e');
      throw Exception('Failed to delete snapshot: $e');
    }
  }

  /// Delete all snapshots for a device
  Future<void> deleteAllSnapshots(String deviceId) async {
    try {
      final deviceRef = _orgPath('devices').child(deviceId);
      
      await deviceRef.child('snapshots').remove();
      await deviceRef.child('latestSnapshot').remove();

      print('✅ All snapshots deleted for device: $deviceId');
    } catch (e) {
      print('❌ Error deleting all snapshots: $e');
      throw Exception('Failed to delete all snapshots: $e');
    }
  }
}
