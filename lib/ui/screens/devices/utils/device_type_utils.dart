import 'package:flutter/material.dart';

class DeviceTypeUtils {
  static IconData getIcon(String deviceType) {
    const iconMap = {
      'incubator': Icons.science,
      'oven': Icons.science,
      'freezer': Icons.ac_unit,
      'centrifuge': Icons.sync,
      'microscope': Icons.microwave,
    };

    final lowerType = deviceType.toLowerCase();
    for (final entry in iconMap.entries) {
      if (lowerType.contains(entry.key)) {
        return entry.value;
      }
    }

    return Icons.devices;
  }

  static String getDeviceCategory(String deviceType) {
    final lowerType = deviceType.toLowerCase();
    if (lowerType.contains('incubator') || lowerType == 'oven') {
      return 'incubator';
    } else if (lowerType.contains('freezer')) {
      return 'freezer';
    }
    return 'generic';
  }
}

