import 'package:firebase_database/firebase_database.dart';
import '../models/device_model.dart';
import '../models/alert_model.dart';

class RTDBSource {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  // Device operations
  Stream<List<DeviceModel>> getDevicesStream() {
    return _database.child('devices').onValue.map((event) {
      print('RTDBSource: Device stream event received');
      if (event.snapshot.exists) {
        final rawData = event.snapshot.value;
        print('RTDBSource: Raw data type: ${rawData.runtimeType}');
        if (rawData is Map) {
          final data = Map<String, dynamic>.from(rawData);
          print('RTDBSource: Found ${data.length} devices in Firebase');
          print('RTDBSource: Device keys: ${data.keys.toList()}');
          
          final devices = data.entries.map((entry) {
            try {
              print('RTDBSource: Parsing device ${entry.key}');
              print('RTDBSource: Raw device data: ${entry.value}');
              // Fix type casting issue with Firebase data
              final deviceData = entry.value as Map<Object?, Object?>;
              print('RTDBSource: Casted device data: $deviceData');
              print('RTDBSource: Device data keys: ${deviceData.keys.toList()}');
              
              final device = DeviceModel.fromMap(entry.key, Map<String, dynamic>.from(deviceData));
              print('RTDBSource: Successfully parsed device ${device.id}');
              print('RTDBSource: Device model: ${device.model}');
              print('RTDBSource: Device type: ${device.type}');
              print('RTDBSource: Device liveData exists: ${device.liveData != null}');
              return device;
            } catch (e, stackTrace) {
              print('RTDBSource: Error parsing device ${entry.key}: $e');
              print('RTDBSource: Stack trace: $stackTrace');
              print('RTDBSource: Device data that caused error: ${entry.value}');
              return null;
            }
          }).where((device) => device != null).cast<DeviceModel>().toList();
          
          print('RTDBSource: Successfully parsed ${devices.length} devices');
          return devices;
        }
      } else {
        print('RTDBSource: No devices found in Firebase');
      }
      return <DeviceModel>[];
    });
  }

  Future<List<DeviceModel>> getDevices() async {
    try {
      final snapshot = await _database.child('devices').get();
      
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

  Future<DeviceModel?> getDeviceById(String deviceId) async {
    try {
      final snapshot = await _database.child('devices/$deviceId').get();
      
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
      await _database.child('configs/$deviceId').update(config);
    } catch (e) {
      throw Exception('Failed to update device config: $e');
    }
  }

  Future<void> updateDeviceLiveData(String deviceId, Map<String, dynamic> liveData) async {
    try {
      await _database.child('devices/$deviceId/liveData').set(liveData);
    } catch (e) {
      throw Exception('Failed to update device live data: $e');
    }
  }

  // Alert operations
  Stream<List<AlertModel>> getAlertsStream() {
    return _database.child('alerts').onValue.map((event) {
      print('RTDBSource: Alerts stream event received');
      if (event.snapshot.exists) {
        final rawData = event.snapshot.value;
        if (rawData is Map) {
          final data = Map<String, dynamic>.from(rawData);
          print('RTDBSource: Found ${data.length} alerts in Firebase');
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
          print('RTDBSource: Parsed ${alerts.length} alerts');
          return alerts;
        }
      }
      print('RTDBSource: No alerts found in Firebase');
      return <AlertModel>[];
    });
  }

  Future<List<AlertModel>> getAlerts() async {
    try {
      final snapshot = await _database.child('alerts').get();
      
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
      final snapshot = await _database.child('alerts').get();
      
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
      await _database.child('alerts/$alertId').update({
        'status': 'acknowledged',
        'acknowledgedBy': userId,
        'acknowledgedAt': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      throw Exception('Failed to acknowledge alert: $e');
    }
  }

  Future<void> resolveAlert(String alertId, String userId) async {
    try {
      await _database.child('alerts/$alertId').update({
        'status': 'resolved',
        'resolvedBy': userId,
        'resolvedAt': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      throw Exception('Failed to resolve alert: $e');
    }
  }

  Future<void> createAlert(Map<String, dynamic> alertData) async {
    try {
      final alertRef = _database.child('alerts').push();
      await alertRef.set(alertData);
    } catch (e) {
      throw Exception('Failed to create alert: $e');
    }
  }

  // Maintenance operations
  Future<void> createMaintenanceLog(Map<String, dynamic> logData) async {
    try {
      final maintenanceRef = _database.child('maintenance').push();
      await maintenanceRef.set(logData);
    } catch (e) {
      throw Exception('Failed to create maintenance log: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getMaintenanceLogs() async {
    try {
      final snapshot = await _database.child('maintenance').get();
      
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
      final snapshot = await _database.child('maintenance').get();
      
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
      final dateKey = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final minuteKey = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      
      await _database.child('timeseries/$deviceId/$dateKey/$minuteKey').set(data);
    } catch (e) {
      throw Exception('Failed to add timeseries data: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getTimeseriesData(String deviceId, DateTime startDate, DateTime endDate) async {
    try {
      print('📊 Fetching timeseries data for $deviceId from $startDate to $endDate');
      final List<Map<String, dynamic>> data = [];
      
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
      
      print('📅 Date keys to fetch: $dateKeys');
      
      // Fetch data for each date
      for (final dateKey in dateKeys) {
        try {
          final snapshot = await _database.child('timeseries/$deviceId/$dateKey').get();
          
          if (snapshot.exists) {
            final dayData = Map<String, dynamic>.from(snapshot.value as Map);
            
            dayData.forEach((timeKey, timeEntries) {
              if (timeEntries is Map) {
                final timeData = Map<String, dynamic>.from(timeEntries);
                
                // timeData contains multiple entries (from push())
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
                      
                      // Debug first few entries to verify conversion
                      if (data.isEmpty) {
                        print('🔍 Raw timestamp: $timestamp, Is seconds: $isInSeconds, msTimestamp: $msTimestamp');
                        print('🔍 Converted date: ${DateTime.fromMillisecondsSinceEpoch(msTimestamp)}');
                      }
                      
                      final entryDate = DateTime.fromMillisecondsSinceEpoch(msTimestamp);
                      
                      // Check if entry is within the date range
                      if (entryDate.isAfter(startDate.subtract(const Duration(minutes: 1))) && 
                          entryDate.isBefore(endDate.add(const Duration(minutes: 1)))) {
                        data.add({
                          'id': entryId,
                          'deviceId': deviceId,
                          'timestamp': msTimestamp, // Already converted to milliseconds
                          'dateKey': dateKey,
                          'timeKey': timeKey,
                          ...entry,
                          'timestamp': msTimestamp, // Override the original timestamp with converted version
                        });
                      }
                    }
                  }
                });
              }
            });
          }
        } catch (dateError) {
          print('⚠️ Error fetching date $dateKey: $dateError');
          // Continue with other dates
        }
      }
      
      print('📈 Collected ${data.length} timeseries entries');
      
      // Sort by timestamp (newest first) - ensure all timestamps are in milliseconds
      data.sort((a, b) => (b['timestamp'] as int).compareTo(a['timestamp'] as int));
      
      // Debug: Show first few converted timestamps
      if (data.isNotEmpty) {
        print('📊 Data sorting complete. First entry converted timestamp: ${data.first['timestamp']} = ${DateTime.fromMillisecondsSinceEpoch(data.first['timestamp'])}');
        print('📊 Data sorting complete. Last entry converted timestamp: ${data.last['timestamp']} = ${DateTime.fromMillisecondsSinceEpoch(data.last['timestamp'])}');
      }
      
      return data;
    } catch (e) {
      print('❌ Error in getTimeseriesData: $e');
      throw Exception('Failed to get timeseries data: $e');;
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
      
      final deviceRef = _database.child('devices').child(serial);
      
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
      
      // Optional: Update device registry for tracking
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
      final devicesRef = _database.child('devices');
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
}
