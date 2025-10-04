import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';
import '../../../data/models/log_model.dart';

class LogsScreen extends StatefulWidget {
  final Map<String, dynamic>? arguments;
  
  const LogsScreen({super.key, this.arguments});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  String _selectedFilter = 'All';
  String _selectedTimeRange = 'Last 24 hours';
  List<Map<String, dynamic>> _timeseriesData = [];
  bool _isLoadingTimeseries = false;

  @override
  void initState() {
    super.initState();
    // Set filter from arguments if provided
    if (widget.arguments != null && widget.arguments!['filter'] == 'alerts') {
      _selectedFilter = 'Alert Actions';
    }
    
    // Add some test device action logs immediately
    _addTestDeviceActions();
    
    // Load device action logs
    _loadDeviceActionLogs();
    // Load timeseries data
    _loadTimeseriesData();
  }

  void _addTestDeviceActions() {
    final testActions = [
      LogModel(
        id: 'test_door_1',
        timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
        message: 'Door opened',
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: 'Incubator',
      ),
      LogModel(
        id: 'test_temp_1',
        timestamp: DateTime.now().subtract(const Duration(minutes: 10)),
        message: 'Temperature increased by 3.2°C',
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: 'Freezer',
      ),
      LogModel(
        id: 'test_humidity_1',
        timestamp: DateTime.now().subtract(const Duration(minutes: 15)),
        message: 'Humidity decreased by 12.5%',
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: 'Incubator',
      ),
      LogModel(
        id: 'test_vibration_1',
        timestamp: DateTime.now().subtract(const Duration(minutes: 20)),
        message: 'Vibration increased by 45mg',
        type: 'device_action',
        userId: 'system',
        userName: 'System',
        deviceId: 'Freezer',
      ),
    ];
    
    setState(() {
      _deviceActionLogs.addAll(testActions);
    });
    
    print('📝 Added ${testActions.length} test device actions');
  }

  Future<void> _loadTimeseriesData() async {
    setState(() {
      _isLoadingTimeseries = true;
    });

    try {
      // Get device provider from context
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final timeseriesData = await deviceProvider.getRecentTimeseriesData();
      
      setState(() {
        _timeseriesData = timeseriesData;
        _isLoadingTimeseries = false;
      });
    } catch (e) {
      print('Error loading timeseries data: $e');
      setState(() {
        _isLoadingTimeseries = false;
      });
    }
  }

  // Sample logs data - in real app this would come from Firebase
  final List<Map<String, dynamic>> _allLogs = [
    {
      'id': '1',
      'timestamp': DateTime.now().subtract(const Duration(minutes: 5)),
      'action': 'Temperature adjusted',
      'device': 'Incubator',
      'user': 'John Doe',
      'userId': 'user123',
      'details': 'Temperature changed from 36.5°C to 37.0°C',
      'type': 'device_action',
    },
    {
      'id': '2',
      'timestamp': DateTime.now().subtract(const Duration(minutes: 15)),
      'action': 'User login',
      'device': 'System',
      'user': 'Jane Smith',
      'userId': 'user456',
      'details': 'User logged in from mobile app',
      'type': 'user_action',
    },
    {
      'id': '3',
      'timestamp': DateTime.now().subtract(const Duration(minutes: 30)),
      'action': 'Alert acknowledged',
      'device': 'Freezer',
      'user': 'Mike Johnson',
      'userId': 'user789',
      'details': 'Critical temperature alert acknowledged',
      'type': 'alert_action',
    },
    {
      'id': '4',
      'timestamp': DateTime.now().subtract(const Duration(hours: 1)),
      'action': 'System maintenance',
      'device': 'System',
      'user': 'Admin User',
      'userId': 'admin001',
      'details': 'Scheduled maintenance completed',
      'type': 'system_action',
    },
    {
      'id': '5',
      'timestamp': DateTime.now().subtract(const Duration(hours: 2)),
      'action': 'Role changed',
      'device': 'System',
      'user': 'Owner',
      'userId': 'owner001',
      'details': 'User role changed from viewer to tech',
      'type': 'admin_action',
    },
  ];

  // Convert _allLogs to LogModel format for compatibility
  List<LogModel> get _dummyLogs => _allLogs.map((log) => LogModel(
    id: log['id'],
    timestamp: log['timestamp'],
    message: log['details'] ?? log['action'],
    type: log['type'],
    userId: log['userId'],
    userName: log['user'],
    deviceId: log['device'],
  )).toList();

  // Device action logs from Firebase RTDB
  List<LogModel> _deviceActionLogs = [];
  bool _isLoadingDeviceActions = false;

  Future<void> _loadDeviceActionLogs() async {
    if (!mounted) return;
    
    setState(() => _isLoadingDeviceActions = true);

    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final devices = deviceProvider.devices; // Use getter instead of method
      
      final allActions = <LogModel>[];
      
      for (final device in devices) {
        if (device.id != null) {
          final actions = await _getDeviceActions(device.id!, device.name ?? 'Unknown Device');
          allActions.addAll(actions);
        }
      }
      
      // Sort by timestamp (newest first) and take last 30
      allActions.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      
      setState(() {
        // Keep existing test device actions and add detected actions
        final existingTestActions = _deviceActionLogs.where((action) => action.id.startsWith('test_')).toList();
        final newActions = allActions.take(20 - existingTestActions.length).toList();
        _deviceActionLogs = [...existingTestActions, ...newActions];
        _isLoadingDeviceActions = false;
      });
      
      print('✅ Device actions loaded: ${allActions.length} total, showing ${allActions.take(20).length}');
      
    } catch (e) {
      print('❌ Error loading device action logs: $e');
      setState(() => _isLoadingDeviceActions = false);
    }
  }

  Future<List<LogModel>> _getDeviceActions(String deviceId, String deviceName) async {
    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      
      // Get recent timeseries data (last 24 hours)
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(hours: 24));
      
      final timeseriesData = await deviceProvider.getTimeseriesData(deviceId, yesterday, now);
      
      print('👂 Analyzing $deviceName ($deviceId): ${timeseriesData.length} timeseries entries');
      
      final actions = <LogModel>[];
      final deviceType = timeseriesData.isNotEmpty ? 
          _getDeviceTypeFromTimeseries(timeseriesData.first) : 'unknown';
      
      // Analyze consecutive readings for major changes
      for (int i = 1; i < timeseriesData.length; i++) {
        final current = timeseriesData[i];
        final previous = timeseriesData[i - 1];
        
        final timestamp = DateTime.fromMillisecondsSinceEpoch(current['timestamp'] ?? 0);
        
        // Door state changes
        final currentDoor = current['door'];
        final previousDoor = previous['door'];
        if (currentDoor != previousDoor) {
          actions.add(LogModel(
            id: 'door_action_$i',
            timestamp: timestamp,
            message: currentDoor == 1 ? 'Door closed' : 'Door opened',
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          ));
        }
        
        // Temperature changes
        final tempChange = _detectTemperatureChange(current, previous, deviceType);
        if (tempChange != null) {
          actions.add(LogModel(
            id: 'temp_action_$i',
            timestamp: timestamp,
            message: tempChange,
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          ));
        }
        
        // Humidity changes (incubator only)
        final humidityChange = _detectHumidityChange(current, previous);
        if (humidityChange != null) {
          actions.add(LogModel(
            id: 'humidity_action_$i',
            timestamp: timestamp,
            message: humidityChange,
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          ));
        }
        
        // CO2 changes (incubator only)
        final co2Change = _detectCO2Change(current, previous);
        if (co2Change != null) {
          actions.add(LogModel(
            id: 'co2_action_$i',
            timestamp: timestamp,
            message: co2Change,
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          ));
        }
        
        // Vibration changes (freezer only)
        final vibrationChange = _detectVibrationChange(current, previous);
        if (vibrationChange != null) {
          actions.add(LogModel(
            id: 'vibration_action_$i',
            timestamp: timestamp,
            message: vibrationChange,
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          ));
        }
      }
      
      print('🔍 $deviceName actions detected: ${actions.length}');
      if (actions.isNotEmpty) {
        print('   Actions: ${actions.map((a) => a.message).join(', ')}');
      }
      
      return actions;
    } catch (e) {
      print('❌ Error analyzing device actions for $deviceId: $e');
      return [];
    }
  }

  String _getDeviceTypeFromTimeseries(Map<String, dynamic> data) {
    if (data['humidity'] != null || data['co2Percent'] != null) {
      return 'incubator';
    } else if (data['temperatureC'] is Map || data['vibRms'] != null) {
      return 'freezer';
    }
    return 'unknown';
  }

  String? _detectTemperatureChange(Map<String, dynamic> current, Map<String, dynamic> previous, String deviceType) {
    double currentTemp, previousTemp;
    
    if (deviceType == 'freezer' && current['temperatureC'] is Map) {
      final tempData = Map<String, dynamic>.from(current['temperatureC'] as Map<Object?, Object?>);
      final prevTempData = Map<String, dynamic>.from(previous['temperatureC'] as Map<Object?, Object?>);
      currentTemp = tempData['air']?.toDouble() ?? 0.0;
      previousTemp = prevTempData['air']?.toDouble() ?? 0.0;
    } else {
      currentTemp = (current['temperatureC'] as num?)?.toDouble() ?? 0.0;
      previousTemp = (previous['temperatureC'] as num?)?.toDouble() ?? 0.0;
      if (deviceType == 'freezer' && previous['temperatureC'] is Map) {
        final prevTempData = Map<String, dynamic>.from(previous['temperatureC'] as Map<Object?, Object?>);
        previousTemp = prevTempData['air']?.toDouble() ?? 0.0;
      }
    }
    
    final change = currentTemp - previousTemp;
    final absChange = change.abs();
    
    if (absChange >= 2.0) { // Significant temperature change
      return 'Temperature ${change > 0 ? 'increased' : 'decreased'} by ${absChange.toStringAsFixed(1)}°C';
    }
    
    return null;
  }

  String? _detectHumidityChange(Map<String, dynamic> current, Map<String, dynamic> previous) {
    final currentHumidity = (current['humidity'] as num?)?.toDouble();
    final previousHumidity = (previous['humidity'] as num?)?.toDouble();
    
    if (currentHumidity == null || previousHumidity == null) return null;
    
    final change = currentHumidity - previousHumidity;
    final absChange = change.abs();
    
    if (absChange >= 10.0) { // Major humidity change
      return 'Humidity ${change > 0 ? 'increased' : 'decreased'} by ${absChange.toStringAsFixed(1)}%';
    }
    
    return null;
  }

  String? _detectCO2Change(Map<String, dynamic> current, Map<String, dynamic> previous) {
    final currentCO2 = (current['co2Percent'] as num?)?.toDouble();
    final previousCO2 = (previous['co2Percent'] as num?)?.toDouble();
    
    if (currentCO2 == null || previousCO2 == null) return null;
    
    final change = currentCO2 - previousCO2;
    final absChange = change.abs();
    
    if (absChange >= 2.0) { // Major CO2 change
      return 'CO₂ ${change > 0 ? 'increased' : 'decreased'} by ${absChange.toStringAsFixed(1)}%';
    }
    
    return null;
  }

  String? _detectVibrationChange(Map<String, dynamic> current, Map<String, dynamic> previous) {
    final currentVib = (current['vibRms'] as num?)?.toDouble();
    final previousVib = (previous['vibRms'] as num?)?.toDouble();
    
    if (currentVib == null || previousVib == null) return null;
    
    final change = currentVib - previousVib;
    final absChange = change.abs();
    
    if (absChange >= 0.050) { // Major vibration change (0.05g)
      return 'Vibration ${change > 0 ? 'increased' : 'decreased'} by ${(absChange * 1000).toStringAsFixed(0)}mg';
    }
    
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'System Logs',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 20,
            color: Colors.white,
          ),
        ),
        backgroundColor: AppColors.primary,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(
          color: Colors.white,
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
              onPressed: _showFilterDialog,
              tooltip: 'Filter Logs',
            ),
          ),
        ],
      ),
      body: Consumer2<AuthProvider, DeviceProvider>(
        builder: (context, authProvider, deviceProvider, child) {
          final user = authProvider.user;
          if (user == null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                    strokeWidth: 3,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Loading logs...',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            );
          }

          // Convert alerts to log format for display
          List<LogModel> alertLogs = deviceProvider.alerts.map((alert) {
            return LogModel(
              id: alert.id,
              timestamp: alert.timestamp,
              message: alert.message,
              type: 'alert_action',
              userId: 'system',
              userName: 'System',
              deviceId: _getDeviceName(alert.deviceId),
            );
          }).toList();

          // Convert timeseries data to log format for display
          List<LogModel> timeseriesLogs = _timeseriesData.map((data) {
            final deviceId = data['deviceId'] ?? '';
            final timestamp = DateTime.fromMillisecondsSinceEpoch(data['timestamp'] ?? 0);
            final message = _formatTimeseriesMessage(data);
            final logType = _getLogTypeFromMessage(message);
            
            return LogModel(
              id: data['id'] ?? 'timeseries_${timestamp.millisecondsSinceEpoch}',
              timestamp: timestamp,
              message: message,
              type: logType,
              userId: 'device',
              userName: 'Device',
              deviceId: _getDeviceName(deviceId),
            );
          }).toList();

          // Combine alerts, timeseries data, and device actions
          List<LogModel> allLogs = [...alertLogs, ...timeseriesLogs, ..._deviceActionLogs];
          
          print('📊 Log counts: ${alertLogs.length} alerts, ${timeseriesLogs.length} timeseries, ${_deviceActionLogs.length} device actions = ${allLogs.length} total');
          
          // Sort all logs by timestamp (newest first)
          allLogs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
          
          final filteredLogs = _getFilteredLogsFromList(allLogs, user.role);
          
          print('🎯 After filtering "${_selectedFilter}": ${filteredLogs.length} logs');
          
          return Column(
            children: [
              // Enhanced Filter Bar
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border.withOpacity(0.3)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedFilter,
                              isExpanded: true,
                              icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary),
                              items: _getFilterOptions(user.role).map((filter) {
                                return DropdownMenuItem(
                                  value: filter,
                                  child: Text(
                                    filter,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 14,
                                    ),
                                  ),
                                );
                              }).toList(),
                              onChanged: (value) {
                                setState(() {
                                  _selectedFilter = value!;
                                });
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border.withOpacity(0.3)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedTimeRange,
                              isExpanded: true,
                              icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary),
                              items: ['Last 24 hours', 'Last 7 days', 'Last 30 days'].map((range) {
                                return DropdownMenuItem(
                                  value: range,
                                  child: Text(
                                    range,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 14,
                                    ),
                                  ),
                                );
                              }).toList(),
                              onChanged: (value) {
                                setState(() {
                                  _selectedTimeRange = value!;
                                });
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              
              // Results Count
              if (filteredLogs.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    children: [
                      Text(
                        '${filteredLogs.length} ${filteredLogs.length == 1 ? 'log entry' : 'log entries'} found',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      if (_isLoadingTimeseries)
                        Row(
                          children: [
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Loading data...',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              
              // Enhanced Logs List
              Expanded(
                child: filteredLogs.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.history_rounded,
                                size: 48,
                                color: AppColors.textSecondary.withOpacity(0.5),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              'No log entries found',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 40),
                              child: Text(
                                'Alerts and device data updates will appear here',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 14,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filteredLogs.length,
                        itemBuilder: (context, index) {
                          final log = filteredLogs[index];
                          // Mark alert as viewed when displayed in logs
                          if (log.type == 'alert_action' && log.id != null) {
                            deviceProvider.markAlertAsViewed(log.id!);
                          }
                          return _buildLogItem(log, user.role);
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Map<String, dynamic>> _getFilteredLogs(String userRole) {
    List<Map<String, dynamic>> logs = List.from(_allLogs);
    
    // Apply role-based filtering
    if (userRole == AppConstants.roleViewer || userRole == AppConstants.roleTech) {
      // Hide user details for viewer and tech
      logs = logs.map((log) {
        return {
          ...log,
          'user': 'User',
          'userId': 'hidden',
        };
      }).toList();
    }
    
    // Apply filter
    if (_selectedFilter != 'All') {
      logs = logs.where((log) {
        switch (_selectedFilter) {
          case 'Device Actions':
            return log['type'] == 'device_action';
          case 'User Actions':
            return log['type'] == 'user_action';
          case 'Alert Actions':
            return log['type'] == 'alert_action';
          case 'System Actions':
            return log['type'] == 'system_action';
          case 'Admin Actions':
            return log['type'] == 'admin_action';
          default:
            return true;
        }
      }).toList();
    }
    
    return logs;
  }

  List<LogModel> _getFilteredLogsFromList(List<LogModel> allLogs, String userRole) {
    List<LogModel> logs = allLogs;
    
    // Apply role-based filtering
    if (userRole == AppConstants.roleViewer || userRole == AppConstants.roleTech) {
      // Hide sensitive information for viewers and techs
      logs = logs.map((log) {
        return LogModel(
          id: log.id,
          timestamp: log.timestamp,
          message: log.message.replaceAll(log.userName ?? '', 'User'),
          type: log.type,
          userId: 'hidden',
          userName: 'User',
          deviceId: log.deviceId,
        );
      }).toList();
    }
    
    // Apply filter
    if (_selectedFilter != 'All') {
      logs = logs.where((log) {
        switch (_selectedFilter) {
          case 'Device Actions':
            return log.type == 'device_action';
          case 'User Actions':
            return log.type == 'user_action';
          case 'Alert Actions':
            return log.type == 'alert_action';
          case 'System Actions':
            return log.type == 'system_action';
          case 'Admin Actions':
            return log.type == 'admin_action';
          default:
            return true;
        }
      }).toList();
    }
    
    // Sort by timestamp (newest first)
    logs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    
    return logs;
  }

  List<String> _getFilterOptions(String userRole) {
    List<String> options = ['All'];
    
    if (userRole == AppConstants.roleOwner || userRole == AppConstants.roleAdmin) {
      options.addAll([
        'Device Actions',
        'User Actions',
        'Alert Actions',
        'System Actions',
        'Admin Actions',
      ]);
    } else {
      options.addAll([
        'Device Actions',
        'Alert Actions',
        'System Actions',
      ]);
    }
    
    return options;
  }

  Widget _buildLogItem(LogModel log, String userRole) {
    final color = _getActionColor(log.type);
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon with background
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _getActionIcon(log.type),
                color: color,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              log.message,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                height: 1.3,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              log.deviceId,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _formatTimestamp(log.timestamp),
                          style: TextStyle(
                            fontSize: 11,
                            color: color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 8),
                  
                  // User info for admin/owner
                  if (userRole == AppConstants.roleOwner || userRole == AppConstants.roleAdmin) 
                    Row(
                      children: [
                        Icon(Icons.person_outline_rounded, size: 14, color: AppColors.textSecondary),
                        const SizedBox(width: 4),
                        Text(
                          log.userName,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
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
    );
  }

  IconData _getActionIcon(String type) {
    switch (type) {
      case 'device_action':
        return Icons.devices_rounded;
      case 'user_action':
        return Icons.person_rounded;
      case 'alert_action':
        return Icons.warning_rounded;
      case 'system_action':
        return Icons.settings_rounded;
      case 'admin_action':
        return Icons.admin_panel_settings_rounded;
      default:
        return Icons.info_rounded;
    }
  }

  Color _getActionColor(String type) {
    switch (type) {
      case 'device_action':
        return AppColors.primary;
      case 'user_action':
        return AppColors.info;
      case 'alert_action':
        return AppColors.warning;
      case 'system_action':
        return AppColors.textSecondary;
      case 'admin_action':
        return AppColors.error;
      default:
        return AppColors.textSecondary;
    }
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  String _getDeviceName(String deviceId) {
    switch (deviceId) {
      case 'SXL90OgtnvVaySjf0uZAmxDN7503':
        return 'Incubator';
      case '9xlWS3FcbndS8B9SPrrka3dweD12':
        return 'Freezer';
      default:
        return 'Unknown Device';
    }
  }

  String _formatTimeseriesMessage(Map<String, dynamic> data) {
    final temperatureC = data['temperatureC'];
    final humidity = data['humidity'];
    final pressure = data['pressure'];
    final co2 = data['co2'];
    final o2 = data['o2'];
    final batteryLevel = data['batteryLevel'];
    final doorStatus = data['doorStatus'];
    final serviceStatus = data['serviceStatus'];

    // Check for specific events first
    if (doorStatus != null) {
      if (doorStatus.toLowerCase() == 'open') {
        return 'Door opened';
      } else if (doorStatus.toLowerCase() == 'closed') {
        return 'Door closed';
      } else {
        return 'Door status: $doorStatus';
      }
    }

    if (serviceStatus != null && serviceStatus != 'OK') {
      return 'Service required: $serviceStatus';
    }

    if (batteryLevel != null && batteryLevel is num && batteryLevel < 20) {
      return 'Low battery: ${batteryLevel.toStringAsFixed(1)}%';
    }

    // Check for significant temperature changes
    if (temperatureC != null) {
      double? tempValue;
      
      // Handle both direct values and nested map structure
      if (temperatureC is num) {
        tempValue = temperatureC.toDouble();
      } else if (temperatureC is Map) {
        // For freezer with nested temperature, use air temperature
        final tempData = Map<String, dynamic>.from(temperatureC as Map<Object?, Object?>);
        final airTemp = tempData['air'] as num?;
        tempValue = airTemp?.toDouble();
      }
      
      if (tempValue != null) {
        if (tempValue < -70) {
          return 'Ultra-low temperature: ${tempValue.toStringAsFixed(1)}°C';
        } else if (tempValue > 40) {
          return 'High temperature: ${tempValue.toStringAsFixed(1)}°C';
        } else if (tempValue < 0) {
          return 'Freezing temperature: ${tempValue.toStringAsFixed(1)}°C';
        }
      }
    }

    // Check for significant humidity changes
    if (humidity != null && humidity is num) {
      if (humidity > 90) {
        return 'High humidity: ${humidity.toStringAsFixed(1)}%';
      } else if (humidity < 10) {
        return 'Low humidity: ${humidity.toStringAsFixed(1)}%';
      }
    }

    // Check for significant pressure changes
    if (pressure != null && pressure is num) {
      if (pressure > 30) {
        return 'High pressure: ${pressure.toStringAsFixed(1)} bar';
      } else if (pressure < 10) {
        return 'Low pressure: ${pressure.toStringAsFixed(1)} bar';
      }
    }

    // Check for significant CO2 changes
    if (co2 != null && co2 is num) {
      if (co2 > 5) {
        return 'High CO₂: ${co2.toStringAsFixed(1)}%';
      } else if (co2 < 0.1) {
        return 'Low CO₂: ${co2.toStringAsFixed(1)}%';
      }
    }

    // Check for significant O2 changes
    if (o2 != null && o2 is num) {
      if (o2 > 25) {
        return 'High O₂: ${o2.toStringAsFixed(1)}%';
      } else if (o2 < 15) {
        return 'Low O₂: ${o2.toStringAsFixed(1)}%';
      }
    }

    // If no significant events, show normal readings
    List<String> readings = [];

    if (temperatureC != null) {
      readings.add('Temperature: ${temperatureC.toStringAsFixed(1)}°C');
    }
    if (humidity != null) {
      readings.add('Humidity: ${humidity.toStringAsFixed(1)}%');
    }
    if (pressure != null) {
      readings.add('Pressure: ${pressure.toStringAsFixed(1)} bar');
    }
    if (co2 != null) {
      readings.add('CO₂: ${co2.toStringAsFixed(1)}%');
    }
    if (o2 != null) {
      readings.add('O₂: ${o2.toStringAsFixed(1)}%');
    }
    if (batteryLevel != null) {
      readings.add('Battery: ${batteryLevel.toStringAsFixed(1)}%');
    }

    if (readings.isEmpty) {
      return 'Device data update';
    }

    return 'Data update - ${readings.join(', ')}';
  }

  String _getLogTypeFromMessage(String message) {
    // Determine log type based on message content
    if (message.toLowerCase().contains('door')) {
      return 'device_action';
    } else if (message.toLowerCase().contains('service') || 
               message.toLowerCase().contains('battery') ||
               message.toLowerCase().contains('high') ||
               message.toLowerCase().contains('low') ||
               message.toLowerCase().contains('freezing') ||
               message.toLowerCase().contains('ultra-low')) {
      return 'system_action';
    } else if (message.toLowerCase().contains('data update')) {
      return 'device_action';
    } else {
      return 'device_action';
    }
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.filter_alt_rounded,
                size: 48,
                color: AppColors.primary,
              ),
              const SizedBox(height: 16),
              const Text(
                'Filter Options',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Advanced filtering options will be available here.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Close',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}