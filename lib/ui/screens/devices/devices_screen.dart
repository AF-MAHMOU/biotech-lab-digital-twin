import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';
import '../../../data/models/device_model.dart';
import '../device_detail/device_detail_screen.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  DeviceModel? _incubatorDevice;
  DeviceModel? _freezerDevice;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Devices'),
        actions: [
          Consumer<AuthProvider>(
            builder: (context, authProvider, child) {
              final user = authProvider.user;
              if (user?.role == AppConstants.roleOwner || 
                  user?.role == AppConstants.roleAdmin || 
                  user?.role == AppConstants.roleTech) {
                return IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () {
                    // Refresh device data
                    setState(() {});
                  },
                  tooltip: 'Refresh Devices',
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
      body: Consumer<DeviceProvider>(
        builder: (context, deviceProvider, child) {
          // Update device references when data changes
          _updateDeviceReferences(deviceProvider.devices);
          
          return RefreshIndicator(
            onRefresh: () async {
              // Refresh device data
              setState(() {});
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Devices Header
                  Row(
                    children: [
                      Icon(Icons.devices, color: AppColors.primary),
                      const SizedBox(width: 8),
                      const Text(
                        'Devices',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.statusOk.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          '${(_incubatorDevice?.isOnline == true ? 1 : 0) + (_freezerDevice?.isOnline == true ? 1 : 0)} Online',
                          style: TextStyle(
                            color: AppColors.statusOk,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  
                  // Show loading/error status
                  if (deviceProvider.isLoading)
                    const Center(child: CircularProgressIndicator()),
                  if (deviceProvider.error != null)
                    Card(
                      color: Colors.red.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text('Error: ${deviceProvider.error}'),
                      ),
                    ),
                  
                  
                  // Device Cards
                  _buildIncubatorCard(),
                  const SizedBox(height: 16),
                  _buildFreezerCard(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _updateDeviceReferences(List<DeviceModel> devices) {
    _incubatorDevice = devices.firstWhere(
      (device) => device.type == 'incubator',
      orElse: () => DeviceModel(id: ''),
    );
    _freezerDevice = devices.firstWhere(
      (device) => device.type == 'freezer',
      orElse: () => DeviceModel(id: ''),
    );
  }


  Widget _buildIncubatorCard() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        // Debug: Print available devices
        print('Available devices: ${deviceProvider.devices.map((d) => d.id).toList()}');
        
        // DYNAMIC: Find incubator by type instead of hardcoded ID
        final device = deviceProvider.devices.firstWhere(
          (d) => d.type == 'incubator',
          orElse: () => DeviceModel(id: ''),
        );

        print('Incubator device found: ${device.id}');

        // Only show card if device exists and has data
        if (device.id.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('Incubator Device Not Found'),
                  Text('Available devices: ${deviceProvider.devices.length}'),
                  if (deviceProvider.devices.isNotEmpty)
                    Text('Device IDs: ${deviceProvider.devices.map((d) => d.id).join(', ')}'),
                ],
              ),
            ),
          );
        }

        final liveData = device.liveData;
        final data = {
          'name': device.displayName, // Use displayName: "Incubator - BINDER CB 170"
          'model': device.model ?? 'BINDER CB 170',
          'temperature': liveData?.temperatureC ?? 37.0,
          'humidity': liveData?.humidity ?? 95.0,
          'co2': liveData?.co2 ?? 5.0,
          'o2': liveData?.o2 ?? 20.9,
          'doorStatus': liveData?.doorStatus ?? 'closed',
          'status': liveData?.status ?? 'offline', // Get status from liveData
        };

        return _buildDeviceCard(
          'incubator',
          data,
          Icons.science,
          [
            _buildControlRow('Status', data['status']?.toString() ?? 'Unknown', 'status'),
            _buildControlRow('Temperature', '${(data['temperature'] as double? ?? 0.0).toStringAsFixed(1)}°C', 'temp'),
            _buildControlRow('Humidity', '${(data['humidity'] as double? ?? 0.0).toStringAsFixed(1)}%', 'humidity'),
            _buildControlRow('CO₂ Concentration', '${(data['co2'] as double? ?? 0.0).toStringAsFixed(1)}%', 'co2'),
            _buildControlRow('O₂ Concentration', '${(data['o2'] as double? ?? 0.0).toStringAsFixed(1)}%', 'o2'),
            _buildControlRow('Door Status', data['doorStatus']?.toString() ?? 'Unknown', 'door'),
          ],
          device,
        );
      },
    );
  }

  Widget _buildFreezerCard() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        // DYNAMIC: Find freezer by type instead of hardcoded ID
        final device = deviceProvider.devices.firstWhere(
          (d) => d.type == 'freezer',
          orElse: () => DeviceModel(id: ''),
        );

        print('Freezer device found: ${device.id}');

        // Only show card if device exists and has data
        if (device.id.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('Freezer Device Not Found'),
                  Text('Available devices: ${deviceProvider.devices.length}'),
                  if (deviceProvider.devices.isNotEmpty)
                    Text('Device IDs: ${deviceProvider.devices.map((d) => d.id).join(', ')}'),
                ],
              ),
            ),
          );
        }

        final liveData = device.liveData;
        final data = {
          'name': device.displayName, // Use displayName: "Freezer - BINDER UF V 500"
          'model': device.model ?? 'BINDER UF V 500',
          'temperature': liveData?.temperatureC ?? -80.0,
          'doorStatus': liveData?.doorStatus ?? 'closed',
          'status': liveData?.status ?? 'offline', // Get status from liveData
          'serviceStatus': liveData?.serviceStatus ?? 'OK',
          'vibration': liveData?.vibRms ?? 0.0, // Add vibration data
        };

        return _buildDeviceCard(
          'freezer',
          data,
          Icons.ac_unit,
          [
            _buildControlRow('Status', data['status']?.toString() ?? 'Unknown', 'status'),
            _buildControlRow('Temperature', '${(data['temperature'] as double? ?? 0.0).toStringAsFixed(1)}°C', 'temp'),
            _buildControlRow('Door Status', (data['doorStatus'] as String? ?? 'Unknown'), 'door'),
            _buildControlRow('Service Status', (data['serviceStatus'] as String? ?? 'Unknown'), 'service'),
            _buildControlRow('Vibration (RMS)', '${(data['vibration'] as double? ?? 0.0).toStringAsFixed(3)}g', 'vibration'),
          ],
          device,
        );
      },
    );
  }

  Widget _buildDeviceCard(String deviceType, Map<String, dynamic> data, IconData icon, List<Widget> controls, DeviceModel device) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Device Header
            Row(
              children: [
                Icon(icon, color: AppColors.primary, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data['name'] ?? 'Unknown Device',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        data['model'] ?? 'Unknown Model',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: device.statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    device.statusText,
                    style: TextStyle(
                      color: device.statusColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Device Controls or Offline Message
            Consumer<AuthProvider>(
              builder: (context, authProvider, child) {
                final user = authProvider.user;
                final isViewer = user?.role == AppConstants.roleViewer;
                
                if (device.isOnline) {
                  // Show live controls for online devices (only for non-viewers)
                  if (!isViewer) {
                    return Column(children: controls);
                  } else {
                    // Show read-only readings for viewers
                    return Column(
                      children: controls.map((control) => _buildReadOnlyControl(control)).toList(),
                    );
                  }
                } else {
                  // Show offline message for offline devices
                  return Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.error.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.error.withOpacity(0.3)),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.cloud_off_rounded,
                              color: AppColors.error,
                              size: 32,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Device Offline',
                              style: TextStyle(
                                color: AppColors.error,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Last readings shown below',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Show last known readings
                      ...controls.map((control) => _buildLastReadingControl(control)),
                    ],
                  );
                }
              },
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => DeviceDetailScreen(
                          device: device,
                        ),
                      ),
                    );
                    },
                    icon: const Icon(Icons.info_outline),
                    label: const Text('View Details'),
                  ),
                ),
                const SizedBox(width: 12),
                Consumer<AuthProvider>(
                  builder: (context, authProvider, child) {
                    final user = authProvider.user;
                    if (user?.role == AppConstants.roleOwner || 
                        user?.role == AppConstants.roleAdmin || 
                        user?.role == AppConstants.roleTech) {
                      return Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            _showDeviceSettingsDialog(deviceType);
                          },
                          icon: const Icon(Icons.settings),
                          label: const Text('Settings'),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContextualControlButton(String controlType, String label, String value, BuildContext context) {
    ButtonStyle? buttonStyle;
    String buttonText;
    IconData buttonIcon;
    
    switch (controlType) {
      case 'door':
        // Door control: Show opposite of current state
        final isOpen = value.toLowerCase().contains('open');
        buttonText = isOpen ? 'Close' : 'Open';
        buttonIcon = isOpen ? Icons.lock : Icons.lock_open;
        buttonStyle = ButtonStyle(
          backgroundColor: WidgetStateProperty.all(AppColors.border.withOpacity(0.3)),
          foregroundColor: WidgetStateProperty.all(AppColors.textSecondary),
          side: WidgetStateProperty.all(BorderSide(color: AppColors.border)),
        );
        break;
      
      case 'temp':
        buttonText = 'Adjust';
        buttonIcon = Icons.tune;
        buttonStyle = ButtonStyle(
          backgroundColor: WidgetStateProperty.all(AppColors.border.withOpacity(0.3)),
          foregroundColor: WidgetStateProperty.all(AppColors.textSecondary),
          side: WidgetStateProperty.all(BorderSide(color: AppColors.border)),
        );
        break;
        
      case 'co2':
      case 'o2':
        buttonText = 'Set Point';
        buttonIcon = Icons.radio_button_checked;
        buttonStyle = ButtonStyle(
          backgroundColor: WidgetStateProperty.all(AppColors.border.withOpacity(0.3)),
          foregroundColor: WidgetStateProperty.all(AppColors.textSecondary),
          side: WidgetStateProperty.all(BorderSide(color: AppColors.border)),
        );
        break;
        
      case 'humidity':
        buttonText = 'Adjust';
        buttonIcon = Icons.water_drop;
        buttonStyle = ButtonStyle(
          backgroundColor: WidgetStateProperty.all(AppColors.border.withOpacity(0.3)),
          foregroundColor: WidgetStateProperty.all(AppColors.textSecondary),
          side: WidgetStateProperty.all(BorderSide(color: AppColors.border)),
        );
        break;
        
      case 'service':
        buttonText = 'Reset';
        buttonIcon = Icons.refresh;
        buttonStyle = ButtonStyle(
          backgroundColor: WidgetStateProperty.all(AppColors.border.withOpacity(0.3)),
          foregroundColor: WidgetStateProperty.all(AppColors.textSecondary),
          side: WidgetStateProperty.all(BorderSide(color: AppColors.border)),
        );
        break;
        
      default:
        buttonText = 'Control';
        buttonIcon = Icons.settings;
        buttonStyle = ButtonStyle(
          backgroundColor: WidgetStateProperty.all(AppColors.border.withOpacity(0.3)),
          foregroundColor: WidgetStateProperty.all(AppColors.textSecondary),
          side: WidgetStateProperty.all(BorderSide(color: AppColors.border)),
        );
    }
    
    return ElevatedButton.icon(
      onPressed: () => _showFeatureNotImplemented(context, label),
      style: buttonStyle,
      icon: Icon(buttonIcon, size: 16),
      label: Text(buttonText, style: const TextStyle(fontSize: 12)),
    );
  }
  
  void _showFeatureNotImplemented(BuildContext context, String featureName) {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    
    // First, dismiss any existing snackbars to prevent stacking
    scaffoldMessenger.clearSnackBars();
    
    // Then show the new snackbar
    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Text('$featureName control feature not implemented yet'),
        backgroundColor: AppColors.info,
        duration: const Duration(seconds: 2), // Reduced duration for better UX
        behavior: SnackBarBehavior.floating, // Better visual separation
        margin: const EdgeInsets.all(16), // Add margin for floating style
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        // Removed action button for cleaner look since user can't dismiss anyway
      ),
    );
  }

  Widget _buildControlRow(String label, String value, String controlType) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          Consumer<AuthProvider>(
            builder: (context, authProvider, child) {
              final user = authProvider.user;
              if (user?.role == AppConstants.roleOwner || 
                  user?.role == AppConstants.roleAdmin || 
                  user?.role == AppConstants.roleTech) {
                return _buildContextualControlButton(controlType, label, value, context);
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLastReadingControl(Widget control) {
    // Extract the control row widget and modify it to show "Last read" instead of live controls
    if (control is Row) {
      final children = control.children;
      if (children.length >= 2) {
        // Get the label and value from the original control
        final labelWidget = children[0];
        final valueWidget = children[1];
        
        String label = '';
        String value = '';
        
        // Extract text from widgets
        if (labelWidget is Text) {
          label = labelWidget.data ?? '';
        }
        if (valueWidget is Text) {
          value = valueWidget.data ?? '';
        }
        
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Last read $label',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
      }
    }
    
    // Fallback: return original control wrapped in a container
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border.withOpacity(0.3)),
      ),
      child: control,
    );
  }

  Widget _buildReadOnlyControl(Widget control) {
    // Extract the control row widget and modify it to show read-only readings for viewers
    if (control is Row) {
      final children = control.children;
      if (children.length >= 2) {
        // Get the label and value from the original control
        final labelWidget = children[0];
        final valueWidget = children[1];
        
        String label = '';
        String value = '';
        
        // Extract text from widgets
        if (labelWidget is Text) {
          label = labelWidget.data ?? '';
        }
        if (valueWidget is Text) {
          value = valueWidget.data ?? '';
        }
        
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
      }
    }
    
    // Fallback: return original control wrapped in a container
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border.withOpacity(0.3)),
      ),
      child: control,
    );
  }

  void _showDeviceSettingsDialog(String deviceType) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${deviceType.toUpperCase()} Settings'),
        content: const Text('Device configuration options will be available here.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
