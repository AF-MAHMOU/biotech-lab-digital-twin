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
    // Load timeseries data
    _loadTimeseriesData();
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

          // Combine alerts and timeseries data
          List<LogModel> allLogs = [...alertLogs, ...timeseriesLogs];
          final filteredLogs = _getFilteredLogsFromList(allLogs, user.role);
          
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
    final temperatureF = data['temperatureF'];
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

    if (batteryLevel != null && batteryLevel < 20) {
      return 'Low battery: ${batteryLevel.toStringAsFixed(1)}%';
    }

    // Check for significant temperature changes
    if (temperatureC != null) {
      if (temperatureC < -70) {
        return 'Ultra-low temperature: ${temperatureC.toStringAsFixed(1)}°C';
      } else if (temperatureC > 40) {
        return 'High temperature: ${temperatureC.toStringAsFixed(1)}°C';
      } else if (temperatureC < 0) {
        return 'Freezing temperature: ${temperatureC.toStringAsFixed(1)}°C';
      }
    }

    // Check for significant humidity changes
    if (humidity != null) {
      if (humidity > 90) {
        return 'High humidity: ${humidity.toStringAsFixed(1)}%';
      } else if (humidity < 10) {
        return 'Low humidity: ${humidity.toStringAsFixed(1)}%';
      }
    }

    // Check for significant pressure changes
    if (pressure != null) {
      if (pressure > 30) {
        return 'High pressure: ${pressure.toStringAsFixed(1)} bar';
      } else if (pressure < 10) {
        return 'Low pressure: ${pressure.toStringAsFixed(1)} bar';
      }
    }

    // Check for significant CO2 changes
    if (co2 != null) {
      if (co2 > 5) {
        return 'High CO₂: ${co2.toStringAsFixed(1)}%';
      } else if (co2 < 0.1) {
        return 'Low CO₂: ${co2.toStringAsFixed(1)}%';
      }
    }

    // Check for significant O2 changes
    if (o2 != null) {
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