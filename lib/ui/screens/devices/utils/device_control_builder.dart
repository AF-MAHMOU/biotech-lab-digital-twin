import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../data/models/device_model.dart';
import 'device_type_utils.dart';

class DeviceControlBuilder {
  static List<Widget> buildControls(DeviceModel device) {
    final deviceType = device.type?.toLowerCase() ?? 'unknown';
    final liveData = device.liveData;
    final category = DeviceTypeUtils.getDeviceCategory(deviceType);

    final controls = <Widget>[
      _buildControlRow('Status', liveData?.status ?? 'offline'),
    ];

    switch (category) {
      case 'incubator':
        controls.addAll(_buildIncubatorControls(liveData));
        break;
      case 'freezer':
        controls.addAll(_buildFreezerControls(liveData));
        break;
      default:
        controls.addAll(_buildGenericControls(liveData));
    }

    return controls;
  }

  static List<Widget> _buildIncubatorControls(DeviceData? liveData) {
    final controls = <Widget>[
      _buildControlRow(
        'Temperature',
        '${(liveData?.temperatureC ?? 0.0).toStringAsFixed(1)}°C',
      ),
    ];

    if (liveData?.humidity != null) {
      controls.add(_buildControlRow(
        'Humidity',
        '${liveData!.humidity!.toStringAsFixed(1)}%',
      ));
    }

    if (liveData?.co2 != null) {
      controls.add(_buildControlRow(
        'CO₂ Concentration',
        '${liveData!.co2!.toStringAsFixed(1)}%',
      ));
    }

    if (liveData?.o2 != null) {
      controls.add(_buildControlRow(
        'O₂ Concentration',
        '${liveData!.o2!.toStringAsFixed(1)}%',
      ));
    }

    controls.add(_buildControlRow(
      'Door Status',
      liveData?.doorStatus ?? 'Unknown',
    ));

    return controls;
  }

  static List<Widget> _buildFreezerControls(DeviceData? liveData) {
    final controls = <Widget>[
      _buildControlRow(
        'Temperature',
        '${(liveData?.temperatureC ?? 0.0).toStringAsFixed(1)}°C',
      ),
      _buildControlRow(
        'Door Status',
        liveData?.doorStatus ?? 'Unknown',
      ),
    ];

    if (liveData?.serviceStatus != null && liveData!.serviceStatus!.isNotEmpty) {
      controls.add(_buildControlRow(
        'Service Status',
        liveData.serviceStatus!,
      ));
    }

    if (liveData?.vibRms != null) {
      controls.add(_buildControlRow(
        'Vibration (RMS)',
        '${liveData!.vibRms!.toStringAsFixed(3)}g',
      ));
    }

    return controls;
  }

  static List<Widget> _buildGenericControls(DeviceData? liveData) {
    final controls = <Widget>[];

    if (liveData?.temperatureC != null) {
      controls.add(_buildControlRow(
        'Temperature',
        '${liveData!.temperatureC!.toStringAsFixed(1)}°C',
      ));
    }

    if (liveData?.doorStatus != null) {
      controls.add(_buildControlRow(
        'Door Status',
        liveData!.doorStatus!,
      ));
    }

    return controls;
  }

  static Widget _buildControlRow(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // Build control item for GridView (without Expanded)
  static Widget _buildControlItem(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 3),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // Build controls for GridView (without Expanded widgets)
  static List<Widget> buildControlsForGrid(DeviceModel device) {
    final deviceType = device.type?.toLowerCase() ?? 'unknown';
    final liveData = device.liveData;
    final category = DeviceTypeUtils.getDeviceCategory(deviceType);

    final controls = <Widget>[
      _buildControlItem('Status', liveData?.status ?? 'offline'),
    ];

    switch (category) {
      case 'incubator':
        controls.add(_buildControlItem(
          'Temperature',
          '${(liveData?.temperatureC ?? 0.0).toStringAsFixed(1)}°C',
        ));
        if (liveData?.humidity != null) {
          controls.add(_buildControlItem(
            'Humidity',
            '${liveData!.humidity!.toStringAsFixed(1)}%',
          ));
        }
        if (liveData?.co2 != null) {
          controls.add(_buildControlItem(
            'CO₂ Concentration',
            '${liveData!.co2!.toStringAsFixed(1)}%',
          ));
        }
        if (liveData?.o2 != null) {
          controls.add(_buildControlItem(
            'O₂ Concentration',
            '${liveData!.o2!.toStringAsFixed(1)}%',
          ));
        }
        controls.add(_buildControlItem(
          'Door Status',
          liveData?.doorStatus ?? 'Unknown',
        ));
        break;
      case 'freezer':
        controls.add(_buildControlItem(
          'Temperature',
          '${(liveData?.temperatureC ?? 0.0).toStringAsFixed(1)}°C',
        ));
        controls.add(_buildControlItem(
          'Door Status',
          liveData?.doorStatus ?? 'Unknown',
        ));
        if (liveData?.serviceStatus != null && liveData!.serviceStatus!.isNotEmpty) {
          controls.add(_buildControlItem(
            'Service Status',
            liveData.serviceStatus!,
          ));
        }
        if (liveData?.vibRms != null) {
          controls.add(_buildControlItem(
            'Vibration (RMS)',
            '${liveData!.vibRms!.toStringAsFixed(3)}g',
          ));
        }
        break;
      default:
        if (liveData?.temperatureC != null) {
          controls.add(_buildControlItem(
            'Temperature',
            '${liveData!.temperatureC!.toStringAsFixed(1)}°C',
          ));
        }
        if (liveData?.doorStatus != null) {
          controls.add(_buildControlItem(
            'Door Status',
            liveData!.doorStatus!,
          ));
        }
    }

    return controls;
  }
}

