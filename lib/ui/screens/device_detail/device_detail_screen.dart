import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_text.dart';
import '../../../data/models/device_model.dart';
import '../../../data/sources/rtdb_source.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';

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
  
  // Graph control states
  String _selectedChartHeight = 'Medium';
  bool _showCustomTimeDialog = false;
  int _customDays = 7;
  
  // Data availability tracking
  final Map<String, bool> _timeRangeAvailability = {};
  final List<String> _availableTimeRanges = ['Last 24h'];

  @override
  void initState() {
    super.initState();
    _loadTimeseriesData();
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
    return Container(
      margin: const EdgeInsets.only(right: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        shape: BoxShape.circle,
      ),
      child: IconButton(
        icon: const Icon(Icons.settings_rounded, color: Colors.white),
        onPressed: () => _showConfigDialog(context),
        tooltip: 'Device Configuration',
      ),
    );
  }

  Widget _buildDeviceInfo() {
    return _InfoCard(
      icon: Icons.info_rounded,
      title: AppText.deviceInfo,
      children: [
        _InfoRow(label: AppText.model, value: widget.device.model ?? 'Unknown'),
        _InfoRow(label: AppText.serialNumber, value: widget.device.serialNo ?? 'N/A'),
        _InfoRow(label: AppText.location, value: widget.device.location ?? 'Unknown'),
        _InfoRow(label: AppText.firmwareVersion, value: widget.device.firmwareVersion ?? 'Unknown'),
        _InfoRow(label: AppText.lastSeen, value: _formatTime(widget.device.lastSeen ?? DateTime.now())),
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
    return _DropdownCard(
      value: _availableTimeRanges.contains(_selectedTimeRange) ? _selectedTimeRange : null,
      items: [
        ..._availableTimeRanges.map((range) => _DropdownItem(
          value: range,
          enabled: _timeRangeAvailability[range] ?? false,
          label: range,
          showCheck: true,
        )),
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
              Expanded(child: _buildDeviceChart()),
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
    final liveData = widget.device.liveData;
    
    if (liveData == null) {
      return _InfoCard(
        icon: Icons.sensors_off_rounded,
        title: AppText.liveTelemetry,
        children: [
          Center(
            child: Column(
              children: [
                Icon(Icons.sensors_off_rounded, size: 48, color: AppColors.textSecondary.withOpacity(0.5)),
                const SizedBox(height: 12),
                Text(AppText.noLiveDataAvailable, style: TextStyle(color: AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      );
    }

    return _InfoCard(
      icon: Icons.sensors_rounded,
      title: AppText.liveTelemetry,
      children: [
        const SizedBox(height: 20),
        _buildTelemetryGrid(liveData),
        const SizedBox(height: 20),
        Consumer<AuthProvider>(
          builder: (context, authProvider, child) {
            final isViewer = authProvider.user?.role == AppConstants.roleViewer;
            return isViewer ? _buildReadOnlyTemperatureInfo() : _buildTemperatureControls();
          },
        ),
      ],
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
    return _InfoCard(
      icon: Icons.health_and_safety_rounded,
      title: AppText.healthMetrics,
      children: [
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: _buildHealthCard(
              AppText.healthIndex,
              widget.device.healthIndex?.toStringAsFixed(2) ?? 'N/A',
              Icons.favorite_rounded,
              _getHealthColor(widget.device.healthIndex, goodThreshold: 0.8, fairThreshold: 0.6),
            )),
            const SizedBox(width: 12),
            Expanded(child: _buildHealthCard(
              AppText.remainingUsefulLife,
              widget.device.remainingUsefulLife != null 
                  ? '${widget.device.remainingUsefulLife} ${AppText.daysRemaining}'
                  : 'N/A',
              Icons.schedule_rounded,
              _getHealthColor(widget.device.remainingUsefulLife?.toDouble(), goodThreshold: 30, fairThreshold: 7),
            )),
          ],
        ),
      ],
    );
  }

  Color _getHealthColor(double? value, {required double goodThreshold, required double fairThreshold}) {
    if (value == null) return AppColors.textSecondary;
    return value > goodThreshold ? AppColors.healthGood 
         : value > fairThreshold ? AppColors.healthFair 
         : AppColors.healthPoor;
  }

  void _calculateTimeRangeAvailability() {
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
    
    // Always keep at least the first available option selected
    if (_availableTimeRanges.isNotEmpty && !_availableTimeRanges.contains(_selectedTimeRange)) {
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
    
    // Determine appropriate interval to ensure readable charts
    double intervalHours;
    
    if (totalHours < 2) {
      // Very short data - use minute-level intervals
      intervalHours = totalHours / 100; // Split into ~100 points max
      intervalHours = intervalHours.clamp(0.0167, 1.0); // Min 1 minute, max 1 hour
      print('📊 Short data: using ${(intervalHours * 60).round()}min intervals');
    } else if (totalHours >= 2 && totalHours < 24) {
      // Less than a day - use hour-level intervals  
      intervalHours = totalHours / 200; // Split into ~200 points max
      intervalHours = intervalHours.clamp(0.25, 2.0); // Min 15min, max 2h
      print('📊 Daily data: using ${(intervalHours * 60).round()}min intervals');
    } else {
      // Multiple days - use day-level intervals
      intervalHours = totalHours / 60; // Split into ~60 points max
      intervalHours = intervalHours.clamp(0.5, 8.0); // Min 30min, max 8h
      print('📊 Multi-day: using ${intervalHours.toStringAsFixed(1)}h intervals');
    }

    List<Map<String, dynamic>> filteredData = [];
    
    // Always include first data point
    filteredData.add(data.first);
    
    int nextInterval = startTime + (intervalHours * 60 * 60 * 1000).round();
    
    for (int i = 1; i < data.length - 1; i++) {
      final currentTime = data[i]['timestamp'] ?? 0;
      
      if (currentTime >= nextInterval) {
        filteredData.add(data[i]);
        nextInterval = currentTime + (intervalHours * 60 * 60 * 1000).round();
      }
    }
    
    // Always include last data point if it wasn't already included
    if (filteredData.last['timestamp'] != endTime) {
      filteredData.add(data.last);
    }
    
    String intervalDescription = intervalHours < 1 
        ? '${(intervalHours * 60).round()}min' 
        : intervalHours < 24 
            ? '${intervalHours.toStringAsFixed(1)}hrs'
            : '${(intervalHours / 24).toStringAsFixed(1)}days';
    
    print('🧠 Smart filter: ${data.length} → ${filteredData.length} data points ($intervalDescription intervals)');
    
    return filteredData;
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
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: AppColors.info, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Showing $dataPoints of $originalPoints data points',
              style: TextStyle(
                color: AppColors.info,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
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
    return LineChart(
      LineChartData(
        gridData: _buildGridData(),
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
        minY: _calculateYAxisRange(spots).min,
        maxY: _calculateYAxisRange(spots).max,
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: false,
            color: metricConfig.color,
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                return FlDotCirclePainter(
                  radius: 4,
                  color: metricConfig.color,
                  strokeWidth: 2,
                  strokeColor: Colors.white,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                colors: [
                  metricConfig.color.withOpacity(0.1),
                  metricConfig.color.withOpacity(0.05),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<FlSpot> _prepareChartSpots(List<Map<String, dynamic>> filteredData) {
    final metricConfig = _getMetricConfig();
    
    return filteredData.asMap().entries.map((entry) {
      final index = entry.key;
      final dataPoint = entry.value;
      final value = _extractValue(dataPoint, metricConfig.key);
      return FlSpot(index.toDouble(), value);
    }).toList();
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

  FlTitlesData _buildTitlesData(MetricConfig metricConfig) {
    return FlTitlesData(
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: 1,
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
          getTitlesWidget: (value, meta) {
            final filteredData = _applySmartIntervalFilter(_timeseriesData);
            final index = value.toInt();
            
            if (index >= 0 && index < filteredData.length) {
              final timestamp = DateTime.fromMillisecondsSinceEpoch(
                filteredData[index]['timestamp'] ?? 0,
              );
              return Text(
                '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                ),
              );
            }
            return const SizedBox();
          },
        ),
      ),
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    );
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

  void _showConfigDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Device Configuration', style: TextStyle(color: AppColors.primary)),
        content: Text('Device configuration features coming soon!'),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('OK', style: TextStyle(color: Colors.white)),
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
              fontSize: 14,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTemperatureControls() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.info.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.info.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.tune, color: AppColors.info, size: 20),
              const SizedBox(width: 8),
              Text(
                'Temperature Control',
                style: TextStyle(
                  color: AppColors.info,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () => _adjustTemperature(1.0),
            icon: const Icon(Icons.add),
            label: const Text('Increase +1°C'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
          ),
        ],
      ),
    );
  }

  Widget _buildReadOnlyTemperatureInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_rounded, color: AppColors.warning, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Temperature controls require Tech or Admin permissions',
             style: TextStyle(color: AppColors.warning, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  void _adjustTemperature(double delta) {
    // Placeholder for temperature adjustment logic
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Temperature adjustment feature: $delta°C'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    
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

  // Helper methods for chart calculations (keep existing)
  double _getChartHeight() => switch (_selectedChartHeight) {
    'Small' => 150,
    'Large' => 300,
    _ => 200,
  };

  double _getMaxXForTimeRange() => switch (_selectedTimeRange) {
    'Last 24h' => 24,
    'Last 7 days' => 168,
    'Last 30 days' => 720,
    _ => 24,
  };
}

// Reusable Widget Classes
class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? trailing;
  final List<Widget> children;

  const _InfoCard({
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

  const _InfoRow({required this.label, required this.value});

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