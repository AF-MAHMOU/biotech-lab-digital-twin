import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import '../../../core/constants/app_colors.dart';
import '../../../data/models/device_model.dart';
import '../../../state/devices/device_provider.dart';
import '../../../services/cloudinary_image_service.dart';
import '../../../ui/widgets/device_image_widget.dart';

class DeviceConfigurationScreen extends StatefulWidget {
  final DeviceModel device;

  const DeviceConfigurationScreen({super.key, required this.device});

  @override
  State<DeviceConfigurationScreen> createState() => _DeviceConfigurationScreenState();
}

class _DeviceConfigurationScreenState extends State<DeviceConfigurationScreen> {
  final _formKey = GlobalKey<FormState>();
  final ImageService _imageService = ImageService();
  
  // Form controllers
  late TextEditingController _nameController;
  late TextEditingController _modelController;
  late TextEditingController _locationController;
  late TextEditingController _descriptionController;
  late TextEditingController _dataSourceController;
  late TextEditingController _timeseriesSourceController;
  late TextEditingController _alertsSourceController;
  late TextEditingController _configSourceController;
  
  // Configuration values
  String _selectedType = 'freezer';
  String _selectedStatus = 'active';
  bool _isOnline = true;
  bool _enableAlerts = true;
  bool _enableTimeseries = true;
  bool _enableLiveData = true;
  int _dataIntervalSeconds = 30;
  int _heartbeatIntervalMinutes = 5;
  int _alertThresholdMinutes = 60;
  
  // Device image
  String? _imageUrl;
  File? _selectedImage;
  bool _isUploadingImage = false;
  
  // Loading states
  bool _isLoading = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _initializeControllers();
    _loadDeviceData();
    
    // Check if device has config and create default if missing (after build)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _ensureDeviceConfigExists();
      }
    });
  }

  void _initializeControllers() {
    _nameController = TextEditingController();
    _modelController = TextEditingController();
    _locationController = TextEditingController();
    _descriptionController = TextEditingController();
    _dataSourceController = TextEditingController();
    _timeseriesSourceController = TextEditingController();
    _alertsSourceController = TextEditingController();
    _configSourceController = TextEditingController();
  }

  void _loadDeviceData() {
    _nameController.text = widget.device.name ?? '';
    _modelController.text = widget.device.model ?? '';
    _locationController.text = widget.device.location ?? '';
    _descriptionController.text = widget.device.description ?? '';
    
    // Set data source paths
    _dataSourceController.text = widget.device.dataSource ?? '/devices/${widget.device.id}/liveData';
    _timeseriesSourceController.text = widget.device.timeseriesSource ?? '/timeseries/${widget.device.id}';
    _alertsSourceController.text = widget.device.alertsSource ?? '/alerts';
    _configSourceController.text = widget.device.configSource ?? '/devices/${widget.device.id}/config';
    
    // Set configuration values
    _selectedType = widget.device.type ?? 'freezer';
    _selectedStatus = widget.device.status ?? 'active';
    _isOnline = widget.device.isOnline ?? true;
    _enableAlerts = widget.device.enableAlerts ?? true;
    _enableTimeseries = widget.device.enableTimeseries ?? true;
    _enableLiveData = widget.device.enableLiveData ?? true;
    // Clamp values to valid ranges to prevent slider assertion errors
    final originalDataInterval = widget.device.dataIntervalSeconds ?? 30;
    final originalHeartbeat = widget.device.heartbeatIntervalMinutes ?? 5;
    final originalAlert = widget.device.alertThresholdMinutes ?? 60;
    
    _dataIntervalSeconds = originalDataInterval.clamp(10, 300);
    _heartbeatIntervalMinutes = originalHeartbeat.clamp(1, 60);
    _alertThresholdMinutes = originalAlert.clamp(5, 180);
    
    // If values were clamped, update them in Firebase to prevent future errors
    if (originalDataInterval != _dataIntervalSeconds || 
        originalHeartbeat != _heartbeatIntervalMinutes || 
        originalAlert != _alertThresholdMinutes) {
      print('⚠️ DeviceConfig: Invalid values detected and clamped. Original: data=${originalDataInterval}s, heartbeat=${originalHeartbeat}m, alert=${originalAlert}m');
      print('   Corrected to: data=${_dataIntervalSeconds}s, heartbeat=${_heartbeatIntervalMinutes}m, alert=${_alertThresholdMinutes}m');
      // Update in background without blocking UI
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _saveCorrectedValues();
        }
      });
    }
    
    _imageUrl = widget.device.imageUrl;
    
    // Check if device has config and create default if missing
    _ensureDeviceConfigExists();
  }

  /// Ensure device has a config section, create default if missing
  Future<void> _ensureDeviceConfigExists() async {
    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      
      // Check if device already has config values
      if (widget.device.dataIntervalSeconds != null && 
          widget.device.heartbeatIntervalMinutes != null && 
          widget.device.alertThresholdMinutes != null) {
        print('✅ DeviceConfig: Device ${widget.device.id} already has config');
        return;
      }
      
      print('🔧 DeviceConfig: Creating default config for device ${widget.device.id}');
      
      // Create default config based on device type
      final defaultConfig = _getDefaultConfigForDeviceType(widget.device.type ?? 'freezer');
      
      // Update device with default config
      await deviceProvider.updateDevice(widget.device.id!, defaultConfig);
      
      print('✅ DeviceConfig: Default config created for device ${widget.device.id}');
      
    } catch (e) {
      print('❌ DeviceConfig: Error creating default config: $e');
    }
  }

  /// Save corrected values to Firebase if they were invalid
  Future<void> _saveCorrectedValues() async {
    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      await deviceProvider.updateDevice(widget.device.id!, {
        'dataIntervalSeconds': _dataIntervalSeconds,
        'heartbeatIntervalMinutes': _heartbeatIntervalMinutes,
        'alertThresholdMinutes': _alertThresholdMinutes,
      });
      print('✅ DeviceConfig: Corrected invalid values saved to Firebase');
    } catch (e) {
      print('⚠️ DeviceConfig: Failed to save corrected values: $e');
    }
  }

  /// Get default configuration based on device type
  Map<String, dynamic> _getDefaultConfigForDeviceType(String deviceType) {
    switch (deviceType.toLowerCase()) {
      case 'freezer':
      case 'ult freezer':
        return {
          'dataIntervalSeconds': 30,
          'heartbeatIntervalMinutes': 5,
          'alertThresholdMinutes': 60,
          't_max': -70,
          't_min': -90,
          'doorAlertDelay': 60,
          'recoveryTimeout': 300,
        };
      case 'incubator':
      case 'co2 incubator':
        return {
          'dataIntervalSeconds': 30,
          'heartbeatIntervalMinutes': 5,
          'alertThresholdMinutes': 180,
          't_max': 40,
          't_min': 30,
          'co2_max': 10,
          'co2_min': 4,
          'humidity_max': 100,
          'humidity_min': 80,
          'doorAlertDelay': 60,
          'recoveryTimeout': 300,
        };
      default:
        return {
          'dataIntervalSeconds': 30,
          'heartbeatIntervalMinutes': 5,
          'alertThresholdMinutes': 60,
          'doorAlertDelay': 60,
          'recoveryTimeout': 300,
        };
    }
  }

  /// Manually create default config for the device
  Future<void> _createDefaultConfig() async {
    try {
      setState(() => _isSaving = true);
      
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      
      print('🔧 DeviceConfig: Manually creating default config for device ${widget.device.id}');
      
      // Create default config based on device type
      final defaultConfig = _getDefaultConfigForDeviceType(widget.device.type ?? 'freezer');
      
      // Update device with default config
      await deviceProvider.updateDevice(widget.device.id!, defaultConfig);
      
      print('✅ DeviceConfig: Default config created manually for device ${widget.device.id}');
      
      // Reload device data to reflect the new config
      _loadDeviceData();
      
    } catch (e) {
      print('❌ DeviceConfig: Error creating default config manually: $e');
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _modelController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    _dataSourceController.dispose();
    _timeseriesSourceController.dispose();
    _alertsSourceController.dispose();
    _configSourceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Configure ${widget.device.name ?? 'Device'}',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 20,
            color: Colors.white,
          ),
        ),
        backgroundColor: AppColors.primary,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
            )
          else ...[
            // Button to create config if missing
            if (widget.device.dataIntervalSeconds == null || 
                widget.device.heartbeatIntervalMinutes == null || 
                widget.device.alertThresholdMinutes == null)
              IconButton(
                onPressed: _createDefaultConfig,
                icon: const Icon(Icons.build),
                tooltip: 'Create Default Config',
              ),
            TextButton(
              onPressed: _saveConfiguration,
              child: const Text(
                'Save',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildDeviceImageSection(),
                    const SizedBox(height: 24),
                    _buildBasicInfoSection(),
                    const SizedBox(height: 24),
                    _buildDataSourceSection(),
                    const SizedBox(height: 24),
                    _buildConfigurationSection(),
                    const SizedBox(height: 24),
                    _buildAdvancedSettingsSection(),
                    const SizedBox(height: 24),
                    _buildDangerZoneSection(),
                    const SizedBox(height: 100), // Bottom padding
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildDeviceImageSection() {
    return _ConfigCard(
      icon: Icons.image_rounded,
      title: 'Device Image',
      children: [
        Center(
          child: Column(
            children: [
              DeviceConfigImage(
                imageUrl: _selectedImage != null ? null : _imageUrl,
                deviceType: _selectedType,
                onTap: _showImageOptions,
              ),
              if (_selectedImage != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.file(
                    _selectedImage!,
                    width: 120,
                    height: 120,
                    fit: BoxFit.cover,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _isUploadingImage ? null : () => _pickImageFromCamera(),
                    icon: _isUploadingImage 
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.camera_alt_rounded),
                    label: Text(_isUploadingImage ? 'Uploading...' : 'Take Photo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _isUploadingImage ? null : () => _pickImageFromGallery(),
                    icon: const Icon(Icons.photo_library_rounded),
                    label: const Text('Gallery'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
              if (_imageUrl != null || _selectedImage != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _isUploadingImage ? null : _removeImage,
                  icon: const Icon(Icons.delete_rounded),
                  label: const Text('Remove Image'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBasicInfoSection() {
    return _ConfigCard(
      icon: Icons.info_rounded,
      title: 'Basic Information',
      children: [
        _buildTextField(
          controller: _nameController,
          label: 'Device Name',
          hint: 'Enter device name',
          icon: Icons.label_rounded,
          validator: (value) => value?.isEmpty == true ? 'Device name is required' : null,
        ),
        const SizedBox(height: 16),
        _buildTextField(
          controller: _modelController,
          label: 'Model',
          hint: 'Enter device model',
          icon: Icons.device_hub_rounded,
        ),
        const SizedBox(height: 16),
        _buildTextField(
          controller: _locationController,
          label: 'Location',
          hint: 'Enter device location',
          icon: Icons.location_on_rounded,
        ),
        const SizedBox(height: 16),
        _buildTextField(
          controller: _descriptionController,
          label: 'Description',
          hint: 'Enter device description',
          icon: Icons.description_rounded,
          maxLines: 3,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildDropdownField(
                value: _selectedType,
                label: 'Device Type',
                icon: Icons.category_rounded,
                items: const [
                  DropdownMenuItem(value: 'freezer', child: Text('Freezer')),
                  DropdownMenuItem(value: 'incubator', child: Text('Incubator')),
                  DropdownMenuItem(value: 'centrifuge', child: Text('Centrifuge')),
                  DropdownMenuItem(value: 'microscope', child: Text('Microscope')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (value) => setState(() => _selectedType = value!),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildDropdownField(
                value: _selectedStatus,
                label: 'Status',
                icon: Icons.info_rounded,
                items: const [
                  DropdownMenuItem(value: 'active', child: Text('Active')),
                  DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
                  DropdownMenuItem(value: 'maintenance', child: Text('Maintenance')),
                  DropdownMenuItem(value: 'retired', child: Text('Retired')),
                ],
                onChanged: (value) => setState(() => _selectedStatus = value!),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDataSourceSection() {
    return _ConfigCard(
      icon: Icons.data_usage_rounded,
      title: 'Data Sources',
      children: [
        Text(
          'Configure where the app reads data from Firebase',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 16),
        _buildTextField(
          controller: _dataSourceController,
          label: 'Live Data Path',
          hint: '/devices/{deviceId}/liveData',
          icon: Icons.sensors_rounded,
          helperText: 'Path to live telemetry data',
        ),
        const SizedBox(height: 16),
        _buildTextField(
          controller: _timeseriesSourceController,
          label: 'Timeseries Path',
          hint: '/timeseries/{deviceId}',
          icon: Icons.timeline_rounded,
          helperText: 'Path to historical data',
        ),
        const SizedBox(height: 16),
        _buildTextField(
          controller: _alertsSourceController,
          label: 'Alerts Path',
          hint: '/alerts',
          icon: Icons.warning_rounded,
          helperText: 'Path to device alerts',
        ),
        const SizedBox(height: 16),
        _buildTextField(
          controller: _configSourceController,
          label: 'Configuration Path',
          hint: '/devices/{deviceId}/config',
          icon: Icons.settings_rounded,
          helperText: 'Path to device configuration',
        ),
      ],
    );
  }

  Widget _buildConfigurationSection() {
    return _ConfigCard(
      icon: Icons.settings_rounded,
      title: 'Device Configuration',
      children: [
        _buildSwitchField(
          title: 'Enable Live Data',
          subtitle: 'Collect and display real-time data',
          icon: Icons.sensors_rounded,
          value: _enableLiveData,
          onChanged: (value) => setState(() => _enableLiveData = value),
        ),
        const SizedBox(height: 16),
        _buildSwitchField(
          title: 'Enable Timeseries',
          subtitle: 'Store historical data for charts',
          icon: Icons.timeline_rounded,
          value: _enableTimeseries,
          onChanged: (value) => setState(() => _enableTimeseries = value),
        ),
        const SizedBox(height: 16),
        _buildSwitchField(
          title: 'Enable Alerts',
          subtitle: 'Send notifications for critical events',
          icon: Icons.warning_rounded,
          value: _enableAlerts,
          onChanged: (value) => setState(() => _enableAlerts = value),
        ),
        const SizedBox(height: 16),
        _buildSwitchField(
          title: 'Device Online',
          subtitle: 'Mark device as online/offline',
          icon: Icons.wifi_rounded,
          value: _isOnline,
          onChanged: (value) => setState(() => _isOnline = value),
        ),
      ],
    );
  }

  Widget _buildAdvancedSettingsSection() {
    return _ConfigCard(
      icon: Icons.tune_rounded,
      title: 'Advanced Settings',
      children: [
        _buildSliderField(
          title: 'Data Collection Interval',
          subtitle: 'How often to collect data (seconds)',
          icon: Icons.timer_rounded,
          value: _dataIntervalSeconds.toDouble().clamp(10.0, 300.0),
          min: 10,
          max: 300,
          divisions: 29,
          onChanged: (value) {
            final clampedValue = value.clamp(10.0, 300.0).round();
            if (_dataIntervalSeconds != clampedValue) {
              setState(() => _dataIntervalSeconds = clampedValue);
            }
          },
          formatter: (value) => '${value.round()}s',
        ),
        const SizedBox(height: 16),
        _buildSliderField(
          title: 'Heartbeat Interval',
          subtitle: 'How often to send heartbeat (minutes)',
          icon: Icons.favorite_rounded,
          value: _heartbeatIntervalMinutes.toDouble().clamp(1.0, 60.0),
          min: 1,
          max: 60,
          divisions: 59,
          onChanged: (value) {
            final clampedValue = value.clamp(1.0, 60.0).round();
            if (_heartbeatIntervalMinutes != clampedValue) {
              setState(() => _heartbeatIntervalMinutes = clampedValue);
            }
          },
          formatter: (value) => '${value.round()}m',
        ),
        const SizedBox(height: 16),
        _buildSliderField(
          title: 'Alert Threshold',
          subtitle: 'Minutes before sending alerts',
          icon: Icons.warning_rounded,
          value: _alertThresholdMinutes.toDouble().clamp(5.0, 180.0),
          min: 5,
          max: 180,
          divisions: 35,
          onChanged: (value) {
            final clampedValue = value.clamp(5.0, 180.0).round();
            if (_alertThresholdMinutes != clampedValue) {
              setState(() => _alertThresholdMinutes = clampedValue);
            }
          },
          formatter: (value) => '${value.round()}m',
        ),
      ],
    );
  }

  Widget _buildDangerZoneSection() {
    return _ConfigCard(
      icon: Icons.warning_rounded,
      title: 'Danger Zone',
      iconColor: AppColors.error,
      children: [
        Text(
          'These actions cannot be undone. Please be careful.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _resetToDefaults,
                icon: const Icon(Icons.restore_rounded),
                label: const Text('Reset to Defaults'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _deleteDevice,
                icon: const Icon(Icons.delete_forever_rounded),
                label: const Text('Delete Device'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.error,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? helperText,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            helperText: helperText,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDropdownField({
    required String value,
    required String label,
    required IconData icon,
    required List<DropdownMenuItem<String>> items,
    required Function(String?) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border.withOpacity(0.3)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              items: items,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSwitchField({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required Function(bool) onChanged,
  }) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeColor: AppColors.primary,
        ),
      ],
    );
  }

  Widget _buildSliderField({
    required String title,
    required String subtitle,
    required IconData icon,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required Function(double) onChanged,
    required String Function(double) formatter,
  }) {
    // Clamp value to be within min/max bounds to prevent assertion errors
    final clampedValue = value.clamp(min, max);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              formatter(clampedValue),
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Slider(
          value: clampedValue,
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
          activeColor: AppColors.primary,
        ),
      ],
    );
  }


  void _resetToDefaults() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_rounded, color: AppColors.warning),
            const SizedBox(width: 8),
            const Text('Reset to Defaults'),
          ],
        ),
        content: const Text('Are you sure you want to reset all settings to default values?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _loadDefaultValues();
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
            child: const Text('Reset', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _deleteDevice() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: AppColors.error),
            const SizedBox(width: 8),
            const Text('Delete Device'),
          ],
        ),
        content: const Text('Are you sure you want to permanently delete this device? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _confirmDeleteDevice();
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _loadDefaultValues() {
    setState(() {
      _selectedType = 'freezer';
      _selectedStatus = 'active';
      _isOnline = true;
      _enableAlerts = true;
      _enableTimeseries = true;
      _enableLiveData = true;
      _dataIntervalSeconds = 30;
      _heartbeatIntervalMinutes = 5;
      _alertThresholdMinutes = 60;
      
      _dataSourceController.text = '/devices/${widget.device.id}/liveData';
      _timeseriesSourceController.text = '/timeseries/${widget.device.id}';
      _alertsSourceController.text = '/alerts';
      _configSourceController.text = '/devices/${widget.device.id}/config';
    });
  }

  void _confirmDeleteDevice() async {
    try {
      setState(() => _isSaving = true);
      
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      await deviceProvider.deleteDevice(widget.device.id!);
      
      print('✅ DeviceConfig: Device "${widget.device.name}" deleted successfully');
      
      // Navigate back immediately without showing SnackBar to avoid widget lifecycle issues
      if (mounted) {
        Navigator.pop(context); // Go back to device list
      }
    } catch (e) {
      print('❌ DeviceConfig: Error deleting device: $e');
      // Just print the error instead of showing SnackBar to avoid widget lifecycle issues
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _saveConfiguration() async {
    if (!_formKey.currentState!.validate()) return;
    
    try {
      setState(() => _isSaving = true);
      
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      
      // Prepare update data
      final updateData = {
        'name': _nameController.text.trim(),
        'model': _modelController.text.trim(),
        'location': _locationController.text.trim(),
        'description': _descriptionController.text.trim(),
        'type': _selectedType,
        'status': _selectedStatus,
        'isOnline': _isOnline,
        'enableAlerts': _enableAlerts,
        'enableTimeseries': _enableTimeseries,
        'enableLiveData': _enableLiveData,
        'dataIntervalSeconds': _dataIntervalSeconds,
        'heartbeatIntervalMinutes': _heartbeatIntervalMinutes,
        'alertThresholdMinutes': _alertThresholdMinutes,
        'dataSource': _dataSourceController.text.trim(),
        'timeseriesSource': _timeseriesSourceController.text.trim(),
        'alertsSource': _alertsSourceController.text.trim(),
        'configSource': _configSourceController.text.trim(),
      };
      
      // Handle image upload if needed
      if (_imageUrl != null) {
        updateData['imageUrl'] = _imageUrl!;
      }
      
      print('🔄 DeviceConfig: Saving device configuration with intervals:');
      print('   📊 Data Interval: ${_dataIntervalSeconds}s');
      print('   💓 Heartbeat Interval: ${_heartbeatIntervalMinutes}min');
      print('   🚨 Alert Threshold: ${_alertThresholdMinutes}min');

      await deviceProvider.updateDevice(widget.device.id!, updateData);
      
      print('✅ DeviceConfig: Configuration saved successfully!');
      
      // Show success state briefly before navigation
      if (mounted) {
        setState(() => _isSaving = false);
        // Add a brief delay to show success state
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted) {
          Navigator.pop(context);
        }
      }
    } catch (e) {
      print('❌ DeviceConfig: Error saving configuration: $e');
      // Just print the error instead of showing SnackBar to avoid widget lifecycle issues
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showImageOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Select Image Source',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.pop(context);
                _pickImageFromCamera();
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.pop(context);
                _pickImageFromGallery();
              },
            ),
            if (_imageUrl != null || _selectedImage != null)
              ListTile(
                leading: const Icon(Icons.delete_rounded, color: AppColors.error),
                title: const Text('Remove Image', style: TextStyle(color: AppColors.error)),
                onTap: () {
                  Navigator.pop(context);
                  _removeImage();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImageFromCamera() async {
    try {
      final image = await _imageService.pickImageFromCamera();
      if (image != null) {
        setState(() {
          _selectedImage = image;
        });
        await _uploadImage();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick image: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _pickImageFromGallery() async {
    try {
      final image = await _imageService.pickImageFromGallery();
      if (image != null) {
        setState(() {
          _selectedImage = image;
        });
        await _uploadImage();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick image: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _uploadImage() async {
    if (_selectedImage == null) return;

    try {
      setState(() => _isUploadingImage = true);

      // Try Cloudinary upload
      String? downloadUrl;
      try {
        downloadUrl = await _imageService.uploadDeviceImage(
          widget.device.id!,
          _selectedImage!,
        );
      } catch (e) {
        // If Cloudinary fails, show a helpful dialog
        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Cloudinary Not Configured'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Cloudinary image service is not configured.'),
                  const SizedBox(height: 16),
                  const Text('To fix this:'),
                  const SizedBox(height: 8),
                  const Text('1. Go to cloudinary.com'),
                  const Text('2. Create a free account'),
                  const Text('3. Get your cloud name'),
                  const Text('4. Create an upload preset'),
                  const SizedBox(height: 16),
                  const Text('Would you like to save the image locally for now?'),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    // Use base64 fallback
                    final base64Url = await _imageService.uploadImageAsBase64(
                      widget.device.id!,
                      _selectedImage!,
                    );
                    if (base64Url != null) {
                      setState(() {
                        _imageUrl = base64Url;
                        _selectedImage = null;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Image saved locally (Cloudinary not configured)'),
                          backgroundColor: AppColors.warning,
                        ),
                      );
                    }
                  },
                  child: const Text('Save Locally'),
                ),
              ],
            ),
          );
        }
        return;
      }

      if (downloadUrl != null) {
        setState(() {
          _imageUrl = downloadUrl;
          _selectedImage = null; // Clear local image after upload
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Image uploaded successfully!'),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } else {
        throw Exception('Failed to upload image');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to upload image: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingImage = false);
      }
    }
  }

  void _removeImage() async {
    try {
      if (_imageUrl != null) {
        await _imageService.deleteDeviceImage(_imageUrl!);
      }
      
      setState(() {
        _imageUrl = null;
        _selectedImage = null;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image removed successfully'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to remove image: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }
}

class _ConfigCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color? iconColor;
  final List<Widget> children;

  const _ConfigCard({
    required this.icon,
    required this.title,
    required this.children,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (iconColor ?? AppColors.primary).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: iconColor ?? AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}
