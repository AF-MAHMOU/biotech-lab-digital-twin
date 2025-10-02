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
      final endDate = DateTime.now();
      final startDate = _getStartDateForTimeRange(_selectedTimeRange);
      
      print('🔍 Loading timeseries data for ${widget.device.id} from $startDate to $endDate');
      
      final data = await deviceProvider.getTimeseriesData(
        widget.device.id!,
        startDate,
        endDate,
      );
      
      print('📊 Loaded ${data.length} timeseries entries for device detail');
      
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

  DateTime _getStartDateForTimeRange(String timeRange) {
    final now = DateTime.now();
    switch (timeRange) {
      case 'Last 24h':
        return now.subtract(const Duration(hours: 24));
      case 'Last 7 days':
        return now.subtract(const Duration(days: 7));
      case 'Last 30 days':
        return now.subtract(const Duration(days: 30));
      default:
        return now.subtract(const Duration(hours: 24));
    }
  }

  List<String> _getAvailableMetrics() {
    final deviceName = widget.device.name?.toLowerCase() ?? '';
    if (deviceName.contains('incubator')) {
      return [
        'Temperature (°C)',
        'Temperature (°F)',
        'Humidity (%)',
        'CO₂ (%)',
        'O₂ (%)',
        'Battery (%)',
      ];
    } else if (deviceName.contains('freezer')) {
      return [
        'Temperature (°C)',
        'Temperature (°F)',
        'Pressure (bar)',
        'Battery (%)',
        'Refrigerant Level',
      ];
    } else {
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
              icon: const Icon(Icons.settings_rounded, color: Colors.white),
              onPressed: () => _showConfigDialog(context),
              tooltip: 'Device Configuration',
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDeviceInfo(),
            const SizedBox(height: 20),
            _build24HourMetrics(),
            const SizedBox(height: 20),
            _buildLiveData(),
            const SizedBox(height: 20),
            _buildHealthMetrics(),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceInfo() {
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
                  child: Icon(
                    Icons.info_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  AppText.deviceInfo,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildInfoRow(AppText.model, widget.device.model ?? 'Unknown'),
            _buildInfoRow(AppText.serialNumber, widget.device.serialNo ?? 'N/A'),
            _buildInfoRow(AppText.location, widget.device.location ?? 'Unknown'),
            _buildInfoRow(AppText.firmwareVersion, widget.device.firmwareVersion ?? 'Unknown'),
            _buildInfoRow(AppText.lastSeen, _formatTime(widget.device.lastSeen ?? DateTime.now())),
          ],
        ),
      ),
    );
  }

  Widget _build24HourMetrics() {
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
                  child: Icon(
                    Icons.timeline_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Performance Metrics',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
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
            const SizedBox(height: 20),
            
            // Metric and Time Range Selection
            Column(
              children: [
                // Metric Selection
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border.withOpacity(0.3)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedMetric,
                        isExpanded: true,
                        icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary),
                        items: _getAvailableMetrics().map((metric) {
                          return DropdownMenuItem(
                            value: metric,
                            child: Text(
                              metric,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14,
                              ),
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
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Time Range Selection
                Container(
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
                        items: ['Last 24h', 'Last 7 days', 'Last 30 days'].map((range) {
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
                          _loadTimeseriesData();
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            
            // Real Chart
            Container(
              height: 200,
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border.withOpacity(0.3)),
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
                  : _buildDeviceChart(),
            ),
            const SizedBox(height: 20),
            
            // Real Stats
            _buildRealStats(),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceChart() {
    print('🎯 Building chart for device: ${widget.device.name}');
    print('📊 Total timeseries data: ${_timeseriesData.length} entries');

    if (_timeseriesData.isEmpty) {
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
          ],
        ),
      );
    }

    // Sort by timestamp
    _timeseriesData.sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));

    // Prepare chart data
    final metricKey = _getMetricKey();
    final metricUnit = _getMetricUnit();
    
    List<FlSpot> spots = [];
    for (int i = 0; i < _timeseriesData.length; i++) {
      final data = _timeseriesData[i];
      final timestamp = data['timestamp'] ?? 0;
      final value = data[metricKey]?.toDouble() ?? 0.0;
      
      // Convert timestamp to hours from start for x-axis
      final startTime = _timeseriesData.first['timestamp'] ?? timestamp;
      final hoursFromStart = (timestamp - startTime) / (1000 * 60 * 60);
      
      spots.add(FlSpot(hoursFromStart.toDouble(), value));
    }

    // Calculate min/max for y-axis
    final values = _timeseriesData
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
            verticalInterval: 2,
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
                interval: 4,
                getTitlesWidget: (double value, TitleMeta meta) {
                  if (value == 0) return const Text('Start');
                  if (value == 4) return const Text('4h');
                  if (value == 8) return const Text('8h');
                  if (value == 12) return const Text('12h');
                  if (value == 16) return const Text('16h');
                  if (value == 20) return const Text('20h');
                  if (value == 24) return const Text('24h');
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
          maxX: _getMaxXForTimeRange(),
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

  double _getMaxXForTimeRange() {
    switch (_selectedTimeRange) {
      case 'Last 24h':
        return 24;
      case 'Last 7 days':
        return 168; // 7 * 24
      case 'Last 30 days':
        return 720; // 30 * 24
      default:
        return 24;
    }
  }

  Widget _buildRealStats() {
    if (_timeseriesData.isEmpty) {
      return Row(
        children: [
          Expanded(
            child: _buildStatCard('Min', 'N/A', AppColors.info),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard('Max', 'N/A', AppColors.success),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard('Avg', 'N/A', AppColors.primary),
          ),
        ],
      );
    }

    final metricKey = _getMetricKey();
    final metricUnit = _getMetricUnit();
    
    final values = _timeseriesData
        .map((data) => data[metricKey]?.toDouble() ?? 0.0)
        .where((value) => value != 0.0)
        .toList();

    if (values.isEmpty) {
      return Row(
        children: [
          Expanded(
            child: _buildStatCard('Min', 'N/A', AppColors.info),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard('Max', 'N/A', AppColors.success),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard('Avg', 'N/A', AppColors.primary),
          ),
        ],
      );
    }

    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final avgValue = values.reduce((a, b) => a + b) / values.length;

    return Row(
      children: [
        Expanded(
          child: _buildStatCard('Min', '${minValue.toStringAsFixed(1)}$metricUnit', AppColors.info),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard('Max', '${maxValue.toStringAsFixed(1)}$metricUnit', AppColors.success),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard('Avg', '${avgValue.toStringAsFixed(1)}$metricUnit', AppColors.primary),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveData() {
    final liveData = widget.device.liveData;
    
    if (liveData == null) {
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
          child: Center(
            child: Column(
              children: [
                Icon(
                  Icons.sensors_off_rounded,
                  size: 48,
                  color: AppColors.textSecondary.withOpacity(0.5),
                ),
                const SizedBox(height: 12),
                Text(
                  AppText.noLiveDataAvailable,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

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
                  child: Icon(
                    Icons.sensors_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  AppText.liveTelemetry,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _buildTelemetryCard(
                    AppText.temperature,
                    '${liveData.temperatureC.toStringAsFixed(1)}°C',
                    Icons.thermostat_rounded,
                    AppColors.error,
                  ),
                ),
                const SizedBox(width: 12),
                if (liveData.humidity != null)
                  Expanded(
                    child: _buildTelemetryCard(
                      AppText.humidity,
                      '${liveData.humidity!.toStringAsFixed(1)}%',
                      Icons.water_drop_rounded,
                      AppColors.info,
                    ),
                  ),
              ],
            ),
            if (liveData.co2 != null || liveData.o2 != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (liveData.co2 != null)
                    Expanded(
                      child: _buildTelemetryCard(
                        AppText.co2,
                        '${liveData.co2!.toStringAsFixed(1)}%',
                        Icons.air_rounded,
                        AppColors.success,
                      ),
                    ),
                  if (liveData.o2 != null) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildTelemetryCard(
                        AppText.o2,
                        '${liveData.o2!.toStringAsFixed(1)}%',
                        Icons.air_rounded,
                        AppColors.info,
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildTelemetryCard(
                    AppText.doorStatus,
                    (liveData.doorStatus ?? 'Unknown').toUpperCase(),
                    (liveData.doorStatus ?? 'closed') == 'open' ? Icons.open_in_new_rounded : Icons.lock_rounded,
                    (liveData.doorStatus ?? 'closed') == 'open' ? AppColors.warning : AppColors.success,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildTelemetryCard(
                    AppText.serviceStatus,
                    (liveData.serviceStatus?.isEmpty ?? true) ? AppText.statusOk : AppText.statusDue,
                    Icons.build_rounded,
                    (liveData.serviceStatus?.isEmpty ?? true) ? AppColors.success : AppColors.statusService,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Consumer<AuthProvider>(
              builder: (context, authProvider, child) {
                final user = authProvider.user;
                final isViewer = user?.role == AppConstants.roleViewer;
                
                if (isViewer) {
                  // Show read-only temperature info for viewers
                  return _buildReadOnlyTemperatureInfo();
                } else {
                  // Show full temperature controls for tech/admin/owner
                  return _buildTemperatureControls();
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTemperatureControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Temperature Control',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildControlButton(
                icon: Icons.remove_rounded,
                label: 'Decrease',
                onPressed: () => _adjustTemperature(-1.0),
                color: AppColors.error,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildControlButton(
                icon: Icons.add_rounded,
                label: 'Increase',
                onPressed: () => _adjustTemperature(1.0),
                color: AppColors.success,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    required Color color,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white, size: 20),
      label: Text(
        label, 
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        )
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 0,
      ),
    );
  }

  Widget _buildReadOnlyTemperatureInfo() {
    final liveData = widget.device.liveData;
    final currentTemp = liveData?.temperatureC ?? 0.0;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Temperature Information',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.thermostat_rounded,
                color: AppColors.primary,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current Temperature',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${currentTemp.toStringAsFixed(1)}°C',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.info.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Read Only',
                  style: TextStyle(
                    color: AppColors.info,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Temperature control is not available for your role. Contact an administrator for device adjustments.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }

  Future<void> _adjustTemperature(double adjustment) async {
    try {
      // Get current temperature
      final currentTemp = widget.device.liveData?.temperatureC ?? 0.0;
      final newTemp = currentTemp + adjustment;
      
      // Update device configuration with new target temperature
      await _rtdbSource.updateDeviceConfig(
        widget.device.id,
        {'target_temperature': newTemp},
      );
      
      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Temperature adjusted to ${newTemp.toStringAsFixed(1)}°C'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to adjust temperature: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        );
      }
    }
  }

  Widget _buildHealthMetrics() {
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
                  child: Icon(
                    Icons.health_and_safety_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  AppText.healthMetrics,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _buildHealthCard(
                    AppText.healthIndex,
                    widget.device.healthIndex?.toStringAsFixed(2) ?? 'N/A',
                    Icons.favorite_rounded,
                    widget.device.healthIndex != null 
                        ? (widget.device.healthIndex! > 0.8 ? AppColors.healthGood : 
                           widget.device.healthIndex! > 0.6 ? AppColors.healthFair : AppColors.healthPoor)
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildHealthCard(
                    AppText.remainingUsefulLife,
                    widget.device.remainingUsefulLife != null 
                        ? '${widget.device.remainingUsefulLife} ${AppText.daysRemaining}'
                        : 'N/A',
                    Icons.schedule_rounded,
                    widget.device.remainingUsefulLife != null 
                        ? (widget.device.remainingUsefulLife! > 30 ? AppColors.healthGood : 
                           widget.device.remainingUsefulLife! > 7 ? AppColors.healthFair : AppColors.healthPoor)
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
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
    );
  }

  Widget _buildHealthCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _showConfigDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.settings_rounded,
                  size: 30,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Device Configuration',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Configuration options will be available here.',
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
                    AppText.close,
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

  String _formatTime(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    if (difference.inMinutes < 1) {
      return AppText.justNow;
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}${AppText.minutesAgo}';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}${AppText.hoursAgo}';
    } else {
      return '${difference.inDays}${AppText.daysAgo}';
    }
  }
}