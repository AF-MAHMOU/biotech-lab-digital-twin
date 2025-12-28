import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';
import '../../../data/models/log_model.dart';
import '../../../services/maintenance_service.dart';

class LogsScreen extends StatefulWidget {
  final Map<String, dynamic>? arguments;
  
  const LogsScreen({super.key, this.arguments});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  String _selectedFilter = 'All';
  String _selectedTimeRange = 'All time';
  List<Map<String, dynamic>> _timeseriesData = [];
  bool _isLoadingTimeseries = false;

  @override
  void initState() {
    super.initState();
    print('🔄 LogsScreen: initState() called');
    // Always default to 'All' filter
    _selectedFilter = 'All';
    
    // Wait for next frame to ensure providers are ready, then load data
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        print('🔄 LogsScreen: Post-frame callback - loading data...');
        // Load device action logs from real Firebase data
        _loadDeviceActionLogs();
        // Load timeseries data
        _loadTimeseriesData();
      }
    });
  }

  Future<void> _loadTimeseriesData() async {
    if (!mounted) return;
    
    setState(() {
      _isLoadingTimeseries = true;
    });

    try {
      // Get device provider from context
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final devices = deviceProvider.devices;
      print('📊 LogsScreen._loadTimeseriesData: Found ${devices.length} devices');
      
      if (devices.isEmpty) {
        print('⚠️ LogsScreen._loadTimeseriesData: No devices available yet, skipping timeseries load');
        if (mounted) {
          setState(() {
            _timeseriesData = [];
            _isLoadingTimeseries = false;
          });
        }
        return;
      }
      
      final timeseriesData = await deviceProvider.getRecentTimeseriesData();
      print('📊 LogsScreen._loadTimeseriesData: Got ${timeseriesData.length} timeseries entries');
      
      if (mounted) {
        setState(() {
          _timeseriesData = timeseriesData;
          _isLoadingTimeseries = false;
        });
      }
    } catch (e, stackTrace) {
      print('❌ LogsScreen: Error loading timeseries data: $e');
      print('❌ Stack trace: $stackTrace');
      if (mounted) {
        setState(() {
          _timeseriesData = [];
          _isLoadingTimeseries = false;
        });
      }
    }
  }


  // Device action logs from Firebase RTDB
  List<LogModel> _deviceActionLogs = [];
  bool _isLoadingDeviceActions = false;

  Future<void> _loadDeviceActionLogs() async {
    print('🔄 _loadDeviceActionLogs() called');
    if (!mounted) {
      print('⚠️ Widget not mounted, returning early');
      return;
    }
    
    print('🔄 Setting loading state...');
    setState(() => _isLoadingDeviceActions = true);

    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final devices = deviceProvider.devices; // Use getter instead of method
      print('🔄 Got ${devices.length} devices from provider');
      
      final allActions = <LogModel>[];
      int firebaseLogsCount = 0;
      
      // CRITICAL: Load logs from Firebase /logs path first
      print('📋 Loading logs from Firebase /logs path...');
      try {
        final firebaseLogs = await deviceProvider.getLogs();
        firebaseLogsCount = firebaseLogs.length;
        print('📋 Firebase getLogs() returned ${firebaseLogs.length} logs');
        if (firebaseLogs.isNotEmpty) {
          print('📋 First log example: ${firebaseLogs.first.id} - ${firebaseLogs.first.message}');
        }
        allActions.addAll(firebaseLogs);
        print('📋 Added ${firebaseLogs.length} logs from Firebase /logs path to allActions');
      } catch (e, stackTrace) {
        print('❌ Error loading Firebase logs: $e');
        print('❌ Stack trace: $stackTrace');
      }
      
      // Detect changes from timeseries data (read-only, not saved to Firebase)
      print('🔍 Detecting device actions from timeseries...');
      for (final device in devices) {
        final actions = await _getDeviceActions(device.id!, device.name ?? 'Unknown Device');
        allActions.addAll(actions);
            }
      
      // Load maintenance actions (user actions)
      print('🔧 Loading maintenance actions...');
      final maintenanceActions = await _getMaintenanceActions();
      allActions.addAll(maintenanceActions);
      print('🔧 Added ${maintenanceActions.length} maintenance actions');
      
      // Load device status changes (online/offline) - track from timeseries
      print('📡 Loading device status changes...');
      final statusActions = await _getDeviceStatusChanges(devices);
      allActions.addAll(statusActions);
      print('📡 Added ${statusActions.length} status actions');
      
      // Remove duplicates based on ID (Firebase logs take priority)
      final uniqueActions = <String, LogModel>{};
      for (final action in allActions) {
        if (!uniqueActions.containsKey(action.id)) {
          uniqueActions[action.id] = action;
        } else if (action.id == null) {
          // For actions without IDs, use timestamp + message as key
          final key = '${action.timestamp.millisecondsSinceEpoch}_${action.message}';
          if (!uniqueActions.containsKey(key)) {
            uniqueActions[key] = action;
          }
        }
      }
      
      // Sort by timestamp (newest first)
      final sortedActions = uniqueActions.values.toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      
      if (mounted) {
        setState(() {
          _deviceActionLogs = sortedActions;
          _isLoadingDeviceActions = false;
        });
      }
      
      print('✅ Device actions loaded: ${sortedActions.length} unique logs ($firebaseLogsCount from Firebase, ${allActions.length - firebaseLogsCount} detected)');
      
    } catch (e) {
      print('❌ Error loading device action logs: $e');
      if (mounted) {
        setState(() => _isLoadingDeviceActions = false);
      }
    }
  }

  Future<List<LogModel>> _getDeviceActions(String deviceId, String deviceName) async {
    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      
      // Get recent timeseries data (last 24 hours)
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(hours: 24));
      
      print('👂 LogsScreen._getDeviceActions: Fetching timeseries for $deviceName ($deviceId)');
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
          final log = LogModel(
            id: 'door_action_${deviceId}_${timestamp.millisecondsSinceEpoch}',
            timestamp: timestamp,
            message: currentDoor == 1 ? 'Door closed' : 'Door opened',
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          );
          actions.add(log);
        }
        
        // Temperature changes
        final tempChange = _detectTemperatureChange(current, previous, deviceType);
        if (tempChange != null) {
          final log = LogModel(
            id: 'temp_action_${deviceId}_${timestamp.millisecondsSinceEpoch}',
            timestamp: timestamp,
            message: tempChange,
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          );
          actions.add(log);
        }
        
        // Humidity changes (incubator only)
        final humidityChange = _detectHumidityChange(current, previous);
        if (humidityChange != null) {
          final log = LogModel(
            id: 'humidity_action_${deviceId}_${timestamp.millisecondsSinceEpoch}',
            timestamp: timestamp,
            message: humidityChange,
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          );
          actions.add(log);
        }
        
        // CO2 changes (incubator only)
        final co2Change = _detectCO2Change(current, previous);
        if (co2Change != null) {
          final log = LogModel(
            id: 'co2_action_${deviceId}_${timestamp.millisecondsSinceEpoch}',
            timestamp: timestamp,
            message: co2Change,
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          );
          actions.add(log);
        }
        
        // Vibration changes (freezer only)
        final vibrationChange = _detectVibrationChange(current, previous);
        if (vibrationChange != null) {
          final log = LogModel(
            id: 'vibration_action_${deviceId}_${timestamp.millisecondsSinceEpoch}',
            timestamp: timestamp,
            message: vibrationChange,
            type: 'device_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
          );
          actions.add(log);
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

  Future<List<LogModel>> _getMaintenanceActions() async {
    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      
      // Get maintenance data from Firebase using a timeout
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final maintenanceStream = MaintenanceService.getMaintenance(organizationId: authProvider.activeOrgId);
      final maintenanceRecords = await maintenanceStream.first.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          print('⏰ Maintenance stream timeout, returning empty list');
          return <Map<String, dynamic>>[];
        },
      );
      
      final actions = <LogModel>[];
      
      print('🔍 Processing ${maintenanceRecords.length} maintenance records');
      
      if (maintenanceRecords.isEmpty) {
        print('⚠️ No maintenance records found in Firebase');
        return actions;
      }
      
      for (final record in maintenanceRecords) {
        print('📋 Processing maintenance record: ${record['id']} - ${record['type']} - ${record['status']}');
        
        // Create log for maintenance creation
        final createdAt = record['createdAt'] as DateTime;
        final scheduledBy = record['scheduledBy'] as String;
        final userName = scheduledBy.split('@')[0]; // Extract name from email
        
        final creationLog = LogModel(
          id: 'mnt_created_${record['id']}',
          timestamp: createdAt,
          message: 'Maintenance scheduled: ${record['type']} for ${record['deviceName']}',
          type: 'user_action',
          userId: scheduledBy,
          userName: userName,
          deviceId: record['deviceName'] as String,
        );
        actions.add(creationLog);
        
        print('✅ Added maintenance creation log: ${record['type']} for ${record['deviceName']}');
        
        // Create log for maintenance completion if completed
        if (record['status'] == 'completed' && record['completedAt'] != null) {
          final completedAt = DateTime.fromMillisecondsSinceEpoch(record['completedAt'] as int);
          
          final completionLog = LogModel(
            id: 'mnt_completed_${record['id']}',
            timestamp: completedAt,
            message: 'Maintenance completed: ${record['type']} for ${record['deviceName']}',
            type: 'user_action',
            userId: scheduledBy,
            userName: userName,
            deviceId: record['deviceName'] as String,
          );
          actions.add(completionLog);
          
          print('✅ Added maintenance completion log: ${record['type']} for ${record['deviceName']}');
        }
      }
      
      print('🔧 Maintenance actions loaded: ${actions.length} total');
      return actions;
    } catch (e) {
      print('❌ Error loading maintenance actions: $e');
      return [];
    }
  }

  Future<List<LogModel>> _getDeviceStatusChanges(List<dynamic> devices) async {
    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final actions = <LogModel>[];
      
      for (final device in devices) {
        if (device.id != null) {
          final deviceName = device.name ?? 'Unknown Device';
          
          // Get recent timeseries data to track status changes
          final now = DateTime.now();
          final yesterday = now.subtract(const Duration(hours: 24));
          
          final timeseriesData = await deviceProvider.getTimeseriesData(device.id!, yesterday, now);
          
          if (timeseriesData.length >= 2) {
            // Track status changes by comparing consecutive timeseries entries
            String? previousStatus;
            
            for (int i = 0; i < timeseriesData.length; i++) {
              final entry = timeseriesData[i];
              final timestamp = DateTime.fromMillisecondsSinceEpoch(entry['timestamp'] ?? 0);
              
              // Determine current status from timeseries data
              String? currentStatus;
              if (entry['status'] != null) {
                currentStatus = entry['status'].toString();
              } else if (device.liveData != null) {
                // Fallback to liveData if status not in timeseries
                currentStatus = device.liveData.status;
              }
              
              // Only log when status actually changes
              if (currentStatus != null && previousStatus != null && currentStatus != previousStatus) {
                final statusMessage = currentStatus == 'online' ? 'Device came online' : 'Device went offline';
                final log = LogModel(
                  id: 'status_${device.id}_${timestamp.millisecondsSinceEpoch}',
                  timestamp: timestamp,
                  message: statusMessage,
                  type: 'system_action',
                  userId: 'system',
                  userName: 'System',
                  deviceId: deviceName,
                );
        actions.add(log);
              }
              
              previousStatus = currentStatus;
            }
          } else if (device.liveData != null) {
            // If no timeseries data, use current liveData status (but only if it's a new status)
          final status = device.liveData.status;
          final timestamp = device.liveData.timestamp.millisecondsSinceEpoch;
          final statusTime = DateTime.fromMillisecondsSinceEpoch(timestamp);
          
            // Only create log if this is a recent status change (within last hour)
            final timeDiff = now.difference(statusTime);
            if (timeDiff.inHours < 1) {
          final statusMessage = status == 'online' ? 'Device came online' : 'Device went offline';
              final log = LogModel(
            id: 'status_${device.id}_$timestamp',
            timestamp: statusTime,
            message: statusMessage,
            type: 'system_action',
            userId: 'system',
            userName: 'System',
            deviceId: deviceName,
              );
        actions.add(log);
            }
          }
        }
      }
      
      print('📡 Device status changes loaded: ${actions.length}');
      return actions;
    } catch (e) {
      print('❌ Error loading device status changes: $e');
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
      backgroundColor: context.themeBackground,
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
          Consumer2<AuthProvider, DeviceProvider>(
            builder: (context, authProvider, deviceProvider, child) {
              final user = authProvider.user;
              final canClearLogs = authProvider.isOwner || authProvider.isAdmin;
              
              if (!canClearLogs) {
                return const SizedBox.shrink();
              }
              
              // Check if there are any logs to clear
              final hasAlerts = deviceProvider.alerts.isNotEmpty;
              final hasTimeseries = _timeseriesData.isNotEmpty;
              final hasDeviceActions = _deviceActionLogs.isNotEmpty;
              final hasLogs = hasAlerts || hasTimeseries || hasDeviceActions;
              
              if (!hasLogs) {
                return const SizedBox.shrink();
              }
              
              // Determine if we should show filter-specific clear or clear all
              final isFiltered = _selectedFilter != 'All';
              final filterType = _getLogTypeFromFilter(_selectedFilter);
              
              return Container(
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
                  color: AppColors.error.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: IconButton(
                  icon: const Icon(Icons.delete_sweep, color: Colors.white),
                  onPressed: () => isFiltered && filterType != null
                      ? _showClearFilteredLogsDialog(context, _selectedFilter, filterType)
                      : _showClearAllLogsDialog(context),
                  tooltip: isFiltered ? 'Clear $_selectedFilter Logs' : 'Clear All Logs',
            ),
              );
            },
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
          
          final filteredLogs = _getFilteredLogsFromList(allLogs, authProvider.activeRole ?? 'viewer');
          
          print('🎯 After filtering "$_selectedFilter": ${filteredLogs.length} logs');
          
          return Column(
            children: [
              // Enhanced Filter Bar
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: context.themeSurface,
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
                          color: context.themeCardBackground,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: context.themeBorder.withOpacity(0.3)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: DropdownButtonHideUnderline(
                            child: Builder(
                              builder: (context) {
                                final filterOptions = _getFilterOptions(authProvider.activeRole ?? 'viewer');
                                
                                // Ensure selected filter is valid for current role
                                // Reset to 'All' if current filter is not available
                                final validFilter = filterOptions.contains(_selectedFilter) 
                                    ? _selectedFilter 
                                    : 'All';
                                
                                // Update state if filter was invalid (but do it asynchronously to avoid setState during build)
                                if (validFilter != _selectedFilter) {
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    if (mounted) {
                                      setState(() {
                                        _selectedFilter = 'All';
                                      });
                                    }
                                  });
                                }
                                
                                // Ensure no duplicate values in the list
                                final uniqueFilterOptions = filterOptions.toSet().toList();
                                
                                return DropdownButton<String>(
                                  value: validFilter,
                                  isExpanded: true,
                                  style: TextStyle(
                                    color: context.themeTextPrimary,
                                    fontSize: 14,
                                  ),
                                  icon: Icon(Icons.keyboard_arrow_down_rounded, color: context.themeTextSecondary),
                                  items: uniqueFilterOptions.map((filter) {
                                    return DropdownMenuItem(
                                      value: filter,
                                      child: Text(
                                        filter,
                                        style: TextStyle(
                                          color: context.themeTextPrimary,
                                          fontSize: 14,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (value) {
                                    if (value != null) {
                                      setState(() {
                                        _selectedFilter = value;
                                      });
                                    }
                                  },
                                );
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
                          color: context.themeCardBackground,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: context.themeBorder.withOpacity(0.3)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedTimeRange,
                              isExpanded: true,
                              style: TextStyle(
                                color: context.themeTextPrimary,
                                fontSize: 14,
                              ),
                              icon: Icon(Icons.keyboard_arrow_down_rounded, color: context.themeTextSecondary),
                              items: ['All time', 'Last 24 hours', 'Last 7 days', 'Last 30 days'].map((range) {
                                return DropdownMenuItem(
                                  value: range,
                                  child: Text(
                                    range,
                                    style: TextStyle(
                                      color: context.themeTextPrimary,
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
                          color: context.themeTextSecondary,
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
                                color: context.themeTextSecondary,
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
                                color: context.themeSurface,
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
                                  color: context.themeTextSecondary,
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
                          if (log.type == 'alert_action') {
                            deviceProvider.markAlertAsViewed(log.id);
                          }
                          return _buildLogItem(log, authProvider.activeRole ?? 'viewer');
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<LogModel> _getFilteredLogsFromList(List<LogModel> allLogs, String userRole) {
    List<LogModel> logs = allLogs;
    
    // Apply time range filtering
    final now = DateTime.now();
    List<LogModel> filteredByTime;
    
    if (_selectedTimeRange == 'All time') {
      // Show all logs without time filtering
      filteredByTime = logs;
      print('🕐 Time range filter: All time - showing ${logs.length} logs (no time filter)');
    } else {
      DateTime startTime;
      switch (_selectedTimeRange) {
        case 'Last 24 hours':
          startTime = now.subtract(const Duration(hours: 24));
          break;
        case 'Last 7 days':
          startTime = now.subtract(const Duration(days: 7));
          break;
        case 'Last 30 days':
          startTime = now.subtract(const Duration(days: 30));
          break;
        default:
          startTime = now.subtract(const Duration(hours: 24));
      }
      
      // Filter by time range, but also include future timestamps (in case system clock is wrong)
      // This handles cases where logs have timestamps in the future
      filteredByTime = logs.where((log) {
        final isInRange = log.timestamp.isAfter(startTime);
        final isFuture = log.timestamp.isAfter(now);
        // Include if in range OR if it's a future timestamp (likely system clock issue)
        return isInRange || isFuture;
      }).toList();
      
      print('🕐 Time range filter: ${logs.length} logs before, ${filteredByTime.length} after (range: $startTime to $now)');
    }
    
    logs = filteredByTime;
    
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
        color: context.themeCardBackground,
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
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                height: 1.3,
                                color: context.themeTextPrimary,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              log.deviceId,
                              style: TextStyle(
                                color: context.themeTextSecondary,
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
                            color: context.themeTextSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            // Delete button for alert logs (only for owner/admin)
            if (log.type == 'alert_action' && 
                (userRole == AppConstants.roleOwner || userRole == AppConstants.roleAdmin))
              Consumer<DeviceProvider>(
                builder: (context, deviceProvider, child) {
                  return IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    color: AppColors.error,
                    onPressed: () async {
                      // Show confirmation dialog
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Delete Alert'),
                          content: Text('Are you sure you want to delete this alert?\n\n${log.message}'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(false),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(true),
                              style: TextButton.styleFrom(foregroundColor: AppColors.error),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      
                      if (confirmed == true) {
                        final success = await deviceProvider.deleteAlert(log.id);
                        if (success && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Alert deleted successfully'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        } else if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Failed to delete alert: ${deviceProvider.error ?? "Unknown error"}'),
                              backgroundColor: AppColors.error,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      }
                    },
                    tooltip: 'Delete alert',
                  );
                },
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
      case '20220000001994':
        return 'Incubator (BINDER CB 170)';
      case '20220000007549':
        return 'Freezer (BINDER UF V 500)';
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
    final co2Percent = data['co2Percent'];
    final o2Percent = data['o2Percent'];
    final door = data['door'];
    final serviceStatus = data['serviceStatus'];
    final vibRms = data['vibRms'];
    final status = data['status'];

    // Check for specific events first
    if (door != null) {
      if (door == 0) {
        return 'Door opened';
      } else if (door == 1) {
        return 'Door closed';
      }
    }

    if (serviceStatus != null && serviceStatus != 'OK') {
      return 'Service required: $serviceStatus';
    }

    if (status != null && status == 'offline') {
      return 'Device went offline';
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

    // Check for significant humidity changes (incubator only)
    if (humidity != null && humidity is num) {
      if (humidity > 90) {
        return 'High humidity: ${humidity.toStringAsFixed(1)}%';
      } else if (humidity < 10) {
        return 'Low humidity: ${humidity.toStringAsFixed(1)}%';
      }
    }

    // Check for significant CO2 changes (incubator only)
    if (co2Percent != null && co2Percent is num) {
      if (co2Percent > 5) {
        return 'High CO₂: ${co2Percent.toStringAsFixed(1)}%';
      } else if (co2Percent < 0.1) {
        return 'Low CO₂: ${co2Percent.toStringAsFixed(1)}%';
      }
    }

    // Check for significant O2 changes (incubator only)
    if (o2Percent != null && o2Percent is num) {
      if (o2Percent > 25) {
        return 'High O₂: ${o2Percent.toStringAsFixed(1)}%';
      } else if (o2Percent < 15) {
        return 'Low O₂: ${o2Percent.toStringAsFixed(1)}%';
      }
    }

    // Check for significant vibration changes (freezer only)
    if (vibRms != null && vibRms is num) {
      if (vibRms > 0.1) {
        return 'High vibration: ${(vibRms * 1000).toStringAsFixed(0)}mg';
      }
    }

    // If no significant events, show normal readings
    List<String> readings = [];

    if (temperatureC != null) {
      if (temperatureC is Map) {
        final tempData = Map<String, dynamic>.from(temperatureC as Map<Object?, Object?>);
        final airTemp = tempData['air'] as num?;
        final massTemp = tempData['mass'] as num?;
        if (airTemp != null && massTemp != null) {
          readings.add('Air: ${airTemp.toStringAsFixed(1)}°C, Mass: ${massTemp.toStringAsFixed(1)}°C');
        }
      } else {
        readings.add('Temperature: ${temperatureC.toStringAsFixed(1)}°C');
      }
    }
    if (humidity != null) {
      readings.add('Humidity: ${humidity.toStringAsFixed(1)}%');
    }
    if (co2Percent != null) {
      readings.add('CO₂: ${co2Percent.toStringAsFixed(1)}%');
    }
    if (o2Percent != null) {
      readings.add('O₂: ${o2Percent.toStringAsFixed(1)}%');
    }
    if (vibRms != null) {
      readings.add('Vibration: ${(vibRms * 1000).toStringAsFixed(0)}mg');
    }

    if (readings.isEmpty) {
      return 'Device data update';
    }

    return 'Data update - ${readings.join(', ')}';
  }

  String? _getLogTypeFromFilter(String filter) {
    switch (filter) {
      case 'Device Actions':
        return 'device_action';
      case 'User Actions':
        return 'user_action';
      case 'Alert Actions':
        return 'alert_action';
      case 'System Actions':
        return 'system_action';
      case 'Admin Actions':
        return 'admin_action';
      default:
        return null;
    }
  }

  String _getLogTypeFromMessage(String message) {
    // Determine log type based on message content
    final lowerMessage = message.toLowerCase();
    
    if (lowerMessage.contains('maintenance scheduled') || 
        lowerMessage.contains('maintenance completed')) {
      return 'user_action';
    } else if (lowerMessage.contains('device came online') || 
               lowerMessage.contains('device went offline')) {
      return 'system_action';
    } else if (lowerMessage.contains('door')) {
      return 'device_action';
    } else if (lowerMessage.contains('service') || 
               lowerMessage.contains('battery') ||
               lowerMessage.contains('high') ||
               lowerMessage.contains('low') ||
               lowerMessage.contains('freezing') ||
               lowerMessage.contains('ultra-low')) {
      return 'system_action';
    } else if (lowerMessage.contains('data update')) {
      return 'device_action';
    } else {
      return 'device_action';
    }
  }

  void _showClearFilteredLogsDialog(BuildContext context, String filterName, String logType) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
            children: [
            Icon(Icons.warning, color: AppColors.error, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Clear $filterName Logs',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
              const Text(
              '⚠️ WARNING: This action cannot be undone!',
                style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                ),
              ),
            const SizedBox(height: 16),
              Text(
              'This will permanently delete all $filterName logs from Firebase.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text('• All $filterName logs'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.error.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.error.withOpacity(0.3)),
              ),
              child: const Text(
                'This action is irreversible. Only logs of this type will be deleted. Other log types will remain.',
                style: TextStyle(fontSize: 13),
                ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              
              try {
                // Clear data immediately in UI (optimistic update)
                setState(() {
                  if (logType == 'alert_action') {
                    _deviceActionLogs = _deviceActionLogs.where((log) => log.type != 'alert_action').toList();
                  } else if (logType == 'device_action') {
                    _deviceActionLogs = _deviceActionLogs.where((log) => log.type != 'device_action').toList();
                  } else if (logType == 'maintenance_action') {
                    _deviceActionLogs = _deviceActionLogs.where((log) => log.type != 'maintenance_action').toList();
                  } else if (logType == 'timeseries') {
                    _timeseriesData = [];
                  }
                });
                
                // Clear from Firebase in background
                final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
                deviceProvider.clearLogsByType(logType).then((success) {
                  if (context.mounted) {
                    if (success) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('$filterName logs cleared successfully'),
                          backgroundColor: AppColors.success,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Failed to clear logs: ${deviceProvider.error ?? "Unknown error"}'),
                          backgroundColor: AppColors.error,
                          duration: const Duration(seconds: 3),
                        ),
                      );
                      // Reload on error to restore data
                      _loadDeviceActionLogs();
                    }
                  }
                });
                
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error clearing logs: $e'),
                      backgroundColor: AppColors.error,
                      duration: const Duration(seconds: 3),
                    ),
                  );
                  // Reload on error to restore data
                  _loadDeviceActionLogs();
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: Text('Clear $filterName Logs'),
          ),
        ],
      ),
    );
  }

  void _showClearAllLogsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: AppColors.error, size: 28),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Clear All Logs',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '⚠️ WARNING: This action cannot be undone!',
                    style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'This will permanently delete:',
              style: TextStyle(fontWeight: FontWeight.w600),
                    ),
            const SizedBox(height: 8),
            const Text('• All system alerts'),
            const Text('• All timeseries data'),
            const Text('• All maintenance logs'),
            const Text('• All device action logs'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.error.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.error.withOpacity(0.3)),
              ),
              child: const Text(
                'This action is irreversible and will permanently remove all historical data. Are you absolutely sure you want to proceed?',
                style: TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              
              try {
                // Clear data immediately in UI (optimistic update)
                setState(() {
                  _deviceActionLogs = [];
                  _timeseriesData = [];
                  _isLoadingDeviceActions = false;
                  _isLoadingTimeseries = false;
                });
                
                // Clear from Firebase in background
                final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
                deviceProvider.clearAllLogs().then((success) {
                  if (context.mounted) {
                    if (success) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('All logs cleared successfully'),
                          backgroundColor: AppColors.success,
                          duration: Duration(seconds: 2),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Failed to clear logs: ${deviceProvider.error ?? "Unknown error"}'),
                          backgroundColor: AppColors.error,
                          duration: const Duration(seconds: 3),
                        ),
                      );
                      // Reload on error to restore data
                      _loadDeviceActionLogs();
                      _loadTimeseriesData();
                    }
                  }
                });
                
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error clearing logs: $e'),
                      backgroundColor: AppColors.error,
                      duration: const Duration(seconds: 3),
                    ),
                  );
                  // Reload on error to restore data
                  _loadDeviceActionLogs();
                  _loadTimeseriesData();
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear All Logs'),
          ),
        ],
      ),
    );
  }
}