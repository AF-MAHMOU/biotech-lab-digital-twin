import 'package:flutter/material.dart';
import 'dart:math';
import '../../core/constants/app_colors.dart';
import '../../data/models/device_architecture_config.dart';

class GridPainter extends CustomPainter {
  final bool isEditMode;
  
  GridPainter({this.isEditMode = false});
  
  @override
  void paint(Canvas canvas, Size size) {
    // For edit mode: gray grid lines on white background
    // For normal mode: white grid lines on dark background
    final gridPaint = Paint()
      ..color = isEditMode ? Colors.grey.shade300 : Colors.white.withOpacity(0.1)
      ..strokeWidth = isEditMode ? 0.5 : 1.0;

    // Draw vertical lines
    for (double x = 0; x <= size.width; x += 20) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        gridPaint,
      );
    }

    // Draw horizontal lines
    for (double y = 0; y <= size.height; y += 20) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        gridPaint,
      );
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

class DeviceArchitectureMap extends StatefulWidget {
  final String deviceId;
  final String deviceType;
  final Map<String, dynamic> deviceData;
  final List<String> detectedIssues;
  final DeviceArchitectureConfig? customConfig;
  final bool showInteractiveElements;
  final Function(String componentId, Map<String, dynamic> data)? onComponentTap;

  const DeviceArchitectureMap({
    super.key,
    required this.deviceId,
    required this.deviceType,
    required this.deviceData,
    required this.detectedIssues,
    this.customConfig,
    this.showInteractiveElements = true,
    this.onComponentTap,
  });

  @override
  State<DeviceArchitectureMap> createState() => _DeviceArchitectureMapState();
}

class _DeviceArchitectureMapState extends State<DeviceArchitectureMap>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late AnimationController _cryoFlowController;
  late AnimationController _co2BubbleController;
  late AnimationController _tempGradientController;
  late Animation<double> _pulseAnimation;
  late Animation<double> _cryoFlowAnimation;
  late Animation<double> _co2BubbleAnimation;
  late Animation<double> _tempGradientAnimation;
  
  bool _isExpanded = false;
  bool _isEditMode = false; // New edit mode state
  bool _isFullscreenEdit = false; // Fullscreen edit mode state
  bool _isResizeMode = false; // Separate resize mode (false = move mode)
  DeviceArchitectureConfig? _config;
  DeviceArchitectureConfig? _originalConfig; // Store original config
  DeviceState? _deviceState;
  final Map<String, bool> _hoveredComponents = {};
  final Map<String, bool> _selectedComponents = {}; // Track selected components
  String? _draggingComponentId; // Track which component is being dragged
  Offset? _dragStartPosition; // Track drag start position

  @override
  void initState() {
    super.initState();
    
    _initializeAnimations();
    _initializeConfig();
    _initializeDeviceState();
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          _pulseController.repeat(reverse: true);
          _cryoFlowController.repeat();
          _co2BubbleController.repeat();
          _tempGradientController.repeat(reverse: true);
        } catch (e) {
          // Controllers not ready yet, will retry on next frame
        }
      }
    });
  }

  void _initializeAnimations() {
    _pulseController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    );
    
    _cryoFlowController = AnimationController(
      duration: const Duration(seconds: 4),
      vsync: this,
    );

    _co2BubbleController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    _tempGradientController = AnimationController(
      duration: const Duration(seconds: 5),
      vsync: this,
    );

    _pulseAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 1.03), weight: 1),
      TweenSequenceItem(tween: Tween<double>(begin: 1.03, end: 1.0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    ));

    _cryoFlowAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _cryoFlowController,
      curve: Curves.linear,
    ));

    _co2BubbleAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _co2BubbleController,
      curve: Curves.easeInOut,
    ));

    _tempGradientAnimation = Tween<double>(
      begin: 0.3,
      end: 0.7,
    ).animate(CurvedAnimation(
      parent: _tempGradientController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void didUpdateWidget(DeviceArchitectureMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    
    // Check if device data has changed
    if (oldWidget.deviceData != widget.deviceData) {
      print('🔄 DeviceArchitectureMap: Device data updated for ${widget.deviceId}');
      _initializeDeviceState();
    }
    
    // Check if detected issues have changed
    if (oldWidget.detectedIssues != widget.detectedIssues) {
      print('🔄 DeviceArchitectureMap: Detected issues updated: ${widget.detectedIssues}');
      setState(() {
        // Trigger rebuild to update component colors
      });
    }
  }

  @override
  void dispose() {
    try {
      _pulseController.dispose();
    } catch (e) {
      // Controller already disposed or not initialized
    }
    try {
      _cryoFlowController.dispose();
    } catch (e) {
      // Controller already disposed or not initialized
    }
    try {
      _co2BubbleController.dispose();
    } catch (e) {
      // Controller already disposed or not initialized
    }
    try {
      _tempGradientController.dispose();
    } catch (e) {
      // Controller already disposed or not initialized
    }
    super.dispose();
  }

  void _initializeConfig() {
    _config = widget.customConfig ?? _getDeviceSpecificConfig();
    _originalConfig = _getDeviceSpecificConfig(); // Store original config
  }

  DeviceArchitectureConfig _getDeviceSpecificConfig() {
    switch (widget.deviceType) {
      case 'ULT Freezer':
        return DeviceArchitectureConfig(
          deviceName: 'ULT FREEZER',
          deviceType: 'ULT Freezer',
          labels: {
            'main_cabinet': 'Main Cabinet',
            'refrigeration_lines': 'Refrigeration Lines',
            'cryo_chamber': 'Cryogenic Chamber',
            'compressor_bay': 'Compressor Bay',
            'control_bay': 'Control System',
          },
          colorScheme: ColorScheme(
            primary: const Color(0xFF0066CC),
            secondary: const Color(0xFF00B4FF),
            surface: const Color(0xFF001F3F),
            background: const Color(0xFF001F3F),
            error: const Color(0xFFFF4136),
            onPrimary: Colors.white,
            onSecondary: Colors.white,
            onSurface: Colors.white,
            onBackground: Colors.white,
            onError: Colors.white,
            brightness: Brightness.dark,
          ),
          components: [
            // Cryogenic cooling system components
            ArchitectureComponent(
              id: 'compressor_stage1',
              name: 'R290 Compressor',
              type: ComponentType.mechanical,
              position: Position(left: 80, top: 60, width: 40, height: 25),
              icon: Icons.compress,
              interactive: true,
              animated: true,
              relatedIssues: ['compressor', 'pressure', 'R290'],
              metadata: {'refrigerant': 'R290', 'max_pressure': '28 bar'},
            ),
            ArchitectureComponent(
              id: 'compressor_stage2',
              name: 'R170 Compressor',
              type: ComponentType.mechanical,
              position: Position(left: 80, top: 100, width: 40, height: 25),
              icon: Icons.ac_unit,
              interactive: true,
              animated: true,
              relatedIssues: ['compressor', 'cryogenic', 'R170'],
              metadata: {'refrigerant': 'R170', 'stage': 'cryogenic'},
            ),
            ArchitectureComponent(
              id: 'evaporator',
              name: 'Evaporator Coils',
              type: ComponentType.mechanical,
              position: Position(left: 140, top: 80, width: 60, height: 40),
              icon: Icons.waves,
              interactive: true,
              animated: false,
              relatedIssues: ['cooling', 'temperature', 'coils'],
            ),
            ArchitectureComponent(
              id: 'temp_sensor',
              name: 'Temperature Sensor',
              type: ComponentType.sensor,
              position: Position(left: 160, top: 140, width: 20, height: 20),
              icon: Icons.thermostat,
              interactive: true,
              animated: true,
              relatedIssues: ['sensor', 'temperature', 'calibration'],
              metadata: {'range': '-90°C to +40°C'},
            ),
            ArchitectureComponent(
              id: 'control_board',
              name: 'Main Control Board',
              type: ComponentType.electrical,
              position: Position(left: 40, top: 160, width: 50, height: 30),
              icon: Icons.memory,
              interactive: true,
              animated: false,
              relatedIssues: ['firmware', 'control', 'electronics'],
              metadata: {'firmware': '380.02.04'},
            ),
            ArchitectureComponent(
              id: 'pressure_sensor',
              name: 'Pressure Monitor',
              type: ComponentType.sensor,
              position: Position(left: 110, top: 160, width: 18, height: 18),
              icon: Icons.speed,
              interactive: true,
              animated: true,
              relatedIssues: ['pressure', 'safety', 'refrigerant'],
              metadata: {'max_pressure': '28 bar'},
            ),
          ],
          zones: [
            ArchitectureZone(
              id: 'cryo_chamber',
              name: 'CRYO CHAMBER\n-76.7°C',
              position: Position(left: 130, top: 30, width: 120, height: 100),
              borderRadius: BorderRadius.circular(8),
              relatedIssues: ['temperature', 'cooling', 'chamber'],
            ),
            ArchitectureZone(
              id: 'compressor_bay',
              name: 'COMPRESSOR BAY',
              position: Position(left: 40, top: 40, width: 90, height: 100),
              borderRadius: BorderRadius.circular(6),
              relatedIssues: ['compressor', 'mechanical', 'vibration'],
            ),
            ArchitectureZone(
              id: 'control_bay',
              name: 'CONTROL SYSTEM',
              position: Position(left: 30, top: 150, width: 130, height: 50),
              borderRadius: BorderRadius.circular(6),
              relatedIssues: ['electronics', 'firmware', 'control'],
            ),
          ],
        );

      case 'CO2 Incubator':
        return DeviceArchitectureConfig(
          deviceName: 'CO₂ INCUBATOR',
          deviceType: 'CO2 Incubator',
          labels: {
            'main_cabinet': 'Main Cabinet',
            'gas_lines': 'Gas Control Lines',
            'incubation_chamber': 'Incubation Chamber',
            'control_module': 'Control Module',
            'gas_system': 'Gas System',
          },
          colorScheme: ColorScheme(
            primary: const Color(0xFF2ECC40),
            secondary: const Color(0xFF01FF70),
            surface: const Color(0xFF003300),
            background: const Color(0xFF003300),
            error: const Color(0xFFFF4136),
            onPrimary: Colors.white,
            onSecondary: Colors.white,
            onSurface: Colors.white,
            onBackground: Colors.white,
            onError: Colors.white,
            brightness: Brightness.dark,
          ),
          components: [
            // CO2 and environmental control components
            ArchitectureComponent(
              id: 'co2_sensor',
              name: 'CO₂ Sensor',
              type: ComponentType.sensor,
              position: Position(left: 70, top: 60, width: 22, height: 22),
              icon: Icons.co2,
              interactive: true,
              animated: true,
              relatedIssues: ['CO2', 'sensor', 'calibration'],
            ),
            ArchitectureComponent(
              id: 'o2_sensor',
              name: 'O₂ Sensor',
              type: ComponentType.sensor,
              position: Position(left: 100, top: 60, width: 22, height: 22),
              icon: Icons.air,
              interactive: true,
              animated: true,
              relatedIssues: ['oxygen', 'sensor', 'atmosphere'],
            ),
            ArchitectureComponent(
              id: 'humidity_sensor',
              name: 'Humidity Sensor',
              type: ComponentType.sensor,
              position: Position(left: 130, top: 60, width: 22, height: 22),
              icon: Icons.water_drop,
              interactive: true,
              animated: true,
              relatedIssues: ['humidity', 'sensor', 'H₂O'],
            ),
            ArchitectureComponent(
              id: 'heating_element',
              name: 'Heating System',
              type: ComponentType.mechanical,
              position: Position(left: 60, top: 100, width: 50, height: 25),
              icon: Icons.local_fire_department,
              interactive: true,
              animated: true,
              relatedIssues: ['heating', 'temperature', 'element'],
              metadata: {'max_temp': '180°C'},
            ),
            ArchitectureComponent(
              id: 'gas_mixer',
              name: 'Gas Mixing Chamber',
              type: ComponentType.mechanical,
              position: Position(left: 120, top: 100, width: 50, height: 25),
              icon: Icons.science,
              interactive: true,
              animated: false,
              relatedIssues: ['gas', 'mixing', 'atmosphere'],
            ),
            ArchitectureComponent(
              id: 'main_controller',
              name: 'Main Controller',
              type: ComponentType.electrical,
              position: Position(left: 40, top: 150, width: 45, height: 30),
              icon: Icons.smart_toy,
              interactive: true,
              animated: false,
              relatedIssues: ['control', 'firmware', 'electronics'],
              metadata: {'sw_version': '337.03.02'},
            ),
            ArchitectureComponent(
              id: 'safety_controller',
              name: 'Safety Controller',
              type: ComponentType.electrical,
              position: Position(left: 100, top: 150, width: 45, height: 30),
              icon: Icons.security,
              interactive: true,
              animated: false,
              relatedIssues: ['safety', 'controller', 'DIN 12880'],
              metadata: {'class': '3.1'},
            ),
            ArchitectureComponent(
              id: 'ethernet_module',
              name: 'Ethernet Module',
              type: ComponentType.electrical,
              position: Position(left: 160, top: 150, width: 40, height: 25),
              icon: Icons.lan,
              interactive: true,
              animated: false,
              relatedIssues: ['network', 'ethernet', 'connectivity'],
              metadata: {'mac': '00-0C-D8-0C-8A-E4'},
            ),
          ],
          zones: [
            ArchitectureZone(
              id: 'incubation_chamber',
              name: 'INCUBATION\nCHAMBER',
              position: Position(left: 50, top: 30, width: 140, height: 80),
              borderRadius: BorderRadius.circular(10),
              relatedIssues: ['temperature', 'CO2', 'humidity'],
            ),
            ArchitectureZone(
              id: 'control_module',
              name: 'CONTROL MODULE',
              position: Position(left: 30, top: 140, width: 180, height: 50),
              borderRadius: BorderRadius.circular(8),
              relatedIssues: ['electronics', 'control', 'firmware'],
            ),
            ArchitectureZone(
              id: 'gas_system',
              name: 'GAS SYSTEM',
              position: Position(left: 50, top: 90, width: 130, height: 40),
              borderRadius: BorderRadius.circular(6),
              relatedIssues: ['CO2', 'O2', 'gas', 'atmosphere'],
            ),
          ],
        );

      default:
        return DeviceArchitectureConfig.fromDeviceType(widget.deviceType);
    }
  }

  void _initializeDeviceState() {
    _deviceState = DeviceState.fromDeviceData(widget.deviceData);
    print('🔍 DeviceArchitectureMap: Initialized device state for ${widget.deviceId}');
    print('   Door state: ${_deviceState?.componentStates['door']}');
    print('   Temperature: ${_deviceState?.sensorData['temperature']}');
    print('   Is online: ${_deviceState?.isOnline}');
  }

  // Edit mode methods
  void _toggleEditMode() {
    if (!_isEditMode) {
      // Save original positions before entering edit mode
      _saveOriginalPositions();
      
      // Enter edit mode - open fullscreen
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.orange.shade800,
              title: Row(
                children: [
                  Icon(Icons.edit, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Edit Mode - ${_config?.deviceName ?? 'Device'}',
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              actions: [
                // Mode Toggle Button
                StatefulBuilder(
                  builder: (context, setState) => Container(
                    margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Move Mode Button
                        InkWell(
                          onTap: () {
                            print('🔧 Mode button tapped: Move Mode');
                            if (mounted) {
                              print('🔄 Setting _isResizeMode = false');
                              setState(() {
                                _isResizeMode = false;
                              });
                              _showModeTip(context, 'Move Mode');
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: !_isResizeMode ? Colors.orange : Colors.transparent,
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(8),
                                bottomLeft: Radius.circular(8),
                              ),
                            ),
                            child: Icon(
                              Icons.open_with,
                              color: !_isResizeMode ? Colors.white : Colors.grey.shade700,
                              size: 20,
                            ),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 24,
                          color: Colors.grey.shade500,
                        ),
                        // Resize Mode Button
                        InkWell(
                          onTap: () {
                            print('🔧 Mode button tapped: Resize Mode');
                            if (mounted) {
                              print('🔄 Setting _isResizeMode = true');
                              setState(() {
                                _isResizeMode = true;
                              });
                              _showModeTip(context, 'Resize Mode');
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: _isResizeMode ? Colors.orange : Colors.transparent,
                              borderRadius: BorderRadius.only(
                                topRight: Radius.circular(8),
                                bottomRight: Radius.circular(8),
                              ),
                            ),
                            child: Icon(
                              Icons.aspect_ratio,
                              color: _isResizeMode ? Colors.white : Colors.grey.shade700,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () {
                    _resetToOriginalPositions();
                  },
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  tooltip: 'Reset to Original',
                ),
                IconButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: 'Exit Edit Mode',
                ),
              ],
            ),
            body: StatefulBuilder(
              builder: (context, fullscreenSetState) {
                return Container(
                  width: double.infinity,
                  height: double.infinity,
                  color: Colors.black, // DARK BACKGROUND to match the original map
                  child: _buildArchitectureMap(fullscreenSetState), // Use the SAME map but editable
                );
              },
            ),
          ),
        ),
      );
    }
  }

  // Store overlay positions for editing
  Map<String, Offset> _overlayPositions = {};
  
  // Store original positions for reset
  Map<String, Offset> _originalOverlayPositions = {};
  Map<String, Position> _originalComponentPositions = {};
  Map<String, Position> _originalZonePositions = {};
  
  void _saveOriginalPositions() {
    // Save original overlay positions
    _originalOverlayPositions = Map.from(_overlayPositions);
    
    // Save original component positions
    if (_config != null) {
      for (final component in _config!.components) {
        _originalComponentPositions[component.id] = component.position;
      }
      
      // Save original zone positions
      for (final zone in _config!.zones) {
        _originalZonePositions[zone.id] = zone.position;
      }
    }
  }
  
  void _resetToOriginalPositions() {
    // Restore component positions
    if (_config != null) {
      for (int i = 0; i < _config!.components.length; i++) {
        final id = _config!.components[i].id;
        if (_originalComponentPositions.containsKey(id)) {
          final originalPos = _originalComponentPositions[id]!;
          _config!.components[i] = ArchitectureComponent(
            id: _config!.components[i].id,
            name: _config!.components[i].name,
            type: _config!.components[i].type,
            position: originalPos,
            icon: _config!.components[i].icon,
            interactive: _config!.components[i].interactive,
            animated: _config!.components[i].animated,
            relatedIssues: _config!.components[i].relatedIssues,
            metadata: _config!.components[i].metadata,
          );
        }
      }
      
      // Restore zone positions
      for (int i = 0; i < _config!.zones.length; i++) {
        final id = _config!.zones[i].id;
        if (_originalZonePositions.containsKey(id)) {
          final originalPos = _originalZonePositions[id]!;
          _config!.zones[i] = ArchitectureZone(
            id: _config!.zones[i].id,
            name: _config!.zones[i].name,
            position: originalPos,
            borderRadius: _config!.zones[i].borderRadius,
            relatedIssues: _config!.zones[i].relatedIssues,
          );
        }
      }
    }
    
    // Restore overlay positions
    _overlayPositions = Map.from(_originalOverlayPositions);
    
    // Clear selections
    _selectedComponents.clear();
    _draggingComponentId = null;
    
    setState(() {});
    
    // Show confirmation
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Reset to original positions'),
        duration: Duration(seconds: 2),
        backgroundColor: Colors.green,
      ),
    );
  }
  
  List<Widget> _buildMovableOverlays(void Function(void Function()) fullscreenSetState) {
    // Initialize overlay positions if empty
    if (_overlayPositions.isEmpty) {
      _overlayPositions = {
        'doorStatus': const Offset(20, 20),
        'deviceLabel': const Offset(10, 10),
        'sensorData': const Offset(20, 400),
      };
    }
    
    return [
      // Door Status Overlay
      _buildMovableOverlay(
        'doorStatus',
        'Door Status',
        _overlayPositions['doorStatus'] ?? const Offset(20, 20),
        _getDoorStatusWidget(),
        fullscreenSetState,
      ),
      
      // Device Label - create non-Positioned version for edit mode
      _buildMovableOverlay(
        'deviceLabel',
        'Device Label',
        _overlayPositions['deviceLabel'] ?? const Offset(10, 10),
        _buildDeviceLabelContent(),
        fullscreenSetState,
      ),
      
      // Sensor Data Panel
      _buildMovableOverlay(
        'sensorData',
        'Sensor Data',
        _overlayPositions['sensorData'] ?? const Offset(20, 400),
        _buildSensorDataPanel(),
        fullscreenSetState,
      ),
    ];
  }
  
  Widget _buildMovableOverlay(
    String overlayId,
    String label,
    Offset position,
    Widget child,
    void Function(void Function()) fullscreenSetState,
  ) {
    final isSelected = _selectedComponents[overlayId] ?? false;
    
    return Positioned(
      left: position.dx,
      top: position.dy,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedComponents[overlayId] = !isSelected;
          });
        },
        onPanStart: !_isResizeMode ? (details) {
          setState(() {
            _selectedComponents[overlayId] = true;
            _draggingComponentId = overlayId;
            _dragStartPosition = details.localPosition;
          });
        } : null,
        onPanUpdate: !_isResizeMode ? (details) {
          if (_draggingComponentId == overlayId) {
            // Apply grid snapping
            final gridSize = 20.0;
            final rawNewPosition = Offset(
              position.dx + details.delta.dx,
              position.dy + details.delta.dy,
            );
            
            final newPosition = Offset(
              (rawNewPosition.dx / gridSize).round() * gridSize,
              (rawNewPosition.dy / gridSize).round() * gridSize,
            );
            
            setState(() {
              _overlayPositions[overlayId] = newPosition;
            });
            fullscreenSetState(() {});
          }
        } : null,
        onPanEnd: (details) {
          setState(() {
            _draggingComponentId = null;
            _dragStartPosition = null;
          });
        },
        child: Container(
          padding: EdgeInsets.all(isSelected ? 2 : 0),
          decoration: isSelected 
              ? BoxDecoration(
                  border: Border.all(
                    color: Colors.yellow,
                    width: 2,
                  ),
                )
              : null,
          child: child,
        ),
      ),
    );
  }
  
  Widget _buildSensorDataPanel() {
    if (_deviceState == null) return const SizedBox.shrink();
    
    final liveData = widget.deviceData['liveData'] as Map<String, dynamic>? ?? {};
    
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sensor Data',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          if (liveData['humidity'] != null)
            Text('Humidity: ${liveData['humidity']}%'),
          if (liveData['co2Percent'] != null)
            Text('CO2: ${liveData['co2Percent']}%'),
          if (liveData['o2Percent'] != null)
            Text('O2: ${liveData['o2Percent']}%'),
        ],
      ),
    );
  }
  
  Widget _getDoorStatusWidget() {
    if (_deviceState == null) return const SizedBox.shrink();
    
    // Get door status from componentStates
    final isDoorOpen = _deviceState!.componentStates['door'] ?? false;
    
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDoorOpen ? Colors.red.shade50 : Colors.green.shade50,
        border: Border.all(
          color: isDoorOpen ? Colors.red.shade300 : Colors.green.shade300,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.door_front_door,
            color: isDoorOpen ? Colors.red : Colors.green,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            isDoorOpen ? 'OPEN' : 'CLOSED',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDoorOpen ? Colors.red : Colors.green,
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildFullscreenEditMap() {
    // This method is no longer used in fullscreen edit mode
    // Components are now built directly in the StatefulBuilder
    return Container();
  }
  
  void _showModeTip(BuildContext context, String mode) {
    String message;
    if (mode == 'Move Mode') {
      message = 'Tap a component, then use the blue drag handle to move it around';
    } else if (mode == 'Resize Mode') {
      message = 'Tap a component, then use the corner handles to resize it';
    } else {
      message = 'Tap components to edit them';
    }
    
    // Clear any existing snackbars before showing new one
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    scaffoldMessenger.clearSnackBars();
    
    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              mode == 'Move Mode' ? Icons.open_with : Icons.aspect_ratio,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.orange.shade800,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  void _selectComponent(String componentId, {bool forceEditMode = false}) {
    // Allow selection if in edit mode OR forced edit mode
    if (!_isEditMode && !forceEditMode) {
      print('❌ _selectComponent: Not in edit mode (force: $forceEditMode, _isEditMode: $_isEditMode)');
      return;
    }
    final isCurrentlySelected = _selectedComponents[componentId] ?? false;
    print('🎯 _selectComponent: $componentId, was: $isCurrentlySelected, now: ${!isCurrentlySelected}');
    setState(() {
      if (isCurrentlySelected) {
        // If already selected, deselect it
        _selectedComponents.clear();
      } else {
        // Clear all other selections - only one at a time
        _selectedComponents.clear();
        // Select the new component
        _selectedComponents[componentId] = true;
      }
    });
    print('📋 Current selection: ${_selectedComponents}');
  }

  void _moveComponent(String componentId, Offset newPosition, {bool forceEditMode = false, void Function()? onUpdate}) {
    // Allow movement if in edit mode OR forced edit mode
    if (!_isEditMode && !forceEditMode || _config == null) {
      return;
    }
    
    final componentIndex = _config!.components.indexWhere((c) => c.id == componentId);
    if (componentIndex == -1) {
      return;
    }
    
    // Update config
    _config!.components[componentIndex] = ArchitectureComponent(
      id: _config!.components[componentIndex].id,
      name: _config!.components[componentIndex].name,
      type: _config!.components[componentIndex].type,
      position: Position(
        left: newPosition.dx,
        top: newPosition.dy,
        width: _config!.components[componentIndex].position.width,
        height: _config!.components[componentIndex].position.height,
      ),
      icon: _config!.components[componentIndex].icon,
      interactive: _config!.components[componentIndex].interactive,
      animated: _config!.components[componentIndex].animated,
      relatedIssues: _config!.components[componentIndex].relatedIssues,
      metadata: _config!.components[componentIndex].metadata,
    );
    
    // Call the update callback if provided (for real-time updates in fullscreen)
    // Throttle updates to avoid lag
    if (onUpdate != null) {
      onUpdate();
    }
  }

  void _resizeComponent(String componentId, Size newSize, {bool forceEditMode = false}) {
    if ((!_isEditMode && !forceEditMode) || _config == null) return;
    
    setState(() {
      final componentIndex = _config!.components.indexWhere((c) => c.id == componentId);
      if (componentIndex != -1) {
        _config!.components[componentIndex] = ArchitectureComponent(
          id: _config!.components[componentIndex].id,
          name: _config!.components[componentIndex].name,
          type: _config!.components[componentIndex].type,
          position: Position(
            left: _config!.components[componentIndex].position.left,
            top: _config!.components[componentIndex].position.top,
            width: newSize.width,
            height: newSize.height,
          ),
          icon: _config!.components[componentIndex].icon,
          interactive: _config!.components[componentIndex].interactive,
          animated: _config!.components[componentIndex].animated,
          relatedIssues: _config!.components[componentIndex].relatedIssues,
          metadata: _config!.components[componentIndex].metadata,
        );
      }
    });
  }

  void _resetToOriginal() {
    setState(() {
      _config = DeviceArchitectureConfig.fromDeviceType(widget.deviceType);
      _selectedComponents.clear();
      _draggingComponentId = null;
      _dragStartPosition = null;
    });
  }

  Color _getComponentColor(ArchitectureComponent component) {
    if (_deviceState?.isOnline == false) {
      return Colors.grey.shade600;
    }
    
    final bool hasIssue = widget.detectedIssues.isNotEmpty && 
        widget.detectedIssues.any((issue) => 
          component.relatedIssues.any((relatedIssue) => 
            issue.toLowerCase().contains(relatedIssue.toLowerCase())
          )
        );
    
    if (hasIssue) {
      return Colors.orange; // More vibrant error color
    }
    
    return _config?.colorScheme.secondary ?? Colors.blue;
  }

  Color _getZoneColor(ArchitectureZone zone) {
    if (_deviceState?.isOnline == false) {
      return Colors.grey.shade300;
    }
    
    if (widget.detectedIssues.isEmpty) {
      return _config?.colorScheme.secondary.withOpacity(0.4) ?? Colors.green.withOpacity(0.4);
    }
    
    // Check if this zone is mentioned in detected issues
    bool hasIssue = widget.detectedIssues.any((issue) => 
      zone.relatedIssues.any((relatedIssue) => 
        issue.toLowerCase().contains(relatedIssue.toLowerCase())
      )
    );
    
    if (hasIssue) {
      return _config?.colorScheme.error.withOpacity(0.4) ?? Colors.red.withOpacity(0.4);
    }
    
    return _config?.colorScheme.secondary.withOpacity(0.4) ?? Colors.green.withOpacity(0.4);
  }

  List<BoxShadow> _getComponentShadows(ArchitectureComponent component) {
    final color = _getComponentColor(component);
    final bool hasIssue = widget.detectedIssues.isNotEmpty && 
        widget.detectedIssues.any((issue) => 
          component.relatedIssues.any((relatedIssue) => 
            issue.toLowerCase().contains(relatedIssue.toLowerCase())
          )
        );

    if (hasIssue) {
      return [
        BoxShadow(
          color: color.withOpacity(0.8),
          blurRadius: 15,
          spreadRadius: 2,
        ),
        BoxShadow(
          color: color.withOpacity(0.4),
          blurRadius: 30,
          spreadRadius: 5,
        ),
      ];
    }

    return [
      BoxShadow(
        color: color.withOpacity(0.3),
        blurRadius: 10,
        spreadRadius: 1,
      ),
    ];
  }

  Gradient _getComponentGradient(ArchitectureComponent component) {
    final baseColor = _getComponentColor(component);
    
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        baseColor.withOpacity(0.9),
        baseColor.withOpacity(0.7),
        baseColor.withOpacity(0.9),
      ],
      stops: const [0.0, 0.5, 1.0],
    );
  }

  bool _isDeviceOffline() {
    return _deviceState?.isOnline == false;
  }

  double _getResponsiveHeight() {
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    
    // Calculate responsive height based on screen size - increased for better spacing
    if (screenHeight < 600) {
      // Small screens (phones in portrait)
      return screenHeight * 0.7; // Increased from 60% to 70%
    } else if (screenHeight < 800) {
      // Medium screens (phones in landscape, small tablets)
      return screenHeight * 0.6; // Increased from 50% to 60%
    } else {
      // Large screens (tablets, desktop)
      return screenHeight * 0.5; // Increased from 40% to 50%
    }
  }

  double _getMapWidth() {
    if (_isFullscreenEdit) {
      return MediaQuery.of(context).size.width;
    }
    final screenWidth = MediaQuery.of(context).size.width;
    return screenWidth - 32; // Account for padding
  }

  double _getMapHeight() {
    if (_isFullscreenEdit) {
      final screenHeight = MediaQuery.of(context).size.height;
      final appBarHeight = kToolbarHeight;
      final statusBarHeight = MediaQuery.of(context).padding.top;
      return screenHeight - appBarHeight - statusBarHeight;
    }
    return _getResponsiveHeight() - 20; // Account for padding
  }

  void _toggleExpanded() {
    setState(() {
      _isExpanded = !_isExpanded;
    });
  }

  void _onComponentTap(ArchitectureComponent component) {
    if (widget.onComponentTap != null) {
      final componentData = {
        'id': component.id,
        'name': component.name,
        'type': component.type.toString(),
        'status': _deviceState?.componentStatuses[component.id] ?? 'Unknown',
        'state': _deviceState?.componentStates[component.id] ?? false,
        'sensorData': _deviceState?.sensorData,
        'metadata': component.metadata,
      };
      widget.onComponentTap!(component.id, componentData);
    }
  }

  Widget _buildArchitectureMap([void Function(void Function())? fullscreenSetState]) {
    if (_config == null || !mounted) return const SizedBox.shrink();

    final inEditMode = fullscreenSetState != null;

    return SingleChildScrollView(
      scrollDirection: Axis.vertical,
      physics: const BouncingScrollPhysics(),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: _getMapWidth(),
            minHeight: _getMapHeight(),
          ),
          child: Container(
            width: _getMapWidth(),
            height: _getMapHeight(),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.5),
                  blurRadius: 20,
                  spreadRadius: 5,
                ),
              ],
            ),
            child: Stack(
              children: [
                // Device-specific background
                _buildDeviceSpecificBackground(),
                
                // Main cabinet/enclosure
                _buildDeviceCabinet(),
                
                // Specialized animations
                if (widget.deviceType == 'ULT Freezer') _buildCryoFlowAnimation(),
                if (widget.deviceType == 'CO2 Incubator') _buildCO2BubbleAnimation(),
                
                // Zones (editable in edit mode)
                if (inEditMode)
                  ..._config!.zones.map((zone) => _buildEditableZone(zone, fullscreenSetState))
                else
                  ..._config!.zones.map((zone) => _buildZone(zone)),
                
                // Components - Make them editable if in edit mode
                ..._config!.components.map((component) => _buildComponent(
                  component,
                  forceEditMode: inEditMode,
                  onUpdate: fullscreenSetState != null ? () => fullscreenSetState(() {}) : null,
                )),
                
                // Connection lines and data flows
                ..._buildConnectionLines(),
                
                // Device label and status (editable in edit mode)
                if (inEditMode)
                  _buildEditableDeviceLabel(fullscreenSetState)
                else
                  _buildDeviceLabel(),
                
                // Real-time data displays (editable in edit mode)
                if (inEditMode)
                  ..._buildEditableRealTimeDataDisplays(fullscreenSetState)
                else
                  ..._buildRealTimeDataDisplays(),
                
                // Interactive overlays (editable in edit mode)
                if (inEditMode && widget.showInteractiveElements)
                  ..._buildEditableInteractiveOverlays(fullscreenSetState)
                else if (widget.showInteractiveElements)
                  ..._buildInteractiveOverlays(),
                
                // Hover tooltips
                ..._buildHoverTooltips(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceSpecificBackground() {
    switch (widget.deviceType) {
      case 'ULT Freezer':
        return AnimatedBuilder(
          animation: _tempGradientController,
          builder: (context, child) {
            try {
              return Container(
                width: double.infinity,
                height: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 1.2,
                    colors: [
                      const Color(0xFF0066CC).withOpacity(_tempGradientAnimation.value * 0.3),
                      const Color(0xFF001F3F).withOpacity(0.9),
                      Colors.black,
                    ],
                  ),
                ),
                child: CustomPaint(
                  painter: _CryoGridPainter(_tempGradientAnimation.value),
                ),
              );
            } catch (e) {
              return Container(
                width: double.infinity,
                height: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: const Color(0xFF001F3F),
                ),
              );
            }
          },
        );

      case 'CO2 Incubator':
        return Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: RadialGradient(
              center: Alignment.center,
              radius: 1.2,
              colors: [
                const Color(0xFF2ECC40).withOpacity(0.2),
                const Color(0xFF003300).withOpacity(0.8),
                Colors.black,
              ],
            ),
          ),
          child: CustomPaint(
            painter: _BioGridPainter(_co2BubbleAnimation.value),
          ),
        );

      default:
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: _config!.colorScheme.surface,
          ),
        );
    }
  }

  Widget _buildDeviceCabinet() {
    switch (widget.deviceType) {
      case 'ULT Freezer':
        return _buildULTFreezerCabinet();
      case 'CO2 Incubator':
        return _buildCO2IncubatorCabinet();
      default:
        return _buildGenericCabinet();
    }
  }

  Widget _buildULTFreezerCabinet() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        try {
          return Stack(
            children: [
              // Cabinet shadow with cryo glow
              Positioned(
                left: 25,
                top: 15,
                child: Container(
                  width: 270,
                  height: 200,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF00B4FF).withOpacity(0.3),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                ),
              ),
              // Main cabinet
              Positioned(
                left: 20,
                top: 10,
                child: Container(
                  width: 280,
                  height: 210,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.grey.shade800,
                        Colors.grey.shade900,
                        const Color(0xFF001F3F),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: const Color(0xFF00B4FF).withOpacity(0.6),
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0066CC).withOpacity(0.4),
                        blurRadius: 15,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: Stack(
                      children: [
                        // Frost pattern overlay
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withOpacity(0.05),
                                Colors.transparent,
                                Colors.white.withOpacity(0.02),
                              ],
                            ),
                          ),
                        ),
                        // Temperature warning stripes
                        Positioned(
                          left: 0,
                          top: 30,
                          child: Container(
                            width: 280,
                            height: 100,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.red.withOpacity(0.3),
                                width: 2,
                                strokeAlign: BorderSide.strokeAlignInside,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        } catch (e) {
          return const SizedBox.shrink();
        }
      },
    );
  }

  Widget _buildCO2IncubatorCabinet() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        try {
          return Stack(
            children: [
              // Cabinet shadow with bio glow
              Positioned(
                left: 25,
                top: 15,
                child: Container(
                  width: 250,
                  height: 180,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2ECC40).withOpacity(0.3),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                ),
              ),
              // Main cabinet
              Positioned(
                left: 20,
                top: 10,
                child: Container(
                  width: 260,
                  height: 190,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.grey.shade700,
                        const Color(0xFF003300),
                        Colors.black,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: const Color(0xFF2ECC40).withOpacity(0.6),
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2ECC40).withOpacity(0.3),
                        blurRadius: 15,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0xFF2ECC40).withOpacity(0.1),
                            Colors.transparent,
                            const Color(0xFF2ECC40).withOpacity(0.05),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        } catch (e) {
          return const SizedBox.shrink();
        }
      },
    );
  }

  Widget _buildGenericCabinet() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        try {
          return Stack(
            children: [
              // Cabinet shadow
              Positioned(
                left: 25,
                top: 15,
                child: Container(
                  width: 250,
                  height: 180,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.3),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                ),
              ),
              // Main cabinet
              Positioned(
                left: 20,
                top: 10,
                child: Container(
                  width: 260,
                  height: 190,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.grey.shade700,
                        Colors.grey.shade900,
                        Colors.black,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: Colors.grey.withOpacity(0.6),
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.3),
                        blurRadius: 15,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        } catch (e) {
          return const SizedBox.shrink();
        }
      },
    );
  }

  Widget _buildCryoFlowAnimation() {
    return AnimatedBuilder(
      animation: _cryoFlowController,
      builder: (context, child) {
        try {
          return CustomPaint(
            painter: _CryoFlowPainter(_cryoFlowAnimation.value),
          );
        } catch (e) {
          return const SizedBox.shrink();
        }
      },
    );
  }

  Widget _buildCO2BubbleAnimation() {
    return AnimatedBuilder(
      animation: _co2BubbleController,
      builder: (context, child) {
        try {
          return CustomPaint(
            painter: _CO2BubblePainter(_co2BubbleAnimation.value),
          );
        } catch (e) {
          return const SizedBox.shrink();
        }
      },
    );
  }

  Widget _buildZone(ArchitectureZone zone) {
    return AnimatedBuilder(
      animation: _tempGradientController,
      builder: (context, child) {
        try {
          return Positioned(
            left: zone.position.left,
            top: zone.position.top,
            child: Container(
              width: zone.position.width,
              height: zone.position.height,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    _getZoneColor(zone).withOpacity(0.1),
                    _getZoneColor(zone).withOpacity(0.05),
                  ],
                ),
                borderRadius: zone.borderRadius ?? BorderRadius.circular(8),
                border: Border.all(
                  color: _getZoneColor(zone).withOpacity(0.3 + _tempGradientAnimation.value * 0.2),
                  width: 1.5,
                ),
              ),
              child: Center(
                child: Text(
                  zone.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: _getZoneColor(zone).withOpacity(0.8),
                    shadows: [
                      Shadow(
                        blurRadius: 10,
                        color: _getZoneColor(zone),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        } catch (e) {
          return const SizedBox.shrink();
        }
      },
    );
  }

  Widget _buildEditableZone(ArchitectureZone zone, void Function(void Function()) fullscreenSetState) {
    final isSelected = _selectedComponents[zone.id] ?? false;
    
    return Positioned(
      left: zone.position.left,
      top: zone.position.top,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedComponents[zone.id] = !isSelected;
          });
        },
        onPanStart: !_isResizeMode ? (details) {
          if (!isSelected) {
            _selectComponent(zone.id, forceEditMode: true);
          }
          setState(() {
            _draggingComponentId = zone.id;
            _dragStartPosition = details.localPosition;
          });
        } : null,
        onPanUpdate: !_isResizeMode ? (details) {
          if (_draggingComponentId == zone.id) {
            // DIRECT UPDATE - immediate response
            _moveZone(zone.id, Offset(
              zone.position.left + details.delta.dx,
              zone.position.top + details.delta.dy,
            ), fullscreenSetState);
          }
        } : null,
        onPanEnd: (details) {
          setState(() {
            _draggingComponentId = null;
            _dragStartPosition = null;
          });
        },
        child: Container(
          width: zone.position.width,
          height: zone.position.height,
          decoration: BoxDecoration(
            color: _getZoneColor(zone).withOpacity(0.1), // No animations
            borderRadius: zone.borderRadius ?? BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? Colors.yellow : _getZoneColor(zone).withOpacity(0.3),
              width: isSelected ? 3 : 1.5,
            ),
          ),
          child: Center(
            child: Text(
              zone.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: _getZoneColor(zone).withOpacity(0.8),
                shadows: [
                  Shadow(
                    blurRadius: 10,
                    color: _getZoneColor(zone),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _moveZone(String zoneId, Offset newPosition, void Function(void Function()) fullscreenSetState) {
    if (_config == null) return;
    
    final zoneIndex = _config!.zones.indexWhere((z) => z.id == zoneId);
    if (zoneIndex == -1) return;
    
    // Direct update - no intermediate variables
    _config!.zones[zoneIndex] = ArchitectureZone(
      id: _config!.zones[zoneIndex].id,
      name: _config!.zones[zoneIndex].name,
      position: Position(
        left: newPosition.dx,
        top: newPosition.dy,
        width: _config!.zones[zoneIndex].position.width,
        height: _config!.zones[zoneIndex].position.height,
      ),
      borderRadius: _config!.zones[zoneIndex].borderRadius,
      relatedIssues: _config!.zones[zoneIndex].relatedIssues,
    );
    
    // Immediate rebuild - no setState wrapper
    fullscreenSetState(() {});
  }

  Widget _buildComponent(ArchitectureComponent component, {bool forceEditMode = false, void Function()? onUpdate}) {
    final inEditMode = forceEditMode || _isEditMode;
    
    final isInteractive = component.interactive && widget.showInteractiveElements;
    final isHovered = _hoveredComponents[component.id] ?? false;

    Widget componentWidget = (inEditMode 
        // In edit mode: NO ANIMATIONS for smooth performance
        ? Container(
            width: component.position.width,
            height: component.position.height,
            decoration: BoxDecoration(
              color: _getComponentColor(component).withOpacity(0.9), // Solid color instead of gradient
              borderRadius: component.type == ComponentType.sensor 
                  ? BorderRadius.circular(component.position.width / 2)
                  : BorderRadius.circular(6),
              border: Border.all(
                color: _selectedComponents[component.id] ?? false
                    ? Colors.yellow.withOpacity(0.9)
                    : Colors.white.withOpacity(0.8),
                width: (_selectedComponents[component.id] ?? false) ? 3 : 1,
              ),
            ),
            child: _buildComponentContent(component),
          )
        // Normal mode: with animations
        : AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              // Get selection state inside builder so it updates when state changes
              final isSelected = _selectedComponents[component.id] ?? false;
              
              try {
                return Transform.scale(
                  scale: isHovered ? 1.2 : (component.animated ? _pulseAnimation.value : 1.0),
                  child: Container(
              width: component.position.width,
              height: component.position.height,
              decoration: BoxDecoration(
                gradient: _getComponentGradient(component),
                borderRadius: component.type == ComponentType.sensor 
                    ? BorderRadius.circular(component.position.width / 2)
                    : BorderRadius.circular(6),
                border: Border.all(
                  color: isSelected 
                      ? Colors.yellow.withOpacity(0.9)
                      : Colors.white.withOpacity(0.8),
                  width: isSelected ? 4 : (isHovered ? 2 : 1),
                ),
                boxShadow: _getComponentShadows(component),
              ),
                    child: _buildComponentContent(component),
                  ),
                );
              } catch (e) {
                return Container(
                  width: component.position.width,
                  height: component.position.height,
                  decoration: BoxDecoration(
                    gradient: _getComponentGradient(component),
                    borderRadius: component.type == ComponentType.sensor 
                        ? BorderRadius.circular(component.position.width / 2)
                        : BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected 
                          ? Colors.yellow.withOpacity(0.9)
                          : Colors.white.withOpacity(0.8),
                      width: isSelected ? 4 : (isHovered ? 2 : 1),
                    ),
                    boxShadow: _getComponentShadows(component),
                  ),
                  child: _buildComponentContent(component),
                );
              }
            },
          ));

    // Wrap with edit mode functionality
    if (inEditMode) {
      final isSelected = _selectedComponents[component.id] ?? false;
      
      // Get CURRENT position (might have been updated during drag)
      final currentComponent = _config?.components.firstWhere(
        (c) => c.id == component.id,
        orElse: () => component,
      );
      
      // Use currentComponent if it exists, otherwise use the original component
      final effectiveComponent = currentComponent ?? component;
      
      return Positioned(
        left: effectiveComponent.position.left,
        top: effectiveComponent.position.top,
        child: Stack(
          children: [
            // Main component widget - single GestureDetector for both tap and pan
            GestureDetector(
              onTap: () {
                print('👆 Tap detected on component $component.id');
                _selectComponent(component.id, forceEditMode: inEditMode);
              },
              onTapDown: (details) {
                print('⬇️ TapDown on component $component.id at ${details.localPosition}');
              },
              onTapUp: (details) {
                print('⬆️ TapUp on component $component.id');
              },
              // Pan handlers for dragging
              onPanStart: !_isResizeMode ? (details) {
                // Select on start if not already selected
                if (!isSelected) {
                  _selectComponent(component.id, forceEditMode: inEditMode);
                }
                setState(() {
                  _draggingComponentId = component.id;
                  _dragStartPosition = details.localPosition;
                });
              } : null,
              onPanUpdate: !_isResizeMode ? (details) {
                if (_draggingComponentId == component.id) {
                  // DIRECT UPDATE - immediate response, no delays
                  _moveComponent(component.id, Offset(
                    effectiveComponent.position.left + details.delta.dx,
                    effectiveComponent.position.top + details.delta.dy,
                  ), forceEditMode: inEditMode, onUpdate: onUpdate);
                }
              } : null,
              onPanEnd: (details) {
                setState(() {
                  _draggingComponentId = null;
                  _dragStartPosition = null;
                });
              },
              child: componentWidget,
            ),
            // Handles for selected components
            if (isSelected && effectiveComponent != null) ..._buildResizeHandles(effectiveComponent, forceEditMode: inEditMode),
          ],
        ),
      );
    } else {
      // Normal interaction for non-edit mode
      if (isInteractive) {
        componentWidget = MouseRegion(
          onEnter: (_) => setState(() => _hoveredComponents[component.id] = true),
          onExit: (_) => setState(() => _hoveredComponents[component.id] = false),
          child: GestureDetector(
            onTap: () => _onComponentTap(component),
            child: componentWidget,
          ),
        );
      }

      return Positioned(
        left: component.position.left,
        top: component.position.top,
        child: componentWidget,
      );
    }
  }

  List<Widget> _buildResizeHandles(ArchitectureComponent component, {bool forceEditMode = false}) {
    List<Widget> handles = [];
    
    // Add drag handle only in move mode
    if (!_isResizeMode) {
      handles.add(
        Positioned(
          left: component.position.width / 2 - 8,
          top: -16,
          child: GestureDetector(
            onPanStart: (details) {
              setState(() {
                _draggingComponentId = component.id;
                _dragStartPosition = details.localPosition;
              });
            },
            onPanUpdate: (details) {
              if (_draggingComponentId == component.id) {
                final newPosition = Offset(
                  component.position.left + details.delta.dx,
                  component.position.top + details.delta.dy,
                );
                setState(() {
                  _moveComponent(component.id, newPosition, forceEditMode: forceEditMode);
                });
              }
            },
            onPanEnd: (details) {
              setState(() {
                _draggingComponentId = null;
                _dragStartPosition = null;
              });
            },
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: Colors.blue.shade600,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 4,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Icon(
                Icons.drag_indicator,
                color: Colors.white,
                size: 10,
              ),
            ),
          ),
        ),
      );
    }
    
    // Add resize handles only in resize mode
    if (_isResizeMode) {
      handles.addAll([
      
      // Resize handles (corners)
      // Top-left corner
      Positioned(
        left: -6,
        top: -6,
        child: GestureDetector(
          onPanUpdate: (details) {
            final newSize = Size(
              component.position.width - details.delta.dx,
              component.position.height - details.delta.dy,
            );
            setState(() {
              _resizeComponent(component.id, newSize, forceEditMode: forceEditMode);
            });
          },
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.orange.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              Icons.open_in_full,
              color: Colors.white,
              size: 8,
            ),
          ),
        ),
      ),
      
      // Top-right corner
      Positioned(
        right: -6,
        top: -6,
        child: GestureDetector(
          onPanUpdate: (details) {
            final newSize = Size(
              component.position.width + details.delta.dx,
              component.position.height - details.delta.dy,
            );
            setState(() {
              _resizeComponent(component.id, newSize, forceEditMode: forceEditMode);
            });
          },
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.orange.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              Icons.open_in_full,
              color: Colors.white,
              size: 8,
            ),
          ),
        ),
      ),
      
      // Bottom-left corner
      Positioned(
        left: -6,
        bottom: -6,
        child: GestureDetector(
          onPanUpdate: (details) {
            final newSize = Size(
              component.position.width - details.delta.dx,
              component.position.height + details.delta.dy,
            );
            setState(() {
              _resizeComponent(component.id, newSize, forceEditMode: forceEditMode);
            });
          },
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.orange.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              Icons.open_in_full,
              color: Colors.white,
              size: 8,
            ),
          ),
        ),
      ),
      
      // Bottom-right corner
      Positioned(
        right: -6,
        bottom: -6,
        child: GestureDetector(
          onPanUpdate: (details) {
            final newSize = Size(
              component.position.width + details.delta.dx,
              component.position.height + details.delta.dy,
            );
            setState(() {
              _resizeComponent(component.id, newSize, forceEditMode: forceEditMode);
            });
          },
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.orange.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              Icons.open_in_full,
              color: Colors.white,
              size: 8,
            ),
          ),
        ),
      ),
      
      // Edge resize handles
      // Top edge
      Positioned(
        left: component.position.width / 2 - 6,
        top: -6,
        child: GestureDetector(
          onPanUpdate: (details) {
            final newSize = Size(
              component.position.width,
              component.position.height - details.delta.dy,
            );
            setState(() {
              _resizeComponent(component.id, newSize, forceEditMode: forceEditMode);
            });
          },
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.green.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              Icons.unfold_less,
              color: Colors.white,
              size: 8,
            ),
          ),
        ),
      ),
      
      // Bottom edge
      Positioned(
        left: component.position.width / 2 - 6,
        bottom: -6,
        child: GestureDetector(
          onPanUpdate: (details) {
            final newSize = Size(
              component.position.width,
              component.position.height + details.delta.dy,
            );
            setState(() {
              _resizeComponent(component.id, newSize, forceEditMode: forceEditMode);
            });
          },
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.green.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              Icons.unfold_more,
              color: Colors.white,
              size: 8,
            ),
          ),
        ),
      ),
      
      // Left edge
      Positioned(
        left: -6,
        top: component.position.height / 2 - 6,
        child: GestureDetector(
          onPanUpdate: (details) {
            final newSize = Size(
              component.position.width - details.delta.dx,
              component.position.height,
            );
            setState(() {
              _resizeComponent(component.id, newSize, forceEditMode: forceEditMode);
            });
          },
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.green.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              Icons.unfold_less,
              color: Colors.white,
              size: 8,
            ),
          ),
        ),
      ),
      
      // Right edge
      Positioned(
        right: -6,
        top: component.position.height / 2 - 6,
        child: GestureDetector(
          onPanUpdate: (details) {
            final newSize = Size(
              component.position.width + details.delta.dx,
              component.position.height,
            );
            setState(() {
              _resizeComponent(component.id, newSize, forceEditMode: forceEditMode);
            });
          },
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.green.shade600,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(
              Icons.unfold_more,
              color: Colors.white,
              size: 8,
            ),
          ),
        ),
      ),
      ]);
    }
    
    return handles;
  }

  Widget _buildComponentContent(ArchitectureComponent component) {
    switch (component.type) {
      case ComponentType.sensor:
        return _buildRealisticSensor(component);
      case ComponentType.door:
        return _buildRealisticDoor(component);
      case ComponentType.mechanical:
        return _buildRealisticMechanical(component);
      case ComponentType.electrical:
        return _buildRealisticElectrical(component);
      default:
        return Icon(
          component.icon,
          color: Colors.white,
          size: component.position.width * 0.6,
        );
    }
  }

  Widget _buildRealisticSensor(ArchitectureComponent component) {
    final isActive = _deviceState?.componentStates[component.id] ?? false;
    final hasIssue = widget.detectedIssues.isNotEmpty && 
        widget.detectedIssues.any((issue) => 
          component.relatedIssues.any((relatedIssue) => 
            issue.toLowerCase().contains(relatedIssue.toLowerCase())
          )
        );

    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            isActive ? Colors.green : Colors.grey.shade600,
            isActive ? Colors.green.shade700 : Colors.grey.shade800,
          ],
        ),
        border: Border.all(
          color: hasIssue ? Colors.red : Colors.white,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isActive ? Colors.green : Colors.grey).withOpacity(0.5),
            blurRadius: 8,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Center(
        child: Icon(
          component.icon,
          color: Colors.white,
          size: component.position.width * 0.5,
        ),
      ),
    );
  }

  Widget _buildRealisticDoor(ArchitectureComponent component) {
    final isOpen = _deviceState?.componentStates[component.id] ?? false;
    final hasIssue = widget.detectedIssues.isNotEmpty && 
        widget.detectedIssues.any((issue) => 
          component.relatedIssues.any((relatedIssue) => 
            issue.toLowerCase().contains(relatedIssue.toLowerCase())
          )
        );

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            isOpen ? Colors.red.shade300 : Colors.grey.shade300,
            isOpen ? Colors.red.shade500 : Colors.grey.shade500,
          ],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasIssue ? Colors.red : Colors.white,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isOpen ? Colors.red : Colors.grey).withOpacity(0.3),
            blurRadius: 6,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Stack(
        children: [
          // Door panel
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withOpacity(0.3),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Door handle
          Positioned(
            right: 8,
            top: component.position.height / 2 - 8,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.grey.shade600, width: 1),
              ),
            ),
          ),
          // Door status indicator
          Positioned(
            left: 8,
            top: 8,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isOpen ? Colors.red : Colors.green,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: (isOpen ? Colors.red : Colors.green).withOpacity(0.6),
                    blurRadius: 4,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
          ),
          // Door text
          Positioned(
            bottom: 4,
            left: 0,
            right: 0,
            child: Text(
              isOpen ? 'OPEN' : 'CLOSED',
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: Colors.black.withOpacity(0.8),
                    blurRadius: 2,
                  ),
                ],
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRealisticMechanical(ArchitectureComponent component) {
    final isActive = _deviceState?.componentStates[component.id] ?? false;
    final hasIssue = widget.detectedIssues.isNotEmpty && 
        widget.detectedIssues.any((issue) => 
          component.relatedIssues.any((relatedIssue) => 
            issue.toLowerCase().contains(relatedIssue.toLowerCase())
          )
        );

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            isActive ? Colors.blue.shade300 : Colors.grey.shade400,
            isActive ? Colors.blue.shade600 : Colors.grey.shade600,
          ],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasIssue ? Colors.red : Colors.white,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isActive ? Colors.blue : Colors.grey).withOpacity(0.3),
            blurRadius: 8,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Stack(
        children: [
          // Mechanical component icon
          Center(
            child: Icon(
              component.icon,
              color: Colors.white,
              size: component.position.width * 0.6,
            ),
          ),
          // Status indicator
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isActive ? Colors.green : Colors.red,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: (isActive ? Colors.green : Colors.red).withOpacity(0.6),
                    blurRadius: 4,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRealisticElectrical(ArchitectureComponent component) {
    final isActive = _deviceState?.componentStates[component.id] ?? false;
    final hasIssue = widget.detectedIssues.isNotEmpty && 
        widget.detectedIssues.any((issue) => 
          component.relatedIssues.any((relatedIssue) => 
            issue.toLowerCase().contains(relatedIssue.toLowerCase())
          )
        );

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            isActive ? Colors.yellow.shade300 : Colors.grey.shade400,
            isActive ? Colors.yellow.shade600 : Colors.grey.shade600,
          ],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasIssue ? Colors.red : Colors.white,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isActive ? Colors.yellow : Colors.grey).withOpacity(0.3),
            blurRadius: 8,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Stack(
        children: [
          // Electrical component icon
          Center(
            child: Icon(
              component.icon,
              color: Colors.white,
              size: component.position.width * 0.6,
            ),
          ),
          // Power indicator
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isActive ? Colors.green : Colors.red,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: (isActive ? Colors.green : Colors.red).withOpacity(0.6),
                    blurRadius: 4,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildConnectionLines() {
    // This would draw animated connection lines between components
    return _config!.components.map((component) {
      // Example connection line - you'd want to implement proper connection logic
      return Positioned(
        left: component.position.left + component.position.width / 2,
        top: component.position.top + component.position.height / 2,
        child: Container(
          width: 50,
          height: 2,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                _getComponentColor(component).withOpacity(0.0),
                _getComponentColor(component),
                _getComponentColor(component).withOpacity(0.0),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  List<Widget> _buildHoverTooltips() {
    return _config!.components.map((component) {
      if (_hoveredComponents[component.id] == true) {
        return Positioned(
          left: component.position.left + component.position.width + 5,
          top: component.position.top,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.9),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.blue.shade400),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  component.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (component.metadata != null) ...[
                  const SizedBox(height: 4),
                  ...component.metadata!.entries.map((entry) => Text(
                    '${entry.key}: ${entry.value}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 8,
                    ),
                  )),
                ],
              ],
            ),
          ),
        );
      }
      return const SizedBox.shrink();
    }).toList();
  }

  Widget _buildDeviceLabel() {
    final isFreezer = widget.deviceType == 'ULT Freezer';
    
    return Positioned(
      left: 0,
      right: 0,
      top: 40, // Moved down to give more breathing room
      child: Center(
        child: _buildDeviceLabelContent(),
      ),
    );
  }
  
  Widget _buildDeviceLabelContent() {
    final isFreezer = widget.deviceType == 'ULT Freezer';
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isFreezer
              ? [const Color(0xFF0066CC), const Color(0xFF004499)]
              : [const Color(0xFF2ECC40), const Color(0xFF228B22)],
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: (isFreezer ? Colors.blue : Colors.green).withOpacity(0.5),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isFreezer ? Icons.ac_unit : Icons.science,
            color: Colors.white,
            size: 18,
          ),
          const SizedBox(width: 8),
          Text(
            _config?.deviceName ?? 'DEVICE',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditableDeviceLabel(void Function(void Function()) fullscreenSetState) {
    // Initialize position if not set
    if (!_overlayPositions.containsKey('deviceLabel')) {
      _overlayPositions['deviceLabel'] = const Offset(0, 40);
    }
    
    final position = _overlayPositions['deviceLabel']!;
    final isSelected = _selectedComponents['deviceLabel'] ?? false;
    
    return Positioned(
      left: position.dx,
      top: position.dy,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedComponents['deviceLabel'] = !isSelected;
          });
        },
        onPanUpdate: !_isResizeMode ? (details) {
          // Direct update - no setState wrapper for smoother performance
          _overlayPositions['deviceLabel'] = Offset(
            position.dx + details.delta.dx,
            position.dy + details.delta.dy,
          );
          fullscreenSetState(() {}); // Only rebuild the screen
        } : null,
        child: Container(
          decoration: BoxDecoration(
            border: isSelected ? Border.all(color: Colors.yellow, width: 3) : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: _buildDeviceLabelContent(),
        ),
      ),
    );
  }

  List<Widget> _buildEditableRealTimeDataDisplays(void Function(void Function()) fullscreenSetState) {
    final isFreezer = widget.deviceType == 'ULT Freezer';
    
    // Initialize position if not set
    if (!_overlayPositions.containsKey('statusIndicator')) {
      _overlayPositions['statusIndicator'] = const Offset(280, 15);
    }
    
    final position = _overlayPositions['statusIndicator']!;
    final isSelected = _selectedComponents['statusIndicator'] ?? false;
    
    return [
      Positioned(
        right: 15,
        top: 15,
        child: GestureDetector(
          onTap: () {
            setState(() {
              _selectedComponents['statusIndicator'] = !isSelected;
            });
          },
          onPanUpdate: !_isResizeMode ? (details) {
            // Direct update - no setState wrapper
            _overlayPositions['statusIndicator'] = Offset(
              position.dx + details.delta.dx,
              position.dy + details.delta.dy,
            );
            fullscreenSetState(() {});
          } : null,
          child: Container(
            decoration: BoxDecoration(
              border: isSelected ? Border.all(color: Colors.yellow, width: 3) : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: (_deviceState?.isOnline == true ? Colors.green : Colors.red).withOpacity(0.8),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withOpacity(0.3), width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (_deviceState?.isOnline == true ? Colors.green : Colors.red).withOpacity(0.6),
                          blurRadius: 6,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _deviceState?.isOnline == true ? 'ONLINE' : 'OFFLINE',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildEditableInteractiveOverlays(void Function(void Function()) fullscreenSetState) {
    if (_deviceState == null) return [];
    
    final List<Widget> overlays = [];
    
    // Temperature overlay
    if (_deviceState!.sensorData['temperature'] != null) {
      if (!_overlayPositions.containsKey('temperatureOverlay')) {
        _overlayPositions['temperatureOverlay'] = const Offset(15, 280);
      }
      
      final position = _overlayPositions['temperatureOverlay']!;
      final isSelected = _selectedComponents['temperatureOverlay'] ?? false;
      
      overlays.add(
        Positioned(
          left: position.dx,
          bottom: 60,
          child: GestureDetector(
            onTap: () {
              setState(() {
                _selectedComponents['temperatureOverlay'] = !isSelected;
              });
            },
            onPanUpdate: !_isResizeMode ? (details) {
              // Direct update - no setState wrapper
              _overlayPositions['temperatureOverlay'] = Offset(
                position.dx + details.delta.dx,
                position.dy - details.delta.dy, // Invert for bottom positioning
              );
              fullscreenSetState(() {});
            } : null,
            child: Container(
              decoration: BoxDecoration(
                border: isSelected ? Border.all(color: Colors.yellow, width: 3) : null,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: widget.deviceType == 'ULT Freezer' 
                        ? [Colors.blue.shade800, Colors.blue.shade900]
                        : [Colors.orange.shade800, Colors.orange.shade900],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: (widget.deviceType == 'ULT Freezer' ? Colors.blue : Colors.orange).withOpacity(0.3),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TEMPERATURE',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_deviceState!.sensorData['temperature']?.toStringAsFixed(1) ?? 'N/A'}°C',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    
    // Door status overlay
    if (!_overlayPositions.containsKey('doorStatus')) {
      _overlayPositions['doorStatus'] = const Offset(230, 280);
    }
    
    final doorPosition = _overlayPositions['doorStatus']!;
    final doorSelected = _selectedComponents['doorStatus'] ?? false;
    
    overlays.add(
      Positioned(
        right: 15,
        bottom: 60,
        child: GestureDetector(
          onTap: () {
            setState(() {
              _selectedComponents['doorStatus'] = !doorSelected;
            });
          },
          onPanUpdate: !_isResizeMode ? (details) {
            // Direct update - no setState wrapper
            _overlayPositions['doorStatus'] = Offset(
              doorPosition.dx + details.delta.dx,
              doorPosition.dy - details.delta.dy,
            );
            fullscreenSetState(() {});
          } : null,
          child: Container(
            decoration: BoxDecoration(
              border: doorSelected ? Border.all(color: Colors.yellow, width: 3) : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: _getDoorStatusWidget(),
          ),
        ),
      ),
    );
    
    return overlays;
  }

  List<Widget> _buildRealTimeDataDisplays() {
    final isFreezer = widget.deviceType == 'ULT Freezer';
    
    return [
      // Device status indicator - top right corner
      Positioned(
        right: 15,
        top: 15,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: (_deviceState?.isOnline == true ? Colors.green : Colors.red).withOpacity(0.8),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white.withOpacity(0.3), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: (_deviceState?.isOnline == true ? Colors.green : Colors.red).withOpacity(0.6),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _deviceState?.isOnline == true ? 'ONLINE' : 'OFFLINE',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildInteractiveOverlays() {
    if (_deviceState == null) return [];
    
    return [
      // Temperature overlay - moved to bottom left to avoid overlap
      if (_deviceState!.sensorData['temperature'] != null)
        Positioned(
          left: 15,
          bottom: 60, // Moved to bottom to avoid overlap
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: widget.deviceType == 'ULT Freezer' 
                    ? [Colors.blue.shade800, Colors.blue.shade900]
                    : [Colors.orange.shade800, Colors.orange.shade900],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
              boxShadow: [
                BoxShadow(
                  color: (widget.deviceType == 'ULT Freezer' ? Colors.blue : Colors.orange).withOpacity(0.3),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TEMPERATURE',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_deviceState!.sensorData['temperature']?.toStringAsFixed(1) ?? 'N/A'}°C',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      
      // Door status overlay - moved to bottom right
      if (_deviceState!.componentStates['door'] != null)
        Positioned(
          right: 15,
          bottom: 60, // Moved to bottom to avoid overlap
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _deviceState!.componentStates['door'] == true 
                    ? [Colors.red.shade600, Colors.red.shade800]
                    : [Colors.green.shade600, Colors.green.shade800],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
              boxShadow: [
                BoxShadow(
                  color: (_deviceState!.componentStates['door'] == true ? Colors.red : Colors.green).withOpacity(0.3),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DOOR STATUS',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _deviceState!.componentStates['door'] == true ? 'OPEN' : 'CLOSED',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      
      // Additional sensor data - utilizing bottom space
      if (_deviceState!.sensorData.isNotEmpty)
        Positioned(
          left: 15,
          bottom: 15,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: widget.deviceType == 'ULT Freezer' 
                    ? [Colors.purple.shade700, Colors.purple.shade900]
                    : [Colors.teal.shade700, Colors.teal.shade900],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
              boxShadow: [
                BoxShadow(
                  color: (widget.deviceType == 'ULT Freezer' ? Colors.purple : Colors.teal).withOpacity(0.3),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SENSOR DATA',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 4),
                ..._deviceState!.sensorData.entries.map((entry) {
                  String label = entry.key.toUpperCase();
                  String value = entry.value?.toString() ?? 'N/A';
                  
                  // Format specific sensor values
                  if (entry.key == 'co2Percent') {
                    label = 'CO₂';
                    value = '${entry.value?.toStringAsFixed(1) ?? 'N/A'}%';
                  } else if (entry.key == 'humidity') {
                    label = 'HUMIDITY';
                    value = '${entry.value?.toStringAsFixed(1) ?? 'N/A'}%';
                  } else if (entry.key == 'battery') {
                    label = 'BATTERY';
                    value = '${entry.value?.toStringAsFixed(1) ?? 'N/A'}V';
                  }
                  
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$label: ',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.8),
                            fontSize: 8,
                          ),
                        ),
                        Text(
                          value,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ],
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Normal mode
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Enhanced header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.blue.shade50,
                Colors.white,
              ],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                Icons.architecture,
                color: AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Device Architecture Map',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              // Status with pulse animation
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  try {
                    return Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _isDeviceOffline() ? Colors.grey : Colors.green,
                        shape: BoxShape.circle,
                        boxShadow: _isDeviceOffline() ? null : [
                          BoxShadow(
                            color: Colors.green.withOpacity(0.6),
                            blurRadius: 6,
                            spreadRadius: _pulseAnimation.value * 1.5,
                          ),
                        ],
                      ),
                    );
                  } catch (e) {
                    return Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _isDeviceOffline() ? Colors.grey : Colors.green,
                        shape: BoxShape.circle,
                      ),
                    );
                  }
                },
              ),
              const SizedBox(width: 6),
              Text(
                _isDeviceOffline() ? 'Offline' : 'Online',
                style: TextStyle(
                  fontSize: 12,
                  color: _isDeviceOffline() ? Colors.grey : Colors.green,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              // Edit mode toggle button
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _isEditMode 
                        ? [Colors.orange.shade600, Colors.orange.shade800]
                        : [Colors.grey.shade600, Colors.grey.shade800],
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: IconButton(
                  onPressed: _toggleEditMode,
                  icon: Icon(
                    _isEditMode ? Icons.edit_off : Icons.edit,
                    color: Colors.white,
                    size: 18,
                  ),
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Reset button (only visible in edit mode)
              if (_isEditMode)
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.red.shade600, Colors.red.shade800],
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: IconButton(
                    onPressed: _resetToOriginal,
                    icon: const Icon(
                      Icons.refresh,
                      color: Colors.white,
                      size: 18,
                    ),
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                  ),
                ),
              if (_isEditMode) const SizedBox(width: 8),
              // Enhanced toggle button
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primary,
                      Colors.blue.shade600,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: IconButton(
                  onPressed: _toggleExpanded,
                  icon: AnimatedRotation(
                    turns: _isExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 300),
                    child: const Icon(
                      Icons.expand_more,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        
        // Edit mode indicator
        if (_isEditMode)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.orange.shade100, Colors.orange.shade50],
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.shade300, width: 1),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.edit,
                  color: Colors.orange.shade700,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Edit Mode: Tap components to select, drag to move, use corner handles to resize',
                    style: TextStyle(
                      color: Colors.orange.shade700,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        
        // Expandable map content
        AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
          height: _isExpanded ? _getResponsiveHeight() : 0,
          child: _isExpanded ? ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: _buildArchitectureMap(),
          ) : const SizedBox.shrink(),
        ),
        
        // Enhanced legend
        if (_isExpanded) _buildEnhancedLegend(),
      ],
    );
  }

  Widget _buildEnhancedLegend() {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.blue.shade50.withOpacity(0.8),
            Colors.white.withOpacity(0.8),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withOpacity(0.1),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info, color: AppColors.primary, size: 16),
              const SizedBox(width: 8),
              Text(
                'Map Legend',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 12,
            children: [
              _buildLegendItem(
                Colors.orange,
                Icons.warning,
                'Issue Detected',
                'Component needs attention',
              ),
              _buildLegendItem(
                Colors.blue,
                Icons.check_circle,
                'Normal Operation',
                'Working as expected',
              ),
              _buildLegendItem(
                Colors.grey,
                Icons.cloud_off,
                'Offline',
                'No connection',
              ),
              _buildLegendItem(
                Colors.green,
                Icons.trending_up,
                'Data Flow',
                'Active communication',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '💡 Hover over components for details • Click for deep inspection',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color color, IconData icon, String title, String subtitle) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: color.withOpacity(0.2),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: color, width: 1),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// Custom painter for ULT Freezer cryo grid
class _CryoGridPainter extends CustomPainter {
  final double animationValue;

  _CryoGridPainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.blue.withOpacity(0.1 + animationValue * 0.1)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    // Draw hexagonal cryo grid
    final double step = 25.0;
    for (double x = 0; x < size.width; x += step) {
      for (double y = 0; y < size.height; y += step) {
        final offset = Offset(x + (y % (2 * step) < step ? 0 : step / 2), y);
        _drawHexagon(canvas, offset, step / 2, paint);
      }
    }
  }

  void _drawHexagon(Canvas canvas, Offset center, double size, Paint paint) {
    final path = Path();
    for (int i = 0; i < 6; i++) {
      final angle = 2.0 * pi * i / 6;
      final x = center.dx + size * cos(angle);
      final y = center.dy + size * sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CryoGridPainter oldDelegate) => 
      oldDelegate.animationValue != animationValue;
}

// Custom painter for CO2 Incubator bio grid
class _BioGridPainter extends CustomPainter {
  final double animationValue;

  _BioGridPainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.green.withOpacity(0.1)
      ..strokeWidth = 0.5
      ..style = PaintingStyle.stroke;

    // Draw organic cell-like pattern
    final double step = 30.0;
    for (double x = 0; x < size.width; x += step) {
      for (double y = 0; y < size.height; y += step) {
        final center = Offset(x + step / 2, y + step / 2);
        final radius = step / 3 + sin(animationValue * 2 * pi + x + y) * 2;
        canvas.drawCircle(center, radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BioGridPainter oldDelegate) => 
      oldDelegate.animationValue != animationValue;
}

// Custom painter for cryogenic flow animation
class _CryoFlowPainter extends CustomPainter {
  final double animationValue;

  _CryoFlowPainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.cyan.withOpacity(0.4)
      ..style = PaintingStyle.fill;

    // Draw flowing cryo particles from compressors to chamber
    for (int i = 0; i < 8; i++) {
      final progress = (animationValue + i * 0.125) % 1.0;
      final x = 100 + progress * 80;
      final y = 80 + sin(progress * pi * 2) * 10;
      
      canvas.drawCircle(
        Offset(x, y),
        2 + sin(progress * pi * 4) * 1,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CryoFlowPainter oldDelegate) => 
      oldDelegate.animationValue != animationValue;
}

// Custom painter for CO2 bubble animation
class _CO2BubblePainter extends CustomPainter {
  final double animationValue;

  _CO2BubblePainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.green.withOpacity(0.3)
      ..style = PaintingStyle.fill;

    // Draw rising CO2 bubbles
    for (int i = 0; i < 6; i++) {
      final progress = (animationValue + i * 0.166) % 1.0;
      final x = 100 + cos(i * 0.8) * 40;
      final y = 150 - progress * 120;
      
      canvas.drawCircle(
        Offset(x, y),
        3 + sin(progress * pi) * 2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CO2BubblePainter oldDelegate) => 
      oldDelegate.animationValue != animationValue;
}