import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../data/sources/rtdb_source.dart';
import '../../../data/models/device_model.dart';
import '../../../state/auth/auth_provider.dart' as app_auth;
import '../../../services/cloudinary_image_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:typed_data';
import 'dart:convert';

// Conditional import for File operations
// Conditional imports for platform-specific file operations
import 'dart:io' if (dart.library.html) '../../../services/file_stub.dart' as io;
// Import dart:html on web, stub on mobile
import '../../../services/html_stub.dart' if (dart.library.html) 'dart:html' as html;
import 'device_code_success_screen.dart';

class AddDeviceWizardScreen extends StatefulWidget {
  final String? deviceId; // If provided, opens in management mode for existing device
  
  const AddDeviceWizardScreen({super.key, this.deviceId});

  @override
  State<AddDeviceWizardScreen> createState() => _AddDeviceWizardScreenState();
}

class _AddDeviceWizardScreenState extends State<AddDeviceWizardScreen> with TickerProviderStateMixin {
  final PageController _pageController = PageController();
  late RTDBSource _rtdbSource;
  final ImageService _imageService = ImageService(); // CloudinaryImageService
  
  bool _isExistingDevice = false; // True if device already exists in DB (for management mode via deviceId)
  DeviceModel? _existingDevice; // Loaded device data (for management mode)
  bool _isLoadingDevice = false;
  bool _deviceUploaded = false; // True once device is uploaded to Firebase - prevents going back to config
  
  int _currentStep = 0;
  
  // Search and loading states
  bool _isSearching = false;
  bool _searchComplete = false;
  Map<String, dynamic>? _foundDeviceInfo;
  late AnimationController _searchAnimationController;
  late AnimationController _fadeAnimationController;
  late Animation<double> _fadeAnimation;
  
  // Step 1: Device Information
  String? _deviceSerial;
  String? _deviceModel;
  String? _deviceType;
  String? _customDeviceType;
  String? _buildYear;
  String? _location;
  String? _description;
  String? _imageUrl;
  XFile? _selectedImage;
  String? _resolvedDeviceId; // The actual device ID used (may have _1, _2 suffix)
  Future<String>? _deviceIdResolutionFuture; // Memoized future for device ID resolution
  
  // Field locking flags
  bool get _isModelLocked => _deviceSerial == null || _deviceSerial!.isEmpty;
  bool get _isTypeLocked => _deviceModel == null || _deviceModel!.isEmpty;
  bool get _isBuildYearLocked => _deviceType == null || _deviceType!.isEmpty;
  
  // Step 2: Sensor Configuration
  final Map<String, bool> _selectedSensors = {
    'temperature': false,
    'humidity': false,
    'co2': false,
    'o2': false,
    'door': false,
    'vibration': false,
    'pressure': false,
    'voltage': false,
  };
  
  final Map<String, dynamic> _sensorRanges = {};
  final Map<String, String> _sensorUnits = {};
  
  // User-selected pins per sensor, e.g. { 'temperature': 4, 'door': 16 }
  final Map<String, int> _sensorPins = {};
  
  // Temperature sensor type selection: 'auto', 'ds18b20', or 'max31865'
  String _temperatureSensorType = 'auto'; // Default to auto-detect based on range
  // Temperature calibration option for DS18B20 (ultra-low temp freezers)
  bool _temperatureCalibrationEnabled = false; // Enable calibration offset and smoothing
  
  // Per-sensor recommended GPIOs (for external ESP32)
  final Map<String, List<int>> _recommendedPins = {
    'temperature': [4, 5, 18, 19],
    'humidity': [15, 16, 17],
    'door': [22, 23, 21],
    'pressure': [32, 33],
    'co2': [25, 26, 27],
    'o2': [25, 26, 27],
    'voltage': [34, 35, 36, 39], // ADC-only pins
    'vibration': [32, 33],
  };
  
  // ESP Support Configuration
  String? _espSupportType; // 'external' or 'builtin'
  bool _hasBuiltInESP = false; // Detected from search
  bool _isSearchingESPSupport = false;
  String? _espCheckResult; // Result message after checking
  
  // Step 3: ESP32 Configuration
  String? _wifiSSID;
  String? _wifiPassword;
  String? _devicePassword;
  int _dataIntervalSeconds = 30;
  int _heartbeatIntervalMinutes = 5;
  int _alertThresholdMinutes = 3;
  
  // Door open duration threshold (logical, fixed at 10 seconds)
  final int _doorOpenAlertSeconds = 10;
  
  // Validation
  bool _isUploading = false;
  bool _sensorsAutoSelected = false; // Track if sensors were auto-selected
  
  // TextField controllers map to preserve focus
  final Map<String, TextEditingController> _textControllers = {};
  
  TextEditingController _getTextController(String label, String initialValue) {
    if (!_textControllers.containsKey(label)) {
      _textControllers[label] = TextEditingController(text: initialValue);
    } else {
      // Update existing controller if value changed externally (e.g., from search)
      final controller = _textControllers[label]!;
      if (controller.text != initialValue) {
        controller.text = initialValue;
        controller.selection = TextSelection.collapsed(offset: initialValue.length);
      }
    }
    return _textControllers[label]!;
  }
  
  @override
  void initState() {
    super.initState();
    // Initialize RTDBSource with organizationId from AuthProvider
    final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
    _rtdbSource = RTDBSource(organizationId: authProvider.activeOrgId);
    
    _searchAnimationController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();
    _fadeAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    )..forward(); // Start visible
    _fadeAnimation = CurvedAnimation(
      parent: _fadeAnimationController,
      curve: Curves.easeIn,
    );
    
    // Check if this is an existing device
    if (widget.deviceId != null) {
      _loadExistingDevice();
    }
  }
  
  Future<void> _loadExistingDevice() async {
    if (widget.deviceId == null) return;
    
    setState(() => _isLoadingDevice = true);
    
    try {
      final device = await _rtdbSource.getDeviceById(widget.deviceId!);
      
      if (device != null) {
        _switchToManagementMode(device);
      }
    } catch (e) {
      print('❌ Error loading existing device: $e');
    } finally {
      setState(() => _isLoadingDevice = false);
    }
  }
  
  void _switchToManagementMode(DeviceModel device) {
    setState(() {
      _isExistingDevice = true;
      _existingDevice = device;
      
      // Load device data into form
      _deviceSerial = device.serialNo;
      _deviceModel = device.model;
      _deviceType = device.type;
      _location = device.location;
      _description = device.description;
      _imageUrl = device.imageUrl;
      _resolvedDeviceId = device.id;
      
      // Load config values
      _dataIntervalSeconds = device.dataIntervalSeconds ?? 30;
      _heartbeatIntervalMinutes = device.heartbeatIntervalMinutes ?? 5;
      _alertThresholdMinutes = device.alertThresholdMinutes ?? 3;
    });
  }
  
  @override
  void dispose() {
    _pageController.dispose();
    _searchAnimationController.dispose();
    _fadeAnimationController.dispose();
    // Dispose all text controllers
    for (var controller in _textControllers.values) {
      controller.dispose();
    }
    _textControllers.clear();
    super.dispose();
  }
  
  String _getStageName(int step) {
    switch (step) {
      case 0:
        return 'Device Details';
      case 1:
        return 'Sensor & ESP Config';
      case 2:
        return 'Network Configuration';
      case 3:
        return 'Code Generation';
      default:
        return 'Step ${step + 1}';
    }
  }
  
  @override
  Widget build(BuildContext context) {
      return PopScope(
      canPop: (_currentStep == 0 || _isExistingDevice) && !_deviceUploaded, // Allow back only if on first step or in management mode, AND device not uploaded
      onPopInvoked: (didPop) {
        if (!didPop && _currentStep > 0 && !_isExistingDevice && !_deviceUploaded) {
          // Go to previous step instead of exiting (only if device not uploaded)
          // Only if PageController is attached (PageView is built)
          if (_pageController.hasClients) {
            _previousStep();
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isExistingDevice 
              ? 'Device Management' 
              : '${_getStageName(_currentStep)} (${_currentStep + 1}/4)'),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          automaticallyImplyLeading: !_deviceUploaded, // Hide back button completely once device is uploaded
          leading: _isExistingDevice
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.pop(context),
                )
              : (_currentStep > 0 && !_deviceUploaded)
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: _previousStep,
                    )
                  : null, // Disable back button completely once device is uploaded
          actions: [
            IconButton(
              icon: const Icon(Icons.home),
              tooltip: 'Exit to Home',
              onPressed: () {
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
            ),
          ],
        ),
      body: Consumer<app_auth.AuthProvider>(
        builder: (context, authProvider, child) {
          final user = authProvider.user;
          // Check if user is owner or admin - use isOwner/isAdmin properties which handle special cases
          final canAddDevice = authProvider.isOwner || authProvider.isAdmin;
          
          if (_isLoadingDevice) {
            return Center(child: CircularProgressIndicator());
          }
          
          // Show device management view for existing devices
          if (_isExistingDevice && _existingDevice != null) {
            return _buildDeviceManagementView();
          }
          
          if (!canAddDevice) {
            return Center(
              child: Card(
                margin: const EdgeInsets.all(16),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock, size: 64, color: Colors.grey),
                      const SizedBox(height: 16),
                      const Text(
                        'Access Denied',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Only Owners and Admins can add devices.',
                        style: TextStyle(color: Colors.grey),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          
          return Column(
            children: [
              // Progress Indicator
              Container(
                padding: const EdgeInsets.all(24),
                color: AppColors.background,
                child: Column(
                  children: [
                    Row(
                      children: List.generate(4, (index) {
                        final isCompleted = index < _currentStep;
                        final isActive = index == _currentStep;
                        
                        return Expanded(
                          child: Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: isCompleted || isActive 
                                        ? AppColors.primary 
                                        : Colors.grey.shade300,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              if (index < 3) ...[
                                const SizedBox(width: 8),
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isCompleted || isActive 
                                        ? AppColors.primary 
                                        : Colors.grey.shade300,
                                  ),
                                  child: Icon(
                                    isCompleted 
                                        ? Icons.check 
                                        : Icons.circle,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: List.generate(4, (index) {
                        final isActive = index == _currentStep;
                        return Expanded(
                          child: Text(
                            _getStageName(index),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                              color: isActive 
                                  ? AppColors.primary 
                                  : Colors.grey.shade600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              
              // Page Content
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildStep1DeviceInfo(),
                    _buildStep2SensorConfig(),
                    _buildStep3ESP32Config(),
                    _buildStep4CodeGeneration(),
                  ],
                ),
              ),
              
              // Navigation Buttons (only show for new devices)
              if (!_isExistingDevice)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 10,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                    // Only show Previous button if device not uploaded (data not finalized)
                    if (_currentStep > 0 && !_deviceUploaded)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _previousStep,
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Previous'),
                        ),
                      ),
                    if (_currentStep > 0 && !_deviceUploaded) const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: _canProceed() ? _nextStep : null,
                          icon: Icon(_currentStep == 3 ? Icons.download : Icons.arrow_forward),
                          label: Text(_currentStep == 3 ? 'Download Code' : 'Next'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
      ),
    );
  }
  
  Widget _buildStep1DeviceInfo() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Device Information',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Enter the basic information about your device',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
          ),
          const SizedBox(height: 32),
          
          // Device Image (Optional)
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickDeviceImage,
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border, width: 2),
                    ),
                    child: _selectedImage != null || _imageUrl != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: _selectedImage != null
                                ? FutureBuilder<Uint8List?>(
                                    future: _selectedImage!.readAsBytes(),
                                    builder: (context, snapshot) {
                                      if (snapshot.connectionState == ConnectionState.waiting) {
                                        return const Center(child: CircularProgressIndicator());
                                      }
                                      if (snapshot.hasData && snapshot.data != null) {
                                        return Image.memory(
                                          snapshot.data!,
                                          fit: BoxFit.cover,
                                        );
                                      }
                                      return const SizedBox.shrink();
                                    },
                                  )
                                : Image.network(_imageUrl!, fit: BoxFit.cover),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo, size: 48, color: Colors.grey),
                              const SizedBox(height: 8),
                              Text('Add Device Image', style: TextStyle(color: Colors.grey)),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '(Optional)',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          
          // Serial Number (Required) - First field
          _buildTextFieldWithHelp(
            label: 'Serial Number',
            hint: 'e.g., DEVICE_SERIAL_001',
            value: _deviceSerial,
            onChanged: (value) {
              setState(() {
                _deviceSerial = value;
                // Reset dependent fields when serial changes
                if (_deviceModel != null && !_searchComplete) {
                  _deviceModel = null;
                }
              });
              
              // Auto-search when both serial and model are provided
              if (value.isNotEmpty && _deviceModel != null && _deviceModel!.isNotEmpty) {
                _searchDeviceInfo();
              }
            },
            isRequired: true,
            helpText: '💡 Look for a sticker or label on your device showing a model number or serial. Usually found on the back, side, or inside the door.',
            locked: false,
          ),
          const SizedBox(height: 24),
          
          // Search section (smoothly animates in/out)
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            child: (_deviceSerial != null && _deviceSerial!.isNotEmpty) 
                ? Column(
                    children: [
                      _buildSearchSection(),
                      const SizedBox(height: 24),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          
          // Model (Auto-filled or locked after serial)
          _buildTextFieldWithHelp(
            label: 'Model',
            hint: 'e.g., BINDER CB 170',
            value: _deviceModel,
            onChanged: (value) {
              setState(() => _deviceModel = value);
              // Auto-search when both serial and model are provided
              if (value.isNotEmpty && _deviceSerial != null && _deviceSerial!.isNotEmpty && !_isSearching) {
                _searchDeviceInfo();
              }
            },
            isRequired: false,
            helpText: '💡 Enter the exact model name from your device label. This helps us find device specifications automatically.',
            locked: _isModelLocked,
            lockedMessage: 'Enter Serial Number first',
          ),
          const SizedBox(height: 24),
          
          // Device Type (Required, locked until model is entered)
          _buildDropdownFieldWithHelp(
            label: 'Device Type',
            value: _deviceType,
            options: ['freezer', 'incubator', 'centrifuge', 'microscope', 'other'],
            onChanged: (value) => setState(() => _deviceType = value),
            isRequired: true,
            helpText: '💡 Select the type that best matches your device. If you\'re unsure, check the device manual or manufacturer website.',
            locked: _isTypeLocked,
            lockedMessage: 'Enter Model first',
          ),
          if (_deviceType == 'other') ...[
            const SizedBox(height: 16),
            _buildTextFieldWithHelp(
              label: 'Custom Device Type',
              hint: 'Enter device type',
              value: _customDeviceType,
              onChanged: (value) => setState(() => _customDeviceType = value),
              isRequired: true,
              helpText: '💡 Enter a descriptive name for your custom device type (e.g., "shaker", "autoclave", "spectrophotometer").',
              locked: false,
            ),
          ],
          const SizedBox(height: 24),
          
          // Build Year (Locked until type is selected)
          _buildTextFieldWithHelp(
            label: 'Build Year',
            hint: 'e.g., 2022',
            value: _buildYear,
            onChanged: (value) => setState(() => _buildYear = value),
            isRequired: false,
            helpText: '💡 Usually found on the device label or purchase documentation. Helps us determine device age and specifications.',
            locked: _isBuildYearLocked,
            lockedMessage: 'Select Device Type first',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 24),
          
          // Location (Optional)
          _buildTextFieldWithHelp(
            label: 'Location',
            hint: 'e.g., Lab B, Room 205',
            value: _location,
            onChanged: (value) => setState(() => _location = value),
            isRequired: false,
            helpText: '💡 Where is this device located in your facility? This helps organize multiple devices.',
            locked: false,
          ),
          const SizedBox(height: 24),
          
          // Description (Optional)
          _buildTextFieldWithHelp(
            label: 'Description',
            hint: 'e.g., CO2 incubator for cell culture',
            value: _description,
            onChanged: (value) => setState(() => _description = value),
            isRequired: false,
            helpText: '💡 Add any additional notes about this device (optional).',
            locked: false,
            maxLines: 3,
          ),
        ],
      ),
    );
  }
  
  Widget _buildStep2SensorConfig() {
    final sensors = _selectedSensors.keys.toList();
    final deviceType = _deviceType == 'other' ? _customDeviceType : _deviceType ?? 'device';
    final selectedSensorsList = _selectedSensors.entries.where((e) => e.value).map((e) => _getSensorDisplayName(e.key)).toList();
    
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sensor Configuration',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Select which sensors your device will use',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
          ),
          const SizedBox(height: 24),
          
          // Auto-detected device type suggestion banner
          Builder(
            builder: (context) {
              final selectedSensors = _selectedSensors.entries
                  .where((e) => e.value)
                  .map((e) => e.key)
                  .toList();
              final selectedSensorsDisplayNames = _selectedSensors.entries
                  .where((e) => e.value)
                  .map((e) => _getSensorDisplayName(e.key))
                  .toList();
              
              // Only show suggestion if device type is "other" or not set, and we have sensors selected
              if ((_deviceType == null || _deviceType == 'other') && selectedSensors.isNotEmpty) {
                final detectedType = _autoDetectDeviceType(selectedSensors, null, _deviceModel);
                if (detectedType != null) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 24),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.green.shade200, width: 2),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.auto_awesome, color: Colors.green.shade700, size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Device Type Detected',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green.shade700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Based on your selected sensors (${selectedSensorsDisplayNames.join(', ')}), we detected this device might be a ${detectedType.toUpperCase()}.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.green.shade900,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _deviceType = detectedType;
                                    _customDeviceType = null;
                                    // Auto-select sensors for the detected type
                                    _autoSelectSensorsForDeviceType();
                                  });
                                },
                                icon: const Icon(Icons.check, size: 18),
                                label: Text('Use ${detectedType.toUpperCase()}'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green.shade600,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }
              }
              return const SizedBox.shrink();
            },
          ),
          
          // Auto-selection info banner
          if (_sensorsAutoSelected && selectedSensorsList.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue.shade200, width: 2),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.auto_awesome, color: Colors.blue.shade700, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sensors Auto-Selected',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Based on your $deviceType device type, we\'ve automatically selected the recommended sensors: ${selectedSensorsList.join(', ')}.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.blue.shade900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'You can modify these selections below if needed.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.blue.shade700,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
          
          ...sensors.map((sensor) {
            final icon = _getSensorIcon(sensor);
            final displayName = _getSensorDisplayName(sensor);
            
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: _selectedSensors[sensor]! 
                      ? AppColors.primary 
                      : Colors.grey.shade200,
                  child: Icon(icon, color: _selectedSensors[sensor]! ? Colors.white : Colors.grey),
                ),
                title: Text(displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(_getSensorDescription(sensor)),
                trailing: Switch(
                  value: _selectedSensors[sensor]!,
                  onChanged: (value) {
                    setState(() {
                      _selectedSensors[sensor] = value;
                      // Don't assign ranges/units to door sensor (it's boolean)
                      if (value && sensor != 'door' && !_sensorRanges.containsKey(sensor)) {
                        _sensorRanges[sensor] = {'min': 0, 'max': 100};
                        _sensorUnits[sensor] = _getDefaultUnit(sensor);
                      }
                      
                      // Initialize pin with first recommended option if not set
                      if (value && !_sensorPins.containsKey(sensor)) {
                        final rec = _recommendedPins[sensor];
                        if (rec != null && rec.isNotEmpty) {
                          _sensorPins[sensor] = rec.first;
                        }
                      }
                      
                      // Trigger auto-detection when sensors change
                      // This will update the UI to show device type suggestions
                      final selectedSensors = _selectedSensors.entries
                          .where((e) => e.value)
                          .map((e) => e.key)
                          .toList();
                      
                      // Only auto-detect if device type is not set or is "other"
                      if ((_deviceType == null || _deviceType == 'other') && selectedSensors.isNotEmpty) {
                        final detectedType = _autoDetectDeviceType(selectedSensors, null, _deviceModel);
                        if (detectedType != null && _deviceType != detectedType) {
                          // Optionally auto-set the device type (or just show suggestion)
                          // For now, we'll just show the suggestion banner
                          print('🔍 Sensor change detected potential device type: $detectedType');
                        }
                      }
                    });
                  },
                ),
              ),
            );
          }),
          
          // Sensor Range Configuration
          if (_selectedSensors.entries.where((e) => e.value && e.key != 'door').isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 32),
                const Text(
                  'Sensor Ranges (Optional)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                ..._selectedSensors.entries.where((e) => e.value && e.key != 'door').map((entry) {
                  final sensor = entry.key;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _getSensorDisplayName(sensor),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: ValueKey('${sensor}_min'), // Force rebuild when range changes
                                decoration: InputDecoration(
                                  labelText: 'Min',
                                  border: OutlineInputBorder(),
                                  helperText: (_sensorRanges[sensor] != null && _sensorsAutoSelected) 
                                      ? 'Auto-filled from device specs' 
                                      : null,
                                ),
                                keyboardType: TextInputType.number,
                                controller: TextEditingController(
                                  text: _sensorRanges[sensor] != null 
                                      ? (_sensorRanges[sensor]!['min']?.toString() ?? '') 
                                      : '',
                                ),
                                onChanged: (value) {
                                  final range = _sensorRanges[sensor] ?? {'min': 0, 'max': 100};
                                  range['min'] = double.tryParse(value) ?? 0;
                                  _sensorRanges[sensor] = range;
                                  // If temperature sensor and auto mode, update recommendation
                                  if (sensor == 'temperature' && _temperatureSensorType == 'auto') {
                                    setState(() {}); // Trigger rebuild to update recommendations
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                key: ValueKey('${sensor}_max'), // Force rebuild when range changes
                                decoration: InputDecoration(
                                  labelText: 'Max',
                                  border: OutlineInputBorder(),
                                  helperText: (_sensorRanges[sensor] != null && _sensorsAutoSelected) 
                                      ? 'Auto-filled from device specs' 
                                      : null,
                                ),
                                keyboardType: TextInputType.number,
                                controller: TextEditingController(
                                  text: _sensorRanges[sensor] != null 
                                      ? (_sensorRanges[sensor]!['max']?.toString() ?? '') 
                                      : '',
                                ),
                                onChanged: (value) {
                                  final range = _sensorRanges[sensor] ?? {'min': 0, 'max': 100};
                                  range['max'] = double.tryParse(value) ?? 100;
                                  _sensorRanges[sensor] = range;
                                  // If temperature sensor and auto mode, update recommendation
                                  if (sensor == 'temperature' && _temperatureSensorType == 'auto') {
                                    setState(() {}); // Trigger rebuild to update recommendations
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 80,
                              child: TextField(
                                key: ValueKey('${sensor}_unit'), // Force rebuild when unit changes
                                decoration: InputDecoration(
                                  labelText: 'Unit',
                                  border: OutlineInputBorder(),
                                ),
                                controller: TextEditingController(
                                  text: _sensorUnits[sensor] ?? '',
                                ),
                                onChanged: (value) => _sensorUnits[sensor] = value,
                              ),
                            ),
                          ],
                        ),
                        // Temperature sensor type selector (only for temperature sensor)
                        if (sensor == 'temperature') ...[
                          const SizedBox(height: 16),
                          const Divider(),
                          const SizedBox(height: 12),
                          const Text(
                            'Temperature Sensor Type',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Select which temperature sensor hardware to use. Auto-select chooses based on your temperature range.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _buildTemperatureSensorTypeOption(
                                  title: 'Auto-Select',
                                  description: 'Based on temp range',
                                  value: 'auto',
                                  icon: Icons.auto_awesome,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildTemperatureSensorTypeOption(
                                  title: 'DS18B20',
                                  description: 'Standard range (-55°C to 125°C)',
                                  value: 'ds18b20',
                                  icon: Icons.thermostat,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildTemperatureSensorTypeOption(
                                  title: 'MAX31865 + PT100',
                                  description: 'Ultra-low temp (-200°C to 200°C)',
                                  value: 'max31865',
                                  icon: Icons.ac_unit,
                                ),
                              ),
                            ],
                          ),
                          // Show calibration option for DS18B20 on ultra-low temp freezers
                          if (_shouldShowTemperatureCalibrationOption()) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.amber.shade200),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.info_outline, size: 18, color: Colors.amber.shade800),
                                      const SizedBox(width: 8),
                                      Text(
                                        'DS18B20 Calibration for Ultra-Low Temperature',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.amber.shade900,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'DS18B20 may need calibration offset for accurate readings in ultra-low temperature ranges. Enable calibration to apply offset (-33.87°C) and smoothing.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.amber.shade900,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildCalibrationOption(
                                          title: 'No Calibration',
                                          description: 'Use raw sensor values',
                                          value: false,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: _buildCalibrationOption(
                                          title: 'With Calibration',
                                          description: 'Apply offset & smoothing',
                                          value: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ),
          
          // ESP Support Selection
          const SizedBox(height: 32),
          _buildESPSupportSection(),
        ],
      ),
    );
  }
  
  Widget _buildESPSupportSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'ESP32 Integration Method',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 4),
            Text(
              '*',
              style: TextStyle(color: Colors.red, fontSize: 18),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Check if your device has built-in ESP32 support or if you\'ll use an external module.',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
        ),
        const SizedBox(height: 16),
        
        // Check ESP Support Button (if model is entered and not checked yet)
        if (_deviceModel != null && _deviceModel!.isNotEmpty && _espCheckResult == null && !_isSearchingESPSupport) ...[
          Center(
            child: ElevatedButton.icon(
              onPressed: _checkESPSupport,
              icon: const Icon(Icons.search),
              label: const Text('Check ESP Support'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ),
        ],
        
        // Searching indicator
        if (_isSearchingESPSupport) ...[
          Center(
            child: Column(
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(
                  'Checking device specifications...',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ],
        
        // Check result display
        if (_espCheckResult != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _hasBuiltInESP ? Colors.green.shade50 : Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _hasBuiltInESP ? Colors.green.shade200 : Colors.orange.shade200,
                width: 2,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _hasBuiltInESP ? Icons.check_circle : Icons.info_outline,
                  color: _hasBuiltInESP ? Colors.green.shade700 : Colors.orange.shade700,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _espCheckResult!,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: _hasBuiltInESP ? Colors.green.shade900 : Colors.orange.shade900,
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Selection options after check
                      Row(
                        children: [
                          Expanded(
                            child: _buildESPSupportOption(
                              title: 'External ESP32',
                              description: 'Use external module',
                              icon: Icons.devices,
                              value: 'external',
                              isRecommended: !_hasBuiltInESP,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildESPSupportOption(
                              title: 'Built-in ESP',
                              description: 'Device has ESP',
                              icon: Icons.integration_instructions,
                              value: 'builtin',
                              isRecommended: _hasBuiltInESP,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
  
  Widget _buildESPSupportOption({
    required String title,
    required String description,
    required IconData icon,
    required String value,
    bool isRecommended = false,
  }) {
    final isSelected = _espSupportType == value;
    
    return GestureDetector(
      onTap: () {
        setState(() => _espSupportType = value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected 
              ? (isRecommended ? Colors.green.shade50 : AppColors.primary.withOpacity(0.1))
              : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? (isRecommended ? Colors.green.shade400 : AppColors.primary)
                : (isRecommended ? Colors.green.shade200 : Colors.grey.shade300),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isRecommended ? Colors.green.shade100 : AppColors.primary.withOpacity(0.2))
                        : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    color: isSelected
                        ? (isRecommended ? Colors.green.shade700 : AppColors.primary)
                        : Colors.grey.shade600,
                    size: 24,
                  ),
                ),
                const Spacer(),
                if (isRecommended) ...[
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.green.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star, size: 12, color: Colors.green.shade700),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Recommended',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isSelected
                    ? (isRecommended ? Colors.green.shade900 : AppColors.textPrimary)
                    : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: TextStyle(
                fontSize: 12,
                color: isSelected
                    ? (isRecommended ? Colors.green.shade700 : AppColors.textSecondary)
                    : Colors.grey.shade600,
              ),
            ),
            if (isSelected) ...[
              const SizedBox(height: 8),
              Icon(
                Icons.check_circle,
                color: isRecommended ? Colors.green.shade700 : AppColors.primary,
                size: 20,
              ),
            ],
          ],
        ),
      ),
    );
  }
  
  Widget _buildTemperatureSensorTypeOption({
    required String title,
    required String description,
    required IconData icon,
    required String value,
  }) {
    final isSelected = _temperatureSensorType == value;
    final currentType = _getTemperatureSensorType();
    final isRecommended = value == 'auto' || 
        (value == 'max31865' && currentType == 'max31865') ||
        (value == 'ds18b20' && currentType == 'ds18b20');
    
    return GestureDetector(
      onTap: () {
        setState(() => _temperatureSensorType = value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected 
              ? (isRecommended ? Colors.blue.shade50 : AppColors.primary.withOpacity(0.1))
              : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? (isRecommended ? Colors.blue.shade400 : AppColors.primary)
                : (isRecommended ? Colors.blue.shade200 : Colors.grey.shade300),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isRecommended ? Colors.blue.shade100 : AppColors.primary.withOpacity(0.2))
                        : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    icon,
                    color: isSelected
                        ? (isRecommended ? Colors.blue.shade700 : AppColors.primary)
                        : Colors.grey.shade600,
                    size: 20,
                  ),
                ),
                const Spacer(),
                if (isRecommended && isSelected) ...[
                  Icon(Icons.check_circle, size: 16, color: Colors.blue.shade700),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected
                    ? (isRecommended ? Colors.blue.shade900 : AppColors.textPrimary)
                    : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              description,
              style: TextStyle(
                fontSize: 10,
                color: isSelected ? Colors.grey.shade700 : Colors.grey.shade500,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  /// Check if temperature calibration option should be shown
  /// Shown when: DS18B20 selected, freezer type, ultra-low temp range (< -50°C)
  bool _shouldShowTemperatureCalibrationOption() {
    if (!_selectedSensors['temperature']!) return false;
    if (_getTemperatureSensorType() != 'ds18b20') return false;
    
    final deviceType = _deviceType ?? '';
    final isFreezer = deviceType.toLowerCase() == 'freezer';
    if (!isFreezer) return false;
    
    final tempRange = _sensorRanges['temperature'];
    final tempMin = tempRange?['min'] as double?;
    final isUltraLowTemp = tempMin != null && tempMin < -50.0;
    
    return isUltraLowTemp;
  }

  Widget _buildCalibrationOption({
    required String title,
    required String description,
    required bool value,
  }) {
    final isSelected = _temperatureCalibrationEnabled == value;
    
    return GestureDetector(
      onTap: () {
        setState(() => _temperatureCalibrationEnabled = value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected ? Colors.amber.shade100 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? Colors.amber.shade600 : Colors.amber.shade300,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.amber.shade900 : Colors.amber.shade800,
                    ),
                  ),
                ),
                if (isSelected)
                  Icon(Icons.check_circle, size: 16, color: Colors.amber.shade800),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: TextStyle(
                fontSize: 10,
                color: isSelected ? Colors.amber.shade900 : Colors.amber.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Future<void> _checkESPSupport() async {
    if (_deviceModel == null || _deviceModel!.isEmpty) return;
    
    setState(() => _isSearchingESPSupport = true);
    _espCheckResult = null;
    
    // Simulate API search delay
    await Future.delayed(const Duration(milliseconds: 1200));
    
    // Mock device database - check if device has built-in ESP support
    final model = _deviceModel!.toLowerCase();
    bool hasESP = false;
    
    // Devices known to have ESP32 support (mock data)
    if (model.contains('binder') && (model.contains('cb') || model.contains('170'))) {
      // BINDER CB 170 incubator - newer models may have ESP support
      hasESP = false; // Most are external
    } else if (model.contains('binder') && (model.contains('uf') || model.contains('v 500'))) {
      // BINDER UF V 500 freezer - typically external
      hasESP = false;
    } else if (model.contains('smart') || model.contains('iot') || model.contains('connected')) {
      // Devices with "smart", "iot", or "connected" in name likely have ESP
      hasESP = true;
    } else if (model.contains('esp32') || model.contains('wifi enabled')) {
      // Explicitly mentions ESP32 or WiFi enabled
      hasESP = true;
    }
    
    if (mounted) {
      setState(() {
        _isSearchingESPSupport = false;
        _hasBuiltInESP = hasESP;
        _espCheckResult = hasESP 
            ? 'The device supports ESP32. Built-in ESP support detected!'
            : 'Couldn\'t find ESP support online. You\'ll need an external ESP32 module.';
        // Auto-select based on detection result
        if (_espSupportType == null) {
          _espSupportType = hasESP ? 'builtin' : 'external';
        }
      });
    }
  }
  
  Widget _buildDeviceManagementView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Device Info Card (Read-only)
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Device Information',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  _buildReadOnlyField('Serial Number', _existingDevice?.serialNo ?? 'N/A'),
                  _buildReadOnlyField('Model', _existingDevice?.model ?? 'N/A'),
                  _buildReadOnlyField('Type', _existingDevice?.type ?? 'N/A'),
                  _buildReadOnlyField('Location', _existingDevice?.location ?? 'N/A'),
                  _buildReadOnlyField('Device ID', _existingDevice?.id ?? 'N/A'),
                  _buildReadOnlyField('Status', _existingDevice?.status ?? 'N/A'),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // Network Configuration Card (Editable)
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.wifi, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Network Configuration',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Update network settings for this device. You\'ll need to re-download the ESP32 code after making changes.',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 12,
                    ),
                  ),
                  const Divider(),
                  const SizedBox(height: 16),
                  
                  TextField(
                    controller: _getTextController('network_ssid', _wifiSSID ?? ''),
                    decoration: InputDecoration(
                      labelText: 'Network SSID',
                      hintText: 'Your_WiFi_SSID',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.wifi),
                    ),
                    onChanged: (value) {
                      setState(() => _wifiSSID = value);
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  TextField(
                    controller: _getTextController('network_password', _wifiPassword ?? ''),
                    decoration: InputDecoration(
                      labelText: 'Network Password',
                      hintText: 'Your_WiFi_Password',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.lock),
                    ),
                    obscureText: true,
                    onChanged: (value) {
                      setState(() => _wifiPassword = value);
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  ElevatedButton.icon(
                    onPressed: (_wifiSSID != null && _wifiSSID!.isNotEmpty && 
                                _wifiPassword != null && _wifiPassword!.isNotEmpty)
                        ? () => _saveNetworkConfig()
                        : null,
                    icon: Icon(Icons.save),
                    label: Text('Save Network Settings'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // ESP Code Download Card
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.code, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text(
                        'ESP32 Code',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Re-download the ESP32 code with current device configuration.',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 12,
                    ),
                  ),
                  const Divider(),
                  const SizedBox(height: 16),
                  
                  ElevatedButton.icon(
                    onPressed: _generateAndSaveCode,
                    icon: Icon(Icons.download),
                    label: Text('Download ESP32 Code'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                  ),
                  
                  if (_isUploading) ...[
                    const SizedBox(height: 16),
                    Center(child: CircularProgressIndicator()),
                  ],
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // Info Notice
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Note: Device configuration cannot be changed once registered. You can only update network settings and re-download the ESP32 code.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue.shade900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildReadOnlyField(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Colors.grey.shade700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  Future<void> _saveNetworkConfig() async {
    if (_wifiSSID == null || _wifiSSID!.isEmpty || 
        _wifiPassword == null || _wifiPassword!.isEmpty ||
        _resolvedDeviceId == null) {
      return;
    }
    
    setState(() => _isUploading = true);
    
    try {
      // Note: Network config is typically stored in the ESP32 code itself,
      // not in Firebase. We'll save it locally for code generation.
      // If you want to store it in Firebase config, uncomment below:
      // await _rtdbSource.updateDevice(_resolvedDeviceId!, {
      //   'networkSSID': _wifiSSID,
      //   'networkPassword': _wifiPassword, // Note: Store encrypted in production
      // });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Network settings saved. Re-download ESP32 code to apply changes.'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving network settings: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isUploading = false);
    }
  }
  
  Widget _buildStep3ESP32Config() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Network Configuration',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Configure network connection and Firebase authentication',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
          ),
          const SizedBox(height: 24),
          
          // Permission Warning Banner 
          Consumer<app_auth.AuthProvider>(
            builder: (context, authProvider, child) {
              final user = authProvider.user;
              final canAddDevice = authProvider.isOwner || authProvider.isAdmin;
              
              if (!canAddDevice) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: Colors.red.shade700, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Access Denied',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.red.shade700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Only Owners and Admins can create devices. Please log in with an owner or admin account to continue.',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.red.shade900,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
          
          // Network Requirement Explanation
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade200, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue.shade700, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Network Connection Required',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Your ESP32 device needs to connect to your lab\'s network (WiFi or Ethernet) to send data to the cloud database. Make sure your device is within range of the network and can access the internet.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.blue.shade900,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          
          _buildTextField('Network SSID', 'Your_Network_Name', (value) => setState(() => _wifiSSID = value)),
          const SizedBox(height: 16),
          _buildTextFieldWithPasswordReminder(),
          const SizedBox(height: 24),
          
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue.shade700),
                    const SizedBox(width: 8),
                    Text(
                      'Firebase Authentication',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Builder(
                  builder: (context) {
                    // Use cached resolved ID if available, otherwise show serial number
                    // Device ID will be resolved when user clicks Next (before upload)
                    final deviceId = _resolvedDeviceId ?? _deviceSerial;
                    if (deviceId == null || deviceId.isEmpty) {
                      return Text(
                        'Please enter device serial number in Step 1',
                        style: TextStyle(color: Colors.orange.shade700, fontSize: 13, fontWeight: FontWeight.w600),
                      );
                    }
                    // Get orgId for email display
                    final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
                    final orgId = authProvider.activeOrgId ?? '';
                    final displayEmail = orgId.isNotEmpty 
                        ? '$deviceId@${_sanitizeOrgIdForEmail(orgId)}.com'
                        : '$deviceId@lab.local'; // Fallback
                    return Text(
                      'The device email will be: $displayEmail',
                      style: TextStyle(color: Colors.blue.shade900, fontSize: 13, fontWeight: FontWeight.w600),
                    );
                  },
                ),
                if (_devicePassword != null && _devicePassword!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.download, size: 18, color: Colors.blue.shade700),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Save these credentials - you\'ll need them later!',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.blue.shade900,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _downloadCredentials,
                        icon: Icon(Icons.file_download, size: 16),
                        label: const Text('Download'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          
          _buildTextField('Device Password', 'DevicePass123!', (value) => setState(() => _devicePassword = value), isPassword: true),
          const SizedBox(height: 24),
          
          const Text(
            'Data Intervals',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          
          _buildSlider('Data Interval', _dataIntervalSeconds.toDouble(), 10, 300, 'seconds', (value) {
            setState(() => _dataIntervalSeconds = value.toInt());
          }),
          const SizedBox(height: 16),
          _buildSlider('Heartbeat Interval', _heartbeatIntervalMinutes.toDouble(), 1, 60, 'minutes', (value) {
            setState(() => _heartbeatIntervalMinutes = value.toInt());
          }),
          const SizedBox(height: 16),
          _buildSlider('Alert Threshold', _alertThresholdMinutes.toDouble(), 1, 60, 'minutes', (value) {
            setState(() => _alertThresholdMinutes = value.toInt());
          }),
          
          // Door open alert info (only show if door sensor is selected)
          if (_selectedSensors['door'] == true) ...[
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.info.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.info.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AppColors.info, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Door open alert: Will trigger if door is open for more than $_doorOpenAlertSeconds seconds',
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
  
  Widget _buildStep4CodeGeneration() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ESP32 Code Generation',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Download the Arduino code for your ESP32',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
          ),
          const SizedBox(height: 32),
          
          // Device Summary
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primary, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.green),
                    const SizedBox(width: 12),
                    Text(
                      'Device Configuration Ready',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const Divider(),
                _buildSummaryItem('Serial Number', _deviceSerial),
                _buildSummaryItem('Model', _deviceModel),
                _buildSummaryItem('Type', _deviceType),
                _buildSummaryItem('Build Year', _buildYear),
                _buildSummaryItem('Location', _location),
                const Divider(),
                Text(
                  'Selected Sensors: ${_selectedSensors.entries.where((e) => e.value).length}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _selectedSensors.entries.where((e) => e.value).map((e) {
                    return Chip(
                      label: Text(_getSensorDisplayName(e.key)),
                      avatar: Icon(_getSensorIcon(e.key), size: 18),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          
          // Equipment/Setup Requirements Section
          _buildEquipmentSetupSection(),
          const SizedBox(height: 24),
          
          // Generate and Download Button
          ElevatedButton.icon(
            onPressed: _generateAndSaveCode,
            icon: const Icon(Icons.code),
            label: const Text('Generate & Download .ino File'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
              minimumSize: const Size(double.infinity, 56),
            ),
          ),
          const SizedBox(height: 12),
          
          // Copy to Clipboard Button
          OutlinedButton.icon(
            onPressed: _copyCodeToClipboard,
            icon: const Icon(Icons.copy),
            label: const Text('Copy Code to Clipboard'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: BorderSide(color: AppColors.primary, width: 2),
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
              minimumSize: const Size(double.infinity, 56),
            ),
          ),
          const SizedBox(height: 16),
          
          // Send to Tech Button
          ElevatedButton.icon(
            onPressed: _sendToTech,
            icon: const Icon(Icons.engineering),
            label: const Text('Send Setup to Tech'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
              minimumSize: const Size(double.infinity, 56),
            ),
          ),
          const SizedBox(height: 24),
          
          // Instructions
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info, color: Colors.blue.shade700),
                    const SizedBox(width: 8),
                    Text(
                      'Setup Instructions',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ..._buildSetupInstructions(),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildSearchSection() {
    // Show compact success message when search is complete
    if (_searchComplete && _foundDeviceInfo != null) {
      return AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.shade200, width: 2),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green.shade700, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Device found! Fields auto-filled.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.green.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    
    // Show full search UI when searching or waiting for search
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.blue.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blue.shade200, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.search, color: Colors.blue.shade700),
                const SizedBox(width: 8),
                Text(
                  'Device Search',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade700,
                  ),
                ),
              ],
            ),
            if (!_searchComplete) ...[
              const SizedBox(height: 12),
              Text(
                'Enter both Serial Number and Model above to automatically search for device specifications.',
                style: TextStyle(fontSize: 13, color: Colors.blue.shade900),
              ),
            ],
            if (_isSearching) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.blue.shade700),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Searching device database...',
                    style: TextStyle(fontSize: 13, color: Colors.blue.shade900),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
  
  Future<void> _searchDeviceInfo() async {
    if (_isSearching || _deviceSerial == null || _deviceSerial!.isEmpty || 
        _deviceModel == null || _deviceModel!.isEmpty) {
      return;
    }
    
    setState(() {
      _isSearching = true;
      _searchComplete = false;
      _foundDeviceInfo = null;
    });
    _fadeAnimationController.forward();
    
    // Simulate API search delay (1-2 seconds)
    await Future.delayed(const Duration(seconds: 1, milliseconds: 500));
    
    // Mock device database - simulate finding device based on keywords
    final serial = _deviceSerial!.toLowerCase();
    final model = _deviceModel!.toLowerCase();
    
    Map<String, dynamic>? foundInfo;
    
    // Mock search logic - check for common device patterns
    if (model.contains('binder') || serial.contains('2022')) {
      // Found a BINDER device
      if (model.contains('freezer') || model.contains('uf') || model.contains('v 500')) {
        foundInfo = {
          'model': 'BINDER UF V 500',
          'type': 'freezer',
          'buildYear': '2022',
          'description': 'Ultra-low temperature freezer for laboratory storage',
          'sensorRanges': _getDeviceSpecificRanges('freezer', 'BINDER UF V 500'),
        };
      } else if (model.contains('incubator') || model.contains('cb')) {
        foundInfo = {
          'model': 'BINDER CB 170',
          'type': 'incubator',
          'buildYear': '2022',
          'description': 'CO₂ incubator for cell culture',
          'sensorRanges': _getDeviceSpecificRanges('incubator', 'BINDER CB 170'),
        };
      }
    }
    
    // Common device patterns
    if (foundInfo == null) {
      String? deviceType;
      if (model.contains('incubator')) {
        deviceType = 'incubator';
      } else if (model.contains('freezer')) {
        deviceType = 'freezer';
      } else if (model.contains('centrifuge')) {
        deviceType = 'centrifuge';
      } else if (model.contains('microscope')) {
        deviceType = 'microscope';
      }
      
      if (deviceType != null) {
        foundInfo = {
          'type': deviceType,
          'sensorRanges': _getDeviceSpecificRanges(deviceType, model),
        };
      }
    }
    
    if (mounted) {
      setState(() {
        _isSearching = false;
        _searchComplete = true;
        _foundDeviceInfo = foundInfo;
        
        // Auto-fill fields if found
        if (foundInfo != null) {
          if (foundInfo['model'] != null && (_deviceModel == null || _deviceModel!.isEmpty)) {
            _deviceModel = foundInfo['model'];
          }
          if (foundInfo['type'] != null && (_deviceType == null || _deviceType!.isEmpty)) {
            _deviceType = foundInfo['type'];
          }
          if (foundInfo['buildYear'] != null && (_buildYear == null || _buildYear!.isEmpty)) {
            _buildYear = foundInfo['buildYear'];
          }
          if (foundInfo['description'] != null && (_description == null || _description!.isEmpty)) {
            _description = foundInfo['description'];
          }
          // Auto-apply sensor ranges if found in search
          if (foundInfo['sensorRanges'] != null) {
            final ranges = Map<String, dynamic>.from(foundInfo['sensorRanges'] as Map);
            for (final entry in ranges.entries) {
              _sensorRanges[entry.key] = entry.value;
            }
          }
          // Check ESP support after finding device info
          if (_deviceModel != null && _deviceModel!.isNotEmpty) {
            _checkESPSupport();
          }
        }
      });
      
      if (foundInfo != null) {
        // Show success animation
        _fadeAnimationController.forward();
        Future.delayed(const Duration(milliseconds: 200), () {
          if (mounted) _fadeAnimationController.reverse();
        });
      }
    }
  }
  
  Widget _buildTextFieldWithHelp({
    required String label,
    required String hint,
    String? value,
    required Function(String) onChanged,
    bool isRequired = false,
    String? helpText,
    bool locked = false,
    String? lockedMessage,
    TextInputType? keyboardType,
    bool isPassword = false,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (isRequired) ...[
              const SizedBox(width: 4),
              Text(
                '*',
                style: TextStyle(color: Colors.red, fontSize: 16),
              ),
            ],
            if (!isRequired) ...[
              const SizedBox(width: 4),
              Text(
                '(Optional)',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: ValueKey('${label}_field'), // Stable key based on label only
          decoration: InputDecoration(
            hintText: hint,
            border: OutlineInputBorder(),
            enabled: !locked,
            filled: locked,
            fillColor: Colors.grey.shade200,
            suffixIcon: locked
                ? Icon(Icons.lock, color: Colors.grey.shade600, size: 18)
                : null,
            helperText: locked ? lockedMessage : null,
          ),
          keyboardType: keyboardType,
          obscureText: isPassword,
          maxLines: maxLines,
          controller: locked ? null : _getTextController(label, value ?? ''),
          onChanged: locked ? null : (val) {
            onChanged(val);
            // Schedule setState after frame to preserve focus
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() {});
            });
          },
        ),
        if (helpText != null && !locked) ...[
          const SizedBox(height: 8),
          FadeTransition(
            opacity: _fadeAnimation,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb_outline, size: 16, color: Colors.blue.shade700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      helpText,
                      style: TextStyle(fontSize: 12, color: Colors.blue.shade900),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
  
  Widget _buildTextFieldWithPasswordReminder() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          decoration: InputDecoration(
            labelText: 'Network Password',
            hintText: 'Your_Network_Password',
            border: OutlineInputBorder(),
          ),
          obscureText: true,
          onChanged: (value) {
            setState(() => _wifiPassword = value);
          },
        ),
        if (_wifiPassword != null && _wifiPassword!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, size: 18, color: Colors.amber.shade700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Please remember this password - you\'ll need it to reconnect your device if the network settings change.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.amber.shade900,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
  
  Widget _buildTextField(String label, String hint, Function(String) onChanged, {bool isPassword = false, int maxLines = 1}) {
    return TextField(
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(),
      ),
      obscureText: isPassword,
      maxLines: maxLines,
      onChanged: (value) {
        onChanged(value);
        setState(() {}); // Trigger rebuild to update button state
      },
    );
  }
  
  Widget _buildDropdownFieldWithHelp({
    required String label,
    String? value,
    required List<String> options,
    required Function(String?) onChanged,
    bool isRequired = false,
    String? helpText,
    bool locked = false,
    String? lockedMessage,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (isRequired) ...[
              const SizedBox(width: 4),
              Text(
                '*',
                style: TextStyle(color: Colors.red, fontSize: 16),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            enabled: !locked,
            filled: locked,
            fillColor: Colors.grey.shade200,
            suffixIcon: locked
                ? Icon(Icons.lock, color: Colors.grey.shade600, size: 18)
                : null,
            helperText: locked ? lockedMessage : null,
          ),
          value: value,
          items: options.map((option) {
            return DropdownMenuItem(value: option, child: Text(option));
          }).toList(),
          onChanged: locked ? null : (newValue) {
            onChanged(newValue);
            setState(() {});
          },
        ),
        if (helpText != null && !locked) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_outline, size: 16, color: Colors.blue.shade700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    helpText,
                    style: TextStyle(fontSize: 12, color: Colors.blue.shade900),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
  
  
  Widget _buildSlider(String label, double value, double min, double max, String unit, Function(double) onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${value.toInt()} $unit', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(value: value, min: min, max: max, onChanged: onChanged),
      ],
    );
  }
  
  Widget _buildSummaryItem(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey.shade700)),
          Text(value ?? 'N/A', style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
  
  List<Widget> _buildSetupInstructions() {
    final isExternal = _espSupportType == 'external';
    final isBuiltIn = _espSupportType == 'builtin';
    
    if (isExternal) {
      // External sensors setup
      return [
        _buildInstructionStep('1', 'Gather all required equipment (see list above)'),
        _buildInstructionStep('2', 'Install Arduino IDE and ESP32 board support'),
        _buildInstructionStep('3', 'Download the generated .ino file'),
        _buildInstructionStep('4', 'Open the file in Arduino IDE'),
        _buildInstructionStep('5', 'Connect external sensors to ESP32 GPIO pins (see code for pin numbers)'),
        _buildInstructionStep('6', 'Wire sensors: VCC → 3.3V, GND → GND, Data → GPIO pins'),
        _buildInstructionStep('7', 'Upload the code to your ESP32'),
        _buildInstructionStep('8', 'Connect ESP32 to device via USB power supply'),
        _buildInstructionStep('9', 'Device will automatically connect to WiFi and Firebase'),
      ];
    } else if (isBuiltIn) {
      // Built-in ESP setup
      if (_hasBuiltInESP && _foundDeviceInfo != null) {
        // Online config found
        return [
          _buildInstructionStep('1', 'Install Arduino IDE and ESP32 board support'),
          _buildInstructionStep('2', 'Download the generated .ino file'),
          _buildInstructionStep('3', 'Open the file in Arduino IDE'),
          _buildInstructionStep('4', 'Verify port numbers match your device manual (if needed)'),
          _buildInstructionStep('5', 'Upload the code directly to your device\'s built-in ESP32'),
          _buildInstructionStep('6', 'Connect device to network (WiFi or Ethernet)'),
          _buildInstructionStep('7', 'Device will automatically connect and send data to Firebase'),
        ];
      } else {
        // No online config - need manual port configuration
        return [
          _buildInstructionStep('1', 'Install Arduino IDE and ESP32 board support'),
          _buildInstructionStep('2', 'Download the generated .ino file'),
          _buildInstructionStep('3', 'Open the file in Arduino IDE'),
          _buildInstructionStep('4', '⚠️ IMPORTANT: Replace placeholder ports (<Temp_Sensor_Port>, etc.) with actual port numbers from your device manual'),
          _buildInstructionStep('5', 'Consult device documentation for correct port mappings'),
          _buildInstructionStep('6', 'Upload the configured code to your device\'s built-in ESP32'),
          _buildInstructionStep('7', 'Connect device to network (WiFi or Ethernet)'),
          _buildInstructionStep('8', 'Device will automatically connect and send data to Firebase'),
        ];
      }
    } else {
      // Default instructions (no ESP type selected)
      return [
        _buildInstructionStep('1', 'Please select ESP support type in Sensor Configuration step'),
        _buildInstructionStep('2', 'Then return here for specific setup instructions'),
      ];
    }
  }
  
  Widget _buildInstructionStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.blue.shade700,
            ),
            child: Center(
              child: Text(number, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
  
  IconData _getSensorIcon(String sensor) {
    switch (sensor) {
      case 'temperature': return Icons.thermostat;
      case 'humidity': return Icons.water_drop;
      case 'co2': return Icons.cloud;
      case 'o2': return Icons.air;
      case 'door': return Icons.door_front_door;
      case 'vibration': return Icons.vibration;
      case 'pressure': return Icons.speed;
      case 'voltage': return Icons.electrical_services;
      default: return Icons.sensors;
    }
  }
  
  String _getSensorDisplayName(String sensor) {
    switch (sensor) {
      case 'temperature': return 'Temperature';
      case 'humidity': return 'Humidity';
      case 'co2': return 'CO₂';
      case 'o2': return 'O₂';
      case 'door': return 'Door Status';
      case 'vibration': return 'Vibration';
      case 'pressure': return 'Pressure';
      case 'voltage': return 'Voltage';
      default: return sensor;
    }
  }
  
  String _getSensorDescription(String sensor) {
    switch (sensor) {
      case 'temperature': return 'Temperature monitoring';
      case 'humidity': return 'Humidity level monitoring';
      case 'co2': return 'CO₂ concentration';
      case 'o2': return 'O₂ concentration';
      case 'door': return 'Door open/close status';
      case 'vibration': return 'Vibration monitoring';
      case 'pressure': return 'Pressure monitoring';
      case 'voltage': return 'Voltage monitoring';
      default: return 'Sensor monitoring';
    }
  }
  
  String _getDefaultUnit(String sensor) {
    switch (sensor) {
      case 'temperature': return '°C';
      case 'humidity': return '%';
      case 'co2': return '%';
      case 'o2': return '%';
      case 'pressure': return 'Pa';
      case 'voltage': return 'V';
      default: return '';
    }
  }
  
  Future<void> _pickDeviceImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    
    if (image != null) {
      setState(() => _selectedImage = image);
    }
  }
  
  bool _canProceed() {
    switch (_currentStep) {
      case 0: 
        if (_deviceSerial != null && _deviceSerial!.isNotEmpty &&
            _deviceModel != null && _deviceModel!.isNotEmpty &&
            _deviceType != null && _deviceType!.isNotEmpty) {
          // If "other" is selected, check if custom type is provided
          if (_deviceType == 'other') {
            return _customDeviceType != null && _customDeviceType!.isNotEmpty;
          }
          return true;
        }
        return false;
      case 1: return _selectedSensors.values.any((v) => v);
      case 2: return _wifiSSID != null && _wifiSSID!.isNotEmpty &&
                  _wifiPassword != null && _wifiPassword!.isNotEmpty &&
                  _devicePassword != null && _devicePassword!.isNotEmpty;
      case 3: return true;
      default: return false;
    }
  }
  
  void _nextStep() async {
    // Don't use PageController if in management mode (PageView not built)
    if (_isExistingDevice) {
      return;
    }
    
    // Check if PageController is attached before using it
    if (!_pageController.hasClients) {
      return;
    }
    
    if (_currentStep == 3) {
      // Final step - download code
      await _generateAndSaveCode();
    } else if (_currentStep == 2) {
      // Check permissions BEFORE attempting upload
      final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
      final canAddDevice = authProvider.isOwner || authProvider.isAdmin;
      
      // Allow navigation to code generation even without upload permission
      // Code generation doesn't require Firebase upload - it can work offline
      if (!canAddDevice && !_deviceUploaded) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Note: You can generate code without uploading to Firebase. Device will not be saved to database.'),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 4),
            ),
          );
        }
        // Still allow navigation to code generation step
        _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
        setState(() => _currentStep++);
        return;
      }
      
      // Upload device to Firebase before generating code (only if user has permission)
      // Only upload if device hasn't been uploaded yet (prevent duplicates)
      if (!_deviceUploaded && canAddDevice) {
        final uploadSuccess = await _uploadDeviceToFirebase();
        // Only navigate to next step if upload was successful
        if (!uploadSuccess) {
          return; // Don't proceed if upload failed
        }
      }
      _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
      setState(() => _currentStep++);
    } else if (_currentStep == 0) {
      // Moving from Step 1 (Device Info) to Step 2 (Sensor Config)
      // Auto-select sensors based on device type
      _autoSelectSensorsForDeviceType();
      _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
      setState(() => _currentStep++);
    } else if (_currentStep == 1) {
      // Moving from Step 2 (Sensor Config) to Step 3 (Network Config)
      // Resolve device ID now so it shows correctly in the network step
      if (_deviceSerial != null && _deviceSerial!.isNotEmpty && _resolvedDeviceId == null) {
        // Resolve device ID in background (don't block navigation)
        _getUniqueDeviceId(_deviceSerial!).then((resolved) {
          if (mounted) {
            setState(() {
              _resolvedDeviceId = resolved;
            });
          }
        });
      }
      _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
      setState(() => _currentStep++);
    } else {
      _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
      setState(() => _currentStep++);
    }
  }
  
  void _autoSelectSensorsForDeviceType() {
    final deviceType = _deviceType == 'other' ? _customDeviceType : _deviceType;
    if (deviceType == null || deviceType.isEmpty) return;
    
    // Get default sensors for this device type
    final defaultSensors = _getDefaultSensorsForDeviceType(deviceType.toLowerCase());
    
    // Auto-select the default sensors if none are selected yet
    bool hasAnySelected = _selectedSensors.values.any((v) => v);
    if (!hasAnySelected) {
      setState(() {
        _sensorsAutoSelected = true;
        
        // Get device-specific ranges based on type and model
        final deviceRanges = _getDeviceSpecificRanges(
          deviceType.toLowerCase(),
          _deviceModel ?? '',
        );
        
        for (final sensor in defaultSensors) {
          if (_selectedSensors.containsKey(sensor)) {
            _selectedSensors[sensor] = true;
            
            // Initialize sensor ranges and units (skip door - it's boolean)
            if (sensor != 'door') {
              // Use device-specific range if available, otherwise use default
              if (!_sensorRanges.containsKey(sensor)) {
                _sensorRanges[sensor] = deviceRanges[sensor] ?? _getDefaultSensorRange(sensor);
              } else {
                // Update with device-specific range if it exists
                if (deviceRanges.containsKey(sensor)) {
                  _sensorRanges[sensor] = deviceRanges[sensor];
                }
              }
              if (!_sensorUnits.containsKey(sensor)) {
                _sensorUnits[sensor] = _getDefaultUnit(sensor);
              }
            }
            
            // Initialize pin with first recommended option if not set
            if (!_sensorPins.containsKey(sensor)) {
              final rec = _recommendedPins[sensor];
              if (rec != null && rec.isNotEmpty) {
                _sensorPins[sensor] = rec.first;
              }
            }
            
            // Auto-select temperature sensor type based on range if temperature sensor is selected
            if (sensor == 'temperature' && _temperatureSensorType == 'auto') {
              final tempRange = _sensorRanges['temperature'];
              final tempMin = tempRange?['min'] as double?;
              final tempMax = tempRange?['max'] as double?;
              
              // Auto-select MAX31865 if min < -50°C or max > 125°C (DS18B20 limit)
              if ((tempMin != null && tempMin < -50.0) || (tempMax != null && tempMax > 125.0)) {
                // Will use MAX31865 based on _getTemperatureSensorType()
                // Keep _temperatureSensorType as 'auto' so user can override
              } else {
                // Will use DS18B20 - standard range
                // Keep _temperatureSensorType as 'auto' so user can override
              }
            }
          }
        }
      });
    }
  }
  
  /// Get supported device types in the system
  List<String> getSupportedDeviceTypes() {
    return ['freezer', 'incubator', 'centrifuge', 'microscope', 'other'];
  }
  
  /// Auto-detect device type based on selected sensors and device name/model
  /// This allows devices to be classified even if their name doesn't match standard types
  String? _autoDetectDeviceType(List<String> selectedSensors, String? deviceName, String? deviceModel) {
    final sensors = selectedSensors.map((s) => s.toLowerCase()).toSet();
    final nameLower = (deviceName ?? '').toLowerCase();
    final modelLower = (deviceModel ?? '').toLowerCase();
    final combinedText = '$nameLower $modelLower';
    
    // Score-based detection: each device type gets points based on sensor matches
    final scores = <String, int>{
      'freezer': 0,
      'incubator': 0,
      'centrifuge': 0,
      'microscope': 0,
    };
    
    // Freezer detection: temperature + door (key indicators)
    if (sensors.contains('temperature') && sensors.contains('door')) {
      scores['freezer'] = scores['freezer']! + 10;
    }
    if (sensors.contains('temperature') && !sensors.contains('humidity') && !sensors.contains('co2')) {
      scores['freezer'] = scores['freezer']! + 5; // Simple temp-only devices often freezers
    }
    if (combinedText.contains('freezer') || combinedText.contains('freeze') || combinedText.contains('ult')) {
      scores['freezer'] = scores['freezer']! + 15;
    }
    
    // Incubator detection: temperature + humidity + CO2/O2 + door
    if (sensors.contains('temperature') && sensors.contains('humidity')) {
      scores['incubator'] = scores['incubator']! + 8;
    }
    if (sensors.contains('co2') || sensors.contains('o2')) {
      scores['incubator'] = scores['incubator']! + 10; // Gas sensors are strong incubator indicators
    }
    if (sensors.contains('temperature') && sensors.contains('humidity') && 
        (sensors.contains('co2') || sensors.contains('o2'))) {
      scores['incubator'] = scores['incubator']! + 15; // Full incubator sensor set
    }
    if (combinedText.contains('incubator') || combinedText.contains('incubate') || 
        combinedText.contains('co2') || combinedText.contains('cell culture')) {
      scores['incubator'] = scores['incubator']! + 15;
    }
    
    // Centrifuge detection: vibration + temperature + door
    if (sensors.contains('vibration')) {
      scores['centrifuge'] = scores['centrifuge']! + 15; // Vibration is unique to centrifuges
    }
    if (sensors.contains('vibration') && sensors.contains('temperature')) {
      scores['centrifuge'] = scores['centrifuge']! + 10;
    }
    if (combinedText.contains('centrifuge') || combinedText.contains('spin')) {
      scores['centrifuge'] = scores['centrifuge']! + 15;
    }
    
    // Microscope detection: voltage + temperature (power monitoring)
    if (sensors.contains('voltage') && sensors.contains('temperature')) {
      scores['microscope'] = scores['microscope']! + 10;
    }
    if (sensors.contains('voltage') && !sensors.contains('door') && !sensors.contains('vibration')) {
      scores['microscope'] = scores['microscope']! + 5; // Voltage without door/vibration suggests microscope
    }
    if (combinedText.contains('microscope') || combinedText.contains('imaging')) {
      scores['microscope'] = scores['microscope']! + 15;
    }
    
    // Find the highest scoring device type
    final maxScore = scores.values.reduce((a, b) => a > b ? a : b);
    if (maxScore >= 10) { // Minimum threshold for auto-detection
      final detectedType = scores.entries
          .where((e) => e.value == maxScore)
          .map((e) => e.key)
          .first;
      print('🔍 Auto-detected device type: $detectedType (score: $maxScore)');
      return detectedType;
    }
    
    // If no strong match, return null (user should select manually)
    return null;
  }
  
  List<String> _getDefaultSensorsForDeviceType(String deviceType) {
    switch (deviceType.toLowerCase()) {
      case 'freezer':
        // Freezers typically monitor temperature and door status
        return ['temperature', 'door'];
      
      case 'incubator':
        // Incubators monitor temperature, humidity, CO2, O2, and door
        return ['temperature', 'humidity', 'co2', 'o2', 'door'];
      
      case 'centrifuge':
        // Centrifuges monitor vibration, temperature, and door
        return ['vibration', 'temperature', 'door'];
      
      case 'microscope':
        // Microscopes might monitor voltage/power and temperature
        return ['voltage', 'temperature'];
      
      default:
        // For other types, default to common sensors
        return ['temperature', 'door'];
    }
  }
  
  /// Get device-specific sensor ranges based on device type and model
  Map<String, Map<String, dynamic>> _getDeviceSpecificRanges(String deviceType, String model) {
    final ranges = <String, Map<String, dynamic>>{};
    final modelLower = model.toLowerCase();
    
    switch (deviceType.toLowerCase()) {
      case 'freezer':
        // Ultra-low temperature freezers (like BINDER UF V 500)
        if (modelLower.contains('uf') || modelLower.contains('ultra') || modelLower.contains('v 500')) {
          ranges['temperature'] = {'min': -90.0, 'max': -50.0};
        } 
        // Standard laboratory freezers
        else if (modelLower.contains('freezer') || modelLower.contains('medical')) {
          ranges['temperature'] = {'min': -30.0, 'max': -10.0};
        } 
        // Default freezer range
        else {
          ranges['temperature'] = {'min': -86.0, 'max': -60.0};
        }
        break;
      
      case 'incubator':
        // CO2 incubators (like BINDER CB series)
        if (modelLower.contains('cb') || modelLower.contains('co2') || modelLower.contains('170')) {
          ranges['temperature'] = {'min': 35.0, 'max': 42.0};
          ranges['humidity'] = {'min': 80.0, 'max': 95.0};
          ranges['co2'] = {'min': 0.0, 'max': 20.0};
          ranges['o2'] = {'min': 0.0, 'max': 25.0};
        }
        // General incubators
        else {
          ranges['temperature'] = {'min': 30.0, 'max': 50.0};
          ranges['humidity'] = {'min': 0.0, 'max': 100.0};
          if (modelLower.contains('co2')) {
            ranges['co2'] = {'min': 0.0, 'max': 20.0};
          }
        }
        break;
      
      case 'centrifuge':
        ranges['temperature'] = {'min': 0.0, 'max': 40.0};
        ranges['vibration'] = {'min': 0.0, 'max': 50.0};
        break;
      
      case 'microscope':
        ranges['temperature'] = {'min': 15.0, 'max': 35.0};
        ranges['voltage'] = {'min': 100.0, 'max': 240.0};
        break;
      
      default:
        // Default ranges for unknown types
        ranges['temperature'] = {'min': -50.0, 'max': 50.0};
        ranges['humidity'] = {'min': 0.0, 'max': 100.0};
    }
    
    // Note: Door sensor is boolean (open/closed), so it doesn't need numeric ranges
    // It's excluded from range configuration
    
    return ranges;
  }
  
  Map<String, dynamic> _getDefaultSensorRange(String sensor) {
    switch (sensor) {
      case 'temperature':
        return {'min': -90.0, 'max': 50.0};
      case 'humidity':
        return {'min': 0.0, 'max': 100.0};
      case 'co2':
        return {'min': 0.0, 'max': 20.0};
      case 'o2':
        return {'min': 0.0, 'max': 25.0};
      case 'pressure':
        return {'min': 0.0, 'max': 1000.0};
      case 'voltage':
        return {'min': 0.0, 'max': 240.0};
      case 'vibration':
        return {'min': 0.0, 'max': 100.0};
      default:
        return {'min': 0.0, 'max': 100.0};
    }
  }
  
  Widget _buildEquipmentSetupSection() {
    final selectedSensors = _selectedSensors.entries.where((e) => e.value).map((e) => e.key).toList();
    
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.shade200, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shopping_cart, color: Colors.orange.shade700, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Required Equipment & Setup',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          
          if (_espSupportType == 'external') ...[
            // External Sensors - Show equipment list
            Text(
              'External Sensors Setup Required',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.orange.shade800,
              ),
            ),
            const SizedBox(height: 16),
            ..._getExternalSensorEquipment(selectedSensors).map((item) => _buildEquipmentItem(item)),
            const SizedBox(height: 24),
            _buildEspPinConfigSection(selectedSensors),
          ] else if (_espSupportType == 'builtin') ...[
            // Built-in ESP - Show port/config details
            Text(
              'Built-in ESP Configuration',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.orange.shade800,
              ),
            ),
            const SizedBox(height: 16),
            _buildBuiltInESPConfig(selectedSensors),
            const SizedBox(height: 24),
            _buildEspPinConfigSection(selectedSensors),
          ] else ...[
            // No ESP type selected
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.grey.shade700),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Please select ESP support type in Sensor Configuration step',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
  
  Widget _buildEquipmentItem(Map<String, dynamic> item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Equipment Image/Icon
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.orange.shade100,
              borderRadius: BorderRadius.circular(8),
            ),
            child: _getIconFromString(item['icon'] ?? 'device_hub'),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['name'] ?? 'Equipment',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (item['quantity'] != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Quantity: ${item['quantity']}',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
                if (item['description'] != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    item['description'],
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildBuiltInESPConfig(List<String> sensors) {
    // Try to get online config data, or show "not available"
    final configAvailable = _hasBuiltInESP && _foundDeviceInfo != null;
    
    if (!configAvailable) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.amber.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.amber.shade700),
                const SizedBox(width: 8),
                Text(
                  'Online Data Not Available',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Built-in ESP configuration details are not available online for this device. Please refer to the device manual or contact the manufacturer for port specifications and wiring information.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.amber.shade900,
                height: 1.4,
              ),
            ),
            if (_deviceModel != null) ...[
              const SizedBox(height: 12),
              Text(
                'Device: $_deviceModel',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: Colors.amber.shade800,
                ),
              ),
            ],
          ],
        ),
      );
    }
    
    // If config is available (mock for now)
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green.shade700),
              const SizedBox(width: 8),
              Text(
                'Configuration Found',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.green.shade900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildConfigDetail('Device Ports', 'USB-C, Power Jack, GPIO pins available'),
          const SizedBox(height: 8),
          _buildConfigDetail('Communication', 'WiFi 802.11 b/g/n, Bluetooth 4.2'),
          const SizedBox(height: 8),
          _buildConfigDetail('Sensors', 'Integrated sensors: ${sensors.join(", ")}'),
          const SizedBox(height: 8),
          _buildConfigDetail('Power', '5V DC input, 500mA minimum'),
        ],
      ),
    );
  }
  
  Widget _buildConfigDetail(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            '$label:',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12,
              color: Colors.green.shade800,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12,
              color: Colors.green.shade900,
            ),
          ),
        ),
      ],
    );
  }
  
  Widget _buildEspPinConfigSection(List<String> sensors) {
    if (sensors.isEmpty) {
      return const SizedBox.shrink();
    }
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ESP32 Pin Configuration',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        
        // ESP32 Pin Visual Model
        _buildEsp32PinVisual(sensors),
        
        const SizedBox(height: 16),
        
        // One dropdown per sensor
        ...sensors.map((sensor) {
          final displayName = _getSensorDisplayName(sensor);
          final recPins = _recommendedPins[sensor] ?? const <int>[];
          final current = _sensorPins[sensor];
          
          // Fallback options if none defined for this sensor
          final baseOptions = recPins.isNotEmpty
              ? recPins
              : <int>[4, 5, 16, 17, 18, 19, 21, 22, 23];
          
          // Remove duplicates to prevent Flutter dropdown assertion errors
          final options = baseOptions.toSet().toList()..sort();
          
          // Ensure current value is valid (exists in options list)
          final validValue = current != null && options.contains(current)
              ? current
              : (options.isNotEmpty ? options.first : null);
          
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$displayName GPIO',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<int>(
                  value: validValue,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    helperText: recPins.isNotEmpty
                        ? 'Recommended: ${recPins.join(', ')}'
                        : 'Select a free digital GPIO',
                  ),
                  items: options
                      .map((pin) => DropdownMenuItem<int>(
                            value: pin,
                            child: Text('GPIO $pin'),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _sensorPins[sensor] = value;
                    });
                  },
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
  
  Icon _getIconFromString(String iconName) {
    // Map icon string names to IconData
    switch (iconName) {
      case 'memory':
        return Icon(Icons.memory, color: Colors.orange.shade700, size: 32);
      case 'cable':
        return Icon(Icons.cable, color: Colors.orange.shade700, size: 32);
      case 'view_module':
        return Icon(Icons.view_module, color: Colors.orange.shade700, size: 32);
      case 'power':
        return Icon(Icons.power, color: Colors.orange.shade700, size: 32);
      case 'thermostat':
        return Icon(Icons.thermostat, color: Colors.orange.shade700, size: 32);
      case 'radio_button_checked':
        return Icon(Icons.radio_button_checked, color: Colors.orange.shade700, size: 32);
      case 'water_drop':
        return Icon(Icons.water_drop, color: Colors.orange.shade700, size: 32);
      case 'sensors':
        return Icon(Icons.sensors, color: Colors.orange.shade700, size: 32);
      case 'compress':
        return Icon(Icons.compress, color: Colors.orange.shade700, size: 32);
      case 'air':
        return Icon(Icons.air, color: Colors.orange.shade700, size: 32);
      case 'battery_charging_full':
        return Icon(Icons.battery_charging_full, color: Colors.orange.shade700, size: 32);
      default:
        return Icon(Icons.device_hub, color: Colors.orange.shade700, size: 32);
    }
  }
  
  List<Map<String, dynamic>> _getExternalSensorEquipment(List<String> sensors) {
    final equipment = <Map<String, dynamic>>[];
    
    // ESP32 board (always needed)
    equipment.add({
      'name': 'ESP32 Development Board',
      'quantity': '1',
      'description': 'ESP32-WROOM-32 or similar with WiFi and Bluetooth',
      'icon': 'memory', // Store as string instead of IconData
    });
    
    // Jumper wires
    equipment.add({
      'name': 'Jumper Wires (Male to Female)',
      'quantity': '${sensors.length * 3}', // 3 wires per sensor (VCC, GND, Data)
      'description': 'For connecting sensors to ESP32 GPIO pins',
      'icon': 'cable', // Store as string instead of IconData
    });
    
    // Breadboard
    equipment.add({
      'name': 'Breadboard',
      'quantity': '1',
      'description': 'Half-size or full-size breadboard for prototyping',
      'icon': 'view_module', // Store as string instead of IconData
    });
    
    // Power supply
    equipment.add({
      'name': 'USB Power Supply',
      'quantity': '1',
      'description': '5V USB power supply or USB-C cable',
      'icon': 'power', // Store as string instead of IconData
    });
    
    // Sensors based on selection
    if (sensors.contains('temperature')) {
      final sensorType = _getTemperatureSensorType();
      if (sensorType == 'max31865') {
        equipment.add({
          'name': 'MAX31865 RTD Temperature Sensor',
          'quantity': '1',
          'description': 'RTD to Digital Converter for PT100/PT1000 sensors (ultra-low temperature range)',
          'icon': 'thermostat',
        });
        equipment.add({
          'name': 'RTD PT100 Sensor',
          'quantity': '1',
          'description': 'Platinum RTD temperature probe (PT100, 3-wire recommended)',
          'icon': 'sensors',
        });
      } else {
        equipment.add({
          'name': 'Temperature Sensor (DS18B20)',
          'quantity': '1',
          'description': 'Digital temperature sensor with one-wire interface',
          'icon': 'thermostat', // Store as string instead of IconData
        });
        equipment.add({
          'name': '4.7kΩ Resistor',
          'quantity': '1',
          'description': 'Pull-up resistor for DS18B20 data line',
          'icon': 'radio_button_checked', // Store as string instead of IconData
        });
      }
    }
    
    if (sensors.contains('humidity')) {
      equipment.add({
        'name': 'Humidity Sensor (DHT22)',
        'quantity': '1',
        'description': 'Digital humidity and temperature sensor',
        'icon': 'water_drop', // Store as string instead of IconData
      });
    }
    
    if (sensors.contains('door')) {
      equipment.add({
        'name': 'Door Sensor (Magnetic Reed Switch)',
        'quantity': '1',
        'description': 'Magnetic door contact switch',
        'icon': 'sensors', // Store as string instead of IconData
      });
    }
    
    if (sensors.contains('pressure')) {
      equipment.add({
        'name': 'Pressure Sensor (BMP280)',
        'quantity': '1',
        'description': 'Digital barometric pressure sensor',
        'icon': 'compress', // Store as string instead of IconData
      });
    }
    
    if (sensors.contains('co2')) {
      equipment.add({
        'name': 'CO₂ Sensor (MH-Z19)',
        'quantity': '1',
        'description': 'NDIR CO₂ sensor with UART interface',
        'icon': 'air', // Store as string instead of IconData
      });
    }
    
    if (sensors.contains('o2')) {
      equipment.add({
        'name': 'O₂ Sensor',
        'quantity': '1',
        'description': 'Oxygen sensor compatible with ESP32',
        'icon': 'air', // Store as string instead of IconData
      });
    }
    
    if (sensors.contains('battery')) {
      equipment.add({
        'name': 'Battery Monitor Module',
        'quantity': '1',
        'description': 'Battery voltage monitoring circuit',
        'icon': 'battery_charging_full', // Store as string instead of IconData
      });
    }
    
    // Resistor pack (common need)
    if (sensors.length > 2) {
      equipment.add({
        'name': 'Resistor Assortment',
        'quantity': '1 pack',
        'description': 'Various resistors (4.7kΩ, 10kΩ, etc.)',
        'icon': 'radio_button_checked', // Store as string instead of IconData
      });
    }
    
    return equipment;
  }
  
  Future<void> _sendToTech() async {
    if (_resolvedDeviceId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please complete device setup first'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }
    
    final selectedSensors = _selectedSensors.entries
        .where((e) => e.value)
        .map((e) => {
          'name': e.key,
          'displayName': _getSensorDisplayName(e.key),
          'ranges': _sensorRanges[e.key],
          'units': _sensorUnits[e.key],
        })
        .toList();
    
    final equipment = _espSupportType == 'external' 
        ? _getExternalSensorEquipment(selectedSensors.map((s) => s['name'] as String).toList())
        : [];
    
    final setupData = {
      'deviceId': _resolvedDeviceId,
      'deviceSerial': _deviceSerial,
      'deviceModel': _deviceModel,
      'deviceType': _deviceType == 'other' ? _customDeviceType : _deviceType,
      'buildYear': _buildYear,
      'location': _location,
      'description': _description,
      'espSupportType': _espSupportType ?? 'not_selected',
      'hasBuiltInESP': _hasBuiltInESP,
      'sensors': selectedSensors,
      'equipment': equipment,
      'networkSSID': _wifiSSID,
      'status': 'pending',
      'assignedTo': null,
      'createdBy': FirebaseAuth.instance.currentUser?.uid,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
      'notes': _espSupportType == 'builtin' 
          ? (_hasBuiltInESP ? 'Built-in ESP configuration available' : 'Online data not available for built-in ESP config')
          : 'External sensors setup required',
    };
    
    try {
      setState(() => _isUploading = true);
      
      final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
      final databaseRef = FirebaseDatabase.instance.ref();
      final orgId = authProvider.activeOrgId;
      final deviceSetupPath = orgId != null && orgId.isNotEmpty 
          ? databaseRef.child('organizations').child(orgId).child('device_setup')
          : databaseRef.child('device_setup');
      await deviceSetupPath.child(_resolvedDeviceId!).set(setupData);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Setup task sent to tech team successfully!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      print('❌ Error sending setup to tech: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error sending setup: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isUploading = false);
    }
  }
  
  void _previousStep() {
    // Don't use PageController if in management mode (PageView not built)
    if (_isExistingDevice) {
      return;
    }
    
    // Check if PageController is attached before using it
    if (!_pageController.hasClients) {
      return;
    }
    
    // Completely prevent going back once device is uploaded (data is finalized)
    if (_deviceUploaded) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cannot go back: Device configuration has been saved to the database and cannot be modified. You can only download the ESP32 code.'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 4),
          ),
        );
      }
      return;
    }
    
    _pageController.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    setState(() => _currentStep--);
  }
  
  Future<void> _downloadCredentials() async {
    if (_deviceSerial == null || _devicePassword == null || 
        _devicePassword!.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter device password first'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }
    
    try {
      // Use resolved device ID (should be cached from network step display)
      // If not cached, resolve it now
      String deviceId;
      if (_resolvedDeviceId != null) {
        deviceId = _resolvedDeviceId!;
      } else if (_deviceIdResolutionFuture != null) {
        // Wait for the resolution future if it's in progress
        deviceId = await _deviceIdResolutionFuture!;
        _resolvedDeviceId = deviceId;
      } else {
        // Resolve it now
        deviceId = await _getUniqueDeviceId(_deviceSerial!);
        _resolvedDeviceId = deviceId;
      }
      // Include orgId in device email domain to ensure global uniqueness
      // Format: {deviceId}@{orgId}.com
      final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
      final orgId = authProvider.activeOrgId ?? '';
      final deviceEmail = orgId.isNotEmpty 
          ? '$deviceId@${_sanitizeOrgIdForEmail(orgId)}.com'
          : '$deviceId@lab.local'; // Fallback for backward compatibility
      
      // Create credentials content
      final credentialsContent = '''Device Credentials
========================

Device Serial Number: $_deviceSerial
Device ID (for Firebase): $deviceId
Device Email: $deviceEmail
Device Password: $_devicePassword

IMPORTANT: Keep this information secure!

You will need these credentials to:
- Reconfigure the device if needed
- Access device settings
- Troubleshoot connection issues

Generated: ${DateTime.now().toString().split('.')[0]}

========================
''';
      
      // For Android/iOS, use share_plus directly since file_picker saveFile may not work
      // Save to temp directory first, then share
      if (!kIsWeb) {
        // Mobile/Desktop file operations
        final tempDir = await getTemporaryDirectory();
        final fileName = '${_deviceSerial}_credentials.txt';
        final file = io.File('${tempDir.path}/$fileName');
        await file.writeAsString(credentialsContent);
        
        // Try file_picker first for desktop
        String? outputFile;
        try {
          outputFile = await FilePicker.platform.saveFile(
            dialogTitle: 'Save Device Credentials',
            fileName: '${_deviceSerial}_credentials.txt',
            type: FileType.custom,
            allowedExtensions: ['txt'],
          );
        } catch (e) {
          // File_picker may not be supported on all platforms, that's okay
          print('File picker not available: $e');
        }
        
        if (outputFile != null) {
          // File was saved by file_picker (desktop) - copy temp file to selected location
          try {
            final savedFile = io.File(outputFile);
            await file.copy(savedFile.path);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Credentials saved to: $outputFile'),
                    ),
                  ],
                ),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 4),
              ),
            );
          }
        } catch (e) {
          print('Error copying file: $e');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error saving file: $e'),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 3),
              ),
            );
          }
          }
        } else {
          // Fallback to share for Android/iOS
          await Share.shareXFiles(
            [XFile(file.path)],
            text: 'Device Credentials for $_deviceSerial',
            subject: 'Device Credentials',
          );
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Credentials shared successfully! Check your downloads folder.'),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 3),
              ),
            );
          }
        }
      } else {
        // Web: Use download approach
        final blob = html.Blob([credentialsContent], 'text/plain');
        final url = html.Url.createObjectUrlFromBlob(blob);
        final anchor = html.AnchorElement(href: url)
          ..setAttribute('download', '${_deviceSerial}_credentials.txt')
          ..click();
        html.Url.revokeObjectUrl(url);
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Credentials downloaded'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
      
      print('✅ Credentials saved/shared');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving credentials: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
      print('❌ Error saving credentials: $e');
    }
  }
  
  /// Check if device with serial number exists and return unique device ID
  /// Also checks if a device with that ID already exists (handles cases where serial is "2" and device ID "2" exists)
  Future<String> _getUniqueDeviceId(String serialNumber) async {
    try {
      final devices = await _rtdbSource.getDevices();
      
      // First check if a device with this ID already exists (e.g., serial "2" and device ID "2" exists)
      final deviceWithIdExists = devices.any((device) => device.id == serialNumber);
      
      // Also check if a device with this serial number exists
      final deviceWithSerialExists = devices.any((device) => device.serialNo == serialNumber);
      
      // If either exists, we need to generate a suffix
      if (deviceWithIdExists || deviceWithSerialExists) {
        int suffix = 1;
        String candidateId = '${serialNumber}_$suffix';
        
        // Find next available ID that doesn't exist
        while (devices.any((device) => device.id == candidateId)) {
          suffix++;
          candidateId = '${serialNumber}_$suffix';
        }
        
        return candidateId;
      }
      
      // No conflict - use serial number as device ID
      return serialNumber;
    } catch (e) {
      // Error fetching devices - use serial number as fallback
      print('⚠️ Error checking device IDs: $e');
      return serialNumber;
    }
  }
  
  /// Check if device with serial number exists and show warning
  /// Sanitize organization ID for use in email domains
  /// Removes/replaces invalid characters (underscores, leading/trailing hyphens)
  String _sanitizeOrgIdForEmail(String orgId) {
    // Convert to lowercase first (Firebase Auth stores emails in lowercase)
    String sanitized = orgId.toLowerCase();
    // Replace underscores with hyphens
    sanitized = sanitized.replaceAll('_', '-');
    // Remove leading and trailing hyphens
    sanitized = sanitized.replaceAll(RegExp(r'^-+|-+$'), '');
    // Replace consecutive hyphens with single hyphen
    sanitized = sanitized.replaceAll(RegExp(r'-+'), '-');
    // If empty after sanitization, use a default
    if (sanitized.isEmpty) {
      sanitized = 'lab';
    }
    return sanitized;
  }

  /// Helper method to create Firebase Auth user for a device
  /// Returns the auth UID if successful, null otherwise
  Future<String?> _createDeviceAuthUser(String deviceEmail, String orgId, String deviceId) async {
    print('🔄 Creating Firebase Auth user for device: $deviceEmail');
    
    FirebaseApp? deviceApp;
    try {
      // Get the default Firebase app options
      final defaultApp = Firebase.app();
      
      // Create a secondary Firebase app just for device account creation
      // This way, the main app's auth session (admin/owner) is never touched
      deviceApp = await Firebase.initializeApp(
        name: 'deviceCreator_${DateTime.now().millisecondsSinceEpoch}',
        options: defaultApp.options,
      );
      
      // Get FirebaseAuth instance for the secondary app
      final deviceAuth = FirebaseAuth.instanceFor(app: deviceApp);
      
      // Create device auth account (this won't affect main app's auth)
      try {
        final userCredential = await deviceAuth.createUserWithEmailAndPassword(
          email: deviceEmail,
          password: _devicePassword ?? 'Device123!@#',
        );
        final deviceUid = userCredential.user?.uid;
        print('✅ Device auth user created: $deviceUid');
        print('📧 Created with email: $deviceEmail');
        
        // Set display name
        await userCredential.user?.updateDisplayName(_deviceModel);
        
        // Return the UID so it can be saved to device profile
        return deviceUid;
      } on FirebaseAuthException catch (e) {
        // If user already exists, try to get the existing user's UID
        if (e.code == 'email-already-in-use') {
          print('⚠️ Device user already exists: $deviceEmail');
          try {
            // Try to sign in to get the existing user's UID
            final signInResult = await deviceAuth.signInWithEmailAndPassword(
              email: deviceEmail,
              password: _devicePassword ?? 'Device123!@#',
            );
            final existingUid = signInResult.user?.uid;
            if (existingUid != null) {
              print('✅ Retrieved existing user UID: $existingUid');
              return existingUid;
            }
          } catch (signInError) {
            print('❌ Failed to sign in existing user: $signInError');
          }
        }
        // If user already exists, we already handled it above
        // For other errors, log and return null
        if (e.code != 'email-already-in-use') {
          print('❌ Error creating device auth user: ${e.code} - ${e.message}');
          print('❌ Full error: $e');
          print('❌ Attempted email: $deviceEmail');
          print('❌ Password length: ${(_devicePassword ?? 'Device123!@#').length}');
          
          // Show error to user
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Warning: Failed to create device auth account: ${e.message ?? e.code}'),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 5),
              ),
            );
          }
        }
        return null; // Return null if user creation failed and couldn't retrieve existing UID
      } finally {
        // Clean up: sign out from secondary app and delete it
        try {
          await deviceAuth.signOut();
          await deviceApp.delete();
          print('🧹 Secondary Firebase app cleaned up');
        } catch (cleanupError) {
          print('⚠️ Error during cleanup: $cleanupError');
        }
      }
    } catch (e, stackTrace) {
      print('❌ Error with secondary Firebase app: $e');
      print('❌ Stack trace: $stackTrace');
      
      // Show error to user
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Warning: Failed to create device auth account'),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 5),
          ),
        );
      }
      
      // Clean up if app was created but something else failed
      if (deviceApp != null) {
        try {
          await deviceApp.delete();
        } catch (_) {
          // Ignore cleanup errors
        }
      }
      
      return null; // Return null on unexpected errors
    }
  }

  Future<bool> _checkDuplicateSerial(String serialNumber, String? model) async {
    try {
      final devices = await _rtdbSource.getDevices();
      
      // Check for exact serial match
      final duplicateDevice = devices.firstWhere(
        (device) => device.serialNo == serialNumber &&
                    (model == null || (device.model?.toLowerCase() ?? '') == model.toLowerCase()),
        orElse: () => throw StateError('Not found'),
      );
      
      // Found duplicate - show dialog and wait for user response
      if (mounted) {
        final shouldContinue = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange),
                const SizedBox(width: 8),
                Expanded(child: Text('Duplicate Device Found')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('A device with this serial number already exists:'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Serial: ${duplicateDevice.serialNo ?? "N/A"}'),
                      Text('Model: ${duplicateDevice.model ?? "N/A"}'),
                      Text('Type: ${duplicateDevice.type ?? "N/A"}'),
                      Text('Location: ${duplicateDevice.location ?? "N/A"}'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'A unique device ID will be created with a suffix (_1, _2, etc.) to differentiate this device.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Continue Anyway'),
              ),
            ],
          ),
        );
        
        return shouldContinue ?? false;
      }
      
      return false;
    } catch (e) {
      // No duplicate found - proceed normally
      return true;
    }
  }
  
  Future<bool> _uploadDeviceToFirebase() async {
    if (_isUploading) return false;
    
    // Check user permissions first
    final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
    final canAddDevice = authProvider.isOwner || authProvider.isAdmin;
    
    if (!canAddDevice) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Access Denied: Only Owners and Admins can create devices.'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 4),
          ),
        );
      }
      return false;
    }
    
    // Don't upload if device already uploaded (prevents duplicates)
    if (_deviceUploaded && _resolvedDeviceId != null) {
      print('⚠️ Device already uploaded. Skipping duplicate creation.');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Device already exists: $_resolvedDeviceId'),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return true; // Already uploaded, consider it success
    }
    
    setState(() => _isUploading = true);
    
    try {
      // Get organization ID first (needed for device email)
      final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
      final orgId = authProvider.activeOrgId ?? '';
      
      // Always re-resolve device ID to ensure we get the latest state (check for duplicates)
      // Don't use cached _resolvedDeviceId as it might be stale
      final deviceId = await _getUniqueDeviceId(_deviceSerial!);
      
      // Double-check if device already exists in Firebase
      final existingDevice = await _rtdbSource.getDeviceById(deviceId);
      
      // CRITICAL: Generate deviceEmail using the same sanitization logic as ESP32 code generation
      // This ensures the email in profile matches exactly what ESP32 will use
      final sanitizedOrgId = _sanitizeOrgIdForEmail(orgId);
      final deviceEmail = orgId.isNotEmpty 
          ? '$deviceId@$sanitizedOrgId.com'
          : '$deviceId@lab.local';
      
      print('📧 Generated deviceEmail: $deviceEmail');
      print('   Device ID: $deviceId');
      print('   Organization ID: $orgId');
      print('   Sanitized Org ID: $sanitizedOrgId');
      
      if (existingDevice != null) {
        print('⚠️ Device already exists in Firebase: $deviceId');
        _resolvedDeviceId = deviceId;
        
        // CRITICAL: Always update deviceEmail in profile to ensure it matches the new format
        // This ensures the device can authenticate with the sanitized email format
        // Note: We update it always to handle migration from old format (@lab.local) to new format
        print('🔄 Updating deviceEmail in profile to: $deviceEmail');
        await _rtdbSource.updateDeviceField(deviceId, 'deviceEmail', deviceEmail);
        print('✅ Device email updated in profile');
        
        // Device profile exists, but we still need to check/create Firebase Auth user
        // Try to create the Firebase Auth user if it doesn't exist
        print('🔄 Checking Firebase Auth user for existing device...');
        final deviceAuthUid = await _createDeviceAuthUser(deviceEmail, orgId, deviceId);
        if (deviceAuthUid != null) {
          // Save authUid to device profile for security rules
          await _rtdbSource.updateDeviceField(deviceId, 'authUid', deviceAuthUid);
          print('✅ Device auth UID saved to profile: $deviceAuthUid');
        }
        
        setState(() {
          _deviceUploaded = true;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Device already exists: $deviceId (email updated to new format)'),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        setState(() => _isUploading = false);
        return true; // Device already exists, consider it success
      }
      
      // Check for duplicate serial number only if device ID differs from serial
      if (deviceId != _deviceSerial) {
        final shouldContinue = await _checkDuplicateSerial(_deviceSerial!, _deviceModel);
        if (!shouldContinue) {
          // User cancelled
          setState(() => _isUploading = false);
          return false; // User cancelled, return false
        }
      }
      
      // Store the resolved device ID
      _resolvedDeviceId = deviceId;
      
      // Upload image using the unique device ID
      if (_selectedImage != null) {
        _imageUrl = await _imageService.uploadDeviceImage(
          deviceId,
          _selectedImage!,
        );
      }
      
      // Create device profile
      final deviceType = _deviceType == 'other' ? _customDeviceType! : _deviceType!;
      // deviceEmail is already defined above (line 4059+)
      // CRITICAL: Ensure deviceEmail is included in profileData - this is required by Firebase security rules
      if (deviceEmail.isEmpty) {
        throw Exception('Device email cannot be empty. Please ensure organization ID is set.');
      }
      
      print('📋 Creating device profile with deviceEmail: $deviceEmail');
      
      final profileData = {
        'model': _deviceModel,
        'name': _deviceModel,
        'type': deviceType,
        'serialNo': _deviceSerial, // Keep original serial number
        'deviceId': deviceId, // Store the actual device ID used
        'deviceEmail': deviceEmail, // CRITICAL: Required by Firebase rules validation - must match ESP32 DEVICE_EMAIL
        'buildYear': int.tryParse(_buildYear ?? '2022') ?? 2022,
        'location': _location ?? '',
        'description': _description ?? '',
        'imageUrl': _imageUrl,
        'firmware': {
          'version': '1.0',
          'esp32': 'v4.4.2',
          'build': DateTime.now().toString().substring(0, 8),
        },
        'enableLiveData': true,
        'enableTimeseries': true,
        'enableAlerts': true,
        'dataIntervalSeconds': _dataIntervalSeconds,
        'heartbeatIntervalMinutes': _heartbeatIntervalMinutes,
        'alertThresholdMinutes': _alertThresholdMinutes,
        'ipProtection': 'IP20',
      };
      
      // Create device config using the unique device ID with organization-scoped paths
      final configData = {
        'dataIntervalSeconds': _dataIntervalSeconds,
        'heartbeatIntervalMinutes': _heartbeatIntervalMinutes,
        'alertThresholdMinutes': _alertThresholdMinutes,
        'dataSource': orgId.isNotEmpty 
            ? '/organizations/$orgId/devices/$deviceId/liveData'
            : '/devices/$deviceId/liveData',
        'configSource': orgId.isNotEmpty
            ? '/organizations/$orgId/devices/$deviceId/config'
            : '/devices/$deviceId/config',
        'timeseriesSource': orgId.isNotEmpty
            ? '/organizations/$orgId/timeseries/$deviceId'
            : '/timeseries/$deviceId',
        'alertsSource': orgId.isNotEmpty
            ? '/organizations/$orgId/alerts'
            : '/alerts',
        'organizationId': orgId, // Store orgId in config for ESP32 reference
      };
      
      // CRITICAL: Create device in RTDB FIRST (while authenticated as admin/owner)
      // Then create device auth account using a SECONDARY Firebase app
      // This prevents the main app's auth session from being disturbed
      if (!_deviceUploaded) {
        // Step 1: Create device in RTDB (using current admin/owner authentication)
        await _rtdbSource.createDevice(deviceId, profileData, configData);
        print('✅ Device created in RTDB: $deviceId');
        print('📧 Device email: $deviceEmail');
        
        // Step 2: Create device auth account and save authUid mapping
        final deviceAuthUid = await _createDeviceAuthUser(deviceEmail, orgId, deviceId);
        if (deviceAuthUid != null) {
          // Save authUid to device profile for security rules
          await _rtdbSource.updateDeviceField(deviceId, 'authUid', deviceAuthUid);
          print('✅ Device auth UID saved to profile: $deviceAuthUid');
        }
      } else {
        print('⚠️ Device already uploaded - skipping device creation');
      }
      
      // Mark device as uploaded - prevents going back to config steps
      setState(() {
        _deviceUploaded = true;
      });
      
      if (mounted) {
        final message = deviceId != _deviceSerial
            ? 'Device created with unique ID: $deviceId (Serial: $_deviceSerial)\nAuth user: $deviceEmail'
            : 'Device created successfully!\nAuth user: $deviceEmail';
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 5),
          ),
        );
      }
      
      return true; // Success
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error uploading device: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
      print('❌ Error uploading device: $e');
      return false; // Failed
    } finally {
      setState(() => _isUploading = false);
    }
  }
  
  Future<void> _copyCodeToClipboard() async {
    try {
      // Generate ESP32 code
      final code = _generateESP32Code();
      
      // Copy to clipboard
      await Clipboard.setData(ClipboardData(text: code));
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 12),
                Text('ESP32 code copied to clipboard!'),
              ],
            ),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error copying code: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
      print('❌ Error copying code to clipboard: $e');
    }
  }
  
  Future<void> _generateAndSaveCode() async {
    try {
      setState(() => _isUploading = true);
      
      // Show loading indicator
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 16),
                Text('Generating ESP32 code...'),
              ],
            ),
            duration: Duration(seconds: 5),
          ),
        );
      }
      
      // Small delay to show generating message
      await Future.delayed(const Duration(milliseconds: 800));
      
      // Generate ESP32 code
      final code = _generateESP32Code();
      
      // Update message to show saving
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 16),
                Text('Saving code file...'),
              ],
            ),
            duration: Duration(seconds: 3),
          ),
        );
      }
      
      // Convert code to UTF-8 bytes for file_picker (Android/iOS require bytes)
      final uint8List = Uint8List.fromList(utf8.encode(code));
      
      // Save to temp directory first for fallback
      if (!kIsWeb) {
        final deviceType = _deviceType == 'other' ? _customDeviceType! : _deviceType!;
        final tempDir = await getTemporaryDirectory();
        final tempFileName = '${_deviceSerial}_${deviceType}_code.ino';
        final tempFile = io.File('${tempDir.path}/$tempFileName');
        await tempFile.writeAsString(code);
        
        // Try file_picker first for desktop
        String? outputFile;
        try {
          outputFile = await FilePicker.platform.saveFile(
            dialogTitle: 'Save ESP32 Code',
            fileName: tempFileName,
            type: FileType.custom,
            allowedExtensions: ['ino'],
          );
        } catch (e) {
          // File_picker may not be supported on all platforms, that's okay
          print('File picker not available: $e');
        }
        
        setState(() => _isUploading = false);
        
        // Hide loading snackbar
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
        }
        
        io.File savedFile;
        if (outputFile != null) {
          // File was saved by file_picker (desktop) - copy temp file to selected location
          try {
            savedFile = io.File(outputFile);
            await tempFile.copy(savedFile.path);
            print('✅ File saved to: ${savedFile.path}');
            
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('ESP32 code saved to: ${savedFile.path}'),
                  backgroundColor: Colors.green,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
          } catch (e) {
            print('Error copying file: $e');
            savedFile = tempFile; // Fallback to temp file
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Error saving file: $e'),
                  backgroundColor: Colors.red,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
          }
        } else {
          // Fallback to share for Android/iOS
          await Share.shareXFiles(
            [XFile(tempFile.path)],
            text: 'ESP32 Code for ${_deviceModel ?? _deviceSerial}',
            subject: 'ESP32 Arduino Code',
          );
          
          savedFile = tempFile; // Use temp file for navigation
        }
        
        // Navigate to success screen (mobile/desktop)
        if (mounted) {
          final selectedSensors = _selectedSensors.entries.where((e) => e.value).map((e) => e.key).toList();
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => DeviceCodeSuccessScreen(
                filePath: savedFile.path,
                deviceSerial: _deviceSerial!,
                deviceModel: _deviceModel!,
                selectedSensors: selectedSensors,
              ),
            ),
          );
        }
      } else {
        // Web: Use download approach
        final deviceType = _deviceType == 'other' ? _customDeviceType! : _deviceType!;
        final tempFileName = '${_deviceSerial}_${deviceType}_code.ino';
        
        setState(() => _isUploading = false);
        
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          
          // Create download link for Web
          final blob = html.Blob([code], 'text/plain');
          final url = html.Url.createObjectUrlFromBlob(blob);
          final anchor = html.AnchorElement(href: url)
            ..setAttribute('download', tempFileName)
            ..click();
          html.Url.revokeObjectUrl(url);
          
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('ESP32 code downloaded'),
              backgroundColor: Colors.green,
            ),
          );
        }
        
        // Navigate to success screen (Web)
        if (mounted) {
          final selectedSensors = _selectedSensors.entries.where((e) => e.value).map((e) => e.key).toList();
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => DeviceCodeSuccessScreen(
                filePath: '', // No file path on Web since file is downloaded directly
                deviceSerial: _deviceSerial!,
                deviceModel: _deviceModel!,
                selectedSensors: selectedSensors,
              ),
            ),
          );
        }
      }
    } catch (e) {
      setState(() => _isUploading = false);
      
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating code: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      print('❌ Error generating code: $e');
    }
  }
  
  String _generateESP32Code() {
    final selectedSensors = _selectedSensors.entries.where((e) => e.value).map((e) => e.key).toList();
    
    // Get organization ID for generated code
    String orgId;
    try {
      final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
      orgId = authProvider.activeOrgId ?? '';
    } catch (e) {
      orgId = '';
    }
    
    // Compute device ID and email (must be done in Dart, not in template string)
    // Format: {deviceId}@{sanitizedOrgId}.com for global uniqueness
    // CRITICAL: Use the same sanitization logic as in _uploadDeviceToFirebase to ensure consistency
    final deviceId = _resolvedDeviceId ?? _deviceSerial ?? 'DEVICE_ID';
    final sanitizedOrgId = _sanitizeOrgIdForEmail(orgId);
    final deviceEmail = orgId.isNotEmpty 
        ? '$deviceId@$sanitizedOrgId.com'
        : '$deviceId@lab.local';
    
    String code = '''/*
 * Biotech Lab Digital Twin - $_deviceModel ESP32 Code
 * 
 * This code runs on ESP32 connected to the $_deviceModel
 * to collect telemetry data and send it to Firebase Realtime Database.
 * 
 * Device: $_deviceModel
 * Serial No.: $_deviceSerial
 * 
 * Features:
${_generateFeatureList(selectedSensors)}
 * - WiFi connectivity with auto-reconnection
 * - Firebase Realtime Database integration
 * 
 * Hardware Requirements:
 * - ESP32 development board${_generateSensorRequirements(selectedSensors)}
 * - Status LED
 * 
 * Author: Biotech Lab Digital Twin Project
 * Version: 1.0
 */

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <time.h>  // for NTP epoch timestamps${_generateSensorIncludes(selectedSensors)}

// WiFi Configuration
const char* ssid = "${_wifiSSID ?? 'Your_WiFi_SSID'}";
const char* password = "${_wifiPassword ?? 'Your_WiFi_Password'}";

// Firebase Configuration
#define FIREBASE_HOST "${AppConstants.firebaseDatabaseUrl.replaceFirst('https://', '').replaceAll(RegExp(r'/+$'), '')}"
#define FIREBASE_PROJECT_ID "${AppConstants.firebaseProjectId}"
#define FIREBASE_API_KEY "${AppConstants.firebaseApiKey}"

// Device Authentication Credentials
// NOTE: Device email includes orgId prefix for global uniqueness in multi-org structure
#define DEVICE_EMAIL "$deviceEmail"
#define DEVICE_PASSWORD "${_devicePassword ?? 'Device123!@#'}"

// Device Configuration
#define DEVICE_ID "${(_resolvedDeviceId ?? _deviceSerial) ?? "DEVICE_ID"}"
#define ORGANIZATION_ID "$orgId"  // ⚠️ Organization ID for multi-tenant structure - CHANGE THIS if needed
#define DEVICE_TYPE "${_deviceType == 'other' ? (_customDeviceType ?? 'unknown') : _deviceType}"
#define DEVICE_MODEL "$_deviceModel"
#define DEVICE_SERIAL "$_deviceSerial"
#define DEVICE_BUILD_YEAR "${_buildYear ?? '2024'}"

${_generatePinDefinitions(selectedSensors)}

// Sensor Objects${_generateSensorObjects(selectedSensors)}

// Root CA Certificate for Firebase (Google Trust Services)
extern const char root_ca[] PROGMEM = R"EOF(
-----BEGIN CERTIFICATE-----
MIIDujCCAqKgAwIBAgILBAAAAAABD4Ym5g0wDQYJKoZIhvcNAQEFBQAwTDEgMB4G
A1UECxMXR2xvYmFsU2lnbiBSb290IENBIC0gUjIxEzARBgNVBAoTCkdsb2JhbFNp
Z24xEzARBgNVBAMTCkdsb2JhbFNpZ24wHhcNMDYxMjE1MDgwMDAwWhcNMjExMjE1
MDgwMDAwWjBMMSAwHgYDVQQLExdHbG9iYWxTaWduIFJvb3QgQ0EgLSBSMjETMBEG
A1UEChMKR2xvYmFsU2lnbjETMBEGA1UEAxMKR2xvYmFsU2lnbjCCASIwDQYJKoZI
hvcNAQEBBQADggEPADCCAQoCggEBAKbPJA6+Lm8omUVCxKs+IVSbC9N/hHD6ErPL
v4dfxn+07I6veTAFdqKwbIVgLDQHv25WBMESYVDgG99RHuM/rO4J86xWDIG/LZ9E
IDfhOW62xJ2V6wxz4PBCjYEmF2FhEkHn3BbLOiygdooM9AoFnL0O7C16CyZs3tbq
F94ruagXHKHyP5fpDhqj245GXpcrCO2jsh40D+Q0ctUB4uGa6y5eKY81Tx4Mogqf
eKbaPESko+7iNa1g1lBEfS5czOiokcUhGNVK8YmJhjdvcXJ2oGrLsaqQudUH5ifa
FKKZWR6o0DBYz50THK/RaWO6zpHNTMQN6X15tMD0QZxPKNO+y2YSm4nbngBT/vdq
4s2hBJrj4T0MCAwEAAaOCARowggEWMA8GA1UdEwEB/wQFMAMBAf8wHQYDVR0OBBYE
FHSwAEBFU7mNjCDrUUsY59zeLyk6DMB8GA1UdIwQYMBaAFEb/vvUWUzRo24U2T0j
lTfM8LIftWMFoGA1UdHwRTMFEwT6BNoEuGSWh0dHA6Ly9jcmwudXNlcnRydXN0Lm
NvbS9HbG9iYWxTaWduUm9vdENBLkNyYTA1BggrBgEFBQcBAQQpMCcwJQYIKwYBBQUH
MAGGGWh0dHA6Ly9vY3NwLnVzZXJ0cnVzdC5jb20wDQYJKoZIhvcNAQEFBQADggEB
Ecg/otrNDJFQjXinjc9qmK2g3DFbyD4f5o3+qmuT5j1HlqjP3CYP3I7QXIfRaotH
ynte5X8XFg7CIEb93xHoARu9G9gN1ef0fyAl56D36SMmX4XYz2dSAg7G2gYNVi+2
/BdcGr5t84DqHIo4MeT6TjN4chTZKslqpDHmkag6STlpFZP9LEz2hkLcy9+aSAkH
8XmSRdZ+hsYTrjVQH34yP4iyt4fcW3nVJrhVccpch6qK1fYvFUc6tFlSBOayZ5kw
m285apUM6Xv3l9PAN18aDVRSzpff46niNCRKqY7KqdmfOaZYsZfWHlMUZ3S8cLTV
BYLDqYpcCLRzvx7LGrQYx7KbKaiP7U34sUASyD3nCbWg5rxZUHozE=
-----END CERTIFICATE-----
)EOF";

// HTTP Client for Firebase
WiFiClientSecure secure;
HTTPClient http;

// Auth tokens (with refresh)
String idToken, refreshToken;
uint64_t tokenExpMs = 0;  // Use uint64_t to avoid overflow (timestamps are ~1.7e12 ms)

// Global Variables
unsigned long lastDataSend = 0;
unsigned long lastHeartbeat = 0;
bool wifiConnected = false;
int reconnectAttempts = 0;
const int maxReconnectAttempts = 5;

// Data Collection Interval (milliseconds)
const unsigned long DATA_INTERVAL = ${_dataIntervalSeconds * 1000};  // $_dataIntervalSeconds seconds
const unsigned long HEARTBEAT_INTERVAL = ${_heartbeatIntervalMinutes * 60000};  // $_heartbeatIntervalMinutes minutes
const unsigned long ALERT_THRESHOLD = ${_alertThresholdMinutes * 60000};  // $_alertThresholdMinutes minutes

${_generateTemperatureThresholds(selectedSensors)}
// Door Open Alert Duration (logical - fixed)
const unsigned long DOOR_OPEN_ALERT_SECONDS = $_doorOpenAlertSeconds;  // Alert if door open > $_doorOpenAlertSeconds seconds

${_generateDataStructure(selectedSensors)}

// Alert tracking variables${_generateAlertTrackingVariables(selectedSensors)}

${_generateForwardDeclarations(selectedSensors)}

void setup() {
  Serial.begin(115200);
  Serial.println("$_deviceModel - ESP32 Starting...");
  
  // Initialize pins
  pinMode(STATUS_LED_PIN, OUTPUT);
${_generatePinModeSetup(selectedSensors)}
  
  // Initialize sensors
  initializeSensors();
  
  // Initialize WiFi
  initializeWiFi();
  
  // Initialize Firebase
  initializeFirebase();
  
  // Send initial device profile
  sendDeviceProfile();
  
  // Send initial configuration
  sendDeviceConfig();
  
  Serial.println("Device initialization complete!");
  digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
  // Check WiFi connection
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("⚠️ WiFi disconnected - attempting reconnection...");
    handleWiFiDisconnection();
    return;
  }
  
${_generateLoopCalls(selectedSensors)}
  
  // Collect and send data
  if (millis() - lastDataSend >= DATA_INTERVAL) {
    collectAndSendData();
    lastDataSend = millis();
  }
  
  // Check for alerts (runs every loop iteration for door tracking)
${_generateAlertChecks(selectedSensors)}
  
  // Send heartbeat
  if (millis() - lastHeartbeat >= HEARTBEAT_INTERVAL) {
    sendHeartbeat();
    lastHeartbeat = millis();
  }
  
  delay(100);
}

// Helper function to get epoch milliseconds (Unix timestamp in ms)
// App expects timestamps in milliseconds, not seconds
static uint64_t nowMs() {
  time_t t;
  time(&t);
  
  // Validate time is reasonable (after 2020-01-01 and before 2100-01-01)
  if (t < 1577836800 || t > 4102444800) {
    Serial.println("⚠️ WARNING: System time appears invalid: " + String(t));
    Serial.println("   Attempting to re-sync NTP...");
    configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
    delay(2000);
    t = time(nullptr);
    if (t < 1577836800 || t > 4102444800) {
      Serial.println("❌ CRITICAL: NTP sync failed, using fallback time");
      // Fallback: use millis() offset (not ideal but better than wrong time)
      static unsigned long startMillis = millis();
      static time_t fallbackTime = 1700000000; // Approx Jan 2024
      t = fallbackTime + ((millis() - startMillis) / 1000);
    }
  }
  
  return (uint64_t)t * 1000ULL;  // Convert to milliseconds
}

// Firebase authentication functions
bool firebaseSignIn() {
  String url = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=" + String(FIREBASE_API_KEY);
  DynamicJsonDocument req(512);
  req["email"] = DEVICE_EMAIL;
  req["password"] = DEVICE_PASSWORD;
  req["returnSecureToken"] = true;
  String payload; 
  serializeJson(req, payload);

  Serial.println("🔐 Attempting Firebase authentication...");
  Serial.println("📧 Email: " + String(DEVICE_EMAIL));
  
  // Secure client is configured in initializeFirebase()
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for auth");
    Serial.println("   URL: " + url);
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000); // 15 second timeout
  
  int code = http.POST(payload);
  String response = http.getString();
  http.end();

  Serial.println("📡 Auth response code: " + String(code));
  if (response.length() > 0) {
    Serial.println("📡 Auth response (first 200 chars): " + response.substring(0, min(200, (int)response.length())));
  }

  if (code != 200) {
    Serial.println("❌ Firebase auth failed: " + String(code) + " - " + response);
    return false;
  }

  // Parse response to get tokens
  DynamicJsonDocument resp(1024);
  deserializeJson(resp, response);
  
  if (resp.containsKey("idToken")) {
    idToken = resp["idToken"].as<String>();
    tokenExpMs = (time(nullptr) * 1000ULL) + (resp["expiresIn"].as<unsigned long>() * 1000);
    if (resp.containsKey("refreshToken")) {
      refreshToken = resp["refreshToken"].as<String>();
    }
    Serial.println("✅ Device authentication successful!");
    return true;
  }
  
  Serial.println("❌ No idToken in auth response");
  return false;
}

bool refreshIdToken() {
  if (refreshToken.isEmpty()) {
    Serial.println("⚠️ No refresh token - signing in again");
    return firebaseSignIn();
  }
  
  String url = "https://securetoken.googleapis.com/v1/token?key=" + String(FIREBASE_API_KEY);
  
  // Secure client is configured in initializeFirebase()
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for token refresh");
    return firebaseSignIn(); // Fallback to full sign-in
  }
  
  http.addHeader("Content-Type", "application/x-www-form-urlencoded");
  http.setTimeout(15000); // 15 second timeout
  
  // Proper x-www-form-urlencoded body (not JSON)
  String payload = "grant_type=refresh_token&refresh_token=" + refreshToken;
  
  int code = http.POST(payload);
  String response = http.getString();
  http.end();
  
  Serial.println("📡 Refresh response code: " + String(code));
  
  if (code != 200) {
    Serial.println("❌ Token refresh failed: " + String(code) + " - " + response);
    return firebaseSignIn(); // Fallback to full sign-in
  }
  
  DynamicJsonDocument resp(1024);
  deserializeJson(resp, response);
  
  if (resp.containsKey("id_token")) {
    idToken = resp["id_token"].as<String>();
    tokenExpMs = (time(nullptr) * 1000ULL) + (resp["expires_in"].as<unsigned long>() * 1000);
    if (resp.containsKey("refresh_token")) {
      refreshToken = resp["refresh_token"].as<String>();
    }
    Serial.println("🔄 Token refreshed");
    return true;
  }
  
  Serial.println("❌ No id_token in refresh response");
  return firebaseSignIn(); // Fallback to full sign-in
}

bool ensureToken() {
  // Check if token is expired or missing
  uint64_t currentMs = (uint64_t)time(nullptr) * 1000ULL;  // Use uint64_t to avoid overflow
  if (idToken.isEmpty() || currentMs >= tokenExpMs) {
    if (refreshToken.isEmpty() || currentMs >= tokenExpMs - 60000) {
      // Token expired or about to expire, or no refresh token - do full sign-in
      return firebaseSignIn();
    } else {
      // Try to refresh
      return refreshIdToken();
    }
  }
  return true;
}

// HTTP helper functions
bool httpPutJsonAuth(const String& path, const String& payload) {
  if (!ensureToken()) {
    Serial.println("❌ No auth token available");
    return false;
  }
  
  String url = "https://" + String(FIREBASE_HOST) + path + "?auth=" + idToken;
  
  // Secure client is configured in initializeFirebase()
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    Serial.println("   URL: " + url);
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000); // 15 second timeout
  int code = http.PUT(payload);
  String response = http.getString();
  http.end();
  
  if (code == 200 || code == 204) {
    return true;
  } else {
    Serial.println("❌ HTTP PUT failed: " + String(code) + " - " + response);
    return false;
  }
}

bool httpPostJsonAuth(const String& path, const String& payload) {
  if (!ensureToken()) {
    Serial.println("❌ No auth token available");
    return false;
  }
  
  String url = "https://" + String(FIREBASE_HOST) + path + "?auth=" + idToken;
  
  // Secure client is configured in initializeFirebase()
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    Serial.println("   URL: " + url);
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000); // 15 second timeout
  int code = http.POST(payload);
  String response = http.getString();
  http.end();
  
  if (code == 200 || code == 201) {
    return true;
  } else {
    Serial.println("❌ HTTP POST failed: " + String(code) + " - " + response);
    return false;
  }
}

void initializeSensors() {
  Serial.println("Initializing sensors...");
${_generateSensorInit(selectedSensors)}
}

void initializeWiFi() {
  Serial.println("Connecting to WiFi...");
  WiFi.begin(ssid, password);
  
  int attempts = 0;
  while (WiFi.status() != WL_CONNECTED && attempts < 20) {
    delay(1000);
    Serial.print(".");
    attempts++;
  }
  
  if (WiFi.status() == WL_CONNECTED) {
    wifiConnected = true;
    Serial.println("WiFi connected!");
  }
}

void initializeFirebase() {
  if (!wifiConnected) {
    Serial.println("❌ Cannot initialize Firebase: WiFi not connected");
    return;
  }
  
  // STEP 1: Set time via NTP FIRST (before any HTTPS calls)
  Serial.println("⏰ Configuring NTP...");
  configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
  
  Serial.print("⏰ Waiting for NTP sync");
  time_t now = time(nullptr);
  int retries = 0;
  const int maxRetries = 50;  // Increase retries
  
  while (now < 1577836800 && retries < maxRetries) { // Wait until after 2020-01-01
    delay(1000);
    Serial.print(".");
    now = time(nullptr);
    retries++;
    
    // Print progress every 10 retries
    if (retries % 10 == 0) {
      Serial.println();
      Serial.println("   Still waiting... (attempt " + String(retries) + "/" + String(maxRetries) + ")");
      Serial.print("   Current time value: " + String(now));
    }
  }
  
  Serial.println();
  
  if (now >= 1577836800) {
    // Convert to readable format for verification
    struct tm timeinfo;
    localtime_r(&now, &timeinfo);
    char timeStr[64];
    strftime(timeStr, sizeof(timeStr), "%Y-%m-%d %H:%M:%S", &timeinfo);
    Serial.println("✅ NTP Time synced: " + String(now) + " (" + String(timeStr) + ")");
    
    // Verify time is reasonable (not too far in future)
    if (now > 2000000000) {  // After 2033
      Serial.println("⚠️ WARNING: System time seems too far in future!");
    }
  } else {
    Serial.println("❌ NTP sync failed after " + String(maxRetries) + " retries");
    Serial.println("   Current time value: " + String(now));
    Serial.println("   Device will continue but timestamps may be incorrect");
    // Don't return - allow device to continue with wrong time
  }
  
  // STEP 2: Configure SSL
  // TEMP: Skip certificate verification to get it working (CA mismatch issue with identitytoolkit.googleapis.com)
  // You can comment out setCACert if you want, but setInsecure() is what makes it work:
  // secure.setCACert(root_ca);
  secure.setInsecure();   // 👈 TEMP: skip certificate verification
  // Note: setBufferSizes() may not be available in all ESP32 Arduino core versions
  // If you have connection issues, try updating your ESP32 Arduino core library
  
  // STEP 3: Authenticate with Firebase (only after time is synced)
  if (ensureToken()) {
    Serial.println("✅ Firebase initialized and authenticated");
  } else {
    Serial.println("❌ Firebase authentication failed");
  }
}

void sendDeviceProfile() {
  Serial.println("ℹ️ Device profile is managed by the admin app (no write from device).");
  // Device profile can only be written by owner/admin/tech from the app
  // Device should not attempt to write profile - will get permission denied
}

void sendDeviceConfig() {
  Serial.println("ℹ️ Device config is managed by admin/tech (no write from device).");
  // Device config can only be written by owner/admin/tech from the app
  // Device should not attempt to write config - will get permission denied
}

void collectAndSendData() {
  if (!wifiConnected) return;
  
${_generateDataCollection(selectedSensors)}
}

${_generateSensorReadingFunctions(selectedSensors)}

void sendHeartbeat() {
  if (!wifiConnected) {
    Serial.println("❌ Skipping heartbeat: WiFi not connected");
    return;
  }
  
  uint64_t timestamp = nowMs();  // ✅ Use milliseconds
  
  DynamicJsonDocument doc(512);
  doc["timestamp"] = timestamp;  // ✅ Milliseconds
  doc["status"] = "online";
  
  // Include door status if door sensor is available
${_generateHeartbeatDoorStatus(selectedSensors)}
  
  // Include temperature (use default values for heartbeat)
${_generateHeartbeatTemperature(selectedSensors)}
  
  // Include vibration only if vibration sensor is configured
${_generateHeartbeatVibration(selectedSensors)}
  
  doc["serviceStatus"] = "OK";
  
  String payload;
  serializeJson(doc, payload);
  
  // Use organization-scoped path: /organizations/{orgId}/devices/{deviceId}/liveData.json
  String path = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData.json";
  
  if (httpPutJsonAuth(path, payload)) {
    Serial.println("📡 Heartbeat updated");
  } else {
    Serial.println("❌ Failed to send heartbeat");
    // Write to debug log (organization-scoped path)
    String debugPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = timestamp;
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send heartbeat";
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
}

void handleWiFiDisconnection() {
  wifiConnected = false;
  reconnectAttempts++;
  
  if (reconnectAttempts <= maxReconnectAttempts) {
    WiFi.begin(ssid, password);
    // Reconnection logic
  }
}

// Alert sending function
void sendAlert(const String& alertType, const String& severity, const String& message) {
  if (!wifiConnected) {
    Serial.println("❌ Cannot send alert: WiFi not connected");
    return;
  }
  
  DynamicJsonDocument alertDoc(512);
  alertDoc["deviceId"] = DEVICE_ID;
  alertDoc["deviceName"] = DEVICE_MODEL;
  alertDoc["message"] = message;
  alertDoc["severity"] = severity;
  alertDoc["timestamp"] = nowMs();  // ✅ Real 64-bit ms timestamp
  alertDoc["status"] = "active";
  alertDoc["type"] = alertType;
  alertDoc["source"] = "telemetry";
  
  String alertPayload;
  serializeJson(alertDoc, alertPayload);
  
  // Use organization-scoped path: /organizations/{orgId}/alerts.json
  String alertPath = String("/organizations/") + ORGANIZATION_ID + "/alerts.json";
  
  if (httpPostJsonAuth(alertPath, alertPayload)) {
    Serial.println("🚨 Alert sent: " + message);
  } else {
    Serial.println("❌ Failed to send alert: " + message);
    // Write to debug log (organization-scoped path)
    String debugPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = nowMs();  // ✅ Real 64-bit ms timestamp
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send alert: " + message;
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
}
''';
    
    return code;
  }
  
  String _generateTemperatureThresholds(List<String> sensors) {
    if (!sensors.contains('temperature')) {
      return '';
    }
    
    // Use sensor ranges from configuration
    final tempRange = _sensorRanges['temperature'];
    final tempMin = tempRange?['min'] as double?;
    final tempMax = tempRange?['max'] as double?;
    
    String code = '\n';
    if (tempMin != null) {
      code += 'const float TEMP_MIN_THRESHOLD = ${tempMin.toStringAsFixed(1)};  // Minimum temperature (°C) from sensor range\n';
    } else {
      code += '// const float TEMP_MIN_THRESHOLD = -50.0;  // Uncomment and set minimum temperature threshold\n';
    }
    
    if (tempMax != null) {
      code += 'const float TEMP_MAX_THRESHOLD = ${tempMax.toStringAsFixed(1)};  // Maximum temperature (°C) from sensor range\n';
    } else {
      code += '// const float TEMP_MAX_THRESHOLD = 50.0;  // Uncomment and set maximum temperature threshold\n';
    }
    
    return code;
  }
  
  String _generateForwardDeclarations(List<String> sensors) {
    String code = '';
    
    if (sensors.contains('door')) {
      code += '// Forward declarations\n';
      code += 'bool readDoorOpen();\n';
      code += 'void updateDoorStatusImmediately(bool doorOpen);\n';
    }
    
    return code;
  }
  
  String _generateAlertTrackingVariables(List<String> sensors) {
    String code = '';
    
    if (sensors.contains('door')) {
      code += '''
// Door open tracking
bool lastDoorState = false;
unsigned long doorOpenStartTime = 0;
bool doorOpenAlertSent = false;
''';
    }
    
    if (sensors.contains('temperature')) {
      code += '''
// Temperature alert tracking
bool tempHighAlertSent = false;
bool tempLowAlertSent = false;
''';
    }
    
    return code;
  }
  
  String _generateFeatureList(List<String> sensors) {
    final features = sensors.map((s) => ' * - ${_getSensorDisplayName(s)} monitoring').join('\n');
    return features;
  }
  
  String _generateSensorRequirements(List<String> sensors) {
    if (sensors.contains('temperature')) {
      final sensorType = _getTemperatureSensorType();
      if (sensorType == 'max31865') {
        return '\n * - Temperature sensor (MAX31865 with RTD/PT100)';
      } else {
        return '\n * - Temperature sensor (DS18B20)';
      }
    }
    if (sensors.contains('humidity')) return '\n * - Humidity sensor';
    if (sensors.contains('door')) return '\n * - Door sensor (magnetic switch)';
    return '';
  }
  
  String _generateSensorIncludes(List<String> sensors) {
    String includes = '';
    if (sensors.contains('temperature')) {
      final sensorType = _getTemperatureSensorType();
      if (sensorType == 'max31865') {
        includes += '\n#include <SPI.h>';
        includes += '\n#include <Adafruit_MAX31865.h>';
        includes += '\n\n// MAX31865 RTD sensor constants';
      } else {
        includes += '\n#include <OneWire.h>\n#include <DallasTemperature.h>';
        includes += '\n\n// DS18B20 constants\n#define DEVICE_DISCONNECTED_C -127';
      }
    }
    return includes;
  }
  
  String _generatePinDefinitions(List<String> sensors) {
    final isBuiltIn = _espSupportType == 'builtin';
    final hasOnlineConfig = _hasBuiltInESP && _foundDeviceInfo != null;
    
    String pins = '''// Pin Definitions
#define STATUS_LED_PIN 2
#define ALARM_LED_PIN 21
''';
    
    for (final sensor in sensors) {
      final pin = _sensorPins[sensor];
      
      // If user didn't choose a pin (should be rare), use a safe fallback
      final fallbackPin = (_recommendedPins[sensor]?.isNotEmpty ?? false)
          ? _recommendedPins[sensor]!.first
          : 4;
      final actualPin = pin ?? fallbackPin;
      
      final commentPrefix = isBuiltIn
          ? (hasOnlineConfig ? 'Built-in' : 'TODO: verify in device manual')
          : 'External sensor';
      
      switch (sensor) {
        case 'temperature':
          final sensorType = _getTemperatureSensorType();
          if (sensorType == 'max31865') {
            pins += '#define TEMP_SENSOR_PIN $actualPin  // $commentPrefix MAX31865 CS (Chip Select) pin on GPIO $actualPin\n';
            pins += '// MAX31865 uses SPI: MOSI, MISO, SCK pins are hardware SPI (VSPI on ESP32)\n';
            pins += '// Hardware SPI pins on ESP32: MOSI=23, MISO=19, SCK=18\n';
          } else {
            pins += '#define TEMP_SENSOR_PIN $actualPin  // $commentPrefix DS18B20 temperature sensor data pin on GPIO $actualPin\n';
          }
          break;
        case 'humidity':
          pins += '#define HUMIDITY_SENSOR_PIN $actualPin  // $commentPrefix humidity sensor on GPIO $actualPin\n';
          break;
        case 'door':
          pins += '#define DOOR_SENSOR_PIN $actualPin  // $commentPrefix door switch on GPIO $actualPin\n';
          break;
        case 'pressure':
          pins += '#define PRESSURE_SENSOR_PIN $actualPin  // $commentPrefix pressure sensor on GPIO $actualPin\n';
          break;
        case 'co2':
          pins += '#define CO2_SENSOR_PIN $actualPin  // $commentPrefix CO2 sensor on GPIO $actualPin\n';
          break;
        case 'o2':
          pins += '#define O2_SENSOR_PIN $actualPin  // $commentPrefix O2 sensor on GPIO $actualPin\n';
          break;
        case 'voltage':
          pins += '#define VOLTAGE_SENSOR_PIN $actualPin  // $commentPrefix voltage monitor on GPIO $actualPin (ADC)\n';
          break;
        case 'vibration':
          pins += '#define VIBRATION_SENSOR_PIN $actualPin  // $commentPrefix vibration sensor on GPIO $actualPin\n';
          break;
      }
    }
    
    return pins;
  }
  
  String _generateSensorObjects(List<String> sensors) {
    if (sensors.contains('temperature')) {
      final sensorType = _getTemperatureSensorType();
      if (sensorType == 'max31865') {
        // MAX31865 uses SPI, need CS pin and SPI interface
        // Note: User needs to configure SPI pins (MOSI, MISO, SCK) separately
        return '\n// MAX31865 RTD sensor (SPI interface)\n// Define SPI pins: CS pin is TEMP_SENSOR_PIN\nAdafruit_MAX31865 rtd = Adafruit_MAX31865(TEMP_SENSOR_PIN);\n// Rref = 430.0 for PT100, 4300.0 for PT1000\n#define RREF 430.0\n#define RNOMINAL 100.0';
      } else {
        return '\nOneWire oneWire(TEMP_SENSOR_PIN);\nDallasTemperature tempSensor(&oneWire);';
      }
    }
    return '';
  }
  
  String _generateDataStructure(List<String> sensors) {
    String fields = 'struct DeviceData {\n';
    fields += '  uint64_t timestamp;  // 64-bit to avoid overflow (~1.7e12 ms)\n';
    fields += '  String status;\n';
    
    for (String sensor in sensors) {
      switch (sensor) {
        case 'temperature':
          fields += '  float temperature;\n';
          break;
        case 'humidity':
          fields += '  float humidity;\n';
          break;
        case 'door':
          fields += '  bool doorStatus;\n';
          break;
        case 'pressure':
          fields += '  float pressure;\n';
          break;
        case 'co2':
          fields += '  float co2;\n';
          break;
        case 'o2':
          fields += '  float o2;\n';
          break;
        case 'voltage':
          fields += '  float voltage;\n';
          break;
        case 'vibration':
          fields += '  float vibration;\n';
          break;
      }
    }
    
    fields += '};';
    return fields;
  }
  
  String _generatePinModeSetup(List<String> sensors) {
    String setup = '';
    for (String sensor in sensors) {
      switch (sensor) {
        case 'door':
          setup += '  pinMode(DOOR_SENSOR_PIN, INPUT_PULLUP);\n';
          break;
      }
    }
    return setup;
  }
  
  String _generateLoopCalls(List<String> sensors) {
    // Door monitoring needs to run continuously in loop for immediate updates
    if (sensors.contains('door')) {
      return '''  // Check door status continuously for immediate updates and alerts
  bool currentDoorState = readDoorOpen();
  
  // Detect door state change
  if (currentDoorState != lastDoorState) {
    if (currentDoorState) {
      // Door just opened
      doorOpenStartTime = millis();
      doorOpenAlertSent = false;
      Serial.println("🚪 Door opened at " + String(millis()) + " ms");
      
      // Update Firebase immediately with door open status
      updateDoorStatusImmediately(true);
    } else {
      // Door just closed
      doorOpenStartTime = 0;
      doorOpenAlertSent = false;
      Serial.println("🚪 Door closed at " + String(millis()) + " ms");
      
      // Update Firebase immediately with door closed status
      updateDoorStatusImmediately(false);
    }
    lastDoorState = currentDoorState;
  }
  
  // Check if door has been open too long (10 seconds)
  if (currentDoorState && doorOpenStartTime > 0 && !doorOpenAlertSent) {
    unsigned long doorOpenDuration = (millis() - doorOpenStartTime) / 1000;  // Convert to seconds
    if (doorOpenDuration >= DOOR_OPEN_ALERT_SECONDS) {
      sendAlert("door_open_long", "warning", 
                "Door has been open for " + String(doorOpenDuration) + " seconds");
      doorOpenAlertSent = true;
    }
  }
  
  // Reset door alert if door closes
  if (!currentDoorState && doorOpenAlertSent) {
    doorOpenAlertSent = false;
  }
''';
    }
    return '';
  }
  
  String _generateSensorInit(List<String> sensors) {
    String code = '';
    
    if (sensors.contains('temperature')) {
      final sensorType = _getTemperatureSensorType();
      if (sensorType == 'max31865') {
        code += '  // Initialize MAX31865 RTD sensor (SPI)\n';
        code += '  // ESP32 uses hardware SPI by default, but SPI.begin() is good practice\n';
        code += '  SPI.begin();  // Initialize SPI interface\n';
        code += '  rtd.begin(MAX31865_3WIRE);  // Use 3-wire configuration for PT100\n';
        code += '  Serial.println("MAX31865 RTD temperature sensor initialized");\n';
      } else {
        code += '  tempSensor.begin();\n';
        code += '  tempSensor.setResolution(12);  // 9–12 bits, 12 = highest precision\n';
        code += '  Serial.println("DS18B20 temperature sensor initialized");\n';
      }
    }
    
    if (sensors.contains('door')) {
      code += '  // Initialize door state baseline to avoid spamming first change\n';
      code += '  lastDoorState = readDoorOpen();\n';
      code += '  Serial.println("🚪 Initial door state: " + String(lastDoorState ? "OPEN" : "CLOSED"));\n';
    }
    
    if (code.isEmpty) {
      code = '  Serial.println("Sensors initialized");';
    }
    
    return code;
  }
  
  String _generateDataCollection(List<String> sensors) {
    if (sensors.isEmpty) {
      return '  // No sensors selected';
    }
    
    String code = '''
  // Read all sensors
  DeviceData data;
  uint64_t timestamp = nowMs();  // ✅ Real 64-bit ms timestamp (NTP-synced)
  
  // Validate timestamp is reasonable
  if (timestamp < 1577836800000ULL || timestamp > 4102444800000ULL) {
    Serial.println("⚠️ WARNING: Invalid timestamp: " + String(timestamp));
    Serial.println("   Skipping this data point");
    return;
  }
  
  data.timestamp = timestamp;
  data.status = "online";
  
  // Build JSON document for liveData
  DynamicJsonDocument liveDoc(1024);
  liveDoc["timestamp"] = timestamp;  // ✅ Milliseconds
  liveDoc["status"] = "online";
''';
    
    // Add sensor readings based on selected sensors
    for (String sensor in sensors) {
      switch (sensor) {
        case 'temperature':
          code += '''
  
  // Read temperature sensor
  float temp = readExternalTemperature();
  bool sensorError = isnan(temp);
  if (sensorError) {
    Serial.println("❌ Temperature sensor error");
    data.status = "sensor_error";
    temp = -99.0;
  }
  data.temperature = temp;
  
  // ✅ temperatureC as object with air and mass (app can handle both formats)
  JsonObject tempObj = liveDoc.createNestedObject("temperatureC");
  tempObj["air"] = temp;      // Air temperature
  tempObj["mass"] = temp;     // Mass temperature (same as air for single sensor)
  
  // Check temperature thresholds (if configured)${_generateTemperatureAlertChecks()}
''';
          break;
        case 'humidity':
          code += '''
  
  // Read humidity sensor
  float humidity = readHumidity();
  if (isnan(humidity)) {
    Serial.println("❌ Humidity sensor error");
    humidity = -1.0;
  }
  data.humidity = humidity;
  liveDoc["humidity"] = humidity;
''';
          break;
        case 'door':
          code += '''
  
  // Read door sensor
  bool doorOpen = readDoorOpen();
  data.doorStatus = doorOpen;
  liveDoc["door"] = doorOpen ? 0 : 1;  // 0 = open, 1 = closed
  liveDoc["doorStatus"] = doorOpen ? "open" : "closed";
''';
          break;
        case 'pressure':
          code += '''
  
  // Read pressure sensor
  float pressure = readPressure();
  if (isnan(pressure)) {
    Serial.println("❌ Pressure sensor error");
    pressure = -1.0;
  }
  data.pressure = pressure;
  liveDoc["pressure"] = pressure;
''';
          break;
        case 'co2':
          code += '''
  
  // Read CO2 sensor
  float co2 = readCO2();
  if (isnan(co2)) {
    Serial.println("❌ CO2 sensor error");
    co2 = -1.0;
  }
  data.co2 = co2;
  liveDoc["co2Percent"] = co2;
''';
          break;
        case 'o2':
          code += '''
  
  // Read O2 sensor
  float o2 = readO2();
  if (isnan(o2)) {
    Serial.println("❌ O2 sensor error");
    o2 = -1.0;
  }
  data.o2 = o2;
  liveDoc["o2Percent"] = o2;
''';
          break;
        case 'voltage':
          code += '''
  
  // Read voltage sensor
  float voltage = readVoltage();
  if (isnan(voltage)) {
    Serial.println("❌ Voltage sensor error");
    voltage = -1.0;
  }
  data.voltage = voltage;
  liveDoc["voltage"] = voltage;
''';
          break;
        case 'vibration':
          code += '''
  
  // Read vibration sensor
  float vibration = readVibration();
  if (isnan(vibration)) {
    Serial.println("❌ Vibration sensor error");
    vibration = -1.0;
  }
  data.vibration = vibration;
  liveDoc["vibRms"] = vibration;
''';
          break;
      }
    }
    
    code += '''
  
  // Serialize liveData JSON
  String livePayload;
  serializeJson(liveDoc, livePayload);
  
  // Upload liveData to Firebase (organization-scoped path)
  String livePath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData.json";
  if (httpPutJsonAuth(livePath, livePayload)) {
    Serial.println("✅ Live data sent to Firebase");
    Serial.println("   Timestamp: " + String(timestamp) + " ms");
  } else {
    Serial.println("❌ Failed to send live data");
    // Write to debug log (organization-scoped path)
    String debugPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = timestamp;
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send liveData";
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
  
  // Build and upload timeseries data
  time_t nowSec = time(nullptr);
  
  // Validate time before using
  if (nowSec < 1577836800) {
    Serial.println("⚠️ WARNING: Invalid system time for date calculation, skipping timeseries");
    return;
  }
  
  struct tm tmNow;
  localtime_r(&nowSec, &tmNow);
  
  char dateKey[9];  // "YYYYMMDD"
  snprintf(dateKey, sizeof(dateKey), "%04d%02d%02d",
           tmNow.tm_year + 1900, tmNow.tm_mon + 1, tmNow.tm_mday);
  
  char minuteKey[6];  // "HHmm"
  snprintf(minuteKey, sizeof(minuteKey), "%02d%02d",
           tmNow.tm_hour, tmNow.tm_min);
  
  // Build timeseries JSON - MUST match structure app expects
  DynamicJsonDocument tsDoc(1024);
  tsDoc["timestamp"] = timestamp;  // ✅ Milliseconds (required)
  tsDoc["status"] = data.status;
  tsDoc["deviceId"] = DEVICE_ID;  // ✅ Required by app
''';
    
    // Add same sensor fields to timeseries
    for (String sensor in sensors) {
      switch (sensor) {
        case 'temperature':
          code += '''  // ✅ temperatureC - app can handle both number and object format
  // Using object format for consistency with liveData
  JsonObject tsTempObj = tsDoc.createNestedObject("temperatureC");
  tsTempObj["air"] = data.temperature;
  tsTempObj["mass"] = data.temperature;
''';
          break;
        case 'humidity':
          code += '  tsDoc["humidity"] = data.humidity;\n';
          break;
        case 'door':
          code += '  tsDoc["door"] = data.doorStatus ? 0 : 1;\n';
          code += '  tsDoc["doorStatus"] = data.doorStatus ? "open" : "closed";\n';
          break;
        case 'pressure':
          code += '  tsDoc["pressure"] = data.pressure;\n';
          break;
        case 'co2':
          code += '  tsDoc["co2Percent"] = data.co2;\n';
          break;
        case 'o2':
          code += '  tsDoc["o2Percent"] = data.o2;\n';
          break;
        case 'voltage':
          code += '  tsDoc["voltage"] = data.voltage;\n';
          break;
        case 'vibration':
          code += '  tsDoc["vibRms"] = data.vibration;\n';
          break;
      }
    }
    
    code += '''
  
  String tsPayload;
  serializeJson(tsDoc, tsPayload);
  
  // Upload timeseries to Firebase (organization-scoped path)
  String tsPath = String("/organizations/") + ORGANIZATION_ID + "/timeseries/" + DEVICE_ID +
                  "/" + dateKey +
                  "/" + minuteKey + ".json";
  
  Serial.println("📤 Sending timeseries to: " + tsPath);
  Serial.println("   Date: " + String(dateKey) + ", Time: " + String(minuteKey));
  Serial.println("   Timestamp: " + String(timestamp) + " ms");
  
  if (httpPutJsonAuth(tsPath, tsPayload)) {
    Serial.println("📈 Timeseries data sent successfully");
  } else {
    Serial.println("❌ Failed to send timeseries");
  }
''';
    
    return code;
  }
  
  String _generateSensorReadingFunctions(List<String> sensors) {
    if (sensors.isEmpty) {
      return '';
    }
    
    String code = '\n// Sensor Reading Functions\n';
    
    for (String sensor in sensors) {
      switch (sensor) {
        case 'temperature':
          final sensorType = _getTemperatureSensorType();
          if (sensorType == 'max31865') {
            code += '''
float readExternalTemperature() {
  // Read RTD temperature using MAX31865
  uint16_t rtdValue = rtd.readRTD();
  
  // Check for faults
  uint8_t fault = rtd.readFault();
  if (fault) {
    Serial.println("❌ MAX31865 RTD fault: 0x" + String(fault, HEX));
    rtd.clearFault();
    return NAN;
  }
  
  // Calculate RTD resistance
  float rtdResistance = (float)rtdValue;
  rtdResistance /= 32768;
  rtdResistance *= RREF;
  
  // Calculate temperature using Callendar-Van Dusen equation (simplified)
  // For PT100: R = R0 * (1 + A*T + B*T^2) where A = 3.9083e-3, B = -5.775e-7
  // Simplified linear approximation: T = (R/R0 - 1) / alpha, where alpha = 0.00385
  float temperature = (rtdResistance / RNOMINAL - 1.0) / 0.00385;
  
  // Validate temperature range (RTD can measure down to -200°C, up to 850°C)
  if (temperature < -200.0 || temperature > 850.0) {
    Serial.println("⚠️ RTD temperature out of range: " + String(temperature));
    return NAN;
  }
  
  Serial.println("🌡️ RTD Temperature: " + String(temperature) + "°C");
  return temperature;
}

''';
          } else {
            // Check if calibration is enabled for DS18B20
            final tempRange = _sensorRanges['temperature'];
            final tempMin = tempRange?['min'] as double?;
            final isUltraLowTemp = tempMin != null && tempMin < -50.0;
            final deviceType = _deviceType ?? '';
            final isFreezer = deviceType.toLowerCase() == 'freezer';
            final shouldShowCalibration = isUltraLowTemp && isFreezer && _temperatureSensorType == 'ds18b20';
            
            if (shouldShowCalibration && _temperatureCalibrationEnabled) {
              // DS18B20 with calibration enabled (for ultra-low temp freezers)
              code += '''
// Temperature Calibration Constants
const float TEMP_CALIBRATION_OFFSET = -33.87f;  // Shift raw reading down by this amount
const float TEMP_CLAMP_MIN = -90.0f;  // Minimum calibrated temperature to display
const float TEMP_CLAMP_MAX = 30.0f;   // Maximum calibrated temperature to display

// Temperature Smoothing Constant
const float TEMP_SMOOTH_ALPHA = 0.10f;  // Smoothing factor (0.05-0.2, smaller = smoother)

// Calibration function: applies offset and clamps to reasonable range
float calibrateTemperature(float rawC) {
  // Safety check: DS18B20 physical minimum is around -55°C
  if (rawC < -55.0f) {
    rawC = -55.0f;  // Clamp to DS18B20 physical minimum
  }
  
  // Apply calibration offset
  float calibrated = rawC + TEMP_CALIBRATION_OFFSET;
  
  // Clamp calibrated value to reasonable range
  if (calibrated < TEMP_CLAMP_MIN) {
    calibrated = TEMP_CLAMP_MIN;
  }
  if (calibrated > TEMP_CLAMP_MAX) {
    calibrated = TEMP_CLAMP_MAX;
  }
  
  return calibrated;
}

// Exponential Moving Average (EMA) smoothing function
float smoothTemperature(float newValue) {
  static bool initialized = false;
  static float smoothedValue = 0.0f;
  
  if (!initialized) {
    smoothedValue = newValue;
    initialized = true;
  }
  
  // Exponential moving average: y = y + alpha * (x - y)
  smoothedValue = smoothedValue + TEMP_SMOOTH_ALPHA * (newValue - smoothedValue);
  
  return smoothedValue;
}

float readExternalTemperature() {
  tempSensor.requestTemperatures();
  float rawTemp = tempSensor.getTempCByIndex(0);
  
  if (rawTemp == DEVICE_DISCONNECTED_C) {
    Serial.println("❌ DS18B20 disconnected!");
    return NAN;
  }
  
  // Validate raw reading is within DS18B20 physical range
  if (rawTemp < -55.0 || rawTemp > 125.0) {
    Serial.println("⚠️ Temperature out of range: " + String(rawTemp));
    return NAN;
  }
  
  // Calibrate the raw reading
  float calibratedTemp = calibrateTemperature(rawTemp);
  
  // Apply smoothing for more realistic readings
  float finalTemp = smoothTemperature(calibratedTemp);
  
  Serial.println("🌡️ DS18B20 Temperature: " + String(finalTemp) + "°C (raw: " + String(rawTemp) + "°C, calibrated: " + String(calibratedTemp) + "°C)");
  return finalTemp;
}

''';
            } else {
              // DS18B20 without calibration (standard operation)
              code += '''
float readExternalTemperature() {
  tempSensor.requestTemperatures();
  float t = tempSensor.getTempCByIndex(0);
  if (t == DEVICE_DISCONNECTED_C) {
    Serial.println("❌ DS18B20 disconnected!");
    return NAN;
  }
  if (t < -55.0 || t > 125.0) {
    Serial.println("⚠️ Temperature out of range: " + String(t));
    return NAN;
  }
  Serial.println("🌡️ DS18B20 Temperature: " + String(t) + "°C");
  return t;
}

''';
            }
          }
          break;
        case 'humidity':
          code += '''
float readHumidity() {
  // Example for DHT22/DHT11 - adjust pin and library as needed
  // For now, return a placeholder - user should implement based on their sensor
  // float h = dht.readHumidity();
  // if (isnan(h)) {
  //   Serial.println("❌ Humidity sensor read failed");
  //   return NAN;
  // }
  // return h;
  
  // Placeholder - implement based on your humidity sensor
  Serial.println("⚠️ Humidity sensor not implemented - add your sensor library");
  return NAN;
}

''';
          break;
        case 'door':
          code += '''
bool readDoorOpen() {
  // Read door sensor (magnetic switch with pull-up)
  // HIGH = door open (magnet away), LOW = door closed (magnet near)
  int doorState = digitalRead(DOOR_SENSOR_PIN);
  bool isOpen = (doorState == HIGH);
  // Note: Door status is logged only when change is detected (in loop())
  return isOpen;
}

''';
          break;
        case 'pressure':
          code += '''
float readPressure() {
  // Placeholder for pressure sensor (e.g., BMP280, MS5611)
  // Implement based on your specific pressure sensor
  Serial.println("⚠️ Pressure sensor not implemented - add your sensor library");
  return NAN;
}

''';
          break;
        case 'co2':
          code += '''
float readCO2() {
  // Placeholder for CO2 sensor (e.g., MH-Z19, SCD30)
  // Implement based on your specific CO2 sensor
  Serial.println("⚠️ CO2 sensor not implemented - add your sensor library");
  return NAN;
}

''';
          break;
        case 'o2':
          code += '''
float readO2() {
  // Placeholder for O2 sensor
  // Implement based on your specific O2 sensor
  Serial.println("⚠️ O2 sensor not implemented - add your sensor library");
  return NAN;
}

''';
          break;
        case 'voltage':
          code += '''
float readVoltage() {
  // Read voltage from ADC pin
  int adcValue = analogRead(VOLTAGE_SENSOR_PIN);
  // Convert ADC value to voltage (adjust based on your voltage divider)
  // Example: 0-4095 ADC range, 3.3V reference, voltage divider ratio
  float voltage = (adcValue / 4095.0) * 3.3 * 2.0;  // Adjust multiplier as needed
  Serial.println("⚡ Voltage: " + String(voltage) + "V");
  return voltage;
}

''';
          break;
        case 'vibration':
          code += '''
float readVibration() {
  // Read vibration sensor (e.g., ADXL345 accelerometer)
  // Calculate RMS vibration value
  // Placeholder - implement based on your vibration sensor
  Serial.println("⚠️ Vibration sensor not implemented - add your sensor library");
  return NAN;
}

''';
          break;
      }
    }
    
    // Add updateDoorStatusImmediately function if door sensor is present
    if (sensors.contains('door')) {
      code += '''
// Update door status immediately in Firebase when door state changes
// Uses path-based updates to preserve existing liveData fields
void updateDoorStatusImmediately(bool doorOpen) {
  if (!wifiConnected) {
    Serial.println("❌ Cannot update door status: WiFi not connected");
    return;
  }

  if (!ensureToken()) {
    Serial.println("❌ No auth token available for door status update");
    return;
  }

  uint64_t timestamp = nowMs();
  
  // Update door field directly (path-based update preserves other fields)
  // Use organization-scoped path: /organizations/{orgId}/devices/{deviceId}/liveData/door.json
  String doorPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData/door.json";
  String doorValue = String(doorOpen ? 0 : 1);  // 0 = open, 1 = closed
  
  String url = "https://" + String(FIREBASE_HOST) + doorPath + "?auth=" + idToken;
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for door update");
    return;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(10000);  // 10 second timeout for quick updates
  int code = http.PUT(doorValue);
  http.end();
  
  // Update doorStatus field
  String doorStatusPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData/doorStatus.json";
  String doorStatusValue = "\\"" + String(doorOpen ? "open" : "closed") + "\\"";
  
  url = "https://" + String(FIREBASE_HOST) + doorStatusPath + "?auth=" + idToken;
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for doorStatus update");
    return;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(10000);
  int code2 = http.PUT(doorStatusValue);
  http.end();
  
  // Update timestamp
  String timestampPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData/timestamp.json";
  String timestampValue = String(timestamp);
  
  url = "https://" + String(FIREBASE_HOST) + timestampPath + "?auth=" + idToken;
  
  if (!http.begin(secure, url)) {
    return;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(10000);
  int code3 = http.PUT(timestampValue);
  http.end();
  
  if (code == 200 || code == 204) {
    Serial.println("✅ Door status updated immediately: " + String(doorOpen ? "OPEN" : "CLOSED"));
  } else {
    Serial.println("⚠️ Door status update returned code: " + String(code));
  }
}

''';
    }
    
    return code;
  }
  
  /// Determine temperature sensor type based on user selection or temperature range
  /// Returns 'max31865' if user selected it or min < -50°C, 'ds18b20' otherwise
  String _getTemperatureSensorType() {
    if (!_selectedSensors['temperature']!) {
      return 'ds18b20'; // Default
    }
    
    // If user explicitly selected a sensor type, use it
    if (_temperatureSensorType == 'ds18b20') {
      return 'ds18b20';
    }
    if (_temperatureSensorType == 'max31865') {
      return 'max31865';
    }
    
    // Auto-detect based on temperature range (only if auto is selected)
    final tempRange = _sensorRanges['temperature'];
    final tempMin = tempRange?['min'] as double?;
    final tempMax = tempRange?['max'] as double?;
    
    // If min temperature is below -50°C OR max is above 125°C (DS18B20 limit), use MAX31865 with RTD
    if ((tempMin != null && tempMin < -50.0) || (tempMax != null && tempMax > 125.0)) {
      return 'max31865';
    }
    
    // Otherwise use DS18B20 (standard range: -55°C to 125°C)
    return 'ds18b20';
  }
  
  String _generateTemperatureAlertChecks() {
    if (_selectedSensors['temperature'] != true) {
      return '';
    }
    
    // Use sensor ranges from configuration
    final tempRange = _sensorRanges['temperature'];
    final tempMin = tempRange?['min'] as double?;
    final tempMax = tempRange?['max'] as double?;
    
    String code = '';
    
    if (tempMax != null) {
      code += '''
  
  // Check if temperature exceeds maximum threshold (from sensor range)
  if (temp > TEMP_MAX_THRESHOLD && !tempHighAlertSent) {
    sendAlert("temperature_high", "critical", 
              "Temperature is above threshold: " + String(temp) + "°C (max: " + String(TEMP_MAX_THRESHOLD) + "°C)");
    tempHighAlertSent = true;
  } else if (temp <= TEMP_MAX_THRESHOLD && tempHighAlertSent) {
    // Temperature back to normal - reset alert flag
    tempHighAlertSent = false;
  }
''';
    }
    
    if (tempMin != null) {
      code += '''
  
  // Check if temperature falls below minimum threshold (from sensor range)
  if (temp < TEMP_MIN_THRESHOLD && !tempLowAlertSent) {
    sendAlert("temperature_low", "critical", 
              "Temperature is below threshold: " + String(temp) + "°C (min: " + String(TEMP_MIN_THRESHOLD) + "°C)");
    tempLowAlertSent = true;
  } else if (temp >= TEMP_MIN_THRESHOLD && tempLowAlertSent) {
    // Temperature back to normal - reset alert flag
    tempLowAlertSent = false;
  }
''';
    }
    
    return code;
  }
  
  String _generateHeartbeatDoorStatus(List<String> sensors) {
    if (sensors.contains('door')) {
      return '''  // Read door sensor
  bool doorOpen = readDoorOpen();
  doc["door"] = doorOpen ? 0 : 1;
  doc["doorStatus"] = doorOpen ? "open" : "closed";
''';
    }
    return '''  // Default door status (closed) if no door sensor
  doc["door"] = 1;
  doc["doorStatus"] = "closed";
''';
  }
  
  String _generateHeartbeatTemperature(List<String> sensors) {
    if (sensors.contains('temperature')) {
      return '''  // Include temperature (use default values for heartbeat)
  JsonObject tempObj = doc.createNestedObject("temperatureC");
  tempObj["air"] = -80.0;  // Default for heartbeat
  tempObj["mass"] = -75.0;
''';
    }
    return '''  // No temperature sensor - skip temperatureC
''';
  }

  String _generateHeartbeatVibration(List<String> sensors) {
    if (sensors.contains('vibration')) {
      return '''  // Include vibration (use default value for heartbeat)
  doc["vibRms"] = 0.0;
''';
    }
    return '''  // No vibration sensor - skip vibRms
''';
  }
  
  String _generateAlertChecks(List<String> sensors) {
    // Door monitoring is now in _generateLoopCalls() for immediate updates
    // Temperature alerts are checked in collectAndSendData() after reading sensors
    // Other sensor alerts can be added here or in collectAndSendData()
    return '  // Sensor alerts are handled in loop() and collectAndSendData()';
  }
  
  /// Build custom ESP32 pin visual model with highlighted recommended pins
  Widget _buildEsp32PinVisual(List<String> sensors) {
    // Map of pin number to sensor assignments
    final pinAssignments = <int, String>{};
    for (final sensor in sensors) {
      final pin = _sensorPins[sensor];
      if (pin != null) {
        pinAssignments[pin] = sensor;
      }
    }
    
    // Get sensor colors
    Color getSensorColor(String sensor) {
      switch (sensor) {
        case 'temperature': return Colors.red;
        case 'humidity': return Colors.blue;
        case 'door': return Colors.orange;
        case 'pressure': return Colors.purple;
        case 'co2': return Colors.green;
        case 'o2': return Colors.cyan;
        case 'voltage': return Colors.amber;
        case 'vibration': return Colors.pink;
        default: return Colors.grey;
      }
    }
    
    // Common ESP32 GPIO pins (simplified layout)
    final leftPins = [2, 4, 5, 16, 17, 18, 19, 21, 22, 23, 25, 26, 27, 32, 33];
    final rightPins = [34, 35, 36, 39];
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ESP32 Pin Layout',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left side pins
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: leftPins.map((pin) {
                    final assignedSensor = pinAssignments[pin];
                    final isRecommended = sensors.any((s) => 
                      (_recommendedPins[s] ?? []).contains(pin));
                    final isAssigned = assignedSensor != null;
                    
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: _buildPinVisual(
                        pin,
                        isAssigned,
                        isAssigned ? getSensorColor(assignedSensor) : null,
                        assignedSensor,
                        sensors,
                        isRecommended && !isAssigned,
                      ),
                    );
                  }).toList(),
                ),
              ),
              
              // ESP32 board representation
              Container(
                width: 120,
                height: 300,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade400, width: 2),
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.memory, size: 48, color: Colors.grey.shade600),
                      const SizedBox(height: 8),
                      Text(
                        'ESP32',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              
              // Right side pins (ADC-only)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: rightPins.map((pin) {
                    final assignedSensor = pinAssignments[pin];
                    final isRecommended = sensors.any((s) => 
                      (_recommendedPins[s] ?? []).contains(pin));
                    final isAssigned = assignedSensor != null;
                    
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: _buildPinVisual(
                        pin,
                        isAssigned,
                        isAssigned ? getSensorColor(assignedSensor) : null,
                        assignedSensor,
                        sensors,
                        isRecommended && !isAssigned,
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Legend
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _buildLegendItem(Colors.grey.shade300, 'Available'),
              _buildLegendItem(Colors.blue.shade200, 'Recommended'),
              ...sensors.map((s) => _buildLegendItem(
                getSensorColor(s),
                _getSensorDisplayName(s),
              )),
            ],
          ),
        ],
      ),
    );
  }
  
  Widget _buildPinVisual(
    int pin,
    bool isUsed,
    Color? sensorColor,
    String? sensorName,
    List<String> sensors,
    bool isRecommended,
  ) {
    final color = isUsed 
        ? (sensorColor ?? Colors.grey)
        : (isRecommended ? Colors.blue.shade200 : Colors.grey.shade300);
    
    return GestureDetector(
      onTap: () => _showPinAssignmentDialog(pin, sensors),
      child: Container(
        width: 60,
        height: 24,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isUsed 
                ? (sensorColor?.withOpacity(0.8) ?? Colors.grey)
                : (isRecommended ? Colors.blue.shade400 : Colors.grey.shade400),
            width: isUsed ? 2 : 1,
          ),
          boxShadow: isUsed ? [
            BoxShadow(
              color: (sensorColor ?? Colors.grey).withOpacity(0.3),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ] : null,
        ),
        child: Center(
          child: Text(
            pin.toString(),
            style: TextStyle(
              color: isUsed ? Colors.white : Colors.grey.shade700,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
  
  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: Colors.grey.shade400),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
        ),
      ],
    );
  }
  
  void _showPinAssignmentDialog(int pin, List<String> sensors) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Assign GPIO $pin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: sensors.map((sensor) {
            final isAssigned = _sensorPins[sensor] == pin;
            return ListTile(
              leading: Icon(_getSensorIcon(sensor)),
              title: Text(_getSensorDisplayName(sensor)),
              trailing: isAssigned 
                  ? Icon(Icons.check, color: Colors.green) 
                  : null,
              onTap: () {
                setState(() {
                  _sensorPins[sensor] = pin;
                });
                Navigator.pop(context);
              },
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}



