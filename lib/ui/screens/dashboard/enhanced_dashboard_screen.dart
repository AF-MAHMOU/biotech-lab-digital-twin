import 'dart:async';
import 'dart:math';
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
  
  // Auto-refresh timer for live data
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadTimeseriesData();
    _startAutoRefresh();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _startAutoRefresh() {
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (mounted) {
        _loadTimeseriesData();
      }
    });
  }

  Future<void> _loadTimeseriesData() async {
    setState(() => _isLoadingTimeseries = true);

    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final deviceId = _getDeviceIdFromName(_selectedDevice);
      
      // Smart live tracking: Start from now and go back to find available data
      final now = DateTime.now();
      final oneHourAgo = now.subtract(const Duration(hours: 1));
      final twoHoursAgo = now.subtract(const Duration(hours: 2));
      
      print('🔍 Smart live tracking: Searching for available data...');
      print('📅 Time range: ${oneHourAgo.toIso8601String()} to ${now.toIso8601String()}');
      
      // First try to get the last hour of data
      var data = await deviceProvider.getTimeseriesData(deviceId, oneHourAgo, now);
      print('📊 Attempted to load last hour: ${data.length} entries');
      
      // If no recent data, try getting data from last 2 hours
      if (data.isEmpty) {
        data = await deviceProvider.getTimeseriesData(deviceId, twoHoursAgo, now);
        print('📊 No recent data, trying last 2 hours: ${data.length} entries');
      }
      
      // If still no data, try getting any available data from today
      if (data.isEmpty) {
        final todayStart = DateTime(now.year, now.month, now.day);
        data = await deviceProvider.getTimeseriesData(deviceId, todayStart, now);
        print('📊 No recent data, trying today: ${data.length} entries');
      }
      
      // If still no data, try getting all available data within last 24 hours
      if (data.isEmpty) {
        final yesterday = now.subtract(const Duration(hours: 24));
        data = await deviceProvider.getTimeseriesData(deviceId, yesterday, now);
        print('📊 No today data, trying last 24h: ${data.length} entries');
      }
      
      if (data.isNotEmpty) {
        // Sort by timestamp and filter to show sensible window
        data.sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));
        
        print('📊 Raw data sample: ${data.length} entries');
        if (data.isNotEmpty) {
          print('📊 First entry timestamp: ${data.first['timestamp']} (${DateTime.fromMillisecondsSinceEpoch(data.first['timestamp'] ?? 0).toIso8601String()})');
          print('📊 Last entry timestamp: ${data.last['timestamp']} (${DateTime.fromMillisecondsSinceEpoch(data.last['timestamp'] ?? 0).toIso8601String()})');
        }
        
        // Determine smart tracking window based on data
        final latestTime = data.last['timestamp'] ?? now.millisecondsSinceEpoch;
        final earliestTime = data.first['timestamp'] ?? oneHourAgo.millisecondsSinceEpoch;
        
        final latestDate = DateTime.fromMillisecondsSinceEpoch(latestTime);
        final earliestDate = DateTime.fromMillisecondsSinceEpoch(earliestTime);
        final dataSpanHours = latestDate.difference(earliestDate).inHours;
        
        print('⏰ Data spans ${dataSpanHours}h from ${earliestDate.toIso8601String()} to ${latestDate.toIso8601String()}');
        
        if (dataSpanHours < 1) {
          print('🎯 Using flex tracking: Recent data within ${(latestDate.difference(earliestDate).inMinutes)} minutes');
        } else {
          print('🎯 Using 1-hour window: ${data.length} points over ${dataSpanHours}h');
        }
      } else {
        print('❌ No timeseries data found for $deviceId (${_selectedDevice})');
        print('🔍 Tried ranges: last hour, last 2 hours, today, last 24 hours');
        
        // Create a fallback: Try to generate a minimal chart from current live data
        print('🆘 Attempting fallback: Create minimal chart from current live data...');
        data = await _createFallbackLiveChart(deviceId);
      }
      
      print('📊 Final dataset: ${data.length} entries for live tracking');
      setState(() => _timeseriesData = data);
      
    } catch (e) {
      print('❌ Error loading timeseries data: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingTimeseries = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: RefreshIndicator(
        onRefresh: () async => await Future.delayed(const Duration(milliseconds: 500)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSystemAlertsSection(),
              const SizedBox(height: 24),
              _buildLabPerformanceSection(),
              const SizedBox(height: 24),
              _buildQuickDeviceAccess(),
            ],
          ),
        ),
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      title: const Text(AppText.dashboard),
      leading: _buildUserMenu(),
      actions: [_buildOwnerManagementButton()],
    );
  }

  Widget _buildUserMenu() {
    return Consumer<AuthProvider>(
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
            child: const Icon(Icons.person, color: Colors.white),
          ),
          onSelected: (value) => value == 'signout' ? _showSignOutDialog(context) : null,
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
                      Text(user.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(user.roleDisplayName, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'signout',
              child: Row(children: [Icon(Icons.logout), SizedBox(width: 8), Text('Sign Out')]),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOwnerManagementButton() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final user = authProvider.user;
        if (user?.role != AppConstants.roleOwner) return const SizedBox.shrink();
        
        return IconButton(
          icon: const Icon(Icons.admin_panel_settings),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const OwnerManagementScreen())),
          tooltip: 'Owner Management',
        );
      },
    );
  }

  Widget _buildSystemAlertsSection() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        return _DashboardCard(
          icon: Icons.warning,
          title: 'System Alerts',
          trailing: Row(
            children: [
              _buildAlertCountBadge(deviceProvider.alerts.length),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(Icons.refresh, color: AppColors.primary),
                onPressed: () => deviceProvider.refreshAlerts(),
                tooltip: 'Refresh Alerts',
              ),
            ],
          ),
          child: Column(
            children: [
              if (deviceProvider.isLoading) const Center(child: CircularProgressIndicator()),
              if (!deviceProvider.isLoading && deviceProvider.alerts.isEmpty)
                const Text('No active alerts.', style: TextStyle(color: AppColors.textSecondary)),
              if (!deviceProvider.isLoading && deviceProvider.alerts.isNotEmpty) ...[
                ...deviceProvider.alerts.take(3).map((alert) {
                  deviceProvider.markAlertAsViewed(alert.id);
                  return _AlertItem(alert: alert);
                }).toList(),
                if (deviceProvider.alerts.length > 3) _buildViewAllAlertsButton(deviceProvider),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildAlertCountBadge(int alertCount) {
    final hasAlerts = alertCount > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: hasAlerts ? AppColors.error.withOpacity(0.2) : AppColors.success.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$alertCount',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: hasAlerts ? AppColors.error : AppColors.success,
        ),
      ),
    );
  }

  Widget _buildViewAllAlertsButton(DeviceProvider deviceProvider) {
    return Align(
      alignment: Alignment.bottomRight,
      child: TextButton(
        onPressed: () {
          final alertIds = deviceProvider.alerts.map((alert) => alert.id).toList();
          deviceProvider.markAlertsAsViewed(alertIds);
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => LogsScreen(arguments: {'filter': 'alerts'})),
          );
        },
        child: Text('View All ${deviceProvider.alerts.length} Alerts'),
      ),
    );
  }

  Widget _buildLabPerformanceSection() {
    return _DashboardCard(
      icon: Icons.live_tv,
      title: 'Live Performance Tracking',
      trailing: IconButton(
        icon: Icon(Icons.refresh, color: AppColors.primary),
        onPressed: _loadTimeseriesData,
        tooltip: 'Refresh Live Data',
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          _buildDeviceMetricSelection(),
          const SizedBox(height: 16),
          Container(
            height: 200,
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: _isLoadingTimeseries ? _buildLoadingIndicator() : _buildTemperatureChart(),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceMetricSelection() {
    return Column(
      children: [
        DropdownButtonFormField<String>(
          value: _selectedDevice,
          decoration: const InputDecoration(labelText: 'Device', border: OutlineInputBorder()),
          items: ['Incubator', 'Freezer'].map((device) => DropdownMenuItem(value: device, child: Text(device))).toList(),
          onChanged: (value) => _handleDeviceChange(value!),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: _selectedMetric,
          decoration: const InputDecoration(labelText: 'Metric', border: OutlineInputBorder()),
          items: _getAvailableMetrics().map((metric) => 
            DropdownMenuItem(value: metric, child: Text(metric, overflow: TextOverflow.ellipsis))
          ).toList(),
          onChanged: (value) => setState(() => _selectedMetric = value!),
        ),
      ],
    );
  }

  void _handleDeviceChange(String device) {
    setState(() {
      _selectedDevice = device;
      final availableMetrics = _getAvailableMetrics();
      _selectedMetric = availableMetrics.isNotEmpty ? availableMetrics.first : 'Temperature (°C)';
    });
    _loadTimeseriesData();
  }

  Widget _buildQuickDeviceAccess() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        return _DashboardCard(
          icon: Icons.devices,
          title: 'Quick Device Access',
          trailing: _buildOnlineDevicesBadge(deviceProvider),
          child: Column(
            children: [
              if (deviceProvider.isLoading) const Center(child: CircularProgressIndicator()),
              if (!deviceProvider.isLoading && deviceProvider.devices.isEmpty)
                const Center(child: Text('No devices found')),
              if (!deviceProvider.isLoading && deviceProvider.devices.isNotEmpty)
                Row(children: [
                  Expanded(child: _DeviceCard(device: _getDeviceByType(deviceProvider.devices, 'incubator'))),
                  const SizedBox(width: 16),
                  Expanded(child: _DeviceCard(device: _getDeviceByType(deviceProvider.devices, 'freezer'))),
                ]),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOnlineDevicesBadge(DeviceProvider deviceProvider) {
    final onlineCount = deviceProvider.devices.where((d) => d.isOnline).length;
    final totalCount = deviceProvider.devices.length;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.success.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$onlineCount/$totalCount Online',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.success),
      ),
    );
  }

  DeviceModel _getDeviceByType(List<DeviceModel> devices, String type) {
    return devices.firstWhere(
      (d) => d.type == type,
      orElse: () => DeviceModel(
        id: 'placeholder',
        name: type.capitalize(),
        model: type == 'incubator' ? 'BINDER CB 170' : 'BINDER UF V 500',
        type: type,
        serialNo: type == 'incubator' ? '20220000001994' : '20220000007549',
        location: type == 'incubator' ? 'Lab B' : 'Lab A',
        lastSeen: DateTime.now(),
        firmwareVersion: type == 'incubator' ? '337.03.02' : '380.02.04',
      ),
    );
  }

  Widget _buildLoadingIndicator() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary)),
          const SizedBox(height: 8),
          Text('Loading live data...', style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 4),
          Text('Fetching last hour performance', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildTemperatureChart() {
    final deviceId = _getDeviceIdFromName(_selectedDevice);
    final deviceData = _timeseriesData.where((data) => data['deviceId'] == deviceId).toList();

    if (deviceData.isEmpty) {
      return _buildEmptyChartState();
    }

    deviceData.sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));
    
    final metricConfig = _getMetricConfig();
    final spots = _prepareLiveChartSpots(deviceData, metricConfig.key);
    
    if (spots.isEmpty) {
      return Center(child: Text('No ${_selectedMetric.toLowerCase()} data available', style: TextStyle(color: AppColors.textSecondary)));
    }

    final yAxisRange = _calculateYAxisRange(deviceData, metricConfig.key);
    
    // Calculate smart X-axis range based on actual data span
    final dataSpan = _calculateDataSpan(deviceData);
    final maxX = dataSpan.maxX;
    
    print('📊 Chart X-axis: 0 to ${maxX.toStringAsFixed(1)} minutes (${dataSpan.description})');
    
    return Container(
      height: 220, // Slightly taller for better visibility
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Chart header with live indicator
          _buildChartHeader(deviceData.length, dataSpan.description),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: LineChart(
                  LineChartData(
                    gridData: _buildEnhancedGridData(maxX),
                    titlesData: _buildEnhancedTitlesData(metricConfig.unit, maxX),
                    borderData: FlBorderData(
                      show: true,
                      border: Border.all(
                        color: AppColors.border.withOpacity(0.3),
                        width: 1,
                      ),
                    ),
                    minX: 0,
                    maxX: maxX,
                    minY: yAxisRange.min,
                    maxY: yAxisRange.max,
                    lineBarsData: [_buildEnhancedLineBarData(spots, metricConfig.unit)],
                    // Add these for better touch interaction
                    lineTouchData: LineTouchData(
                      enabled: true,
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipColor: (touchedSpot) => AppColors.primary.withOpacity(0.9),
                        getTooltipItems: (touchedSpots) {
                          return touchedSpots.map((touchedSpot) {
                            final date = DateTime.now().subtract(
                              Duration(minutes: touchedSpot.x.toInt()),
                            );
                            return LineTooltipItem(
                              '${touchedSpot.y.toStringAsFixed(1)}${metricConfig.unit}\n'
                              '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
                              const TextStyle(color: Colors.white, fontSize: 12),
                            );
                          }).toList();
                        },
                      ),
                    ),
                    // Add range annotations for better readability
                    rangeAnnotations: RangeAnnotations(
                      horizontalRangeAnnotations: [
                        HorizontalRangeAnnotation(
                          y1: yAxisRange.min + (yAxisRange.max - yAxisRange.min) * 0.25,
                          y2: yAxisRange.min + (yAxisRange.max - yAxisRange.min) * 0.25,
                          color: AppColors.border.withOpacity(0.2),
                        ),
                        HorizontalRangeAnnotation(
                          y1: yAxisRange.min + (yAxisRange.max - yAxisRange.min) * 0.75,
                          y2: yAxisRange.min + (yAxisRange.max - yAxisRange.min) * 0.75,
                          color: AppColors.border.withOpacity(0.2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartHeader(int dataPoints, String description) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.success.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.success.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'LIVE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.success,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$dataPoints data points • $description',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyChartState() {
    return Container(
      height: 220,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.auto_graph_rounded, size: 48, color: AppColors.textSecondary.withOpacity(0.5)),
          const SizedBox(height: 12),
          Text(
            'Awaiting Live Data',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Live performance data will appear here\nwhen the device starts sending telemetry',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary.withOpacity(0.8),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loadTimeseriesData,
            icon: Icon(Icons.refresh, size: 16),
            label: Text('Check for Data'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary.withOpacity(0.1),
              foregroundColor: AppColors.primary,
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  // Helper methods for chart data preparation
  
  // Smart live chart methods - adapts to available data span
  List<FlSpot> _prepareLiveChartSpots(List<Map<String, dynamic>> deviceData, String metricKey) {
    if (deviceData.isEmpty) return [];
    
    final now = DateTime.now().millisecondsSinceEpoch;
    
    // Sort data to get time span
    final sortedData = deviceData.toList()
      ..sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));
    
    final earliestTime = sortedData.first['timestamp'] ?? now;
    final latestTime = sortedData.last['timestamp'] ?? now;
    final dataSpanMinutes = (latestTime - earliestTime) / (1000 * 60);
    
    print('🎯 Chart span: ${dataSpanMinutes.toStringAsFixed(1)} minutes');
    
    return sortedData.map((data) {
      final timestamp = data['timestamp'] ?? 0;
      final value = _extractValue(data, metricKey);
      
      if (value == 0.0) return null;
      
      // Calculate position relative to latest time (most recent = 0)
      final minutesFromLatest = (latestTime - timestamp) / (1000 * 60);
      
      // Smart scaling: if data span is < 60 minutes, scale accordingly
      double xPosition = minutesFromLatest.toDouble();
      double maxX = 60.0; // Default 1 hour window
      
      // For short data spans (e.g., 5-10 minutes), adjust the scale
      if (dataSpanMinutes < 60) {
        maxX = (dataSpanMinutes * 1.2).clamp(10.0, 60.0); // At least 10, max 60
        print('📏 Adjusted chart scale: ${maxX.toStringAsFixed(1)} minutes window for ${dataSpanMinutes.toStringAsFixed(1)} minutes of data');
      }
      
      return FlSpot(xPosition, value);
    }).where((spot) => spot != null).cast<FlSpot>().toList();
  }
  
  // Legacy method for general chart data
  List<FlSpot> _prepareChartSpots(List<Map<String, dynamic>> deviceData, String metricKey) {
    final now = DateTime.now().millisecondsSinceEpoch;
    const maxMinutesToShow = 60.0; // 1 hour boundary
    
    return deviceData.map((data) {
      final timestamp = data['timestamp'] ?? 0;
      final value = _extractValue(data, metricKey);
      final minutesAgo = (now - timestamp) / (1000 * 60);
      
      // Enforce 1-hour boundary - don't show data older than 60 minutes
      if (minutesAgo > maxMinutesToShow) {
        return null; // Filter out old data
      }
      
      return FlSpot(minutesAgo.toDouble(), value);
    }).where((spot) => spot != null && spot!.y != 0.0).cast<FlSpot>().toList();
  }

  // Calculate smart data span for flexible chart sizing
  ({double maxX, String description}) _calculateDataSpan(List<Map<String, dynamic>> deviceData) {
    if (deviceData.isEmpty) return (maxX: 60.0, description: '1 hour default');
    
    final now = DateTime.now().millisecondsSinceEpoch;
    
    // Filter data to only include data within last hour
    final recentData = deviceData.where((data) {
      final timestamp = data['timestamp'] ?? now;
      final minutesAgo = (now - timestamp) / (1000 * 60);
      return minutesAgo <= 60.0; // Only consider data within 1 hour
    }).toList();
    
    if (recentData.isEmpty) return (maxX: 60.0, description: '1 hour default');
    
    final earliestTime = recentData.first['timestamp'] ?? now;
    final latestTime = recentData.last['timestamp'] ?? now;
    final dataSpanMinutes = (now - earliestTime) / (1000 * 60); // Time from earliest to now
    
    // Cap at 60 minutes maximum
    final cappedSpan = dataSpanMinutes.clamp(0.0, 60.0);
    
    if (cappedSpan < 5) {
      return (maxX: 10.0, description: '${cappedSpan.toStringAsFixed(1)}min span');
    } else if (cappedSpan < 30) {
      return (maxX: 30.0, description: '${cappedSpan.toStringAsFixed(1)}min span');
    } else if (cappedSpan < 60) {
      return (maxX: 60.0, description: '${cappedSpan.toStringAsFixed(1)}min span');
    } else {
      return (maxX: 60.0, description: '1+ hour span (showing last hour)');
    }
  }

  ({double min, double max}) _calculateYAxisRange(List<Map<String, dynamic>> deviceData, String metricKey) {
    return _calculateSmartYAxisRange(deviceData, metricKey);
  }

  ({double min, double max}) _calculateSmartYAxisRange(List<Map<String, dynamic>> deviceData, String metricKey) {
    final values = deviceData.map((data) => _extractValue(data, metricKey)).where((value) => value != 0.0).toList();
    
    if (values.isEmpty) {
      // Return sensible defaults based on metric type
      return switch (metricKey) {
        'temperatureC' => (min: 15, max: 40), // Typical temperature range
        'humidity' => (min: 0, max: 100),     // Humidity percentage
        'co2Percent' || 'o2Percent' => (min: 0, max: 25), // Gas percentages
        'vibRms' => (min: 0, max: 10),        // Vibration
        _ => (min: 0, max: 100),
      };
    }
    
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    
    // Add padding but keep it reasonable
    final range = maxValue - minValue;
    final padding = range > 0 ? range * 0.15 : 2.0; // 15% padding or fixed 2.0
    
    // Ensure we don't go below 0 for most metrics
    final calculatedMin = (minValue - padding).clamp(0.0, double.infinity);
    final calculatedMax = maxValue + padding;
    
    // For very small ranges, use a minimum range
    if (calculatedMax - calculatedMin < 5) {
      final center = (calculatedMin + calculatedMax) / 2;
      return (min: center - 2.5, max: center + 2.5);
    }
    
    return (min: calculatedMin, max: calculatedMax);
  }

  FlGridData _buildLiveGridData([double maxX = 60.0]) {
    return _buildEnhancedGridData(maxX);
  }

  FlGridData _buildEnhancedGridData(double maxX) {
    return FlGridData(
      show: true,
      drawVerticalLine: true,
      drawHorizontalLine: true,
      horizontalInterval: _calculateHorizontalInterval(maxX),
      verticalInterval: _calculateVerticalInterval(maxX),
      getDrawingHorizontalLine: (value) {
        return FlLine(
          color: AppColors.border.withOpacity(0.15),
          strokeWidth: 0.8,
          dashArray: [3, 3], // Dashed lines for less visual noise
        );
      },
      getDrawingVerticalLine: (value) {
        return FlLine(
          color: AppColors.border.withOpacity(0.1),
          strokeWidth: 0.5,
          dashArray: [2, 2],
        );
      },
    );
  }

  double _calculateHorizontalInterval(double maxX) {
    // Adjust intervals based on data range for better readability
    final yRange = 50; // Adjust based on your typical data range
    if (yRange <= 10) return 2;
    if (yRange <= 25) return 5;
    if (yRange <= 50) return 10;
    return 20;
  }

  double _calculateVerticalInterval(double maxX) {
    if (maxX <= 15) return 2.0;
    if (maxX <= 30) return 5.0;
    if (maxX <= 60) return 10.0;
    return 15.0;
  }

  FlGridData _buildGridData() {
    return FlGridData(
      show: true,
      drawVerticalLine: true,
      horizontalInterval: 5,
      verticalInterval: 10,
      getDrawingHorizontalLine: (value) => FlLine(color: AppColors.border.withOpacity(0.3), strokeWidth: 1),
      getDrawingVerticalLine: (value) => FlLine(color: AppColors.border.withOpacity(0.3), strokeWidth: 1),
    );
  }

  FlTitlesData _buildLiveTitlesData(String unit, [double maxX = 60.0]) {
    return _buildEnhancedTitlesData(unit, maxX);
  }

  FlTitlesData _buildEnhancedTitlesData(String unit, double maxX) {
    return FlTitlesData(
      show: true,
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      bottomTitles: AxisTitles(
        axisNameWidget: Text(
          'Time Ago',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 25,
          interval: _calculateVerticalInterval(maxX),
          getTitlesWidget: (value, meta) {
            final text = switch (value.toInt()) {
              0 => 'Now',
              5 => '5m',
              10 => '10m',
              15 => '15m',
              20 => '20m',
              30 => '30m',
              40 => '40m',
              50 => '50m',
              60 => '1h',
              _ => '',
            };
            return Text(
              text,
              style: TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
                fontWeight: value == 0 ? FontWeight.bold : FontWeight.normal,
              ),
            );
          },
        ),
      ),
      leftTitles: AxisTitles(
        axisNameWidget: Text(
          unit,
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 40,
          interval: _calculateHorizontalInterval(maxX),
          getTitlesWidget: (value, meta) {
            return Text(
              value.toInt().toString(),
              style: TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            );
          },
        ),
      ),
    );
  }

  FlTitlesData _buildTitlesData(String unit) {
    return FlTitlesData(
      show: true,
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 30,
          interval: 30,
          getTitlesWidget: (value, meta) {
            return switch (value.toInt()) {
              0 => const Text('Now'),
              60 => const Text('1h ago'),
              120 => const Text('2h ago'),
              _ => const Text(''),
            };
          },
        ),
      ),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: 10,
          reservedSize: 40,
          getTitlesWidget: (value, meta) => Text('${value.toStringAsFixed(1)}$unit', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ),
      ),
    );
  }

  LineChartBarData _buildLiveLineBarData(List<FlSpot> spots) {
    return _buildEnhancedLineBarData(spots, '°C');
  }

  LineChartBarData _buildEnhancedLineBarData(List<FlSpot> spots, String unit) {
    final isStable = _isDataStable(spots);
    final lineColor = isStable ? AppColors.success : AppColors.warning;
    
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      curveSmoothness: 0.3, // Smoother curves
      color: lineColor,
      gradient: LinearGradient(
        colors: [
          lineColor.withOpacity(0.8),
          lineColor.withOpacity(0.3),
        ],
        stops: const [0.0, 1.0],
      ),
      barWidth: 4, // Slightly thicker line
      isStrokeCapRound: true,
      dotData: FlDotData(
        show: false, // Hide dots for cleaner look on live data
        checkToShowDot: (spot, barData) {
          // Only show dots for first, last, and significant points
          final index = barData.spots.indexOf(spot);
          return index == 0 || 
                 index == barData.spots.length - 1 || 
                 index % 5 == 0; // Every 5th point
        },
        getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
          radius: 3,
          color: lineColor,
          strokeWidth: 2,
          strokeColor: Colors.white,
        ),
      ),
      shadow: Shadow(
        color: lineColor.withOpacity(0.2),
        blurRadius: 8,
        offset: const Offset(0, 2),
      ),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          colors: [
            lineColor.withOpacity(0.3),
            lineColor.withOpacity(0.1),
          ],
          stops: const [0.0, 1.0],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        cutOffY: 0, // Prevent area from going below 0
        applyCutOffY: true,
      ),
      // Add this for better visual feedback
      aboveBarData: BarAreaData(
        show: false, // Disabled to prevent gradient issues
      ),
    );
  }

  bool _isDataStable(List<FlSpot> spots) {
    if (spots.length < 2) return true;
    
    // Calculate variance to determine stability
    final values = spots.map((spot) => spot.y).toList();
    final mean = values.reduce((a, b) => a + b) / values.length;
    final variance = values.map((v) => pow(v - mean, 2)).reduce((a, b) => a + b) / values.length;
    
    return variance < 5.0; // Adjust threshold based on your data
  }

  LineChartBarData _buildLineBarData(List<FlSpot> spots) {
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      color: AppColors.primary,
      gradient: LinearGradient(
        colors: [AppColors.primary.withOpacity(0.8), AppColors.primary.withOpacity(0.3)],
        stops: const [0.0, 1.0],
      ),
      barWidth: 3,
      isStrokeCapRound: true,
      dotData: FlDotData(
        show: true,
        getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
          radius: 4, color: AppColors.primary, strokeWidth: 2, strokeColor: Colors.white,
        ),
      ),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          colors: [AppColors.primary.withOpacity(0.3), AppColors.primary.withOpacity(0.1)],
          stops: const [0.0, 1.0],
          begin: Alignment.topCenter, 
          end: Alignment.bottomCenter,
        ),
      ),
    );
  }


  DashboardMetricConfig _getMetricConfig() {
    const configs = {
      'Temperature (°C)': DashboardMetricConfig(key: 'temperatureC', unit: '°C'),
      'Temperature (°F)': DashboardMetricConfig(key: 'temperatureF', unit: '°F'),
      'Humidity (%)': DashboardMetricConfig(key: 'humidity', unit: '%'),
      'CO₂ (%)': DashboardMetricConfig(key: 'co2Percent', unit: '%'),
      'O₂ (%)': DashboardMetricConfig(key: 'o2Percent', unit: '%'),
      'Vibration (RMS)': DashboardMetricConfig(key: 'vibRms', unit: 'g'),
    };
    
    return configs[_selectedMetric] ?? const DashboardMetricConfig(key: 'temperatureC', unit: '°C');
  }

  List<String> _getAvailableMetrics() {
    return switch (_selectedDevice) {
      'Incubator' => ['Temperature (°C)', 'Temperature (°F)', 'Humidity (%)', 'CO₂ (%)', 'O₂ (%)'],
      'Freezer' => ['Temperature (°C)', 'Temperature (°F)', 'Vibration (RMS)'],
      _ => ['Temperature (°C)'],
    };
  }

  double _extractValue(Map<String, dynamic> data, String metricKey) {
    return switch (metricKey) {
      'temperatureC' => _extractTemperatureC(data),
      'temperatureF' => (_extractTemperatureC(data) * 9/5) + 32,
      _ => (data[metricKey] as num?)?.toDouble() ?? 0.0,
    };
  }

  double _extractTemperatureC(Map<String, dynamic> data) {
    final temperatureC = data['temperatureC'];
    if (temperatureC is Map) {
      // Handle Map<Object?, Object?> casting properly
      final tempData = Map<String, dynamic>.from(temperatureC as Map<Object?, Object?>);
      return (tempData['air'] as num?)?.toDouble() ?? 0.0;
    }
    return (temperatureC as num?)?.toDouble() ?? 0.0;
  }

  // Fallback method to create minimal chart from live data when no timeseries available
  Future<List<Map<String, dynamic>>> _createFallbackLiveChart(String deviceId) async {
    try {
      // Use the device provider to get live data
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final devices = deviceProvider.devices;
      
      // Find the device by serial number
      final device = devices.where((d) => d.serialNo == deviceId).first;
      final liveData = device.liveData;
      
      if (liveData != null) {
        // Create a minimal dataset with current live data
        print('🎯 Creating fallback chart from live data for ${device.model}');
        
        // Generate a few chart points to create a minimal visualization
        final now = DateTime.now().millisecondsSinceEpoch;
        final samplePoints = <Map<String, dynamic>>[];
        
        // Create 3-5 sample points descending from current time (simulating recent activity)
        for (int i = 0; i < 4; i++) {
          final timestamp = now - (i * 60000); // 1 minute intervals
          final value = liveData.temperatureC;
          
          if (device.type == 'freezer' && value is Map) {
            // Handle freezer nested temperature
            final tempData = Map<String, dynamic>.from(value as Map<Object?, Object?>);
            samplePoints.add({
              'timestamp': timestamp,
              'temperatureC': tempData['air'] ?? tempData.values.first ?? 0.0,
              'deviceId': deviceId,
            });
          } else {
            // Handle incubator flat temperature
            samplePoints.add({
              'timestamp': timestamp,
              'temperatureC': value?.toDouble() ?? 37.0,
              'deviceId': deviceId,
            });
          }
        }
        
        print('🆘 Fallback chart: Created ${samplePoints.length} sample points');
        return samplePoints;
      }
    } catch (e) {
      print('❌ Fallback chart creation failed: $e');
    }
    
    return [];
  }

  String _getDeviceIdFromName(String deviceName) {
    return switch (deviceName) {
      'Incubator' => '20220000001994', // Serial number from timeseries structure
      'Freezer' => '20220000007549',   // Serial number from timeseries structure
      _ => '',
    };
  }

  void _showSignOutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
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
}

// Reusable Widget Classes
class _DashboardCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? trailing;
  final Widget child;

  const _DashboardCard({
    required this.icon,
    required this.title,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                if (trailing != null) ...[const Spacer(), trailing!],
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _AlertItem extends StatelessWidget {
  final AlertModel alert;

  const _AlertItem({required this.alert});

  @override
  Widget build(BuildContext context) {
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
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(alert.message, style: const TextStyle(fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('Device: ${_getDeviceName(alert.deviceId)}', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    const SizedBox(width: 8),
                    Text(_formatTimeAgo(alert.timestamp), style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ],
            ),
          ),
          Text(alert.severity.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Color _getAlertColor(String severity) {
    return switch (severity.toLowerCase()) {
      'critical' => AppColors.alertCritical,
      'warning' => AppColors.alertWarning,
      'info' => AppColors.alertInfo,
      _ => AppColors.textSecondary,
    };
  }

  String _getDeviceName(String deviceId) {
    return switch (deviceId) {
      '20220000001994' => 'Incubator',
      '20220000007549' => 'Freezer',
      'SXL90OgtnvVaySjf0uZAmxDN7503' => 'Incubator', // Fallback for old IDs
      '9xlWS3FcbndS8B9SPrrka3dweD12' => 'Freezer',   // Fallback for old IDs
      _ => 'Unknown Device',
    };
  }

  String _formatTimeAgo(DateTime timestamp) {
    final duration = DateTime.now().difference(timestamp);
    return switch (duration) {
      Duration(inMinutes: < 1) => 'Just now',
      Duration(inMinutes: < 60) => '${duration.inMinutes} min ago',
      Duration(inHours: < 24) => '${duration.inHours} hours ago',
      _ => '${duration.inDays} days ago',
    };
  }
}

class _DeviceCard extends StatelessWidget {
  final DeviceModel device;

  const _DeviceCard({required this.device});

  @override
  Widget build(BuildContext context) {
    final liveData = device.liveData;
    final statusColor = device.statusColor;
    final icon = device.type == 'incubator' ? Icons.science : Icons.ac_unit;
    
    final temperature = liveData != null ? '${liveData.temperatureC.toStringAsFixed(1)}°C' : 'N/A';
    final additionalInfo = _getAdditionalInfo(device, liveData);
    
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => DeviceDetailScreen(device: device))),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: statusColor.withOpacity(0.3), width: 2),
          boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), spreadRadius: 1, blurRadius: 3, offset: const Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 24, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(device.model ?? 'Unknown Device', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: statusColor.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
                    child: Text(device.statusText, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor), overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(temperature, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
            const SizedBox(height: 4),
            Text(additionalInfo, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(liveData?.doorStatus == 'open' ? Icons.open_in_new : Icons.lock, size: 14, color: liveData?.doorStatus == 'open' ? AppColors.warning : AppColors.success),
                const SizedBox(width: 4),
                Text('Door: ${liveData?.doorStatus ?? 'Unknown'}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _getAdditionalInfo(DeviceModel device, dynamic liveData) {
    if (liveData == null) return '';
    
    return switch (device.type) {
      'incubator' => 'H: ${liveData.humidity?.toStringAsFixed(1) ?? 'N/A'}%',
      'freezer' => liveData.serviceStatus ?? 'N/A',
      _ => '',
    };
  }
}

// Extension for string capitalization
extension StringExtension on String {
  String capitalize() {
    return "${this[0].toUpperCase()}${substring(1).toLowerCase()}";
  }
}


// Metric configuration class for dashboard
class DashboardMetricConfig {
  final String key;
  final String unit;
  
  const DashboardMetricConfig({required this.key, required this.unit});
}