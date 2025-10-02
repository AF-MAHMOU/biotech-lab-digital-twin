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
              final device = DeviceModel.fromMap(entry.key, Map<String, dynamic>.from(deviceData));
              print('RTDBSource: Successfully parsed device ${device.id}');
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
      final List<Map<String, dynamic>> data = [];
      
      // Get timeseries data from the push-based structure
      final snapshot = await _database.child('timeseries/$deviceId').get();
      
      if (snapshot.exists) {
        final timeseriesData = Map<String, dynamic>.from(snapshot.value as Map);
        
        timeseriesData.forEach((key, value) {
          if (value is Map) {
            final entry = Map<String, dynamic>.from(value);
            final timestamp = entry['timestamp'] as int?;
            
            if (timestamp != null) {
              final entryDate = DateTime.fromMillisecondsSinceEpoch(timestamp);
              
              // Check if entry is within the date range
              if (entryDate.isAfter(startDate.subtract(const Duration(minutes: 1))) && 
                  entryDate.isBefore(endDate.add(const Duration(minutes: 1)))) {
                data.add({
                  'id': key,
                  'deviceId': deviceId,
                  'timestamp': timestamp,
                  ...entry,
                });
              }
            }
          }
        });
      }
      
      // Sort by timestamp (newest first)
      data.sort((a, b) => (b['timestamp'] as int).compareTo(a['timestamp'] as int));
      
      return data;
    } catch (e) {
      throw Exception('Failed to get timeseries data: $e');
    }
  }
}
