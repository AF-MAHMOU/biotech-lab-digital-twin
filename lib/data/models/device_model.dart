import 'package:flutter/material.dart';

// Helper function to parse timestamp (handles both seconds and milliseconds)
DateTime _parseTimestamp(dynamic timestampValue) {
  try {
    if (timestampValue == null) {
      return DateTime.now();
    }
    
    final timestamp = (timestampValue as num).toInt();
    
    // Handle invalid/negative timestamps
    if (timestamp < 0) {
      print('⚠️ Warning: Negative timestamp detected: $timestamp. Using current time instead.');
      return DateTime.now();
    }
    
    // Check if timestamp is in seconds (< year 2001 in milliseconds) or milliseconds
    // Timestamps before year 2001 (946684800000 ms) are likely in seconds
    final bool isInSeconds = timestamp < 946684800000; // Jan 1, 2001 in milliseconds
    
    if (isInSeconds) {
      // Convert seconds to milliseconds
      return DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    } else {
      // Already in milliseconds
      return DateTime.fromMillisecondsSinceEpoch(timestamp);
    }
  } catch (e) {
    print('⚠️ Error parsing timestamp: $timestampValue, error: $e. Using current time.');
    return DateTime.now();
  }
}

class DeviceModel {
  final String id;
  final String? name;
  final String? type;
  final String? model;
  final String? serialNo;
  final String? location;
  final String? description;
  final String? status;
  final DateTime? lastSeen;
  final String? firmwareVersion;
  final DeviceData? liveData;
  final DeviceConfig? config;
  final double? healthIndex;
  final int? remainingUsefulLife;
  
  // Configuration fields
  final bool? isOnline;
  final bool? enableAlerts;
  final bool? enableTimeseries;
  final bool? enableLiveData;
  final int? dataIntervalSeconds;
  final int? heartbeatIntervalMinutes;
  final int? alertThresholdMinutes;
  
  // Data source paths
  final String? dataSource;
  final String? timeseriesSource;
  final String? alertsSource;
  final String? configSource;
  
  // Device image
  final String? imageUrl;

  DeviceModel({
    required this.id,
    this.name,
    this.type,
    this.model,
    this.serialNo,
    this.location,
    this.description,
    this.status,
    this.lastSeen,
    this.firmwareVersion,
    this.liveData,
    this.config,
    this.healthIndex,
    this.remainingUsefulLife,
    this.isOnline,
    this.enableAlerts,
    this.enableTimeseries,
    this.enableLiveData,
    this.dataIntervalSeconds,
    this.heartbeatIntervalMinutes,
    this.alertThresholdMinutes,
    this.dataSource,
    this.timeseriesSource,
    this.alertsSource,
    this.configSource,
    this.imageUrl,
  });

  factory DeviceModel.fromMap(String id, Map<String, dynamic> data) {
    try {
      print('DeviceModel.fromMap: Parsing device $id with data: $data');
      
      // NEW STRUCTURE: /devices/{serial}/profile + /devices/{serial}/liveData
      // Extract profile data (static device info) - Fix Firebase type casting
      final profileDataRaw = data['profile'] as Map<Object?, Object?>?;
      final profileData = profileDataRaw != null ? Map<String, dynamic>.from(profileDataRaw) : <String, dynamic>{};
      
      final liveDataRawRaw = data['liveData'] as Map<Object?, Object?>?;
      final liveDataRaw = liveDataRawRaw != null ? Map<String, dynamic>.from(liveDataRawRaw) : null;
      
      final result = DeviceModel(
        id: id,
        name: profileData['name'] ?? profileData['model'] ?? _getDefaultName(profileData['type']),
        type: profileData['type'] ?? 'unknown',
        model: profileData['model'] ?? 'Unknown Model',
        serialNo: profileData['serialNo'] ?? 'N/A',
        location: profileData['location'] ?? 'Unknown Location',
        description: profileData['description'],
        status: profileData['status'] ?? 'active',
        lastSeen: liveDataRaw?['timestamp'] != null 
            ? _parseTimestamp(liveDataRaw!['timestamp'])
            : null,
        firmwareVersion: profileData['firmware']?['version'] ?? 'Unknown',
        liveData: liveDataRaw != null ? DeviceData.fromMap(liveDataRaw) : null,
        config: data['config'] != null ? DeviceConfig.fromMap(Map<String, dynamic>.from(data['config'] as Map<Object?, Object?>)) :null,
        healthIndex: data['healthIndex']?.toDouble(),
        remainingUsefulLife: data['remainingUsefulLife'],
        // Configuration fields
        isOnline: profileData['isOnline'] ?? true,
        enableAlerts: profileData['enableAlerts'] ?? true,
        enableTimeseries: profileData['enableTimeseries'] ?? true,
        enableLiveData: profileData['enableLiveData'] ?? true,
        dataIntervalSeconds: profileData['dataIntervalSeconds'] ?? 30,
        heartbeatIntervalMinutes: profileData['heartbeatIntervalMinutes'] ?? 5,
        alertThresholdMinutes: profileData['alertThresholdMinutes'] ?? 60,
        // Data source paths
        dataSource: profileData['dataSource'] ?? '/devices/$id/liveData',
        timeseriesSource: profileData['timeseriesSource'] ?? '/timeseries/$id',
        alertsSource: profileData['alertsSource'] ?? '/alerts',
        configSource: profileData['configSource'] ?? '/devices/$id/config',
        // Device image
        imageUrl: profileData['imageUrl'],
      );
      print('DeviceModel.fromMap: Successfully parsed device $id');
      return result;
    } catch (e, stackTrace) {
      print('DeviceModel.fromMap: Error parsing device $id: $e');
      print('DeviceModel.fromMap: Stack trace: $stackTrace');
      print('DeviceModel.fromMap: Data that caused error: $data');
      rethrow;
    }
  }

  static String _getDefaultName(String? type) {
    switch (type) {
      case 'incubator':
        return 'Incubator';
      case 'freezer':
        return 'Freezer';
      default:
        return 'Unknown Device';
    }
  }

  /// Get display name combining type and model
  String get displayName {
    final typeName = type != null ? _getDefaultName(type) : '';
    final modelName = model ?? 'Unknown Model';
    return '$typeName - $modelName';
  }

  /// Get simple type name for cards
  String get typeName {
    return type != null ? _getDefaultName(type) : 'Unknown';
  }

  Map<String, dynamic> toMap() {
    return {
      'profile': {
        'name': name,
        'type': type,
        'model': model,
        'serialNo': serialNo,
        'location': location,
        'description': description,
        'status': status,
        'lastSeen': lastSeen?.millisecondsSinceEpoch,
        'firmwareVersion': firmwareVersion,
        'isOnline': isOnline,
        'enableAlerts': enableAlerts,
        'enableTimeseries': enableTimeseries,
        'enableLiveData': enableLiveData,
        'dataIntervalSeconds': dataIntervalSeconds,
        'heartbeatIntervalMinutes': heartbeatIntervalMinutes,
        'alertThresholdMinutes': alertThresholdMinutes,
        'dataSource': dataSource,
        'timeseriesSource': timeseriesSource,
        'alertsSource': alertsSource,
        'configSource': configSource,
        'imageUrl': imageUrl,
      },
      'liveData': liveData?.toMap(),
      'config': config?.toMap(),
      'healthIndex': healthIndex,
      'remainingUsefulLife': remainingUsefulLife,
    };
  }

  DeviceModel copyWith({
    String? id,
    String? name,
    String? type,
    String? model,
    String? serialNo,
    String? location,
    String? description,
    String? status,
    DateTime? lastSeen,
    String? firmwareVersion,
    DeviceData? liveData,
    DeviceConfig? config,
    double? healthIndex,
    int? remainingUsefulLife,
    bool? isOnline,
    bool? enableAlerts,
    bool? enableTimeseries,
    bool? enableLiveData,
    int? dataIntervalSeconds,
    int? heartbeatIntervalMinutes,
    int? alertThresholdMinutes,
    String? dataSource,
    String? timeseriesSource,
    String? alertsSource,
    String? configSource,
    String? imageUrl,
  }) {
    return DeviceModel(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      model: model ?? this.model,
      serialNo: serialNo ?? this.serialNo,
      location: location ?? this.location,
      description: description ?? this.description,
      status: status ?? this.status,
      lastSeen: lastSeen ?? this.lastSeen,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      liveData: liveData ?? this.liveData,
      config: config ?? this.config,
      healthIndex: healthIndex ?? this.healthIndex,
      remainingUsefulLife: remainingUsefulLife ?? this.remainingUsefulLife,
      isOnline: isOnline ?? this.isOnline,
      enableAlerts: enableAlerts ?? this.enableAlerts,
      enableTimeseries: enableTimeseries ?? this.enableTimeseries,
      enableLiveData: enableLiveData ?? this.enableLiveData,
      dataIntervalSeconds: dataIntervalSeconds ?? this.dataIntervalSeconds,
      heartbeatIntervalMinutes: heartbeatIntervalMinutes ?? this.heartbeatIntervalMinutes,
      alertThresholdMinutes: alertThresholdMinutes ?? this.alertThresholdMinutes,
      dataSource: dataSource ?? this.dataSource,
      timeseriesSource: timeseriesSource ?? this.timeseriesSource,
      alertsSource: alertsSource ?? this.alertsSource,
      configSource: configSource ?? this.configSource,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }

  // Method to determine if device is online based on liveData status
  bool get isDeviceOnline {
    return liveData != null ? liveData!.status == 'online' : false;
  }

  // Method to check if device is online but not sending telemetry
  bool get isOnlineButNotSendingData {
    if (!isDeviceOnline) return false; // Only check if device shows as online
    
    if (liveData == null || lastSeen == null) return true; // No data = not sending
    
    final now = DateTime.now();
    final timeSinceLastData = now.difference(lastSeen!);
    
    // Get expected data interval (default to 30 seconds if not configured)
    final expectedIntervalSeconds = dataIntervalSeconds ?? 30;
    
    // Consider it "not sending" if no data received for more than 3x the expected interval
    // This accounts for network delays but catches actual telemetry failures
    final thresholdSeconds = expectedIntervalSeconds * 3;
    
    return timeSinceLastData.inSeconds > thresholdSeconds;
  }

  // Method to get device status text
  String get statusText {
    if (isDeviceOnline) {
      return 'Online';
    } else if (lastSeen != null) {
      final now = DateTime.now();
      final timeDifference = now.difference(lastSeen!);
      
      // Handle negative time differences (invalid timestamp)
      if (timeDifference.isNegative) {
        return 'Offline';
      }
      
      if (timeDifference.inMinutes < 60) {
        return 'Offline (${timeDifference.inMinutes}m ago)';
      } else if (timeDifference.inHours < 24) {
        return 'Offline (${timeDifference.inHours}h ago)';
      } else {
        return 'Offline (${timeDifference.inDays}d ago)';
      }
    } else {
      return 'Offline (Never connected)';
    }
  }

  // Method to get status color
  Color get statusColor {
    if (isDeviceOnline) {
      return const Color(0xFF4CAF50); // Green for online
    } else {
      return const Color(0xFFF44336); // Red for offline
    }
  }
}

class DeviceData {
  final DateTime timestamp;
  final double temperatureC;
  final double? humidity;
  final double? co2;
  final double? o2;
  final String? doorStatus;
  final String? serviceStatus;
  final String status;
  final double? vibRms;

  DeviceData({
    required this.timestamp,
    required this.temperatureC,
    this.humidity,
    this.co2,
    this.o2,
    this.doorStatus,
    this.serviceStatus,
    required this.status,
    this.vibRms,
  });

  factory DeviceData.fromMap(Map<String, dynamic> data) {
    try {
      print('DeviceData.fromMap: Parsing data: $data');
      
      // NEW STRUCTURE: Handle both freezer and incubator data formats
      double? temperatureValue;
      
      // Check if temperatureC is nested (freezer: {"air": -78.5, "mass": -74.2})
      if (data['temperatureC'] is Map) {
        final tempDataRaw = data['temperatureC'] as Map<Object?, Object?>?;
        final tempData = tempDataRaw != null ? Map<String, dynamic>.from(tempDataRaw) : <String, dynamic>{};
        temperatureValue = (tempData['air'] as num?)?.toDouble(); // Use air temperature as primary - safer conversion
      } else {
        // Flat temperature (incubator: 37.1)
        temperatureValue = (data['temperatureC'] as num?)?.toDouble(); // safer conversion
      }
      
      // Parse doorStatus: Support both string format ("open"/"closed") and legacy integer format (1=closed, 0=open)
      String? parsedDoorStatus;
      if (data['doorStatus'] != null) {
        // New format: string ("open" or "closed")
        final doorStr = data['doorStatus'].toString().toLowerCase();
        parsedDoorStatus = (doorStr == 'open' || doorStr == 'closed') ? doorStr : null;
      } else if (data['door'] != null) {
        // Legacy format: integer (1 = closed, 0 = open)
        parsedDoorStatus = (data['door'] == 1 || data['door'] == '1') ? 'closed' : 'open';
      }

      final result = DeviceData(
        timestamp: data['timestamp'] != null 
            ? _parseTimestamp(data['timestamp'])
            : DateTime.now(),
        temperatureC: temperatureValue ?? 0.0,
        humidity: (data['humidity'] as num?)?.toDouble(),
        co2: (data['co2Percent'] as num?)?.toDouble(), // NEW: Changed from 'co2' to 'co2Percent' - safer conversion
        o2: (data['o2Percent'] as num?)?.toDouble(),   // NEW: Changed from 'o2' to 'o2Percent' - safer conversion
        doorStatus: parsedDoorStatus, // Support both string and legacy integer formats
        serviceStatus: data['serviceStatus']?.toString(),
        status: data['status'] ?? 'unknown', // Extract status from liveData
        vibRms: (data['vibRms'] as num?)?.toDouble(), // Extract vibration data - safer conversion
      );
      print('DeviceData.fromMap: Successfully parsed DeviceData');
      return result;
    } catch (e, stackTrace) {
      print('DeviceData.fromMap: Error parsing data: $e');
      print('DeviceData.fromMap: Stack trace: $stackTrace');
      print('DeviceData.fromMap: Data that caused error: $data');
      rethrow;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'timestamp': timestamp.millisecondsSinceEpoch,
      'temperatureC': temperatureC,
      'humidity': humidity,
      'co2': co2,
      'o2': o2,
      'doorStatus': doorStatus,
      'serviceStatus': serviceStatus,
    };
  }
}

class DeviceConfig {
  final double tMin;
  final double tMax;
  final double? hMin;
  final double? hMax;
  final double? co2Min;
  final double? co2Max;
  final double? o2Min;
  final double? o2Max;
  final int recoveryTimeout;

  DeviceConfig({
    required this.tMin,
    required this.tMax,
    this.hMin,
    this.hMax,
    this.co2Min,
    this.co2Max,
    this.o2Min,
    this.o2Max,
    required this.recoveryTimeout,
  });

  factory DeviceConfig.fromMap(Map<String, dynamic> data) {
    return DeviceConfig(
      tMin: (data['t_min'] ?? 0).toDouble(),
      tMax: (data['t_max'] ?? 0).toDouble(),
      hMin: data['h_min']?.toDouble(),
      hMax: data['h_max']?.toDouble(),
      co2Min: data['co2_min']?.toDouble(),
      co2Max: data['co2_max']?.toDouble(),
      o2Min: data['o2_min']?.toDouble(),
      o2Max: data['o2_max']?.toDouble(),
      recoveryTimeout: data['recoveryTimeout'] ?? 300,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      't_min': tMin,
      't_max': tMax,
      'h_min': hMin,
      'h_max': hMax,
      'co2_min': co2Min,
      'co2_max': co2Max,
      'o2_min': o2Min,
      'o2_max': o2Max,
      'recoveryTimeout': recoveryTimeout,
    };
  }
}
