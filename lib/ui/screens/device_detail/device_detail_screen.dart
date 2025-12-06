import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:async';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_text.dart';
import '../../../data/models/device_model.dart';
import '../../../data/sources/rtdb_source.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';
import '../../../services/maintenance_service.dart';
import '../device_config/device_configuration_screen.dart';
import '../../widgets/device_image_widget.dart';
import '../maintenance/probable_failures_screen.dart';
import '../maintenance/abnormal_behavior_screen.dart';

class DeviceDetailScreen extends StatefulWidget {
  final DeviceModel device;

  const DeviceDetailScreen({super.key, required this.device});

  @override
  State<DeviceDetailScreen> createState() => _DeviceDetailScreenState();
}

class _DeviceDetailScreenState extends State<DeviceDetailScreen> {
  final RTDBSource _rtdbSource = RTDBSource();
  String _selectedMetric = 'Temperature (°C)';
  String _selectedTimeRange = 'Last 24h';
  List<Map<String, dynamic>> _timeseriesData = [];
  bool _isLoadingTimeseries = false;
  Map<String, dynamic>? _latestTimeseriesEntry; // Latest data from timeseries for live display
  bool _isLoadingLatestData = false;
  
  // Graph control states
  String _selectedChartHeight = 'Medium';
  bool _showCustomTimeDialog = false;
  int _customDays = 7;
  
  // Data availability tracking
  final Map<String, bool> _timeRangeAvailability = {};
  final List<String> _availableTimeRanges = ['Last 24h'];

  // Health metrics data
  List<Map<String, dynamic>> _probableFailures = [];
  List<Map<String, dynamic>> _abnormalBehaviors = [];
  bool _isLoadingHealthMetrics = false;
  StreamSubscription? _probableFailuresSubscription;
  StreamSubscription? _abnormalBehaviorsSubscription;

  @override
  void initState() {
    super.initState();
    _loadTimeseriesData();
    _loadLatestTimeseriesData(); // Load latest entry for live data display
    _loadHealthMetrics();
  }

  @override
  void dispose() {
    _probableFailuresSubscription?.cancel();
    _abnormalBehaviorsSubscription?.cancel();
    super.dispose();
  }

  void _loadHealthMetrics() {
    setState(() => _isLoadingHealthMetrics = true);

    // Load probable failures for this device
    _probableFailuresSubscription?.cancel();
    _probableFailuresSubscription = MaintenanceService.getProbableFailures(deviceId: widget.device.id).listen(
      (failures) {
        if (mounted) {
          setState(() {
            // Handle both list and single object formats
            if (failures.isNotEmpty) {
              // If it's a list of failures, use it directly
              _probableFailures = failures;
            } else {
              _probableFailures = [];
            }
            _isLoadingHealthMetrics = false;
          });
        }
      },
      onError: (error) {
        print('❌ Error loading probable failures: $error');
        if (mounted) {
          setState(() {
            _probableFailures = [];
            _isLoadingHealthMetrics = false;
          });
        }
      },
    );

    // Load abnormal behaviors for this device
    _abnormalBehaviorsSubscription?.cancel();
    _abnormalBehaviorsSubscription = MaintenanceService.getAbnormalEvents(deviceId: widget.device.id).listen(
      (events) {
        if (mounted) {
          setState(() {
            _abnormalBehaviors = events;
          });
        }
      },
      onError: (error) {
        print('❌ Error loading abnormal behaviors: $error');
        if (mounted) {
          setState(() {
            _abnormalBehaviors = [];
          });
        }
      },
    );
  }

  Future<void> _loadTimeseriesData() async {
    setState(() => _isLoadingTimeseries = true);

    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final endDate = DateTime.now().add(const Duration(hours: 1));
      final startDate = _getStartDateForTimeRange(_selectedTimeRange);
      
      final data = await deviceProvider.getTimeseriesData(
        widget.device.id!,
        startDate,
        endDate,
      );
      
      setState(() => _timeseriesData = data);
      _calculateTimeRangeAvailability();
      
    } catch (e) {
      print('❌ Error loading timeseries data: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingTimeseries = false);
      }
    }
  }

  /// Load the latest timeseries entry for live data display
  Future<void> _loadLatestTimeseriesData() async {
    setState(() => _isLoadingLatestData = true);

    try {
      final latestEntry = await _rtdbSource.getLatestTimeseriesEntry(widget.device.id!);
      
      if (mounted) {
        setState(() {
          _latestTimeseriesEntry = latestEntry;
          _isLoadingLatestData = false;
        });
      }
    } catch (e) {
      print('❌ Error loading latest timeseries data: $e');
      if (mounted) {
        setState(() {
          _latestTimeseriesEntry = null;
          _isLoadingLatestData = false;
        });
      }
    }
  }

  DateTime _getStartDateForTimeRange(String timeRange) {
    final now = DateTime.now();
    
    return switch (timeRange) {
      'Last 24h' => now.subtract(const Duration(hours: 24)),
      'Last 7 days' => now.subtract(const Duration(days: 7)),
      'Last 30 days' => now.subtract(const Duration(days: 30)),
      String() when timeRange.startsWith('Custom') => now.subtract(Duration(days: _customDays)),
      _ => now.subtract(const Duration(hours: 24)),
    };
  }

  List<String> _getAvailableMetrics() {
    final deviceName = widget.device.name?.toLowerCase() ?? '';
    final deviceType = widget.device.type?.toLowerCase() ?? '';
    
    if (deviceType == 'incubator' || deviceName.contains('incubator')) {
      return [
        'Temperature (°C)',
        'Temperature (°F)',
        'Humidity (%)',
        'CO₂ (%)',
        'O₂ (%)',
      ];
    } else if (deviceType == 'freezer' || deviceName.contains('freezer')) {
      return [
        'Temperature Air (°C)',
        'Temperature Mass (°C)', 
        'Temperature (°C)',
        'Temperature (°F)',
        'Vibration (RMS)',
      ];
    } else {
      return ['Temperature (°C)'];
    }
  }


  MetricConfig _getMetricConfig() {
    const defaultConfig = MetricConfig(key: 'temperatureC', unit: '°C', color: AppColors.warning);
    
    final configs = {
      'Temperature (°C)': const MetricConfig(key: 'temperatureC', unit: '°C', color: AppColors.warning),
      'Temperature Air (°C)': const MetricConfig(key: 'temperatureC_air', unit: '°C', color: AppColors.warning),
      'Temperature Mass (°C)': const MetricConfig(key: 'temperatureC_mass', unit: '°C', color: AppColors.warning),
      'Temperature (°F)': const MetricConfig(key: 'temperatureF', unit: '°F', color: AppColors.warning),
      'Humidity (%)': const MetricConfig(key: 'humidity', unit: '%', color: AppColors.info),
      'CO₂ (%)': const MetricConfig(key: 'co2Percent', unit: '%', color: AppColors.error),
      'O₂ (%)': const MetricConfig(key: 'o2Percent', unit: '%', color: AppColors.success),
      'Vibration (RMS)': const MetricConfig(key: 'vibRms', unit: 'g', color: AppColors.secondary),
    };
    
    return configs[_selectedMetric] ?? defaultConfig;
  }

  /// Extract value from data based on metric key, handling nested structures
  double _extractValue(Map<String, dynamic> data, String metricKey) {
    switch (metricKey) {
      case 'temperatureC':
        final temperatureC = data['temperatureC'];
        if (temperatureC is Map) {
          final tempData = Map<String, dynamic>.from(temperatureC as Map<Object?, Object?>);
          return tempData['air']?.toDouble() ?? 0.0;
        }
        return temperatureC?.toDouble() ?? 0.0;
      
      case 'temperatureC_air':
        final temperatureC = data['temperatureC'];
        if (temperatureC is Map) {
          final tempData = Map<String, dynamic>.from(temperatureC as Map<Object?, Object?>);
          return tempData['air']?.toDouble() ?? 0.0;
        }
        return 0.0;
      
      case 'temperatureC_mass':
        final temperatureC = data['temperatureC'];
        if (temperatureC is Map) {
          final tempData = Map<String, dynamic>.from(temperatureC as Map<Object?, Object?>);
          return tempData['mass']?.toDouble() ?? 0.0;
        }
        return 0.0;
        
      case 'temperatureF':
        final tempC = _extractValue(data, 'temperatureC');
        return (tempC * 9/5) + 32;
      
      default:
        return data[metricKey]?.toDouble() ?? 0.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          widget.device.name ?? 'Unknown Device',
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
          _buildAppBarAction(),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDeviceInfo(),
            const SizedBox(height: 20),
            _buildPerformanceMetrics(),
            const SizedBox(height: 20),
            _buildLiveData(),
            const SizedBox(height: 20),
            _buildHealthMetrics(),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBarAction() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final userRole = authProvider.user?.role;
        final canConfigure = userRole == AppConstants.roleOwner || userRole == AppConstants.roleAdmin;
        
        if (!canConfigure) return const SizedBox.shrink();
        
        return Container(
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.2),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: const Icon(Icons.settings_rounded, color: Colors.white),
            onPressed: () => _navigateToDeviceConfig(),
            tooltip: 'Device Configuration',
          ),
        );
      },
    );
  }

  Widget _buildDeviceInfo() {
    return _InfoCard(
      icon: Icons.info_rounded,
      title: AppText.deviceInfo,
      trailing: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          final userRole = authProvider.user?.role;
          final canConfigure = userRole == AppConstants.roleOwner || userRole == AppConstants.roleAdmin;
          
          if (!canConfigure) return const SizedBox.shrink();
          
          return IconButton(
            icon: Icon(Icons.edit_rounded, color: AppColors.primary),
            onPressed: () => _navigateToDeviceConfig(),
            tooltip: 'Edit Device Info',
          );
        },
      ),
      children: [
        // Device Image
        Center(
          child: DeviceDetailImage(
            imageUrl: widget.device.imageUrl,
            deviceType: widget.device.type ?? 'device',
          ),
        ),
        const SizedBox(height: 16),
        _InfoRow(label: AppText.model, value: widget.device.model ?? 'Unknown'),
        _InfoRow(label: AppText.serialNumber, value: widget.device.serialNo ?? 'N/A'),
        _InfoRow(label: AppText.location, value: widget.device.location ?? 'Unknown'),
        _InfoRow(label: AppText.firmwareVersion, value: widget.device.firmwareVersion ?? 'Unknown'),
        _InfoRow(label: AppText.lastSeen, value: _formatTime(widget.device.lastSeen ?? DateTime.now())),
        const SizedBox(height: 16),
        Consumer<AuthProvider>(
          builder: (context, authProvider, child) {
            final userRole = authProvider.user?.role;
            final canConfigure = userRole == AppConstants.roleOwner || userRole == AppConstants.roleAdmin;
            
            if (!canConfigure) return const SizedBox.shrink();
            
            return _buildQuickConfigOptions();
          },
        ),
      ],
    );
  }

  Widget _buildPerformanceMetrics() {
    return _InfoCard(
      icon: Icons.timeline_rounded,
      title: 'Performance Metrics',
      trailing: IconButton(
        icon: Icon(Icons.refresh, color: AppColors.primary),
        onPressed: _loadTimeseriesData,
        tooltip: 'Refresh Chart Data',
      ),
      children: [
        const SizedBox(height: 20),
        _buildMetricSelection(),
        const SizedBox(height: 16),
        _buildTimeRangeSelection(),
        const SizedBox(height: 20),
        _buildChartContent(),
      ],
    );
  }

  Widget _buildMetricSelection() {
    return _DropdownCard(
      value: _selectedMetric,
      items: _getAvailableMetrics(),
      onChanged: (value) => setState(() => _selectedMetric = value!),
    );
  }

  Widget _buildTimeRangeSelection() {
    // Check if current selection is a custom range
    final isCustomRange = _selectedTimeRange.startsWith('Custom');
    final displayValue = isCustomRange ? _selectedTimeRange : 
                       (_availableTimeRanges.contains(_selectedTimeRange) ? _selectedTimeRange : null);
    
    return _DropdownCard(
      value: displayValue,
      items: [
        ..._availableTimeRanges.map((range) => _DropdownItem(
          value: range,
          enabled: _timeRangeAvailability[range] ?? false,
          label: range,
          showCheck: true,
        )),
        // Add current custom range if it exists
        if (isCustomRange) _DropdownItem(
          value: _selectedTimeRange,
          label: _selectedTimeRange,
          enabled: true,
          showCheck: true,
        ),
        const _DropdownItem(
          value: 'Custom',
          label: 'Custom',
          isCustom: true,
        ),
      ],
      onChanged: (value) {
        if (value == 'Custom') {
          _showCustomTimeRangeDialog();
        } else if (value != null) {
          setState(() => _selectedTimeRange = value);
          _loadTimeseriesData();
        }
      },
    );
  }

  Widget _buildChartContent() {
    if (_isLoadingTimeseries) {
      return _buildLoadingIndicator();
    }

    if (_timeseriesData.isEmpty) {
      return _buildEmptyState();
    }

    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final dataPoints = filteredData.length;

    if (dataPoints < 5) {
      return _buildRawDataReadings(filteredData);
    }

    return Column(
      children: [
        if (_timeseriesData.isNotEmpty) _buildGraphSizeControls(),
        const SizedBox(height: 16),
        Container(
          height: _getChartHeight(),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border.withOpacity(0.3)),
          ),
          child: Column(
            children: [
              _buildDataQualityIndicator(),
              Expanded(
              child: _selectedChartHeight == 'Large' && dataPoints > 50
                  ? _buildInteractiveChart() // Use interactive for large charts
                  : _buildDeviceChart(),     // Use standard for small/medium
            ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _buildRealStats(),
      ],
    );
  }

  Widget _buildLoadingIndicator() {
    return Container(
      height: 200,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary)),
            const SizedBox(height: 8),
            Text(
              'Loading chart data...',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      height: 200,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.analytics_outlined, color: AppColors.textSecondary, size: 48),
            const SizedBox(height: 16),
            Text(
              'No chart data available',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              'Wait for data collection to complete',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGraphSizeControls() {
    return Row(
      children: [
        Text(
          'Chart Size:',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Row(
            children: [
              _buildSizeButton('Small', 150),
              const SizedBox(width: 8),
              _buildSizeButton('Medium', 200),
              const SizedBox(width: 8),
              _buildSizeButton('Large', 300),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSizeButton(String size, double height) {
    final isSelected = _selectedChartHeight == size;
    
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedChartHeight = size),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary.withOpacity(0.1) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? AppColors.primary : AppColors.border.withOpacity(0.3),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                isSelected ? Icons.check_circle : Icons.circle_outlined,
                color: isSelected ? AppColors.primary : AppColors.textSecondary,
                size: 16,
              ),
              const SizedBox(height: 2),
              Text(
                size,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected ? AppColors.primary : AppColors.textPrimary,
                ),
              ),
              Text(
                '${height.toInt()}px',
                style: TextStyle(fontSize: 9, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ... (keep the existing _showCustomTimeRangeDialog, _calculateTimeRangeAvailability, 
  // _applySmartIntervalFilter, _buildRawDataReadings, _buildDataQualityIndicator, 
  // _buildDeviceChart, _buildRealStats methods as they are well-structured)

  Widget _buildLiveData() {
    // Priority: 1) widget.device.liveData, 2) _latestTimeseriesEntry, 3) null
    final liveData = widget.device.liveData;
    final timeseriesData = _latestTimeseriesEntry;
    
    // Use timeseries data if liveData is not available
    final displayData = liveData ?? (timeseriesData != null ? _convertTimeseriesToDeviceData(timeseriesData) : null);
    
    if (displayData == null) {
      return _InfoCard(
        icon: Icons.sensors_off_rounded,
        title: AppText.liveTelemetry,
        trailing: IconButton(
          icon: Icon(Icons.refresh, color: AppColors.primary),
          onPressed: () {
            _loadLatestTimeseriesData();
            // Device data refreshes automatically via stream
          },
          tooltip: 'Refresh Live Data',
        ),
        children: [
          Center(
            child: Column(
              children: [
                if (_isLoadingLatestData)
                  const CircularProgressIndicator()
                else ...[
                  Icon(Icons.sensors_off_rounded, size: 48, color: AppColors.textSecondary.withOpacity(0.5)),
                  const SizedBox(height: 12),
                  Text(AppText.noLiveDataAvailable, style: TextStyle(color: AppColors.textSecondary)),
                  const SizedBox(height: 8),
                  Text(
                    'Checking timeseries data...',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return _InfoCard(
      icon: Icons.sensors_rounded,
      title: AppText.liveTelemetry,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (timeseriesData != null && liveData == null)
            Tooltip(
              message: 'Data from timeseries (latest entry)',
              child: Icon(Icons.history, color: AppColors.textSecondary, size: 18),
            ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(Icons.refresh, color: AppColors.primary),
            onPressed: () {
              _loadLatestTimeseriesData();
              // Also refresh device data
              // Trigger device data refresh by notifying listeners
              Provider.of<DeviceProvider>(context, listen: false);
            },
            tooltip: 'Refresh Live Data',
          ),
        ],
      ),
      children: [
        const SizedBox(height: 20),
        _buildTelemetryGrid(displayData),
        const SizedBox(height: 20),
      ],
    );
  }

  /// Convert timeseries entry to DeviceData-like format for display
  dynamic _convertTimeseriesToDeviceData(Map<String, dynamic> timeseriesEntry) {
    // Create a simple object that mimics DeviceData structure
    return _TimeseriesDataWrapper(
      temperatureC: (timeseriesEntry['temperatureC'] as num?)?.toDouble(),
      humidity: (timeseriesEntry['humidity'] as num?)?.toDouble(),
      co2: (timeseriesEntry['co2'] as num?)?.toDouble(),
      o2: (timeseriesEntry['o2'] as num?)?.toDouble(),
      door: (timeseriesEntry['door'] as num?)?.toInt(),
      doorStatus: timeseriesEntry['doorStatus'] as String?,
      status: timeseriesEntry['status'] as String?,
      timestamp: (timeseriesEntry['timestamp'] as int?),
    );
  }

  Widget _buildTelemetryGrid(dynamic liveData) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _buildTelemetryCard(
              AppText.temperature,
              '${liveData.temperatureC.toStringAsFixed(1)}°C',
              Icons.thermostat_rounded,
              AppColors.error,
            )),
            const SizedBox(width: 12),
            if (liveData.humidity != null) Expanded(child: _buildTelemetryCard(
              AppText.humidity,
              '${liveData.humidity!.toStringAsFixed(1)}%',
              Icons.water_drop_rounded,
              AppColors.info,
            )),
          ],
        ),
        if (liveData.co2 != null || liveData.o2 != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              if (liveData.co2 != null) Expanded(child: _buildTelemetryCard(
                AppText.co2,
                '${liveData.co2!.toStringAsFixed(1)}%',
                Icons.air_rounded,
                AppColors.success,
              )),
              if (liveData.o2 != null) ...[
                const SizedBox(width: 12),
                Expanded(child: _buildTelemetryCard(
                  AppText.o2,
                  '${liveData.o2!.toStringAsFixed(1)}%',
                  Icons.air_rounded,
                  AppColors.info,
                )),
              ],
            ],
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildTelemetryCard(
              AppText.doorStatus,
              (liveData.doorStatus ?? 'Unknown').toUpperCase(),
              (liveData.doorStatus ?? 'closed') == 'open' ? Icons.open_in_new_rounded : Icons.lock_rounded,
              (liveData.doorStatus ?? 'closed') == 'open' ? AppColors.warning : AppColors.success,
            )),
            const SizedBox(width: 12),
            Expanded(child: _buildTelemetryCard(
              AppText.serviceStatus,
              (liveData.serviceStatus?.isEmpty ?? true) ? AppText.statusOk : AppText.statusDue,
              Icons.build_rounded,
              (liveData.serviceStatus?.isEmpty ?? true) ? AppColors.success : AppColors.statusService,
            )),
          ],
        ),
      ],
    );
  }

  Widget _buildHealthMetrics() {
    // Get healthIndex and RUL from probable failures (analytics data)
    double? healthIndex;
    int? rulDays;
    
    if (_probableFailures.isNotEmpty) {
      final failure = _probableFailures.first;
      healthIndex = (failure['healthIndex'] as num?)?.toDouble();
      rulDays = failure['rulDays'] is int 
        ? failure['rulDays'] as int
        : failure['rulDays'] is double 
          ? (failure['rulDays'] as double).toInt()
          : null;
    }
    
    // Fallback to device model if not in analytics
    healthIndex ??= widget.device.healthIndex;
    rulDays ??= widget.device.remainingUsefulLife;
    
    return _InfoCard(
      icon: Icons.health_and_safety_rounded,
      title: AppText.healthMetrics,
      children: [
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: _buildHealthCard(
              'General calculated health index',
              healthIndex != null
                  ? '${(healthIndex * 100).toStringAsFixed(1)}%'
                  : 'N/A',
              Icons.favorite_rounded,
              _getHealthColor(healthIndex, goodThreshold: 0.8, fairThreshold: 0.6),
            )),
            const SizedBox(width: 12),
            Expanded(child: _buildHealthCard(
              'RUL',
              rulDays != null 
                  ? '$rulDays days'
                  : 'N/A',
              Icons.schedule_rounded,
              _getHealthColor(rulDays?.toDouble(), goodThreshold: 30, fairThreshold: 7),
            )),
          ],
        ),
        const SizedBox(height: 20),
        // Navigation buttons
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ProbableFailuresScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.warning_amber_rounded, size: 18),
                label: const Text('Probable Failures'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade50,
                  foregroundColor: Colors.orange.shade900,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: Colors.orange.shade200),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const AbnormalBehaviorScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.insights, size: 18),
                label: const Text('Abnormal Behavior'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade50,
                  foregroundColor: Colors.blue.shade900,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: Colors.blue.shade200),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProbableFailuresSection() {
    if (_isLoadingHealthMetrics) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    // Extract predictions from probable failures
    final allPredictions = <Map<String, dynamic>>[];
    for (final failure in _probableFailures) {
      final predictions = failure['predictions'];
      if (predictions is List && predictions.isNotEmpty) {
        for (final prediction in predictions) {
          allPredictions.add({
            'prediction': prediction.toString(),
            'rulDays': failure['rulDays'] as int? ?? 0,
            'confidence': (failure['confidence'] as num?)?.toDouble() ?? 0.0,
            'riskLevel': failure['riskLevel']?.toString() ?? 'medium',
          });
        }
      } else if (failure.containsKey('prediction') || failure.containsKey('component')) {
        // Handle single prediction format
        allPredictions.add({
          'prediction': failure['prediction']?.toString() ?? 
                       failure['component']?.toString() ?? 
                       'Unknown failure',
          'rulDays': failure['rulDays'] as int? ?? 0,
          'confidence': (failure['confidence'] as num?)?.toDouble() ?? 0.0,
          'riskLevel': failure['riskLevel']?.toString() ?? 'medium',
        });
      }
    }
    
    // If we have a single failure object with healthIndex but no predictions list, show summary
    if (allPredictions.isEmpty && _probableFailures.isNotEmpty) {
      final failure = _probableFailures.first;
      final healthIndex = (failure['healthIndex'] as num?)?.toDouble() ?? 0.0;
      final rulDays = failure['rulDays'] as int? ?? 0;
      final riskLevel = failure['riskLevel']?.toString() ?? 'unknown';
      
      // Only show if there's actual data (not just empty/default values)
      if (healthIndex > 0 || rulDays > 0 || riskLevel != 'unknown') {
        allPredictions.add({
          'prediction': 'Device health analysis available',
          'rulDays': rulDays,
          'confidence': (failure['confidence'] as num?)?.toDouble() ?? 0.0,
          'riskLevel': riskLevel,
          'healthIndex': healthIndex,
        });
      }
    }

    if (allPredictions.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.green.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade700, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'No probable failures detected',
                style: TextStyle(
                  color: Colors.green.shade700,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700, size: 18),
            const SizedBox(width: 6),
            Text(
              'Probable Failures',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${allPredictions.length}',
                style: TextStyle(
                  color: Colors.orange.shade700,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...allPredictions.take(3).map((prediction) {
          final predictionText = prediction['prediction']?.toString() ?? 'Unknown';
          final rulDays = prediction['rulDays'] as int? ?? 0;
          final confidence = (prediction['confidence'] as num?)?.toDouble() ?? 0.0;
          final riskLevel = prediction['riskLevel']?.toString() ?? 'medium';
          final healthIndex = (prediction['healthIndex'] as num?)?.toDouble();
          
          // Determine color based on risk level
          Color cardColor;
          Color borderColor;
          Color textColor;
          
          switch (riskLevel.toLowerCase()) {
            case 'critical':
              cardColor = Colors.red.shade50;
              borderColor = Colors.red.shade200;
              textColor = Colors.red.shade900;
              break;
            case 'high':
              cardColor = Colors.orange.shade50;
              borderColor = Colors.orange.shade200;
              textColor = Colors.orange.shade900;
              break;
            default:
              cardColor = Colors.orange.shade50;
              borderColor = Colors.orange.shade200;
              textColor = Colors.orange.shade900;
          }
          
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        predictionText,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (riskLevel != 'unknown' && riskLevel != 'low')
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: borderColor,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          riskLevel.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (healthIndex != null && healthIndex > 0) ...[
                      Icon(Icons.favorite, size: 14, color: textColor),
                      const SizedBox(width: 4),
                      Text(
                        'Health: ${(healthIndex * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          fontSize: 12,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Icon(Icons.schedule, size: 14, color: textColor),
                    const SizedBox(width: 4),
                    Text(
                      'RUL: $rulDays days',
                      style: TextStyle(
                        fontSize: 12,
                        color: textColor,
                      ),
                    ),
                    if (confidence > 0) ...[
                      const SizedBox(width: 12),
                      Icon(Icons.analytics, size: 14, color: textColor),
                      const SizedBox(width: 4),
                      Text(
                        '${(confidence * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          fontSize: 12,
                          color: textColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        }).toList(),
        if (allPredictions.length > 3)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '+ ${allPredictions.length - 3} more',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAbnormalBehaviorsSection() {
    if (_abnormalBehaviors.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.blue.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.blue.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'No abnormal behaviors detected',
                style: TextStyle(
                  color: Colors.blue.shade700,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.insights, color: Colors.blue.shade700, size: 18),
            const SizedBox(width: 6),
            Text(
              'Abnormal Behaviors',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.blue.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_abnormalBehaviors.length}',
                style: TextStyle(
                  color: Colors.blue.shade700,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ..._abnormalBehaviors.take(3).map((behavior) {
          final eventType = behavior['eventType']?.toString() ?? 'Unknown';
          final severity = behavior['severity']?.toString() ?? 'medium';
          final timestamp = behavior['timestamp'] is DateTime
              ? behavior['timestamp'] as DateTime
              : DateTime.now();
          
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eventType,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.blue.shade900,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      _getSeverityIcon(severity),
                      size: 14,
                      color: _getSeverityColor(severity),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      severity.toUpperCase(),
                      style: TextStyle(
                        fontSize: 12,
                        color: _getSeverityColor(severity),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(Icons.access_time, size: 14, color: Colors.blue.shade700),
                    const SizedBox(width: 4),
                    Text(
                      _formatTimestamp(timestamp),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }).toList(),
        if (_abnormalBehaviors.length > 3)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '+ ${_abnormalBehaviors.length - 3} more',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
      ],
    );
  }

  IconData _getSeverityIcon(String severity) {
    switch (severity.toLowerCase()) {
      case 'high':
      case 'critical':
        return Icons.error;
      case 'medium':
        return Icons.warning;
      default:
        return Icons.info;
    }
  }

  Color _getSeverityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'high':
      case 'critical':
        return Colors.red.shade700;
      case 'medium':
        return Colors.orange.shade700;
      default:
        return Colors.blue.shade700;
    }
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  Color _getHealthColor(double? value, {required double goodThreshold, required double fairThreshold}) {
    if (value == null) return AppColors.textSecondary;
    return value > goodThreshold ? AppColors.healthGood 
         : value > fairThreshold ? AppColors.healthFair 
         : AppColors.healthPoor;
  }

  void _calculateTimeRangeAvailability() {
    // Store current custom range to preserve it
    final currentCustomRange = _selectedTimeRange.startsWith('Custom') ? _selectedTimeRange : null;
    
    _timeRangeAvailability.clear();
    _availableTimeRanges.clear();
    
    final possibleRanges = ['Last 24h', 'Last 7 days', 'Last 30 days'];
    
    for (String range in possibleRanges) {
      final filteredData = _getDataForTimeRange(range);
      final dataPoints = filteredData.length;
      
      // Calculate actual time span covered by the data
      int actualTimeSpanHours = 1;
      if (dataPoints > 1) {
        final firstTime = filteredData.first['timestamp'] ?? 0;
        final lastTime = filteredData.last['timestamp'] ?? 0;
        actualTimeSpanHours = ((lastTime - firstTime) / (1000 * 60 * 60)).ceil();
        actualTimeSpanHours = actualTimeSpanHours.clamp(1, 8760); // Max 1 year
      }
      
      print('📏 Time span analysis for $range: ${actualTimeSpanHours}h of actual data ($dataPoints points)');
      
      bool hasEnoughData = false;
      if (range == 'Last 24h') {
        hasEnoughData = actualTimeSpanHours >= 1; // At least 1 hour of data
      } else if (range == 'Last 7 days') {
        hasEnoughData = actualTimeSpanHours >= 24; // At least 1 day of data for 7-day view
      } else if (range == 'Last 30 days') {
        hasEnoughData = actualTimeSpanHours >= 168; // At least 1 week of data for monthly view
      }
      
      _timeRangeAvailability[range] = hasEnoughData;
      
      // Add to available ranges if it has enough data
      if (hasEnoughData) {
        _availableTimeRanges.add(range);
      } else {
        print('❌ $range: Insufficient data ($dataPoints data points, ${actualTimeSpanHours}h span)');
      }
    }
    
    // Ensure there's always at least one option (force Last 24h if nothing else)
    if (_availableTimeRanges.isEmpty) {
      _availableTimeRanges.add('Last 24h');
      _timeRangeAvailability['Last 24h'] = true;
      print('🛡️ Added Last 24h as fallback option (no data available)');
    }
    
    // Only change selection if it's not a custom range
    if (currentCustomRange == null && _availableTimeRanges.isNotEmpty && !_availableTimeRanges.contains(_selectedTimeRange)) {
      _selectedTimeRange = _availableTimeRanges.first;
    }
  }

  List<Map<String, dynamic>> _getDataForTimeRange(String timeRange) {
    final now = DateTime.now();
    final startDate = _getStartDateForTimeRange(timeRange);
    
    final filteredData = _timeseriesData.where((entry) {
      final entryTime = DateTime.fromMillisecondsSinceEpoch(entry['timestamp'] ?? 0);
      return entryTime.isAfter(startDate.subtract(const Duration(minutes: 1)));
    }).toList();
    
    return filteredData;
  }

  List<Map<String, dynamic>> _applySmartIntervalFilter(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return data;
    
    print('🔍 Smart filter input: ${data.length} raw data points');
    
    // Sort data by timestamp first
    data.sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));
    
    // Calculate total time range
    final startTime = data.first['timestamp'] ?? 0;
    final endTime = data.last['timestamp'] ?? 0;
    final totalHours = (endTime - startTime) / (1000 * 60 * 60);
    
    print('📊 Data covers ${totalHours.toStringAsFixed(1)} hours');
    
    // Determine target number of points based on chart size and time range
    final int targetPoints;
    if (totalHours <= 1) {
      targetPoints = 60; // 1 point per minute for very short ranges
    } else if (totalHours <= 24) {
      targetPoints = 120; // 120 points for daily view
    } else if (totalHours <= 168) { // 7 days
      targetPoints = 168; // 1 point per hour for weekly view
    } else {
      targetPoints = 90; // 90 points for monthly+ view (3 points per day)
    }
    
    // If we have fewer points than target, return all data
    if (data.length <= targetPoints) {
      print('✅ No filtering needed: ${data.length} points ≤ $targetPoints target');
      return data;
    }
    
    // Use time-based sampling for consistent results
    final sampledData = _timeBasedSampling(data, targetPoints, totalHours);
    
    print('🎯 Smart filter: ${data.length} → ${sampledData.length} data points');
    return sampledData;
  }

  List<Map<String, dynamic>> _timeBasedSampling(
    List<Map<String, dynamic>> data, 
    int targetPoints, 
    double totalHours
  ) {
    if (data.length <= targetPoints) return data;
    
    final sampledData = <Map<String, dynamic>>[];
    final double samplingInterval = totalHours / targetPoints; // hours between samples
    
    // Always include first point
    sampledData.add(data.first);
    
    int nextSampleTime = data.first['timestamp'] ?? 0;
    int samplingIntervalMs = (samplingInterval * 60 * 60 * 1000).round();
    
    for (int i = 1; i < data.length - 1; i++) {
      final currentTime = data[i]['timestamp'] ?? 0;
      
      if (currentTime >= nextSampleTime) {
        sampledData.add(data[i]);
        nextSampleTime = currentTime + samplingIntervalMs;
      }
    }
    
    // Always include last point if different from last sampled point
    if (sampledData.last['timestamp'] != data.last['timestamp']) {
      sampledData.add(data.last);
    }
    
    return sampledData;
  }

  Widget _buildRawDataReadings(List<Map<String, dynamic>> readings) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withOpacity(0.3)),
      ),
      child: SingleChildScrollView(
        child: Column(
          children: [
            // Header
            Row(
              children: [
                Icon(Icons.data_usage, color: AppColors.warning, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Direct Readings',
                  style: TextStyle(
                    color: AppColors.warning,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${readings.length} points',
                    style: TextStyle(
                      color: AppColors.warning,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Graph cannot be generated with ${readings.length} data points:',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 8),
            
            // Show all readings directly
            ...readings.asMap().entries.map((entry) {
              final index = entry.key;
              final reading = entry.value;
              final timestamp = DateTime.fromMillisecondsSinceEpoch(reading['timestamp'] ?? 0);
              final metricConfig = _getMetricConfig();
              final value = _extractValue(reading, metricConfig.key);
              
              return Container(
                margin: EdgeInsets.only(bottom: index < readings.length - 1 ? 6 : 0),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    // Timestamp
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${timestamp.day}/${timestamp.month}/${timestamp.year}',
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    
                    // Value
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${value.toStringAsFixed(2)}${metricConfig.unit}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: metricConfig.color,
                            ),
                          ),
                          Text(
                            _selectedMetric,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildDataQualityIndicator() {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final dataPoints = filteredData.length;
    final originalPoints = _timeseriesData.length;
    final reductionPercent = originalPoints > 0 
        ? ((1 - dataPoints / originalPoints) * 100).round()
        : 0;
    
    final densityLevel = originalPoints <= 100 ? 'Low' : 
                        originalPoints <= 500 ? 'Medium' : 'High';
    final densityColor = originalPoints <= 100 ? AppColors.success : 
                        originalPoints <= 500 ? AppColors.warning : AppColors.error;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(
          bottom: BorderSide(color: AppColors.border.withOpacity(0.3)),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.insights_rounded, color: densityColor, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Data Density: $densityLevel • $dataPoints/$originalPoints points',
              style: TextStyle(
                    color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
                ),
                if (reductionPercent > 0)
                  Text(
                    'Smart filtering applied: $reductionPercent% reduction for readability',
                    style: TextStyle(
                      color: AppColors.info,
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceChart() {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final spots = _prepareChartSpots(filteredData);
    
    if (spots.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.analytics_outlined, color: AppColors.textSecondary, size: 48),
            const SizedBox(height: 16),
            Text(
              'No chart data available',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 16),
            ),
          ],
        ),
      );
    }

    final metricConfig = _getMetricConfig();
    final yAxisRange = _calculateYAxisRange(spots);
    
    return LineChart(
      LineChartData(
        gridData: _buildEnhancedGridData(spots.length),
        titlesData: _buildTitlesData(metricConfig),
        borderData: FlBorderData(
          show: true,
          border: Border(
            left: BorderSide(color: AppColors.border.withOpacity(0.3)),
            bottom: BorderSide(color: AppColors.border.withOpacity(0.3)),
            top: BorderSide.none,
            right: BorderSide.none,
          ),
        ),
        minY: yAxisRange.min,
        maxY: yAxisRange.max,
        lineBarsData: [
          _buildChartLineData(spots, metricConfig),
        ],
      ),
    );
  }

  List<FlSpot> _prepareChartSpots(List<Map<String, dynamic>> filteredData) {
    final metricConfig = _getMetricConfig();
    final bool shouldSimplify = filteredData.length > 100;
    
    if (!shouldSimplify) {
      // For small datasets, show all points
    return filteredData.asMap().entries.map((entry) {
      final index = entry.key;
      final dataPoint = entry.value;
      final value = _extractValue(dataPoint, metricConfig.key);
      return FlSpot(index.toDouble(), value);
    }).toList();
    }
    
    // For large datasets, use simplified rendering
    return _prepareSimplifiedSpots(filteredData, metricConfig);
  }

  List<FlSpot> _prepareSimplifiedSpots(List<Map<String, dynamic>> data, MetricConfig metricConfig) {
    final spots = <FlSpot>[];
    final int simplificationFactor = (data.length / 150).ceil(); // Target ~150 points
    
    for (int i = 0; i < data.length; i += simplificationFactor) {
      if (i < data.length) {
        final value = _extractValue(data[i], metricConfig.key);
        spots.add(FlSpot((i / simplificationFactor).toDouble(), value));
      }
    }
    
    // Ensure last point is always included
    if (spots.isEmpty || spots.last.x != (data.length - 1) / simplificationFactor) {
      final lastValue = _extractValue(data.last, metricConfig.key);
      spots.add(FlSpot(((data.length - 1) / simplificationFactor).toDouble(), lastValue));
    }
    
    print('📈 Simplified ${data.length} points → ${spots.length} spots (factor: $simplificationFactor)');
    return spots;
  }

  FlGridData _buildGridData() {
    return FlGridData(
      show: true,
      drawVerticalLine: true,
      drawHorizontalLine: true,
      getDrawingHorizontalLine: (value) {
        return FlLine(
          color: AppColors.border.withOpacity(0.1),
          strokeWidth: 1,
        );
      },
      getDrawingVerticalLine: (value) {
        return FlLine(
          color: AppColors.border.withOpacity(0.1),
          strokeWidth: 1,
        );
      },
    );
  }

  FlGridData _buildEnhancedGridData(int spotCount) {
    final bool isHighDensity = spotCount > 100;
    
    return FlGridData(
      show: true,
      drawVerticalLine: !isHighDensity, // Hide vertical grid for high density
      drawHorizontalLine: true,
      getDrawingHorizontalLine: (value) {
        return FlLine(
          color: AppColors.border.withOpacity(isHighDensity ? 0.05 : 0.1),
          strokeWidth: isHighDensity ? 0.5 : 1,
          dashArray: isHighDensity ? [3, 3] : null,
        );
      },
      getDrawingVerticalLine: (value) {
        return FlLine(
          color: AppColors.border.withOpacity(0.05),
          strokeWidth: 0.5,
          dashArray: [2, 2],
        );
      },
    );
  }

  FlTitlesData _buildTitlesData(MetricConfig metricConfig) {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    
    return FlTitlesData(
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: _calculateYAxisInterval(metricConfig),
          reservedSize: 40,
          getTitlesWidget: (value, meta) {
            return Text(
              '${value.toStringAsFixed(1)}${metricConfig.unit}',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            );
          },
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 30,
          interval: _calculateXAxisInterval(filteredData.length),
          getTitlesWidget: (value, meta) {
            final index = (value * _getXAxisScalingFactor(filteredData.length)).round();
            
            if (index >= 0 && index < filteredData.length) {
              final timestamp = DateTime.fromMillisecondsSinceEpoch(
                filteredData[index]['timestamp'] ?? 0,
              );
              
              // Only show label if it's at a calculated interval
              if (_shouldShowXAxisLabel(index, filteredData.length)) {
              return Text(
                  _formatXAxisLabel(timestamp, filteredData),
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                ),
              );
              }
            }
            return const SizedBox();
          },
        ),
      ),
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    );
  }

  double _calculateXAxisInterval(int dataPoints) {
    if (dataPoints <= 20) return 1.0;
    if (dataPoints <= 50) return 2.0;
    if (dataPoints <= 100) return 5.0;
    if (dataPoints <= 200) return 10.0;
    return (dataPoints / 15).ceilToDouble(); // Max 15 labels
  }

  double _getXAxisScalingFactor(int dataPoints) {
    if (dataPoints <= 100) return 1.0;
    return dataPoints / 100.0;
  }

  bool _shouldShowXAxisLabel(int index, int totalPoints) {
    if (totalPoints <= 15) return true;
    
    final interval = _calculateXAxisInterval(totalPoints);
    return index % interval.toInt() == 0;
  }

  String _formatXAxisLabel(DateTime timestamp, List<Map<String, dynamic>> filteredData) {
    final startTime = DateTime.fromMillisecondsSinceEpoch(filteredData.first['timestamp'] ?? 0);
    final endTime = DateTime.fromMillisecondsSinceEpoch(filteredData.last['timestamp'] ?? 0);
    final totalHours = endTime.difference(startTime).inHours;
    
    if (totalHours <= 24) {
      // For daily view: show hours:minutes
      return '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
    } else if (totalHours <= 168) { // 7 days
      // For weekly view: show day and time
      return '${timestamp.day}/${timestamp.month} ${timestamp.hour.toString().padLeft(2, '0')}h';
    } else {
      // For monthly+ view: show date only
      return '${timestamp.day}/${timestamp.month}';
    }
  }

  LineChartBarData _buildChartLineData(List<FlSpot> spots, MetricConfig metricConfig) {
    final bool isHighDensity = spots.length > 80;
    final bool showArea = spots.length <= 150;
    final bool showDots = spots.length <= 50;
    
    return LineChartBarData(
      spots: spots,
      isCurved: !isHighDensity, // Disable curves for high-density data
      color: metricConfig.color,
      barWidth: isHighDensity ? 2 : 3, // Thinner line for dense data
      isStrokeCapRound: true,
      dotData: FlDotData(
        show: showDots,
        getDotPainter: (spot, percent, barData, index) {
          if (!showDots) {
            // For high-density data, only show key points
            final shouldShowKeyPoint = index == 0 || 
                                      index == barData.spots.length - 1 || 
                                      index % 20 == 0;
            if (!shouldShowKeyPoint) {
              return FlDotCirclePainter(radius: 0);
            }
          }
          
          return FlDotCirclePainter(
            radius: isHighDensity ? 2 : 4,
            color: metricConfig.color,
            strokeWidth: isHighDensity ? 1 : 2,
            strokeColor: Colors.white,
          );
        },
      ),
      belowBarData: BarAreaData(
        show: showArea,
        gradient: LinearGradient(
          colors: [
            metricConfig.color.withOpacity(0.1),
            metricConfig.color.withOpacity(0.05),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      // Add shadow only for lower density for better performance
      shadow: isHighDensity ? const Shadow(color: Colors.transparent) : Shadow(
        color: metricConfig.color.withOpacity(0.2),
        blurRadius: 4,
        offset: const Offset(0, 2),
      ),
    );
  }

  // Add this method for large chart view
  Widget _buildInteractiveChart() {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final spots = _prepareChartSpots(filteredData);
    
    if (spots.isEmpty) {
      return _buildEmptyState();
    }

    final metricConfig = _getMetricConfig();
    final yAxisRange = _calculateYAxisRange(spots);
    
    return InteractiveViewer(
      boundaryMargin: const EdgeInsets.all(20),
      minScale: 0.5,
      maxScale: 3.0,
      child: LineChart(
        LineChartData(
          gridData: _buildGridData(),
          titlesData: _buildTitlesData(metricConfig),
          borderData: FlBorderData(show: true),
          minY: yAxisRange.min,
          maxY: yAxisRange.max,
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: false,
              color: metricConfig.color,
              barWidth: 2,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false), // Hide dots in interactive mode
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    
    // Handle invalid/negative timestamps
    if (difference.isNegative) {
      return 'Unknown';
    }
    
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

  void _showCustomTimeRangeDialog() {
    final TextEditingController daysController = TextEditingController(text: _customDays.toString());
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.edit_calendar, color: AppColors.primary, size: 20),
            const SizedBox(width: 8),
            const Text('Custom Time Range'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Enter number of days',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: daysController,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 16),
              decoration: InputDecoration(
                labelText: 'Days',
                hintText: 'e.g., 7, 14, 30',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: AppColors.primary, width: 2),
                ),
                suffixText: 'days',
                helperText: 'Range: 1-90 days',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              final days = int.tryParse(daysController.text);
              if (days != null && days >= 1 && days <= 90) {
                setState(() {
                  _customDays = days;
                  _selectedTimeRange = 'Custom ($days day${days > 1 ? 's' : ''})';
                });
                Navigator.pop(context);
                _loadTimeseriesData();
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  double _getChartHeight() => switch (_selectedChartHeight) {
    'Small' => 150,
    'Large' => 300,
    _ => 200,
  };

  Widget _buildRealStats() {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final metricConfig = _getMetricConfig();
    
    final values = filteredData.map((entry) => _extractValue(entry, metricConfig.key)).toList();
    
    if (values.isEmpty) return const SizedBox.shrink();
    
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final avg = values.reduce((a, b) => a + b) / values.length;
    
    return Row(
      children: [
        Expanded(child: _buildStat('Min', min.toStringAsFixed(1), metricConfig.unit, AppColors.success)),
        Expanded(child: _buildStat('Max', max.toStringAsFixed(1), metricConfig.unit, AppColors.error)),
        Expanded(child: _buildStat('avg', avg.toStringAsFixed(1), metricConfig.unit, AppColors.info)),
      ],
    );
  }

  Widget _buildStat(String label, String value, String unit, Color color) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          Text(
            '$value$unit',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHealthCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              color: color,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }



  void _navigateToDeviceConfig() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DeviceConfigurationScreen(device: widget.device),
      ),
    );
  }

  Widget _buildQuickConfigOptions() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.settings_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                'Quick Configuration',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildQuickConfigChip('Device Name', Icons.label_rounded, () => _showQuickEditDialog('name')),
              _buildQuickConfigChip('Location', Icons.location_on_rounded, () => _showQuickEditDialog('location')),
              _buildQuickConfigChip('Data Source', Icons.data_usage_rounded, () => _showQuickEditDialog('dataSource')),
              _buildQuickConfigChip('Full Config', Icons.settings_rounded, () => _navigateToDeviceConfig()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickConfigChip(String label, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.primary.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary.withOpacity(0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.primary, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showQuickEditDialog(String field) {
    final TextEditingController controller = TextEditingController();
    String currentValue = '';
    String fieldLabel = '';
    IconData fieldIcon = Icons.edit_rounded;
    
    switch (field) {
      case 'name':
        currentValue = widget.device.name ?? '';
        fieldLabel = 'Device Name';
        fieldIcon = Icons.label_rounded;
        break;
      case 'location':
        currentValue = widget.device.location ?? '';
        fieldLabel = 'Location';
        fieldIcon = Icons.location_on_rounded;
        break;
      case 'dataSource':
        currentValue = widget.device.dataSource ?? '/devices/${widget.device.id}/liveData';
        fieldLabel = 'Data Source Path';
        fieldIcon = Icons.data_usage_rounded;
        break;
    }
    
    controller.text = currentValue;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(fieldIcon, color: AppColors.primary, size: 20),
            const SizedBox(width: 8),
            Text('Edit $fieldLabel'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: fieldLabel,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: AppColors.primary, width: 2),
                ),
              ),
            ),
            if (field == 'dataSource') ...[
              const SizedBox(height: 8),
              Text(
                'Example: /devices/{deviceId}/liveData',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                _updateDeviceField(field, controller.text.trim());
                Navigator.pop(context);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _updateDeviceField(String field, String value) async {
    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      await deviceProvider.updateDeviceField(widget.device.id!, field, value);
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$field updated successfully'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update $field: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  ({double min, double max}) _calculateYAxisRange(List<FlSpot> spots) {
    if (spots.isEmpty) return (min: 0, max: 10);
    
    final values = spots.map((s) => s.y).toList();
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    
    // Add padding: 10% above and below the range
    final padding = (maxValue - minValue) * 0.1;
    final min = minValue - padding;
    final max = maxValue + padding;
    
    return (min: min, max: max);
  }

  double _calculateYAxisInterval(MetricConfig metricConfig) {
    if (_timeseriesData.isEmpty) {
      // Default intervals based on metric type - SUPER COMPACT
      return switch (metricConfig.key) {
        'temperatureC' || 'temperatureC_air' || 'temperatureC_mass' || 'temperatureF' => 20.0,  // 20° intervals
        'humidity' => 25.0,  // 25% intervals
        'co2Percent' || 'o2Percent' => 10.0,  // 10% intervals
        'vibRms' => 2.0,  // 2g intervals
        _ => 20.0,
      };
    }
    
    final values = _timeseriesData.map((data) => _extractValue(data, metricConfig.key)).where((value) => value != 0.0).toList();
    
    if (values.isEmpty) {
      return switch (metricConfig.key) {
        'temperatureC' || 'temperatureC_air' || 'temperatureC_mass' || 'temperatureF' => 20.0,
        'humidity' => 25.0,
        'co2Percent' || 'o2Percent' => 10.0,
        'vibRms' => 2.0,
        _ => 20.0,
      };
    }
    
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final range = maxValue - minValue;
    
    // Calculate SUPER COMPACT logical interval based on data range
    double interval;
    
    if (range <= 20) {
      interval = 5.0;  // Small range: 5 unit intervals
    } else if (range <= 50) {
      interval = 10.0;  // Medium range: 10 unit intervals
    } else if (range <= 100) {
      interval = 20.0;  // Large range: 20 unit intervals
    } else if (range <= 200) {
      interval = 50.0; // Very large range: 50 unit intervals
    } else {
      interval = 100.0; // Huge range: 100 unit intervals
    }
    
    // Ensure we don't have too many labels (max 3 labels for super clean look)
    final maxLabels = 3;
    final currentLabels = (range / interval).ceil();
    
    if (currentLabels > maxLabels) {
      interval = range / maxLabels;
      // Round to nice numbers
      if (interval <= 5) interval = 5.0;
      else if (interval <= 10) interval = 10.0;
      else if (interval <= 20) interval = 20.0;
      else if (interval <= 50) interval = 50.0;
      else if (interval <= 100) interval = 100.0;
      else interval = (interval / 100).ceil() * 100.0;
    }
    
    return interval;
  }
}

// Metric configuration class to reduce switch case redundancy
class MetricConfig {
  final String key;
  final String unit;
  final Color color;
  
  const MetricConfig({
    required this.key,
    required this.unit,
    required this.color,
  });
}

// Reusable Widget Classes
class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? trailing;
  final List<Widget> children;

  const _InfoCard({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    required this.children,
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
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                if (trailing != null) ...[
                  const Spacer(),
                  trailing!,
                ],
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(fontWeight: FontWeight.w500, color: AppColors.textSecondary),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class _DropdownCard extends StatelessWidget {
  final String? value;
  final List<dynamic> items;
  final Function(String?)? onChanged;

  const _DropdownCard({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border.withOpacity(0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary),
            items: items.map((item) {
              if (item is String) {
                return DropdownMenuItem(
                  value: item,
                  child: Text(item, style: TextStyle(color: AppColors.textPrimary)),
                );
              } else if (item is _DropdownItem) {
                return item.build();
              }
              return const DropdownMenuItem<String>(value: null, child: SizedBox());
            }).toList(),
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

class _DropdownItem {
  final String value;
  final String label;
  final bool enabled;
  final bool showCheck;
  final bool isCustom;

  const _DropdownItem({
    required this.value,
    required this.label,
    this.enabled = true,
    this.showCheck = false,
    this.isCustom = false,
  });

  DropdownMenuItem<String> build() {
    return DropdownMenuItem(
      value: value,
      enabled: enabled,
      child: isCustom
          ? Row(
              children: [
                Text(label, style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                const SizedBox(width: 4),
                Icon(Icons.settings, color: AppColors.primary, size: 16),
              ],
            )
          : Row(
              children: [
                if (showCheck) Icon(Icons.check_circle_outline, color: AppColors.success, size: 14),
                if (showCheck) const SizedBox(width: 8),
                Expanded(child: Text(label, style: TextStyle(color: AppColors.textPrimary))),
              ],
            ),
    );
  }
}

/// Wrapper class to convert timeseries data to DeviceData-like format
class _TimeseriesDataWrapper {
  final double? temperatureC;
  final double? humidity;
  final double? co2;
  final double? o2;
  final int? door;
  final String? doorStatus;
  final String? status;
  final int? timestamp;

  _TimeseriesDataWrapper({
    this.temperatureC,
    this.humidity,
    this.co2,
    this.o2,
    this.door,
    this.doorStatus,
    this.status,
    this.timestamp,
  });
}