import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../data/models/device_model.dart';
import '../../../state/devices/device_provider.dart';
import '../../widgets/device_image_widget.dart';

class DeviceComparisonScreen extends StatefulWidget {
  const DeviceComparisonScreen({super.key});

  @override
  State<DeviceComparisonScreen> createState() => _DeviceComparisonScreenState();
}

class _DeviceComparisonScreenState extends State<DeviceComparisonScreen> {
  final List<String> _selectedDeviceIds = [];
  final Map<String, bool> _expandedMetrics = {};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.themeBackground,
      appBar: AppBar(
        title: const Text('Device Comparison'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          if (_selectedDeviceIds.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear_all),
              tooltip: 'Clear Selection',
              onPressed: () {
                setState(() {
                  _selectedDeviceIds.clear();
                  _expandedMetrics.clear();
                });
              },
            ),
        ],
      ),
      body: Consumer<DeviceProvider>(
        builder: (context, deviceProvider, child) {
          final devices = deviceProvider.devices;
          
          if (devices.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.devices_other, size: 64, color: context.themeTextSecondary),
                  const SizedBox(height: 16),
                  Text(
                    'No devices available',
                    style: TextStyle(
                      fontSize: 18,
                      color: context.themeTextSecondary,
                    ),
                  ),
                ],
              ),
            );
          }

          return Column(
            children: [
              // Device Selection Section
              Container(
                padding: const EdgeInsets.all(16),
                color: context.themeSurface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                      Text(
                        'Select Devices to Compare (${_selectedDeviceIds.length}/3)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: context.themeTextPrimary,
                        ),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: devices.map((device) {
                        final isSelected = _selectedDeviceIds.contains(device.id);
                        final canSelect = _selectedDeviceIds.length < 3 || isSelected;
                        
                        return FilterChip(
                          selected: isSelected,
                          label: Text(
                            device.name ?? device.model ?? 'Unknown',
                            overflow: TextOverflow.ellipsis,
                          ),
                          onSelected: canSelect
                              ? (selected) {
                                  setState(() {
                                    if (selected) {
                                      _selectedDeviceIds.add(device.id);
                                    } else {
                                      _selectedDeviceIds.remove(device.id);
                                    }
                                  });
                                }
                              : null,
                          selectedColor: AppColors.primary.withOpacity(0.2),
                          checkmarkColor: AppColors.primary,
                          labelStyle: TextStyle(
                            color: isSelected ? AppColors.primary : AppColors.textPrimary,
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                          ),
                        );
                      }).toList(),
                    ),
                    if (_selectedDeviceIds.length >= 3)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Maximum 3 devices can be compared at once',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.warning,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              
              // Comparison View
              Expanded(
                child: _selectedDeviceIds.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.compare_arrows, size: 64, color: context.themeTextSecondary),
                            const SizedBox(height: 16),
                            Text(
                              'Select devices to compare',
                              style: TextStyle(
                                fontSize: 18,
                                color: context.themeTextSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Choose up to 3 devices from the list above',
                              style: TextStyle(
                                fontSize: 14,
                                color: context.themeTextHint,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          // Device Cards Header
                          _buildComparisonHeader(),
                          const SizedBox(height: 16),
                          
                          // Basic Info Comparison
                          _buildComparisonSection(
                            'Basic Information',
                            Icons.info_outline,
                            _buildBasicInfoComparison(devices),
                          ),
                          const SizedBox(height: 16),
                          
                          // Status Comparison
                          _buildComparisonSection(
                            'Device Status',
                            Icons.speed,
                            _buildStatusComparison(devices),
                          ),
                          const SizedBox(height: 16),
                          
                          // Live Data Comparison
                          _buildComparisonSection(
                            'Live Sensor Data',
                            Icons.sensors,
                            _buildLiveDataComparison(devices),
                          ),
                          const SizedBox(height: 16),
                          
                          // Health Metrics Comparison
                          _buildComparisonSection(
                            'Health Metrics',
                            Icons.favorite,
                            _buildHealthMetricsComparison(devices),
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildComparisonHeader() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        final selectedDevices = _selectedDeviceIds
            .map((id) => deviceProvider.getDeviceById(id))
            .where((d) => d != null)
            .cast<DeviceModel>()
            .toList();

        return Row(
          children: selectedDevices.map((device) {
            return Expanded(
              child: Card(
                elevation: 2,
                color: context.themeCardBackground,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      DeviceCardImage(
                        imageUrl: device.imageUrl,
                        deviceType: device.type ?? 'other',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        device.name ?? device.model ?? 'Unknown',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (device.location != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          device.location!,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.themeTextSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildComparisonSection(String title, IconData icon, Widget content) {
    return Card(
      elevation: 2,
      color: context.themeCardBackground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: context.themeTextPrimary,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          content,
        ],
      ),
    );
  }

  Widget _buildBasicInfoComparison(List<DeviceModel> allDevices) {
    final selectedDevices = _selectedDeviceIds
        .map((id) => allDevices.firstWhere((d) => d.id == id))
        .toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Table(
        columnWidths: {
          0: const FlexColumnWidth(1.5),
          for (int i = 1; i <= selectedDevices.length; i++)
            i: const FlexColumnWidth(1),
        },
        children: [
          _buildTableRow('Type', selectedDevices.map((d) => d.type ?? 'N/A').toList()),
          _buildTableRow('Model', selectedDevices.map((d) => d.model ?? 'N/A').toList()),
          _buildTableRow('Serial No', selectedDevices.map((d) => d.serialNo ?? 'N/A').toList()),
          _buildTableRow('Location', selectedDevices.map((d) => d.location ?? 'N/A').toList()),
          _buildTableRow('Firmware', selectedDevices.map((d) => d.firmwareVersion ?? 'N/A').toList()),
        ],
      ),
    );
  }

  Widget _buildStatusComparison(List<DeviceModel> allDevices) {
    final selectedDevices = _selectedDeviceIds
        .map((id) => allDevices.firstWhere((d) => d.id == id))
        .toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Table(
        columnWidths: {
          0: const FlexColumnWidth(1.5),
          for (int i = 1; i <= selectedDevices.length; i++)
            i: const FlexColumnWidth(1),
        },
        children: [
          _buildTableRow(
            'Status',
            selectedDevices.map((d) {
              final status = d.status ?? 'unknown';
              return status.toUpperCase();
            }).toList(),
            valueColors: selectedDevices.map((d) {
              final status = d.status ?? 'unknown';
              if (status == 'online') return AppColors.success;
              if (status == 'offline') return AppColors.error;
              return AppColors.textSecondary;
            }).toList(),
          ),
          _buildTableRow(
            'Last Seen',
            selectedDevices.map((d) {
              if (d.lastSeen == null) return 'Never';
              final now = DateTime.now();
              final diff = now.difference(d.lastSeen!);
              if (diff.inMinutes < 1) return 'Just now';
              if (diff.inHours < 1) return '${diff.inMinutes}m ago';
              if (diff.inDays < 1) return '${diff.inHours}h ago';
              return '${diff.inDays}d ago';
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveDataComparison(List<DeviceModel> allDevices) {
    final selectedDevices = _selectedDeviceIds
        .map((id) => allDevices.firstWhere((d) => d.id == id))
        .toList();

    final allMetrics = <String>{};
    for (final device in selectedDevices) {
      if (device.liveData != null) {
        final data = device.liveData!;
        allMetrics.add('Temperature'); // Always present
        if (data.humidity != null) allMetrics.add('Humidity');
        if (data.co2 != null) allMetrics.add('CO₂');
        if (data.o2 != null) allMetrics.add('O₂');
        if (data.vibRms != null) allMetrics.add('Vibration');
        if (data.doorStatus != null) allMetrics.add('Door');
      }
    }

    if (allMetrics.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'No live data available for selected devices',
          style: TextStyle(color: context.themeTextSecondary),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Table(
        columnWidths: {
          0: const FlexColumnWidth(1.5),
          for (int i = 1; i <= selectedDevices.length; i++)
            i: const FlexColumnWidth(1),
        },
        children: allMetrics.map((metric) {
          return _buildTableRow(
            metric,
            selectedDevices.map((d) {
              final data = d.liveData;
              if (data == null) return 'N/A';
              
              switch (metric) {
                case 'Temperature':
                  return data.temperatureC != null
                      ? '${data.temperatureC!.toStringAsFixed(1)}°C'
                      : 'N/A';
                case 'Humidity':
                  return data.humidity != null
                      ? '${data.humidity!.toStringAsFixed(1)}%'
                      : 'N/A';
                case 'CO₂':
                  return data.co2 != null
                      ? '${data.co2!.toStringAsFixed(2)}%'
                      : 'N/A';
                case 'O₂':
                  return data.o2 != null
                      ? '${data.o2!.toStringAsFixed(2)}%'
                      : 'N/A';
                case 'Vibration':
                  return data.vibRms != null
                      ? '${data.vibRms!.toStringAsFixed(2)}'
                      : 'N/A';
                case 'Door':
                  return data.doorStatus ?? 'N/A';
                default:
                  return 'N/A';
              }
            }).toList(),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildHealthMetricsComparison(List<DeviceModel> allDevices) {
    final selectedDevices = _selectedDeviceIds
        .map((id) => allDevices.firstWhere((d) => d.id == id))
        .toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Table(
        columnWidths: {
          0: const FlexColumnWidth(1.5),
          for (int i = 1; i <= selectedDevices.length; i++)
            i: const FlexColumnWidth(1),
        },
        children: [
          _buildTableRow(
            'Health Index',
            selectedDevices.map((d) {
              if (d.healthIndex == null) return 'N/A';
              final hi = d.healthIndex!;
              return '${(hi * 100).toStringAsFixed(1)}%';
            }).toList(),
            valueColors: selectedDevices.map((d) {
              if (d.healthIndex == null) return AppColors.textSecondary;
              final hi = d.healthIndex!;
              if (hi >= 0.8) return AppColors.healthGood;
              if (hi >= 0.5) return AppColors.healthFair;
              return AppColors.healthPoor;
            }).toList(),
          ),
          _buildTableRow(
            'RUL (Days)',
            selectedDevices.map((d) {
              if (d.remainingUsefulLife == null) return 'N/A';
              return '${d.remainingUsefulLife} days';
            }).toList(),
          ),
        ],
      ),
    );
  }

  TableRow _buildTableRow(String label, List<String> values, {List<Color>? valueColors}) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: context.themeTextPrimary,
            ),
          ),
        ),
        ...values.asMap().entries.map((entry) {
          final index = entry.key;
          final value = entry.value;
          final color = valueColors != null && index < valueColors.length
              ? valueColors[index]
              : AppColors.textPrimary;
          
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          );
        }).toList(),
      ],
    );
  }
}

