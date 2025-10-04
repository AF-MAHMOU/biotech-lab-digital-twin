import 'package:firebase_database/firebase_database.dart';

import 'package:flutter/material.dart';

class DeviceModel {
  final String id;
  final String? name;
  final String? type;
  final String? model;
  final String? serialNo;
  final String? location;
  final DateTime? lastSeen;
  final String? firmwareVersion;
  final DeviceData? liveData;
  final DeviceConfig? config;
  final double? healthIndex;
  final int? remainingUsefulLife;

  DeviceModel({
    required this.id,
    this.name,
    this.type,
    this.model,
    this.serialNo,
    this.location,
    this.lastSeen,
    this.firmwareVersion,
    this.liveData,
    this.config,
    this.healthIndex,
    this.remainingUsefulLife,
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
        name: profileData['model'] ?? _getDefaultName(profileData['type']), // Use model from profile
        type: profileData['type'] ?? 'unknown',
        model: profileData['model'] ?? 'Unknown Model',
        serialNo: profileData['serialNo'] ?? 'N/A',
        location: profileData['location'] ?? 'Unknown Location',
        lastSeen: liveDataRaw?['timestamp'] != null 
            ? DateTime.fromMillisecondsSinceEpoch(liveDataRaw!['timestamp'] * 1000) // Convert to milliseconds
            : null,
        firmwareVersion: profileData['firmware']?['version'] ?? 'Unknown',
        liveData: liveDataRaw != null ? DeviceData.fromMap(liveDataRaw) : null,
        config: data['config'] != null ? DeviceConfig.fromMap(Map<String, dynamic>.from(data['config'] as Map<Object?, Object?>)) :null,
        healthIndex: data['healthIndex']?.toDouble(),
        remainingUsefulLife: data['remainingUsefulLife'],      );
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
    return type != null ? _getDefaultName(type)! : 'Unknown';
  }

  Map<String, dynamic> toMap() {
    return {
      'profile': {
        'name': name,
        'type': type,
        'model': model,
        'serialNo': serialNo,
        'location': location,
        'lastSeen': lastSeen?.millisecondsSinceEpoch,
        'firmwareVersion': firmwareVersion,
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
    DateTime? lastSeen,
    String? firmwareVersion,
    DeviceData? liveData,
    DeviceConfig? config,
    double? healthIndex,
    int? remainingUsefulLife,
  }) {
    return DeviceModel(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      model: model ?? this.model,
      serialNo: serialNo ?? this.serialNo,
      location: location ?? this.location,
      lastSeen: lastSeen ?? this.lastSeen,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      liveData: liveData ?? this.liveData,
      config: config ?? this.config,
      healthIndex: healthIndex ?? this.healthIndex,
      remainingUsefulLife: remainingUsefulLife ?? this.remainingUsefulLife,
    );
  }

  // Method to determine if device is online based on liveData status
  bool get isOnline {
    return liveData != null ? liveData!.status == 'online' : false;
  }

  // Method to get device status text
  String get statusText {
    if (isOnline) {
      return 'Online';
    } else if (lastSeen != null) {
      final now = DateTime.now();
      final timeDifference = now.difference(lastSeen!);
      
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
    if (isOnline) {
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
      
      // Convert vibRms safely
      final vibRmsConverted = (data['vibRms'] as num?)?.toDouble();
      
      final result = DeviceData(
        timestamp: DateTime.fromMillisecondsSinceEpoch(data['timestamp'] != null ? ((data['timestamp'] as num) * 1000).round() : DateTime.now().millisecondsSinceEpoch), // Convert to milliseconds - safer conversion
        temperatureC: temperatureValue ?? 0.0,
        humidity: (data['humidity'] as num?)?.toDouble(),
        co2: (data['co2Percent'] as num?)?.toDouble(), // NEW: Changed from 'co2' to 'co2Percent' - safer conversion
        o2: (data['o2Percent'] as num?)?.toDouble(),   // NEW: Changed from 'o2' to 'o2Percent' - safer conversion
        doorStatus: data['door'] == 1 ? 'closed' : 'open', // NEW: Convert binary to string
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
