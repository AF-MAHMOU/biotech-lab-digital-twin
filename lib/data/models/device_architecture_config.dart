import 'package:flutter/material.dart';

/// Configuration model for device architecture maps
class DeviceArchitectureConfig {
  final String deviceType;
  final String deviceName;
  final List<ArchitectureZone> zones;
  final List<ArchitectureComponent> components;
  final Map<String, String> labels;
  final ColorScheme colorScheme;

  const DeviceArchitectureConfig({
    required this.deviceType,
    required this.deviceName,
    required this.zones,
    required this.components,
    required this.labels,
    required this.colorScheme,
  });

  factory DeviceArchitectureConfig.freezer() {
    return DeviceArchitectureConfig(
      deviceType: 'freezer',
      deviceName: 'ULT FREEZER',
      zones: [
        ArchitectureZone(
          id: 'evaporator',
          name: 'EVAPORATOR ZONE',
          position: const Position(left: 60, top: 30, width: 180, height: 60),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(6),
          ),
          relatedIssues: ['temperature', 'thermal', 'cooling'],
        ),
        ArchitectureZone(
          id: 'storage',
          name: 'STORAGE CHAMBER',
          position: const Position(left: 60, top: 90, width: 180, height: 100),
          relatedIssues: ['temperature', 'storage', 'access'],
        ),
        ArchitectureZone(
          id: 'circulation',
          name: 'AIR CIRCULATION ZONE',
          position: const Position(left: 60, top: 190, width: 180, height: 60),
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(6),
          ),
          relatedIssues: ['circulation', 'airflow', 'ventilation'],
        ),
      ],
      components: [
        // Main Cabinet (Grouped)
        ArchitectureComponent(
          id: 'main_cabinet',
          name: 'Main Cabinet',
          type: ComponentType.mechanical,
          position: const Position(left: 60, top: 30, width: 180, height: 240),
          icon: Icons.inventory_2,
          relatedIssues: ['cabinet', 'structure', 'insulation'],
        ),
        // Door System (Grouped)
        ArchitectureComponent(
          id: 'door_system',
          name: 'Door System',
          type: ComponentType.door,
          position: const Position(left: 60, top: 30, width: 180, height: 240),
          icon: Icons.door_front_door,
          interactive: true,
          relatedIssues: ['door', 'access', 'seal'],
        ),
        // Storage Chamber (Grouped)
        ArchitectureComponent(
          id: 'storage_chamber',
          name: 'Storage Chamber',
          type: ComponentType.mechanical,
          position: const Position(left: 80, top: 90, width: 140, height: 100),
          icon: Icons.storage,
          relatedIssues: ['storage', 'chamber', 'capacity'],
        ),
        // Temperature Sensor
        ArchitectureComponent(
          id: 'temp_sensor',
          name: 'Temperature Sensor',
          type: ComponentType.sensor,
          position: const Position(left: 80, top: 50, width: 30, height: 30),
          icon: Icons.thermostat,
          animated: true,
          relatedIssues: ['temperature', 'sensor'],
        ),
        // Compressor System (Grouped) - Moved inside main cabinet
        ArchitectureComponent(
          id: 'compressor_system',
          name: 'Compressor System',
          type: ComponentType.mechanical,
          position: const Position(left: 70, top: 90, width: 20, height: 50),
          icon: Icons.ac_unit,
          relatedIssues: ['compressor', 'mechanical', 'cooling'],
        ),
        // Power System (Grouped) - Moved inside main cabinet
        ArchitectureComponent(
          id: 'power_system',
          name: 'Power System',
          type: ComponentType.electrical,
          position: const Position(left: 100, top: 90, width: 20, height: 50),
          icon: Icons.power,
          relatedIssues: ['power', 'electrical'],
        ),
        // Control System (Grouped) - Moved inside main cabinet
        ArchitectureComponent(
          id: 'control_system',
          name: 'Control System',
          type: ComponentType.electrical,
          position: const Position(left: 130, top: 90, width: 60, height: 30),
          icon: Icons.settings,
          relatedIssues: ['control', 'electrical'],
        ),
      ],
      labels: {
        'main_cabinet': 'Main Cabinet',
        'refrigeration_lines': 'Refrigeration Lines',
      },
      colorScheme: const ColorScheme(
        primary: Color(0xFF2196F3),
        onPrimary: Color(0xFFFFFFFF),
        secondary: Color(0xFF4CAF50),
        onSecondary: Color(0xFFFFFFFF),
        error: Color(0xFFF44336),
        onError: Color(0xFFFFFFFF),
        surface: Color(0xFFF5F5F5),
        onSurface: Color(0xFF212121),
        brightness: Brightness.light,
      ),
    );
  }

  factory DeviceArchitectureConfig.incubator() {
    return DeviceArchitectureConfig(
      deviceType: 'incubator',
      deviceName: 'CO₂ INCUBATOR',
      zones: [
        ArchitectureZone(
          id: 'sensor_array',
          name: 'SENSOR ARRAY',
          position: const Position(left: 60, top: 30, width: 180, height: 50),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(6),
          ),
          relatedIssues: ['sensor', 'monitoring'],
        ),
        ArchitectureZone(
          id: 'culture_chamber',
          name: 'CULTURE CHAMBER',
          position: const Position(left: 60, top: 80, width: 180, height: 100),
          relatedIssues: ['culture', 'environment', 'temperature'],
        ),
        ArchitectureZone(
          id: 'gas_control',
          name: 'GAS CONTROL & CIRCULATION',
          position: const Position(left: 60, top: 180, width: 180, height: 70),
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(6),
          ),
          relatedIssues: ['gas', 'co2', 'circulation'],
        ),
      ],
      components: [
        // Main Cabinet (Grouped)
        ArchitectureComponent(
          id: 'main_cabinet',
          name: 'Main Cabinet',
          type: ComponentType.mechanical,
          position: const Position(left: 60, top: 30, width: 180, height: 250),
          icon: Icons.inventory_2,
          relatedIssues: ['cabinet', 'structure', 'insulation'],
        ),
        // Door System (Grouped)
        ArchitectureComponent(
          id: 'door_system',
          name: 'Door System',
          type: ComponentType.door,
          position: const Position(left: 60, top: 30, width: 180, height: 250),
          icon: Icons.door_front_door,
          interactive: true,
          relatedIssues: ['door', 'access', 'seal'],
        ),
        // Culture Chamber (Grouped)
        ArchitectureComponent(
          id: 'culture_chamber',
          name: 'Culture Chamber',
          type: ComponentType.mechanical,
          position: const Position(left: 80, top: 80, width: 140, height: 100),
          icon: Icons.science,
          relatedIssues: ['culture', 'environment', 'chamber'],
        ),
        // Temperature Sensor
        ArchitectureComponent(
          id: 'temp_sensor',
          name: 'Temperature Sensor',
          type: ComponentType.sensor,
          position: const Position(left: 80, top: 45, width: 25, height: 25),
          icon: Icons.thermostat,
          animated: true,
          relatedIssues: ['temperature', 'sensor'],
        ),
        // Humidity Sensor
        ArchitectureComponent(
          id: 'humidity_sensor',
          name: 'Humidity Sensor',
          type: ComponentType.sensor,
          position: const Position(left: 120, top: 45, width: 25, height: 25),
          icon: Icons.water_drop,
          animated: true,
          relatedIssues: ['humidity', 'sensor'],
        ),
        // CO2 Sensor
        ArchitectureComponent(
          id: 'co2_sensor',
          name: 'CO₂ Sensor',
          type: ComponentType.sensor,
          position: const Position(left: 160, top: 45, width: 25, height: 25),
          icon: Icons.cloud,
          animated: true,
          relatedIssues: ['co2', 'sensor'],
        ),
        // Heating System (Grouped) - Moved inside cabinet
        ArchitectureComponent(
          id: 'heating_system',
          name: 'Heating System',
          type: ComponentType.mechanical,
          position: const Position(left: 70, top: 90, width: 20, height: 50),
          icon: Icons.local_fire_department,
          relatedIssues: ['heating', 'temperature'],
        ),
        // Gas Control System (Grouped) - Moved inside cabinet
        ArchitectureComponent(
          id: 'gas_control_system',
          name: 'Gas Control System',
          type: ComponentType.mechanical,
          position: const Position(left: 100, top: 90, width: 20, height: 50),
          icon: Icons.air,
          relatedIssues: ['gas', 'co2', 'control'],
        ),
        // Power System (Grouped) - Moved inside cabinet
        ArchitectureComponent(
          id: 'power_system',
          name: 'Power System',
          type: ComponentType.electrical,
          position: const Position(left: 130, top: 90, width: 20, height: 50),
          icon: Icons.power,
          relatedIssues: ['power', 'electrical'],
        ),
        // Control System (Grouped) - Moved inside cabinet
        ArchitectureComponent(
          id: 'control_system',
          name: 'Control System',
          type: ComponentType.electrical,
          position: const Position(left: 160, top: 90, width: 60, height: 30),
          icon: Icons.settings,
          relatedIssues: ['control', 'electrical'],
        ),
      ],
      labels: {
        'main_cabinet': 'Main Cabinet',
        'gas_lines': 'Gas Control Lines',
      },
      colorScheme: const ColorScheme(
        primary: Color(0xFF2196F3),
        onPrimary: Color(0xFFFFFFFF),
        secondary: Color(0xFF4CAF50),
        onSecondary: Color(0xFFFFFFFF),
        error: Color(0xFFF44336),
        onError: Color(0xFFFFFFFF),
        surface: Color(0xFFF5F5F5),
        onSurface: Color(0xFF212121),
        brightness: Brightness.light,
      ),
    );
  }

  factory DeviceArchitectureConfig.fromDeviceType(String deviceType) {
    switch (deviceType.toLowerCase()) {
      case 'freezer':
        return DeviceArchitectureConfig.freezer();
      case 'incubator':
        return DeviceArchitectureConfig.incubator();
      default:
        // Return a generic configuration for unknown device types
        return DeviceArchitectureConfig(
          deviceType: deviceType,
          deviceName: deviceType.toUpperCase(),
          zones: [],
          components: [],
          labels: {},
          colorScheme: const ColorScheme(
            primary: Color(0xFF2196F3),
            onPrimary: Color(0xFFFFFFFF),
            secondary: Color(0xFF4CAF50),
            onSecondary: Color(0xFFFFFFFF),
            error: Color(0xFFF44336),
            onError: Color(0xFFFFFFFF),
            surface: Color(0xFFF5F5F5),
            onSurface: Color(0xFF212121),
            brightness: Brightness.light,
          ),
        );
    }
  }
}

/// Represents a zone/area within the device architecture
class ArchitectureZone {
  final String id;
  final String name;
  final Position position;
  final BorderRadius? borderRadius;
  final List<String> relatedIssues;
  final Color? customColor;

  const ArchitectureZone({
    required this.id,
    required this.name,
    required this.position,
    this.borderRadius,
    required this.relatedIssues,
    this.customColor,
  });
}

/// Represents a component within the device architecture
class ArchitectureComponent {
  final String id;
  final String name;
  final ComponentType type;
  final Position position;
  final IconData icon;
  final bool interactive;
  final bool animated;
  final List<String> relatedIssues;
  final Color? customColor;
  final Map<String, dynamic>? metadata;

  const ArchitectureComponent({
    required this.id,
    required this.name,
    required this.type,
    required this.position,
    required this.icon,
    this.interactive = false,
    this.animated = false,
    required this.relatedIssues,
    this.customColor,
    this.metadata,
  });
}

/// Position and size information for architecture elements
class Position {
  final double left;
  final double top;
  final double width;
  final double height;

  const Position({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });
}

/// Types of components in the architecture
enum ComponentType {
  sensor,
  mechanical,
  electrical,
  door,
  display,
  control,
  safety,
}

/// Device state information for interactive elements
class DeviceState {
  final Map<String, dynamic> sensorData;
  final Map<String, bool> componentStates;
  final Map<String, String> componentStatuses;
  final DateTime lastUpdate;
  final bool isOnline;

  const DeviceState({
    required this.sensorData,
    required this.componentStates,
    required this.componentStatuses,
    required this.lastUpdate,
    required this.isOnline,
  });

  static double? _safeParseDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value);
    if (value is Map) {
      // If it's a Map, try to extract a numeric value
      print('⚠️ DeviceState: Received Map instead of number: $value');
      return null;
    }
    print('⚠️ DeviceState: Unknown type for numeric conversion: ${value.runtimeType}');
    return null;
  }

  factory DeviceState.fromDeviceData(Map<String, dynamic> deviceData) {
    final liveData = deviceData['liveData'] as Map<String, dynamic>? ?? {};
    final sensorData = <String, dynamic>{};
    final componentStates = <String, bool>{};
    final componentStatuses = <String, String>{};

    // Extract sensor data with proper type conversion
    sensorData['temperature'] = _safeParseDouble(liveData['temperatureC']) ?? 0.0;
    sensorData['humidity'] = _safeParseDouble(liveData['humidity']) ?? 0.0;
    sensorData['co2'] = _safeParseDouble(liveData['co2Percent']) ?? 0.0;
    sensorData['o2'] = _safeParseDouble(liveData['o2Percent']) ?? 0.0;

    // Extract component states
    // Support both doorStatus (string: "open"/"closed") and legacy door (integer: 1=closed, 0=open)
    if (liveData['doorStatus'] != null) {
      // New format: string ("open" or "closed")
      final doorStr = liveData['doorStatus'].toString().toLowerCase();
      componentStates['door'] = doorStr == 'open';
    } else if (liveData['door'] != null) {
      // Legacy format: integer (1 = closed, 0 = open)
      componentStates['door'] = (liveData['door'] ?? 0) != 1;
    } else {
      // Default to closed if no door data
      componentStates['door'] = false;
    }
    componentStates['power'] = liveData['status'] == 'online';
    componentStates['heating'] = sensorData['temperature'] != null;
    componentStates['cooling'] = sensorData['temperature'] != null;

    // Extract component statuses with safe parsing
    componentStatuses['door'] = componentStates['door']! ? 'Open' : 'Closed';
    componentStatuses['power'] = componentStates['power']! ? 'Online' : 'Offline';
    componentStatuses['temperature'] = '${_safeParseDouble(sensorData['temperature'])?.toStringAsFixed(1) ?? 'N/A'}°C';
    componentStatuses['humidity'] = '${_safeParseDouble(sensorData['humidity'])?.toStringAsFixed(1) ?? 'N/A'}%';
    componentStatuses['co2'] = '${_safeParseDouble(sensorData['co2'])?.toStringAsFixed(1) ?? 'N/A'}%';

    return DeviceState(
      sensorData: sensorData,
      componentStates: componentStates,
      componentStatuses: componentStatuses,
      lastUpdate: DateTime.fromMillisecondsSinceEpoch(
        liveData['timestamp'] ?? DateTime.now().millisecondsSinceEpoch,
      ),
      isOnline: liveData['status'] == 'online',
    );
  }
}
