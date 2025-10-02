import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text.dart';
import '../../../core/constants/app_constants.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';
import '../../../data/models/device_model.dart';
import '../../../data/models/alert_model.dart';
import '../auth/login_screen.dart';
import '../owner/owner_management_screen.dart';
import '../device_detail/device_detail_screen.dart';
import '../logs/logs_screen.dart';

class EnhancedDashboardScreen extends StatefulWidget {
  const EnhancedDashboardScreen({super.key});

  @override
  State<EnhancedDashboardScreen> createState() => _EnhancedDashboardScreenState();
}

class _EnhancedDashboardScreenState extends State<EnhancedDashboardScreen> {
  String _selectedMetric = 'Temperature (°C)';
  String _selectedDevice = 'Incubator';
  List<Map<String, dynamic>> _timeseriesData = [];
  bool _isLoadingTimeseries = false;

  @override
  void initState() {
    super.initState();
    _loadTimeseriesData();
  }

  Future<void> _loadTimeseriesData() async {
    setState(() {
      _isLoadingTimeseries = true;
    });

    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      print('🔍 Loading timeseries data for chart...');
      final data = await deviceProvider.getRecentTimeseriesData();
      print('📊 Loaded ${data.length} timeseries entries');
      
      if (data.isNotEmpty) {
        print('📈 Sample data: ${data.first}');
      }
      
      setState(() {
        _timeseriesData = data;
        _isLoadingTimeseries = false;
      });
    } catch (e) {
      print('❌ Error loading timeseries data: $e');
      setState(() {
        _isLoadingTimeseries = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppText.dashboard),
        leading: Consumer<AuthProvider>(
          builder: (context, authProvider, child) {
            final user = authProvider.user;
            if (user == null) return const SizedBox.shrink();
            return PopupMenuButton<String>(
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.person,
                  color: Colors.white,
                ),
              ),
              onSelected: (value) {
                if (value == 'signout') {
                  _showSignOutDialog(context);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'profile',
                  child: Row(
                    children: [
                      const Icon(Icons.person),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            user.displayName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            user.roleDisplayName,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'signout',
                  child: Row(
                    children: [
                      Icon(Icons.logout),
                      SizedBox(width: 8),
                      Text('Sign Out'),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          // Owner Management Button
          Consumer<AuthProvider>(
            builder: (context, authProvider, child) {
              final user = authProvider.user;
              if (user?.role == AppConstants.roleOwner) {
                return IconButton(
                  icon: const Icon(Icons.admin_panel_settings),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const OwnerManagementScreen(),
                      ),
                    );
                  },
                  tooltip: 'Owner Management',
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          // Refresh data - DeviceProvider uses streams so no manual refresh needed
          await Future.delayed(const Duration(milliseconds: 500));
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // System Alerts Section
              _buildSystemAlertsSection(),
              const SizedBox(height: 24),
              
              // Lab Performance Tracking Section
              _buildLabPerformanceSection(),
              const SizedBox(height: 24),
              
              // Quick Device Access
              _buildQuickDeviceAccess(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSystemAlertsSection() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.warning, color: AppColors.warning),
                    const SizedBox(width: 8),
                    const Text(
                      'System Alerts',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: deviceProvider.alerts.isNotEmpty ? AppColors.error.withOpacity(0.2) : AppColors.success.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${deviceProvider.alerts.length}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: deviceProvider.alerts.isNotEmpty ? AppColors.error : AppColors.success,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: Icon(Icons.refresh, color: AppColors.primary),
                      onPressed: () async {
                        print('🔄 Manual refresh triggered from dashboard');
                        await deviceProvider.refreshAlerts();
                      },
                      tooltip: 'Refresh Alerts',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (deviceProvider.isLoading)
                  const Center(child: CircularProgressIndicator()),
                if (!deviceProvider.isLoading && deviceProvider.alerts.isEmpty)
                  const Text('No active alerts.', style: TextStyle(color: AppColors.textSecondary)),
                if (!deviceProvider.isLoading && deviceProvider.alerts.isNotEmpty) ...[
                  // Show first 3 alerts by default and mark them as viewed
                  ...deviceProvider.alerts.take(3).map((alert) {
                    // Mark alert as viewed when displayed
                    deviceProvider.markAlertAsViewed(alert.id);
                    return _buildRealAlertItem(alert);
                  }).toList(),
                  
                  // Show "View All Alerts" button if there are more than 3 alerts
                  if (deviceProvider.alerts.length > 3) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: TextButton(
                        onPressed: () {
                          // Mark all alerts as viewed when user opens the logs screen
                          final alertIds = deviceProvider.alerts.map((alert) => alert.id).toList();
                          deviceProvider.markAlertsAsViewed(alertIds);
                          
                          // Navigate to Logs screen with alerts filter
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => LogsScreen(arguments: {'filter': 'alerts'}),
                            ),
                          );
                        },
                        child: Text('View All ${deviceProvider.alerts.length} Alerts'),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAlertItem(String severity, String message, String time, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            severity.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRealAlertItem(AlertModel alert) {
    final color = _getAlertColor(alert.severity);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.message,
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      'Device: ${_getDeviceName(alert.deviceId)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatTimeAgo(alert.timestamp),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Text(
            alert.severity.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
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

  String _formatTimeAgo(DateTime timestamp) {
    final duration = DateTime.now().difference(timestamp);
    if (duration.inMinutes < 1) {
      return 'Just now';
    } else if (duration.inMinutes < 60) {
      return '${duration.inMinutes} min ago';
    } else if (duration.inHours < 24) {
      return '${duration.inHours} hours ago';
    } else {
      return '${duration.inDays} days ago';
    }
  }

  IconData _getAlertIcon(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical':
        return Icons.error;
      case 'warning':
        return Icons.warning;
      case 'info':
        return Icons.info;
      default:
        return Icons.notifications;
    }
  }

  Color _getAlertColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical':
        return AppColors.alertCritical;
      case 'warning':
        return AppColors.alertWarning;
      case 'info':
        return AppColors.alertInfo;
      default:
        return AppColors.textSecondary;
    }
  }

  Widget _buildLabPerformanceSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.analytics, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text(
                  'Lab Performance Tracking',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    Icons.refresh,
                    color: AppColors.primary,
                  ),
                  onPressed: _loadTimeseriesData,
                  tooltip: 'Refresh Chart Data',
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Device Selection
            Column(
              children: [
                DropdownButtonFormField<String>(
                  value: _selectedDevice,
                  decoration: const InputDecoration(
                    labelText: 'Device',
                    border: OutlineInputBorder(),
                  ),
                  items: ['Incubator', 'Freezer'].map((device) {
                    return DropdownMenuItem(
                      value: device,
                      child: Text(device),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedDevice = value!;
                      // Reset metric to first available metric for new device
                      final availableMetrics = _getAvailableMetrics();
                      _selectedMetric = availableMetrics.isNotEmpty ? availableMetrics.first : 'Temperature (°C)';
                    });
                    _loadTimeseriesData(); // Reload data when device changes
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: _selectedMetric,
                  decoration: const InputDecoration(
                    labelText: 'Metric',
                    border: OutlineInputBorder(),
                  ),
                  items: _getAvailableMetrics().map((metric) {
                    return DropdownMenuItem(
                      value: metric,
                      child: Text(
                        metric,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedMetric = value!;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Temperature Chart
            Container(
              height: 200,
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: _isLoadingTimeseries
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Loading chart data...',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _buildTemperatureChart(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickDeviceAccess() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.devices, color: AppColors.primary),
                    const SizedBox(width: 8),
                    const Text(
                      'Quick Device Access',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.success.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${deviceProvider.devices.where((d) => d.isOnline).length}/${deviceProvider.devices.length} Online',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.success,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (deviceProvider.isLoading)
                  const Center(child: CircularProgressIndicator()),
                if (!deviceProvider.isLoading && deviceProvider.devices.isEmpty)
                  const Center(child: Text('No devices found')),
                if (!deviceProvider.isLoading && deviceProvider.devices.isNotEmpty)
                  Row(
                    children: [
                      Expanded(
                        child: _buildRealDeviceCard(
                          deviceProvider.devices.firstWhere(
                            (d) => d.id == 'SXL90OgtnvVaySjf0uZAmxDN7503',
                            orElse: () => DeviceModel(
                              id: 'SXL90OgtnvVaySjf0uZAmxDN7503',
                              name: 'Incubator',
                              model: 'BINDER CB 170',
                              type: 'incubator',
                              serialNo: '20220000001994',
                              location: 'Lab B',
                              lastSeen: DateTime.now(),
                              firmwareVersion: '337.03.02',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildRealDeviceCard(
                          deviceProvider.devices.firstWhere(
                            (d) => d.id == '9xlWS3FcbndS8B9SPrrka3dweD12',
                            orElse: () => DeviceModel(
                              id: '9xlWS3FcbndS8B9SPrrka3dweD12',
                              name: 'Freezer',
                              model: 'BINDER UF V 500',
                              type: 'freezer',
                              serialNo: '20220000007549',
                              location: 'Lab A',
                              lastSeen: DateTime.now(),
                              firmwareVersion: '380.02.04',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRealDeviceCard(DeviceModel device) {
    final liveData = device.liveData;
    final status = device.isOnline ? 'online' : 'offline';
    final statusColor = device.statusColor;
    final icon = device.type == 'incubator' ? Icons.science : Icons.ac_unit;
    
    String temperature = 'N/A';
    String additionalInfo = '';
    
    if (liveData != null) {
      if (device.type == 'incubator') {
        temperature = '${liveData.temperatureC.toStringAsFixed(1)}°C';
        additionalInfo = 'H: ${liveData.humidity?.toStringAsFixed(1) ?? 'N/A'}%';
      } else if (device.type == 'freezer') {
        temperature = '${liveData.temperatureC.toStringAsFixed(1)}°C';
        additionalInfo = liveData.serviceStatus ?? 'N/A';
      }
    }
    
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => DeviceDetailScreen(device: device),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: statusColor.withOpacity(0.3),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              spreadRadius: 1,
              blurRadius: 3,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 24, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    device.model ?? 'Unknown Device',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      device.statusText,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              temperature,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              additionalInfo,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  liveData?.doorStatus == 'open' ? Icons.open_in_new : Icons.lock,
                  size: 14,
                  color: liveData?.doorStatus == 'open' ? AppColors.warning : AppColors.success,
                ),
                const SizedBox(width: 4),
                Text(
                  'Door: ${liveData?.doorStatus ?? 'Unknown'}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceCard(String name, String model, String value, String status, Color statusColor, IconData icon) {
    return GestureDetector(
      onTap: () {
                      // Create sample device data for navigation
                      final deviceData = DeviceModel(
                        id: name == 'Incubator' ? 'SXL90OgtnvVaySjf0uZAmxDN7503' : '9xlWS3FcbndS8B9SPrrka3dweD12',
                        name: name,
                        model: model,
                        type: name == 'Incubator' ? 'incubator' : 'freezer',
                        serialNo: name == 'Incubator' ? '20220000001994' : '20220000007549',
                        location: name == 'Incubator' ? 'Lab B' : 'Lab A',
                        lastSeen: DateTime.now(),
                        firmwareVersion: 'Unknown',
                      );
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DeviceDetailScreen(
                            device: deviceData,
                          ),
                        ),
                      );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              model,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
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
    );
  }

  void _showSignOutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await Provider.of<AuthProvider>(context, listen: false).signOut();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  Widget _buildTemperatureChart() {
    // Filter data for selected device
    final deviceId = _getDeviceIdFromName(_selectedDevice);
    print('🎯 Building chart for device: $_selectedDevice (ID: $deviceId)');
    print('📊 Total timeseries data: ${_timeseriesData.length} entries');
    
    final deviceData = _timeseriesData
        .where((data) => data['deviceId'] == deviceId)
        .toList();
    
    print('📈 Filtered data for $deviceId: ${deviceData.length} entries');

    if (deviceData.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.show_chart,
              size: 48,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 8),
            Text(
              'No data available',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Data will appear when device sends telemetry',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Debug: Found ${_timeseriesData.length} total entries',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 10,
              ),
            ),
          ],
        ),
      );
    }

    // Sort by timestamp
    deviceData.sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));

    // Prepare chart data
    final metricKey = _getMetricKey();
    final metricUnit = _getMetricUnit();
    
    List<FlSpot> spots = [];
    for (int i = 0; i < deviceData.length; i++) {
      final data = deviceData[i];
      final timestamp = data['timestamp'] ?? 0;
      final value = data[metricKey]?.toDouble() ?? 0.0;
      
      // Convert timestamp to minutes from now for x-axis
      final now = DateTime.now().millisecondsSinceEpoch;
      final minutesAgo = (now - timestamp) / (1000 * 60);
      
      spots.add(FlSpot(minutesAgo.toDouble(), value));
    }

    // Calculate min/max for y-axis
    final values = deviceData
        .map((data) => data[metricKey]?.toDouble() ?? 0.0)
        .where((value) => value != 0.0)
        .toList();
    
    if (values.isEmpty) {
      return Center(
        child: Text(
          'No ${_selectedMetric.toLowerCase()} data available',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 16,
          ),
        ),
      );
    }

    final minValue = values.reduce((a, b) => a < b ? a : b) - (values.first * 0.1);
    final maxValue = values.reduce((a, b) => a > b ? a : b) + (values.first * 0.1);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: LineChart(
        LineChartData(
          gridData: FlGridData(
            show: true,
            drawVerticalLine: true,
            horizontalInterval: 5,
            verticalInterval: 10,
            getDrawingHorizontalLine: (value) {
              return FlLine(
                color: AppColors.border.withOpacity(0.3),
                strokeWidth: 1,
              );
            },
            getDrawingVerticalLine: (value) {
              return FlLine(
                color: AppColors.border.withOpacity(0.3),
                strokeWidth: 1,
              );
            },
          ),
          titlesData: FlTitlesData(
            show: true,
            rightTitles: AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            topTitles: AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                interval: 30,
                getTitlesWidget: (double value, TitleMeta meta) {
                  if (value == 0) return const Text('Now');
                  if (value == 60) return const Text('1h ago');
                  if (value == 120) return const Text('2h ago');
                  return const Text('');
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 10,
                reservedSize: 40,
                getTitlesWidget: (double value, TitleMeta meta) {
                  return Text(
                    '${value.toStringAsFixed(1)}$metricUnit',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  );
                },
              ),
            ),
          ),
          borderData: FlBorderData(
            show: true,
            border: Border.all(color: AppColors.border.withOpacity(0.3)),
          ),
          minX: 0,
          maxX: 120, // 2 hours
          minY: minValue,
          maxY: maxValue,
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withOpacity(0.8),
                  AppColors.primary.withOpacity(0.3),
                ],
              ),
              barWidth: 3,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, percent, barData, index) {
                  return FlDotCirclePainter(
                    radius: 4,
                    color: AppColors.primary,
                    strokeWidth: 2,
                    strokeColor: Colors.white,
                  );
                },
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withOpacity(0.3),
                    AppColors.primary.withOpacity(0.1),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getDeviceIdFromName(String deviceName) {
    switch (deviceName) {
      case 'Incubator':
        return 'SXL90OgtnvVaySjf0uZAmxDN7503';
      case 'Freezer':
        return '9xlWS3FcbndS8B9SPrrka3dweD12';
      default:
        return '';
    }
  }

  List<String> _getAvailableMetrics() {
    switch (_selectedDevice) {
      case 'Incubator':
        return [
          'Temperature (°C)',
          'Temperature (°F)',
          'Humidity (%)',
          'CO₂ (%)',
          'O₂ (%)',
          'Battery (%)',
        ];
      case 'Freezer':
        return [
          'Temperature (°C)',
          'Temperature (°F)',
          'Pressure (bar)',
          'Battery (%)',
          'Refrigerant Level',
        ];
      default:
        return ['Temperature (°C)'];
    }
  }

  String _getMetricKey() {
    switch (_selectedMetric) {
      case 'Temperature (°C)':
        return 'temperatureC';
      case 'Temperature (°F)':
        return 'temperatureF';
      case 'Humidity (%)':
        return 'humidity';
      case 'CO₂ (%)':
        return 'co2';
      case 'O₂ (%)':
        return 'o2';
      case 'Battery (%)':
        return 'batteryLevel';
      case 'Pressure (bar)':
        return 'pressure';
      case 'Refrigerant Level':
        return 'refrigerantLevel';
      default:
        return 'temperatureC';
    }
  }

  String _getMetricUnit() {
    switch (_selectedMetric) {
      case 'Temperature (°C)':
        return '°C';
      case 'Temperature (°F)':
        return '°F';
      case 'Humidity (%)':
        return '%';
      case 'CO₂ (%)':
        return '%';
      case 'O₂ (%)':
        return '%';
      case 'Battery (%)':
        return '%';
      case 'Pressure (bar)':
        return ' bar';
      case 'Refrigerant Level':
        return '';
      default:
        return '°C';
    }
  }
}
