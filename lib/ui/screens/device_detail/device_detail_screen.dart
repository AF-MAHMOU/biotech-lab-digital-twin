import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:async';
import 'dart:math' show sqrt;
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_text.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../data/models/device_model.dart';
import '../../../data/models/device_snapshot_model.dart';
import '../../../data/sources/rtdb_source.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';
import '../../../services/maintenance_service.dart';
import '../device_config/device_configuration_screen.dart';
import '../../widgets/device_image_widget.dart';
import '../maintenance/probable_failures_screen.dart';
import '../maintenance/abnormal_behavior_screen.dart';
import '../devices/snapshot_setup_dialog.dart';

class DeviceDetailScreen extends StatefulWidget {
  final DeviceModel device;

  const DeviceDetailScreen({super.key, required this.device});

  @override
  State<DeviceDetailScreen> createState() => _DeviceDetailScreenState();
}

class _DeviceDetailScreenState extends State<DeviceDetailScreen> {
  late RTDBSource _rtdbSource;
  String _selectedMetric = 'Temperature (°C)';
  String _selectedTimeRange = 'Last 24h';
  List<Map<String, dynamic>> _timeseriesData = [];
  bool _isLoadingTimeseries = false;
  Map<String, dynamic>? _latestTimeseriesEntry; // Latest data from timeseries for live display
  bool _isLoadingLatestData = false;
  String? _lastLoadedOrgId; // Track which org we last loaded data for
  
  // Graph control states
  String _selectedChartHeight = 'Medium';
  final bool _showCustomTimeDialog = false;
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
    // Initialize RTDBSource with organizationId from AuthProvider
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    _lastLoadedOrgId = authProvider.activeOrgId;
    _rtdbSource = RTDBSource(organizationId: authProvider.activeOrgId);
    print('📊 DeviceDetailScreen.initState: Initialized with org ${authProvider.activeOrgId}');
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
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    // Load probable failures for this device
    _probableFailuresSubscription?.cancel();
    _probableFailuresSubscription = MaintenanceService.getProbableFailures(
      organizationId: authProvider.activeOrgId,
      deviceId: widget.device.id,
    ).listen(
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
    _abnormalBehaviorsSubscription = MaintenanceService.getAbnormalEvents(
      organizationId: authProvider.activeOrgId,
      deviceId: widget.device.id,
    ).listen(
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
    if (!mounted) return;
    
    setState(() => _isLoadingTimeseries = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final orgId = authProvider.activeOrgId;
      
      print('📊 DeviceDetailScreen._loadTimeseriesData: Loading for device ${widget.device.id} in org $orgId');
      
      // Update RTDBSource if organization changed
      if (orgId != _lastLoadedOrgId) {
        _rtdbSource = RTDBSource(organizationId: orgId);
        _lastLoadedOrgId = orgId;
        print('📊 DeviceDetailScreen: Organization changed, updated RTDBSource to org $orgId');
      }
      
      final endDate = DateTime.now().add(const Duration(hours: 1));
      final startDate = _getStartDateForTimeRange(_selectedTimeRange);
      
      print('📊 DeviceDetailScreen: Fetching timeseries from ${startDate} to ${endDate}');
      final data = await deviceProvider.getTimeseriesData(
        widget.device.id!,
        startDate,
        endDate,
      );
      
      print('📊 DeviceDetailScreen: Received ${data.length} timeseries entries');
      
      if (mounted) {
        setState(() => _timeseriesData = data);
        _calculateTimeRangeAvailability();
      }
      
    } catch (e, stackTrace) {
      print('❌ Error loading timeseries data: $e');
      print('❌ Stack trace: $stackTrace');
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
      final latestEntry = await _rtdbSource.getLatestTimeseriesEntry(widget.device.id);
      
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

  /// Detect available sensors from actual data (liveData or timeseries)
  Set<String> _detectAvailableSensors() {
    final sensors = <String>{};
    
    // Check liveData first
    final liveData = widget.device.liveData;
    if (liveData != null) {
      // Temperature is always present (required field)
      sensors.add('temperature');
      
      // Check if temperature is nested (has air/mass) or flat
      if (liveData.temperatureC != null) {
        // Temperature exists - check if we have nested structure in timeseries
        final tempData = _timeseriesData.isNotEmpty ? _timeseriesData.first['temperatureC'] : null;
        if (tempData is Map) {
          sensors.add('temperature_air');
          sensors.add('temperature_mass');
        }
      }
      
      if (liveData.humidity != null) sensors.add('humidity');
      if (liveData.co2 != null) sensors.add('co2');
      if (liveData.o2 != null) sensors.add('o2');
      if (liveData.doorStatus != null) sensors.add('door');
      if (liveData.vibRms != null) sensors.add('vibration');
    }
    
    // Also check timeseries data for more complete sensor detection
    if (_timeseriesData.isNotEmpty) {
      final sampleData = _timeseriesData.first;
      
      // Check temperature structure
      if (sampleData['temperatureC'] != null) {
        sensors.add('temperature');
        if (sampleData['temperatureC'] is Map) {
          sensors.add('temperature_air');
          sensors.add('temperature_mass');
        }
      }
      
      if (sampleData['humidity'] != null) sensors.add('humidity');
      if (sampleData['co2Percent'] != null || sampleData['co2'] != null) sensors.add('co2');
      if (sampleData['o2Percent'] != null || sampleData['o2'] != null) sensors.add('o2');
      if (sampleData['doorStatus'] != null || sampleData['door'] != null) sensors.add('door');
      if (sampleData['vibRms'] != null) sensors.add('vibration');
    }
    
    return sensors;
  }

  List<String> _getAvailableMetrics() {
    final availableSensors = _detectAvailableSensors();
    final metrics = <String>[];
    
    // Temperature metrics (always show base temperature if available)
    if (availableSensors.contains('temperature')) {
      // If we have nested temperature (air/mass), show those options
      if (availableSensors.contains('temperature_air') && availableSensors.contains('temperature_mass')) {
        metrics.add('Temperature Air (°C)');
        metrics.add('Temperature Mass (°C)');
      }
      // Always show general temperature and Fahrenheit
      metrics.add('Temperature (°C)');
      metrics.add('Temperature (°F)');
    }
    
    // Other sensors
    if (availableSensors.contains('humidity')) {
      metrics.add('Humidity (%)');
    }
    if (availableSensors.contains('co2')) {
      metrics.add('CO₂ (%)');
    }
    if (availableSensors.contains('o2')) {
      metrics.add('O₂ (%)');
    }
    if (availableSensors.contains('vibration')) {
      metrics.add('Vibration (RMS)');
    }
    if (availableSensors.contains('door')) {
      metrics.add('Door Status');
    }
    
    // Default to temperature if nothing else available
    if (metrics.isEmpty) {
      metrics.add('Temperature (°C)');
    }
    
    return metrics;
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
      'Door Status': const MetricConfig(key: 'doorStatus', unit: '', color: AppColors.secondary),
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
      
      case 'doorStatus':
        // Convert door status to numeric: 1 = open, 0 = closed (for graphing)
        final doorStatus = data['doorStatus']?.toString().toLowerCase();
        if (doorStatus == 'open') {
          return 1.0;
        } else if (doorStatus == 'closed') {
          return 0.0;
        }
        // Handle legacy door field (1 = closed, 0 = open)
        final door = data['door'];
        if (door != null) {
          return (door == 1 || door == '1') ? 0.0 : 1.0;
        }
        return 0.0;
      
      case 'humidity':
        return data['humidity']?.toDouble() ?? 0.0;
      
      case 'co2Percent':
        return data['co2Percent']?.toDouble() ?? data['co2']?.toDouble() ?? 0.0;
      
      case 'o2Percent':
        return data['o2Percent']?.toDouble() ?? data['o2']?.toDouble() ?? 0.0;
      
      case 'vibRms':
        return data['vibRms']?.toDouble() ?? 0.0;
      
      default:
        return data[metricKey]?.toDouble() ?? 0.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        // Check if organization has changed and reload data if needed
        final currentOrgId = authProvider.activeOrgId;
        if (currentOrgId != null && currentOrgId != _lastLoadedOrgId) {
          // Organization changed - reload data
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _lastLoadedOrgId = currentOrgId;
              _rtdbSource = RTDBSource(organizationId: currentOrgId);
              print('📊 DeviceDetailScreen: Organization changed to $currentOrgId, reloading data...');
              _loadTimeseriesData();
              _loadLatestTimeseriesData();
              _loadHealthMetrics();
            }
          });
        }
        
        return Scaffold(
          backgroundColor: context.themeBackground,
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
            const SizedBox(height: 20),
            _buildSnapshotsSection(),
          ],
        ),
      ),
        );
      },
    );
  }

  Widget _buildAppBarAction() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final canConfigure = authProvider.isOwner || authProvider.isAdmin;
        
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
          final canConfigure = authProvider.isOwner || authProvider.isAdmin;
          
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
            final canConfigure = authProvider.isOwner || authProvider.isAdmin;
            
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
            color: context.themeCardBackground,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.themeBorder.withOpacity(0.3)),
          ),
          child: Column(
            children: [
              _buildDataQualityIndicator(),
              Expanded(
                child: _selectedChartHeight == 'Expanded' || 
                       (_selectedChartHeight == 'Medium' && dataPoints > 100)
                    ? _buildInteractiveChart() // Use interactive for Expanded/large datasets
                    : _buildDeviceChart(),     // Use standard for Compact/small
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _buildRealStats(),
      ],
    );
  }

  Widget _buildSnapshotsSection() {
    final deviceId = widget.device.id;
    if (deviceId == null) {
      return const SizedBox.shrink();
    }

    return _InfoCard(
      icon: Icons.camera_alt_rounded,
      title: 'Device Snapshots',
      children: [
        const SizedBox(height: 20),
        StreamBuilder<List<DeviceSnapshot>>(
          stream: _rtdbSource.getSnapshotsStream(deviceId, limit: 10),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(32.0),
                  child: CircularProgressIndicator(),
                ),
              );
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    children: [
                      Icon(Icons.error_outline, color: AppColors.error, size: 48),
                      const SizedBox(height: 16),
                      Text(
                        'Error loading snapshots',
                        style: TextStyle(color: context.themeTextSecondary),
                      ),
                    ],
                  ),
                ),
              );
            }

            final snapshots = snapshot.data ?? [];

            if (snapshots.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    children: [
                      Icon(
                        Icons.camera_alt_outlined,
                        size: 48,
                        color: context.themeTextSecondary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No snapshots available',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: context.themeTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Snapshots will appear here when the ESP32-CAM captures images',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.themeTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            // Show latest snapshot prominently
            final latestSnapshot = snapshots.first;
            final otherSnapshots = snapshots.length > 1 ? snapshots.sublist(1) : [];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Latest snapshot (large)
                Text(
                  'Latest Snapshot',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.themeTextPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                _buildSnapshotCard(latestSnapshot, isLatest: true),
                if (otherSnapshots.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Recent Snapshots (${otherSnapshots.length})',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.themeTextPrimary,
                        ),
                      ),
                      if (snapshots.length > 10)
                        TextButton(
                          onPressed: () {
                            // TODO: Navigate to full gallery
                          },
                          child: Text(
                            'View All',
                            style: TextStyle(color: AppColors.primary),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Gallery grid
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 1,
                    ),
                    itemCount: otherSnapshots.length > 9 ? 9 : otherSnapshots.length,
                    itemBuilder: (context, index) {
                      return _buildSnapshotThumbnail(otherSnapshots[index]);
                    },
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildSnapshotCard(DeviceSnapshot snapshot, {bool isLatest = false}) {
    return GestureDetector(
      onTap: () {
        // TODO: Show full screen image viewer
        _showSnapshotDialog(snapshot);
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: context.themeBorder.withOpacity(0.3),
          ),
          boxShadow: [
            BoxShadow(
              color: context.isDarkMode
                  ? Colors.black.withOpacity(0.3)
                  : Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              // Image
              Image.network(
                isLatest
                    ? snapshot.getResizedUrl(width: 800, height: 600)
                    : snapshot.getThumbnailUrl(size: 400),
                width: double.infinity,
                height: isLatest ? 300 : 200,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    width: double.infinity,
                    height: isLatest ? 300 : 200,
                    color: context.themeCardBackground,
                    child: Center(
                      child: CircularProgressIndicator(
                        value: loadingProgress.expectedTotalBytes != null
                            ? loadingProgress.cumulativeBytesLoaded /
                                loadingProgress.expectedTotalBytes!
                            : null,
                      ),
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: double.infinity,
                    height: isLatest ? 300 : 200,
                    color: context.themeCardBackground,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.broken_image,
                          size: 48,
                          color: context.themeTextSecondary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Failed to load image',
                          style: TextStyle(
                            color: context.themeTextSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              // Overlay with timestamp
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.7),
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.access_time,
                        size: 14,
                        color: Colors.white.withOpacity(0.9),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _formatSnapshotTime(snapshot.dateTime),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (isLatest)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'LATEST',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSnapshotThumbnail(DeviceSnapshot snapshot) {
    return GestureDetector(
      onTap: () => _showSnapshotDialog(snapshot),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: context.themeBorder.withOpacity(0.3),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            children: [
              Image.network(
                snapshot.getThumbnailUrl(size: 200),
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    color: context.themeCardBackground,
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded /
                                  loadingProgress.expectedTotalBytes!
                              : null,
                        ),
                      ),
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color: context.themeCardBackground,
                    child: Icon(
                      Icons.broken_image,
                      size: 24,
                      color: context.themeTextSecondary,
                    ),
                  );
                },
              ),
              // Timestamp overlay
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.6),
                      ],
                    ),
                  ),
                  child: Text(
                    _formatSnapshotTime(snapshot.dateTime, short: true),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSnapshotDialog(DeviceSnapshot snapshot) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            // Full screen image
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.network(
                  snapshot.url,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Container(
                      width: double.infinity,
                      height: double.infinity,
                      color: Colors.black87,
                      child: Center(
                        child: CircularProgressIndicator(
                          value: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded /
                                  loadingProgress.expectedTotalBytes!
                              : null,
                          valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      width: double.infinity,
                      height: double.infinity,
                      color: Colors.black87,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.broken_image, color: Colors.white, size: 64),
                          const SizedBox(height: 16),
                          const Text(
                            'Failed to load image',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            // Close button
            Positioned(
              top: 16,
              right: 16,
              child: IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, color: Colors.white),
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            // Info bar at bottom
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.8),
                    ],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.access_time,
                          size: 16,
                          color: Colors.white.withOpacity(0.9),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatSnapshotTime(snapshot.dateTime),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.camera_alt,
                          size: 16,
                          color: Colors.white.withOpacity(0.9),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Captured by ESP32-CAM Snapshot Agent',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.8),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatSnapshotTime(DateTime dateTime, {bool short = false}) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 7) {
      return short
          ? '${dateTime.day}/${dateTime.month}'
          : '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
    } else if (difference.inDays > 0) {
      return short
          ? '${difference.inDays}d ago'
          : '${difference.inDays} day${difference.inDays > 1 ? 's' : ''} ago';
    } else if (difference.inHours > 0) {
      return short
          ? '${difference.inHours}h ago'
          : '${difference.inHours} hour${difference.inHours > 1 ? 's' : ''} ago';
    } else if (difference.inMinutes > 0) {
      return short
          ? '${difference.inMinutes}m ago'
          : '${difference.inMinutes} minute${difference.inMinutes > 1 ? 's' : ''} ago';
    } else {
      return short ? 'Just now' : 'Just now';
    }
  }

  Widget _buildLoadingIndicator() {
    return SizedBox(
      height: 200,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary)),
            const SizedBox(height: 8),
            Text(
              'Loading chart data...',
              style: TextStyle(color: context.themeTextSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SizedBox(
      height: 200,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.analytics_outlined, color: context.themeTextSecondary, size: 48),
            const SizedBox(height: 16),
            Text(
              'No chart data available',
              style: TextStyle(color: context.themeTextSecondary, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              'Wait for data collection to complete',
              style: TextStyle(color: context.themeTextSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGraphSizeControls() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: context.themeBackground.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.themeBorder.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.height, size: 16, color: context.themeTextSecondary),
          const SizedBox(width: 8),
          Text(
            'Chart Height:',
            style: TextStyle(
              fontSize: 12,
              color: context.themeTextSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          // Increased minimum height for visibility
          Flexible(child: _buildSizeButton('Compact', 160)),
          const SizedBox(width: 4),
          Flexible(child: _buildSizeButton('Medium', 200)),
          const SizedBox(width: 4),
          Flexible(child: _buildSizeButton('Expanded', 280)),
        ],
      ),
    );
  }

  Widget _buildSizeButton(String size, double height) {
    final isSelected = _selectedChartHeight == size;
    
    return GestureDetector(
      onTap: () => setState(() => _selectedChartHeight = size),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : context.themeBackground,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppColors.primary : context.themeBorder.withOpacity(0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Text(
          size,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            color: isSelected ? Colors.white : context.themeTextPrimary,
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
                  Icon(Icons.sensors_off_rounded, size: 48, color: context.themeTextSecondary.withOpacity(0.5)),
                  const SizedBox(height: 12),
                  Text(AppText.noLiveDataAvailable, style: TextStyle(color: context.themeTextSecondary)),
                  const SizedBox(height: 8),
                  Text(
                    'Checking timeseries data...',
                    style: TextStyle(color: context.themeTextSecondary, fontSize: 12),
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
              child: Icon(Icons.history, color: context.themeTextSecondary, size: 18),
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
                color: context.themeTextPrimary,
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
        }),
        if (allPredictions.length > 3)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '+ ${allPredictions.length - 3} more',
              style: TextStyle(
                fontSize: 12,
                color: context.themeTextSecondary,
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
                color: context.themeTextPrimary,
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
        }),
        if (_abnormalBehaviors.length > 3)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '+ ${_abnormalBehaviors.length - 3} more',
              style: TextStyle(
                fontSize: 12,
                color: context.themeTextSecondary,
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
    if (value == null) return context.themeTextSecondary;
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
    
    // IMPORTANT: Only apply filtering for Compact view
    if (_selectedChartHeight != 'Compact') {
      print('✅ No filtering needed for ${_selectedChartHeight} view');
      return data;
    }
    
    // Sort data by timestamp
    data.sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));
    
    // Calculate total time range
    final startTime = data.first['timestamp'] ?? 0;
    final endTime = data.last['timestamp'] ?? 0;
    final totalHours = (endTime - startTime) / (1000 * 60 * 60);
    final totalDays = totalHours / 24;
    
    print('📊 Data covers ${totalHours.toStringAsFixed(1)} hours (${totalDays.toStringAsFixed(1)} days)');
    
    // FIXED: Filter only for Compact view
    final double hoursPerPoint;
    
    if (totalHours <= 24) {
      // For 1 day: keep up to 96 points (1 per 15 minutes)
      hoursPerPoint = 0.25; // 15 minutes = 0.25 hours
    } else if (totalDays <= 3) {
      // For 3 days: keep up to 72 points (1 per hour)
      hoursPerPoint = 1.0; // 1 hour
    } else if (totalDays <= 7) {
      // For 7 days: keep up to 84 points (1 per 2 hours)
      hoursPerPoint = 2.0; // 2 hours
    } else if (totalDays <= 30) {
      // For 30 days: keep up to 60 points (1 per 12 hours)
      hoursPerPoint = 12.0; // 12 hours
    } else {
      // For longer: keep up to 60 points (1 per day)
      hoursPerPoint = 24.0; // 24 hours (1 day)
    }
    
    print('🎯 Compact view filtering: ${hoursPerPoint}h per point');
    
    // Apply time-based sampling
    final sampledData = _timeBasedSampling(data, hoursPerPoint);
    
    print('✅ Compact view filtering: ${data.length} → ${sampledData.length} points');
    return sampledData;
  }

  List<Map<String, dynamic>> _timeBasedSampling(
    List<Map<String, dynamic>> data, 
    double hoursPerPoint
  ) {
    if (data.length <= 1) return data;
    
    final sampledData = <Map<String, dynamic>>[];
    
    // Always include first point
    sampledData.add(data.first);
    
    int lastSampledTime = data.first['timestamp'] ?? 0;
    int intervalMs = (hoursPerPoint * 60 * 60 * 1000).round();
    
    for (int i = 1; i < data.length - 1; i++) {
      final currentTime = data[i]['timestamp'] ?? 0;
      final timeDiff = currentTime - lastSampledTime;
      
      if (timeDiff >= intervalMs) {
        sampledData.add(data[i]);
        lastSampledTime = currentTime;
      }
    }
    
    // Always include last point
    final lastDataPoint = data.last;
    if (sampledData.isEmpty || sampledData.last['timestamp'] != lastDataPoint['timestamp']) {
      sampledData.add(lastDataPoint);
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
              style: TextStyle(color: context.themeTextSecondary, fontSize: 13),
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
                  color: context.themeBackground,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.themeBorder.withOpacity(0.3)),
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
                            style: TextStyle(color: context.themeTextSecondary, fontSize: 12),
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
                            style: TextStyle(color: context.themeTextSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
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
    
    // Show actual time range
    final startTime = filteredData.isNotEmpty 
        ? DateTime.fromMillisecondsSinceEpoch(filteredData.first['timestamp'] ?? 0)
        : DateTime.now();
    final endTime = filteredData.isNotEmpty
        ? DateTime.fromMillisecondsSinceEpoch(filteredData.last['timestamp'] ?? 0)
        : DateTime.now();
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.themeBackground,
        border: Border(
          bottom: BorderSide(color: context.themeBorder.withOpacity(0.3)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, color: densityColor, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Data: $densityLevel • $dataPoints points',
                  style: TextStyle(
                    color: context.themeTextSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          // Only show filtering message for Compact view
          if (_selectedChartHeight == 'Compact' && reductionPercent > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Compact view: $reductionPercent% reduction for performance',
                style: TextStyle(
                  color: AppColors.info,
                  fontSize: 10,
                ),
              ),
            ),
          // Time range label
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${_formatDateTimeForRange(startTime)} - ${_formatDateTimeForRange(endTime)}',
              style: TextStyle(
                color: context.themeTextSecondary.withOpacity(0.8),
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTimeForRange(DateTime dateTime) {
    final now = DateTime.now();
    if (dateTime.year == now.year && dateTime.month == now.month && dateTime.day == now.day) {
      return 'Today ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
    }
    return '${dateTime.day}/${dateTime.month} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildDeviceChart() {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final spots = _prepareChartSpots(filteredData);
    
    if (spots.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.analytics_outlined, color: context.themeTextSecondary, size: 48),
            const SizedBox(height: 16),
            Text(
              'No chart data available',
              style: TextStyle(color: context.themeTextSecondary, fontSize: 16),
            ),
          ],
        ),
      );
    }

    final metricConfig = _getMetricConfig();
    final yAxisRange = _calculateYAxisRange(spots);
    
    // Get device temperature range for out-of-range area
    double? tempMin, tempMax;
    if (metricConfig.key == 'temperatureC' || 
        metricConfig.key == 'temperatureC_air' || 
        metricConfig.key == 'temperatureC_mass' ||
        metricConfig.key == 'temperatureF') {
      final deviceConfig = widget.device.config;
      if (deviceConfig != null && deviceConfig.tMin != 0 && deviceConfig.tMax != 0) {
        tempMin = deviceConfig.tMin;
        tempMax = deviceConfig.tMax;
      }
    }
    
    // FIX: For compact view, simplify the chart
    final isCompact = _selectedChartHeight == 'Compact';
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: LineChart(
        LineChartData(
          gridData: _buildEnhancedGridData(spots.length, isCompact: isCompact),
          titlesData: _buildTitlesData(metricConfig),
          borderData: FlBorderData(
            show: !isCompact, // Hide border in compact view for more space
            border: Border(
              left: BorderSide(color: context.themeBorder.withOpacity(0.3)),
              bottom: BorderSide(color: context.themeBorder.withOpacity(0.3)),
              top: BorderSide.none,
              right: BorderSide.none,
            ),
          ),
          minY: yAxisRange.min,
          maxY: yAxisRange.max,
          lineTouchData: isCompact 
              ? LineTouchData(enabled: false)
              : _buildLineTouchData(filteredData, metricConfig),
          lineBarsData: [
            _buildChartLineData(spots, metricConfig, isCompact: isCompact),
            // Only show out-of-range areas in expanded view
            if (!isCompact && tempMin != null && tempMax != null) 
              ..._buildOutOfRangeAreas(yAxisRange, tempMin, tempMax, spots.length),
          ],
          // Only show extra lines in expanded view
          extraLinesData: (!isCompact && tempMin != null && tempMax != null)
              ? ExtraLinesData(
                  horizontalLines: [
                    // Red line at max temperature
                    HorizontalLine(
                      y: tempMax,
                      color: AppColors.error.withOpacity(0.5),
                      strokeWidth: 2,
                      dashArray: [5, 5],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 8),
                        style: TextStyle(
                          color: AppColors.error,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        labelResolver: (line) => 'Max: ${tempMax!.toStringAsFixed(1)}°C',
                      ),
                    ),
                    // Red line at min temperature
                    HorizontalLine(
                      y: tempMin,
                      color: AppColors.error.withOpacity(0.5),
                      strokeWidth: 2,
                      dashArray: [5, 5],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 8),
                        style: TextStyle(
                          color: AppColors.error,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        labelResolver: (line) => 'Min: ${tempMin!.toStringAsFixed(1)}°C',
                      ),
                    ),
                  ],
                )
              : null,
        ),
      ),
    );
  }

  List<FlSpot> _prepareChartSpots(List<Map<String, dynamic>> filteredData) {
    final metricConfig = _getMetricConfig();
    
    if (filteredData.isEmpty) return [];
    
    final bool isDoorStatus = metricConfig.key == 'doorStatus';
    final isCompact = _selectedChartHeight == 'Compact';
    
    // For Medium/Expanded views, show all data points
    if (!isCompact) {
      return filteredData.asMap().entries.map((entry) {
        final index = entry.key;
        final dataPoint = entry.value;
        final value = _extractValue(dataPoint, metricConfig.key);
        // For door status, ensure clean 0 or 1 values
        final cleanValue = isDoorStatus 
            ? (value > 0.5 ? 1.0 : 0.0)
            : value;
        return FlSpot(index.toDouble(), cleanValue);
      }).toList();
    }
    
    // For Compact view, use optimization
    if (filteredData.length <= 50) {
      // Small dataset: show all points
      return filteredData.asMap().entries.map((entry) {
        final index = entry.key;
        final dataPoint = entry.value;
        final value = _extractValue(dataPoint, metricConfig.key);
        // For door status, ensure clean 0 or 1 values
        final cleanValue = isDoorStatus 
            ? (value > 0.5 ? 1.0 : 0.0)
            : value;
        return FlSpot(index.toDouble(), cleanValue);
      }).toList();
    }
    
    // For larger datasets in Compact view, use optimized rendering
    return _prepareOptimizedSpots(filteredData, metricConfig);
  }

  List<FlSpot> _prepareOptimizedSpots(List<Map<String, dynamic>> data, MetricConfig metricConfig) {
    final spots = <FlSpot>[];
    final bool isDoorStatus = metricConfig.key == 'doorStatus';
    
    // Use time-based compression
    final totalPoints = data.length;
    final compressionFactor = (totalPoints / 100).ceil(); // Target ~100 points
    
    for (int i = 0; i < totalPoints; i += compressionFactor) {
      if (i < totalPoints) {
        final value = _extractValue(data[i], metricConfig.key);
        // For door status, ensure clean 0 or 1 values
        final cleanValue = isDoorStatus 
            ? (value > 0.5 ? 1.0 : 0.0)
            : value;
        spots.add(FlSpot((i / compressionFactor).toDouble(), cleanValue));
      }
    }
    
    // Ensure last point is included
    if (spots.isEmpty || spots.last.x != (totalPoints - 1) / compressionFactor) {
      final lastValue = _extractValue(data.last, metricConfig.key);
      final cleanLastValue = isDoorStatus 
          ? (lastValue > 0.5 ? 1.0 : 0.0)
          : lastValue;
      spots.add(FlSpot(((totalPoints - 1) / compressionFactor).toDouble(), cleanLastValue));
    }
    
    return spots;
  }

  FlGridData _buildGridData() {
    return FlGridData(
      show: true,
      drawVerticalLine: true,
      drawHorizontalLine: true,
      getDrawingHorizontalLine: (value) {
        return FlLine(
          color: context.themeBorder.withOpacity(0.1),
          strokeWidth: 1,
        );
      },
      getDrawingVerticalLine: (value) {
        return FlLine(
          color: context.themeBorder.withOpacity(0.1),
          strokeWidth: 1,
        );
      },
    );
  }

  FlGridData _buildEnhancedGridData(int spotCount, {bool isCompact = false}) {
    final bool isHighDensity = spotCount > 100;
    final metricConfig = _getMetricConfig();
    final bool isDoorStatus = metricConfig.key == 'doorStatus';
    
    // Get device temperature range for grid line highlighting
    double? tempMin, tempMax;
    if (metricConfig.key == 'temperatureC' || 
        metricConfig.key == 'temperatureC_air' || 
        metricConfig.key == 'temperatureC_mass' ||
        metricConfig.key == 'temperatureF') {
      final deviceConfig = widget.device.config;
      if (deviceConfig != null && deviceConfig.tMin != 0 && deviceConfig.tMax != 0) {
        tempMin = deviceConfig.tMin;
        tempMax = deviceConfig.tMax;
      }
    }
    
    return FlGridData(
      show: !isCompact, // Hide grid in compact view
      drawVerticalLine: spotCount <= 50 && !isCompact,
      drawHorizontalLine: !isCompact,
      getDrawingHorizontalLine: (value) {
        // Special handling for door status
        if (isDoorStatus && ((value - 0).abs() < 0.01 || (value - 1).abs() < 0.01)) {
          final isOpen = (value - 1).abs() < 0.01;
          return FlLine(
            color: isOpen ? AppColors.error.withOpacity(0.3) : AppColors.success.withOpacity(0.3),
            strokeWidth: 1.5,
          );
        }
        
        // Highlight temperature range boundaries
        if (tempMin != null && (value - tempMin).abs() < 0.5) {
          return FlLine(
            color: AppColors.error.withOpacity(0.4),
            strokeWidth: 2,
            dashArray: [5, 5],
          );
        }
        if (tempMax != null && (value - tempMax).abs() < 0.5) {
          return FlLine(
            color: AppColors.error.withOpacity(0.4),
            strokeWidth: 2,
            dashArray: [5, 5],
          );
        }
        
        // For other metrics, show fewer grid lines for cleaner look
        return FlLine(
          color: context.themeBorder.withOpacity(0.1),
          strokeWidth: 0.5,
        );
      },
      getDrawingVerticalLine: (value) {
        // Show fewer vertical lines for cleaner look
        return FlLine(
          color: context.themeBorder.withOpacity(0.05),
          strokeWidth: 0.3,
        );
      },
      horizontalInterval: isDoorStatus ? 1.0 : _calculateYAxisInterval(metricConfig) / 2,
      verticalInterval: spotCount <= 50 ? 1.0 : (spotCount / 10).ceilToDouble(),
    );
  }

  FlTitlesData _buildTitlesData(MetricConfig metricConfig) {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final isCompact = _selectedChartHeight == 'Compact';
    final isExpanded = _selectedChartHeight == 'Expanded';
    
    return FlTitlesData(
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: _calculateYAxisInterval(metricConfig),
          reservedSize: isCompact ? 50 : 40,
          getTitlesWidget: (value, meta) {
            // Better door status labels with clearer positioning
            if (metricConfig.key == 'doorStatus') {
              // Show labels at exact 0 and 1 positions
              if ((value - 0).abs() < 0.1 || (value - 1).abs() < 0.1) {
                final isOpen = (value - 1).abs() < 0.1;
                final label = isOpen ? 'OPEN' : 'CLOSED';
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isOpen ? AppColors.error : AppColors.success,
                      fontSize: isCompact ? 9 : 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }
              return const SizedBox();
            }
            
            // Regular numeric labels for other metrics
            return Text(
              '${value.toStringAsFixed(1)}${metricConfig.unit}',
              style: TextStyle(
                color: context.themeTextSecondary,
                fontSize: isCompact ? 9 : 11,
                fontWeight: FontWeight.w500,
              ),
            );
          },
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: isCompact ? 45 : 30,
          interval: _calculateXAxisInterval(filteredData),
          getTitlesWidget: (value, meta) {
            // For Medium/Expanded views, show minimal labels (only first and last)
            if (!isCompact) {
              final index = (value * _getXAxisScalingFactor(filteredData.length)).round();
              
              if (index >= 0 && index < filteredData.length) {
                final timestamp = DateTime.fromMillisecondsSinceEpoch(
                  filteredData[index]['timestamp'] ?? 0,
                );
                
                // Only show first and last labels for Medium/Expanded
                final isFirst = index == 0;
                final isLast = index == filteredData.length - 1;
                
                // Also show a few strategic labels for longer time ranges
                final startTime = DateTime.fromMillisecondsSinceEpoch(
                  filteredData.first['timestamp'] ?? 0,
                );
                final endTime = DateTime.fromMillisecondsSinceEpoch(
                  filteredData.last['timestamp'] ?? 0,
                );
                final totalHours = endTime.difference(startTime).inHours;
                
                // For longer time ranges, show some middle labels
                final bool showMiddleLabel = totalHours > 24 && 
                    _shouldShowMiddleLabel(index, timestamp, filteredData);
                
                if (isFirst || isLast || showMiddleLabel) {
                  final label = _formatMinimalXAxisLabel(timestamp, filteredData, 
                      isFirst: isFirst, isLast: isLast);
                  
                  return Text(
                    label,
                    style: TextStyle(
                      color: context.themeTextPrimary,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  );
                }
              }
              return const SizedBox();
            }
            
            // For Compact view, use existing logic
            final index = (value * _getXAxisScalingFactor(filteredData.length)).round();
            
            if (index >= 0 && index < filteredData.length) {
              final timestamp = DateTime.fromMillisecondsSinceEpoch(
                filteredData[index]['timestamp'] ?? 0,
              );
              
              // FIXED: Always show first and last labels with better logic
              final isFirst = index == 0;
              final isLast = index == filteredData.length - 1;
              final isSignificant = _isSignificantXAxisLabel(index, timestamp, filteredData);
              
              // Show label if it's significant OR first OR last
              if (isFirst || isLast || isSignificant) {
                final label = _formatXAxisLabel(timestamp, filteredData, isFirst: isFirst, isLast: isLast);
                
                // Check if label contains newline (for multi-line format)
                if (label.contains('\n')) {
                  final parts = label.split('\n');
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        parts[0],
                        style: TextStyle(
                          color: context.themeTextPrimary,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        parts[1],
                        style: TextStyle(
                          color: context.themeTextSecondary,
                          fontSize: 8,
                        ),
                      ),
                    ],
                  );
                }
                
                return Text(
                  label,
                  style: TextStyle(
                    color: context.themeTextPrimary,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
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

  double _calculateXAxisInterval(List<Map<String, dynamic>> filteredData) {
    if (filteredData.isEmpty) return 1.0;
    
    final startTime = DateTime.fromMillisecondsSinceEpoch(filteredData.first['timestamp'] ?? 0);
    final endTime = DateTime.fromMillisecondsSinceEpoch(filteredData.last['timestamp'] ?? 0);
    final totalHours = endTime.difference(startTime).inHours;
    final totalDays = totalHours / 24;
    
    // Calculate interval based on time range
    if (totalHours <= 24) {
      // For 1 day: show every 4-6 hours
      return (filteredData.length / 6).ceilToDouble();
    } else if (totalDays <= 7) {
      // For 7 days: show every day
      return (filteredData.length / 7).ceilToDouble();
    } else if (totalDays <= 30) {
      // For 30 days: show every 3-5 days
      return (filteredData.length / 10).ceilToDouble();
    } else {
      // For longer ranges: show fewer labels
      return (filteredData.length / 15).ceilToDouble();
    }
  }

  double _getXAxisScalingFactor(int dataPoints) {
    if (dataPoints <= 100) return 1.0;
    return dataPoints / 100.0;
  }

  bool _isSignificantXAxisLabel(int index, DateTime timestamp, List<Map<String, dynamic>> filteredData) {
    if (filteredData.isEmpty || filteredData.length <= 10) {
      // For very few points, show all labels
      return true;
    }
    
    final startTime = DateTime.fromMillisecondsSinceEpoch(filteredData.first['timestamp'] ?? 0);
    final endTime = DateTime.fromMillisecondsSinceEpoch(filteredData.last['timestamp'] ?? 0);
    final totalHours = endTime.difference(startTime).inHours;
    final totalDays = totalHours / 24;
    
    // For 3-day data (72 hours), show logical intervals
    if (totalHours <= 24) {
      // Show every 4 hours for 1 day data
      return timestamp.hour % 4 == 0 && timestamp.minute == 0;
    } else if (totalDays <= 3) {
      // For 3 days, show: 
      // - Each day at midnight (or first point of day)
      // - Middle of each day at 12:00
      final isMidnight = timestamp.hour == 0 && timestamp.minute == 0;
      final isNoon = timestamp.hour == 12 && timestamp.minute == 0;
      final isDayChange = index > 0 && 
                         DateTime.fromMillisecondsSinceEpoch(filteredData[index - 1]['timestamp'] ?? 0).day != timestamp.day;
      
      return isMidnight || isNoon || isDayChange;
    } else if (totalDays <= 7) {
      // Show once per day
      return index > 0 && 
             DateTime.fromMillisecondsSinceEpoch(filteredData[index - 1]['timestamp'] ?? 0).day != timestamp.day;
    } else if (totalDays <= 30) {
      // Show every 3 days
      if (index == 0) return true;
      final prevTimestamp = DateTime.fromMillisecondsSinceEpoch(filteredData[index - 1]['timestamp'] ?? 0);
      final daysDiff = timestamp.day - prevTimestamp.day;
      return daysDiff >= 3 || timestamp.month != prevTimestamp.month;
    }
    
    // Default: show every ~10th point
    return index % 10 == 0;
  }

  String _formatXAxisLabel(DateTime timestamp, List<Map<String, dynamic>> filteredData, {bool isFirst = false, bool isLast = false}) {
    if (filteredData.isEmpty) return '';
    
    final startTime = DateTime.fromMillisecondsSinceEpoch(filteredData.first['timestamp'] ?? 0);
    final endTime = DateTime.fromMillisecondsSinceEpoch(filteredData.last['timestamp'] ?? 0);
    final totalHours = endTime.difference(startTime).inHours;
    final totalDays = totalHours / 24;
    
    // IMPROVED: Better time formatting based on actual time range
    if (totalHours <= 24) {
      // For 1 day or less: show hour:minute
      return '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
    } else if (totalDays <= 7) {
      // For up to 7 days: show day name with date underneath
      final dayName = _getDayName(timestamp.weekday);
      final date = '${timestamp.day}/${timestamp.month}';
      return '$dayName\n$date';
    } else if (totalDays <= 30) {
      // For up to 30 days: show day name with date underneath
      final dayName = _getDayName(timestamp.weekday);
      final date = '${timestamp.day}/${timestamp.month}';
      return '$dayName\n$date';
    } else {
      // For longer ranges: show month/day with year if needed
      final now = DateTime.now();
      if (timestamp.year != now.year) {
        return '${timestamp.month}/${timestamp.day}/${timestamp.year.toString().substring(2)}';
      }
      return '${timestamp.month}/${timestamp.day}';
    }
  }

  String _getShortDayName(int weekday) {
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return days[weekday - 1];
  }

  String _getDayName(int weekday) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[weekday - 1];
  }

  String _getMonthName(int month) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 
                    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return months[month - 1];
  }

  bool _shouldShowMiddleLabel(int index, DateTime timestamp, List<Map<String, dynamic>> filteredData) {
    if (filteredData.isEmpty || filteredData.length <= 20) {
      return false;
    }
    
    final startTime = DateTime.fromMillisecondsSinceEpoch(filteredData.first['timestamp'] ?? 0);
    final endTime = DateTime.fromMillisecondsSinceEpoch(filteredData.last['timestamp'] ?? 0);
    final totalHours = endTime.difference(startTime).inHours;
    
    if (totalHours <= 24) {
      // For 1 day, show labels every 6 hours
      return timestamp.hour % 6 == 0 && timestamp.minute == 0;
    } else if (totalHours <= 72) {
      // For 3 days, show once per day at noon
      return timestamp.hour == 12 && timestamp.minute == 0;
    } else if (totalHours <= 168) {
      // For 7 days, show every other day
      return index % (filteredData.length ~/ 4) == 0;
    }
    
    // For longer ranges, show every 25% of data
    return index % (filteredData.length ~/ 4) == 0;
  }

  String _formatMinimalXAxisLabel(DateTime timestamp, List<Map<String, dynamic>> filteredData, 
      {bool isFirst = false, bool isLast = false}) {
    if (filteredData.isEmpty) return '';
    
    final startTime = DateTime.fromMillisecondsSinceEpoch(filteredData.first['timestamp'] ?? 0);
    final endTime = DateTime.fromMillisecondsSinceEpoch(filteredData.last['timestamp'] ?? 0);
    final totalHours = endTime.difference(startTime).inHours;
    final totalDays = totalHours / 24;
    
    if (isFirst || isLast) {
      // For first and last labels, show date and time
      if (totalHours <= 24) {
        return '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
      } else if (totalDays <= 3) {
        final dayName = _getDayName(timestamp.weekday);
        final time = '${timestamp.hour.toString().padLeft(2, '0')}h';
        return '$dayName $time';
      } else {
        return '${timestamp.day}/${timestamp.month}';
      }
    } else {
      // For middle labels, show simpler format
      if (totalHours <= 24) {
        return '${timestamp.hour}h';
      } else if (totalDays <= 3) {
        return _getDayName(timestamp.weekday);
      } else {
        return '${timestamp.day}';
      }
    }
  }

  LineTouchData _buildLineTouchData(List<Map<String, dynamic>> filteredData, MetricConfig metricConfig) {
    return LineTouchData(
      enabled: true,
      touchTooltipData: LineTouchTooltipData(
        getTooltipColor: (touchedSpot) => context.themeBackground,
        tooltipRoundedRadius: 8,
        tooltipPadding: const EdgeInsets.all(12),
        tooltipBorder: BorderSide(color: context.themeBorder, width: 1),
        getTooltipItems: (List<LineBarSpot> touchedSpots) {
          return touchedSpots.map((LineBarSpot touchedSpot) {
            final index = (touchedSpot.x).round();
            if (index >= 0 && index < filteredData.length) {
              final dataPoint = filteredData[index];
              final timestamp = DateTime.fromMillisecondsSinceEpoch(
                dataPoint['timestamp'] ?? 0,
              );
              final value = touchedSpot.y;
              
              // Format date and time
              final dateStr = '${timestamp.day}/${timestamp.month}/${timestamp.year}';
              final timeStr = '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
              
              // Format value based on metric type
              String valueStr;
              if (metricConfig.key == 'doorStatus') {
                valueStr = value > 0.5 ? 'Open' : 'Closed';
              } else {
                valueStr = value.toStringAsFixed(metricConfig.unit == '°C' ? 1 : 2);
              }
              
              return LineTooltipItem(
                '$dateStr $timeStr\n${_selectedMetric}: $valueStr${metricConfig.unit}',
                TextStyle(
                  color: context.themeTextPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              );
            }
            return null;
          }).where((item) => item != null).toList();
        },
      ),
      touchSpotThreshold: 50,
    );
  }

  List<LineChartBarData> _buildOutOfRangeAreas(({double min, double max}) yAxisRange, double tempMin, double tempMax, int spotCount) {
    final areas = <LineChartBarData>[];
    final maxX = (spotCount - 1).toDouble();
    
    // Create red area above max temperature
    if (tempMax < yAxisRange.max) {
      // Create spots spanning from min to max X, at max temperature
      final maxSpots = <FlSpot>[
        FlSpot(0, tempMax),
        FlSpot(maxX, tempMax),
      ];
      
      areas.add(
        LineChartBarData(
          spots: maxSpots,
          isCurved: false,
          color: Colors.transparent,
          barWidth: 0,
          dotData: const FlDotData(show: false),
          aboveBarData: BarAreaData(
            show: true,
            color: AppColors.error.withOpacity(0.15),
          ),
        ),
      );
    }
    
    // Create red area below min temperature
    if (tempMin > yAxisRange.min) {
      // Create spots spanning from min to max X, at min temperature
      final minSpots = <FlSpot>[
        FlSpot(0, tempMin),
        FlSpot(maxX, tempMin),
      ];
      
      areas.add(
        LineChartBarData(
          spots: minSpots,
          isCurved: false,
          color: Colors.transparent,
          barWidth: 0,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(
            show: true,
            color: AppColors.error.withOpacity(0.15),
          ),
        ),
      );
    }
    
    return areas;
  }

  LineChartBarData _buildChartLineData(List<FlSpot> spots, MetricConfig metricConfig, {bool isCompact = false}) {
    final bool isHighDensity = spots.length > 100;
    final bool isDoorStatus = metricConfig.key == 'doorStatus';
    
    // IMPROVED: Simplified styling for compact view
    final double barWidth = isCompact ? 2.0 : (isDoorStatus ? 4.0 : (isHighDensity ? 1.5 : 2.5));
    final bool isCurved = !isHighDensity && !isDoorStatus && !isCompact;
    final bool showArea = !isCompact && spots.length <= 100 && !isDoorStatus;
    
    // Get device temperature range for out-of-range detection
    double? tempMin, tempMax;
    if (metricConfig.key == 'temperatureC' || 
        metricConfig.key == 'temperatureC_air' || 
        metricConfig.key == 'temperatureC_mass' ||
        metricConfig.key == 'temperatureF') {
      final deviceConfig = widget.device.config;
      if (deviceConfig != null && deviceConfig.tMin != 0 && deviceConfig.tMax != 0) {
        tempMin = deviceConfig.tMin;
        tempMax = deviceConfig.tMax;
      }
    }
    
    return LineChartBarData(
      spots: spots,
      isCurved: isCurved,
      curveSmoothness: 0.3,
      color: metricConfig.color,
      barWidth: barWidth,
      isStrokeCapRound: true,
      dotData: FlDotData(
        show: !isCompact && spots.length <= 30 && !isDoorStatus, // Hide dots in compact view
        getDotPainter: (spot, percent, barData, index) {
          // For door status, show dots at state changes
          if (isDoorStatus && !isCompact) {
            final prevY = index > 0 ? barData.spots[index - 1].y : spot.y;
            
            // Show dot if door status changes
            if ((spot.y - prevY).abs() > 0.1) {
              return FlDotCirclePainter(
                radius: 5,
                color: (spot.y - 1).abs() < 0.1 ? AppColors.error : AppColors.success,
                strokeWidth: 2,
                strokeColor: Colors.white,
              );
            }
            return FlDotCirclePainter(radius: 0);
          }
          
          // For temperature, highlight out-of-range values in red
          if (!isCompact && tempMin != null && tempMax != null) {
            if (spot.y < tempMin || spot.y > tempMax) {
              return FlDotCirclePainter(
                radius: 5,
                color: AppColors.error,
                strokeWidth: 2,
                strokeColor: Colors.white,
              );
            }
          }
          
          // For other metrics, show dots at key points
          final shouldShow = index == 0 || 
                            index == barData.spots.length - 1 || 
                            index % 10 == 0;
          
          if (shouldShow && !isCompact) {
            return FlDotCirclePainter(
              radius: 3,
              color: metricConfig.color,
              strokeWidth: 1,
              strokeColor: Colors.white,
            );
          }
          return FlDotCirclePainter(radius: 0);
        },
      ),
      belowBarData: BarAreaData(
        show: showArea,
        gradient: LinearGradient(
          colors: [
            metricConfig.color.withOpacity(0.2),
            metricConfig.color.withOpacity(0.05),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      // Add subtle shadow for depth (but not in compact view)
      shadow: (isCompact || isHighDensity || isDoorStatus) 
          ? const Shadow(color: Colors.transparent)
          : Shadow(
              color: metricConfig.color.withOpacity(0.15),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
    );
  }

  // Add this method for large chart view - shows all data points without scrolling
  Widget _buildInteractiveChart() {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final spots = _prepareChartSpots(filteredData);
    
    if (spots.isEmpty) {
      return _buildEmptyState();
    }

    final metricConfig = _getMetricConfig();
    final yAxisRange = _calculateYAxisRange(spots);
    final bool isDoorStatus = metricConfig.key == 'doorStatus';
    final isHighDensity = spots.length > 200;
    
    // Get device temperature range for out-of-range area
    double? tempMin, tempMax;
    if (metricConfig.key == 'temperatureC' || 
        metricConfig.key == 'temperatureC_air' || 
        metricConfig.key == 'temperatureC_mass' ||
        metricConfig.key == 'temperatureF') {
      final deviceConfig = widget.device.config;
      if (deviceConfig != null && deviceConfig.tMin != 0 && deviceConfig.tMax != 0) {
        tempMin = deviceConfig.tMin;
        tempMax = deviceConfig.tMax;
      }
    }
    
    // For very dense data, use thinner lines and curves for smoother appearance
    final lineWidth = isDoorStatus 
        ? 4.0 
        : (isHighDensity ? 1.5 : 2.5);
    final useCurves = !isDoorStatus && !isHighDensity;
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: LineChart(
        LineChartData(
          gridData: _buildEnhancedGridData(spots.length, isCompact: false),
          titlesData: _buildTitlesData(metricConfig),
          borderData: FlBorderData(
            show: true,
            border: Border(
              left: BorderSide(color: context.themeBorder.withOpacity(0.3)),
              bottom: BorderSide(color: context.themeBorder.withOpacity(0.3)),
              top: BorderSide.none,
              right: BorderSide.none,
            ),
          ),
          minY: yAxisRange.min,
          maxY: yAxisRange.max,
          lineTouchData: _buildLineTouchData(filteredData, metricConfig),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: useCurves,
              curveSmoothness: useCurves ? 0.3 : 0.0,
              color: metricConfig.color,
              barWidth: lineWidth,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: false, // Hide dots for dense data - smoother appearance
              ),
              belowBarData: BarAreaData(
                show: !isDoorStatus && !isHighDensity && spots.length <= 100,
                gradient: LinearGradient(
                  colors: [
                    metricConfig.color.withOpacity(0.2),
                    metricConfig.color.withOpacity(0.05),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            // Show out-of-range areas
            if (tempMin != null && tempMax != null) 
              ..._buildOutOfRangeAreas(yAxisRange, tempMin, tempMax, spots.length),
          ],
          // Show temperature range lines
          extraLinesData: tempMin != null && tempMax != null
              ? ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: tempMax,
                      color: AppColors.error.withOpacity(0.5),
                      strokeWidth: 2,
                      dashArray: [5, 5],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 8),
                        style: TextStyle(
                          color: AppColors.error,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        labelResolver: (line) => 'Max: ${tempMax!.toStringAsFixed(1)}°C',
                      ),
                    ),
                    HorizontalLine(
                      y: tempMin,
                      color: AppColors.error.withOpacity(0.5),
                      strokeWidth: 2,
                      dashArray: [5, 5],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 8),
                        style: TextStyle(
                          color: AppColors.error,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        labelResolver: (line) => 'Min: ${tempMin!.toStringAsFixed(1)}°C',
                      ),
                    ),
                  ],
                )
              : null,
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
              style: TextStyle(color: context.themeTextSecondary, fontSize: 14),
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
            child: Text('Cancel', style: TextStyle(color: context.themeTextSecondary)),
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
    'Compact' => 160,  // Increased from 120
    'Expanded' => 280, // Increased from 240
    _ => 200,          // Increased from 180
  };

  Widget _buildRealStats() {
    final filteredData = _applySmartIntervalFilter(_timeseriesData);
    final metricConfig = _getMetricConfig();
    
    // Don't show min/max/avg for door status (it's just open/closed)
    if (metricConfig.key == 'doorStatus') {
      // Show door status summary instead
      final openCount = filteredData.where((entry) {
        final value = _extractValue(entry, metricConfig.key);
        return value > 0.5;
      }).length;
      
      final totalCount = filteredData.length;
      final openPercentage = totalCount > 0 ? (openCount / totalCount * 100).toInt() : 0;
      
      return Row(
        children: [
          Expanded(child: _buildStat('Open', '$openCount times', '', AppColors.error)),
          Expanded(child: _buildStat('Duration', '$openPercentage%', '', AppColors.warning)),
          Expanded(child: _buildStat('Total', '$totalCount samples', '', AppColors.info)),
        ],
      );
    }
    
    final values = filteredData.map((entry) => _extractValue(entry, metricConfig.key)).toList();
    
    if (values.isEmpty) return const SizedBox.shrink();
    
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final avg = values.reduce((a, b) => a + b) / values.length;
    
    // Calculate standard deviation for temperature stability
    final variance = values.map((v) => (v - avg) * (v - avg)).reduce((a, b) => a + b) / values.length;
    final stdDev = sqrt(variance);
    
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _buildStat('Min', min.toStringAsFixed(1), metricConfig.unit, AppColors.success)),
            Expanded(child: _buildStat('Max', max.toStringAsFixed(1), metricConfig.unit, AppColors.error)),
            Expanded(child: _buildStat('Avg', avg.toStringAsFixed(1), metricConfig.unit, AppColors.info)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildStat(
                'Stability', 
                stdDev.toStringAsFixed(2), 
                metricConfig.unit, 
                stdDev < 2 ? AppColors.success : AppColors.warning
              ),
            ),
            Expanded(
              child: _buildStat(
                'Range', 
                (max - min).toStringAsFixed(1), 
                metricConfig.unit, 
                (max - min) < 10 ? AppColors.success : AppColors.warning
              ),
            ),
          ],
        ),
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
          Text(label, style: TextStyle(fontSize: 11, color: context.themeTextSecondary)),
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
                  color: context.themeTextSecondary,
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
                    color: context.themeTextSecondary,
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

  void _showSnapshotSetupDialog() {
    showDialog(
      context: context,
      builder: (context) => SnapshotSetupDialog(device: widget.device),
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
              _buildSnapshotChip(),
              _buildQuickConfigChip('Full Config', Icons.settings_rounded, () => _navigateToDeviceConfig()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSnapshotChip() {
    final deviceId = widget.device.id;
    if (deviceId == null) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<List<DeviceSnapshot>>(
      stream: _rtdbSource.getSnapshotsStream(deviceId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          // Show setup button while loading
          return _buildQuickConfigChip(
            'Setup Snapshot',
            Icons.camera_alt_rounded,
            () => _showSnapshotSetupDialog(),
          );
        }

        final snapshots = snapshot.data ?? [];
        final hasSnapshots = snapshots.isNotEmpty;
        final count = snapshots.length;
        
        if (hasSnapshots) {
          // View Snapshots button with count
          return _buildQuickConfigChip(
            'View Snapshots${count > 0 ? ' ($count)' : ''}',
            Icons.camera_alt_rounded,
            () {
              // Scroll to snapshots section - it's already visible on the same screen
              Future.delayed(const Duration(milliseconds: 100), () {
                final scrollController = PrimaryScrollController.of(context);
                if (scrollController != null && scrollController.hasClients) {
                  scrollController.animateTo(
                    scrollController.position.maxScrollExtent,
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeInOut,
                  );
                }
              });
            },
          );
        } else {
          // Setup Snapshot button
          return _buildQuickConfigChip(
            'Setup Snapshot',
            Icons.camera_alt_rounded,
            () => _showSnapshotSetupDialog(),
          );
        }
      },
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
                style: TextStyle(color: context.themeTextSecondary, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: TextStyle(color: context.themeTextSecondary)),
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
      await deviceProvider.updateDeviceField(widget.device.id, field, value);
      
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
    
    final metricConfig = _getMetricConfig();
    
    // Special handling for door status: fixed range with clear separation
    if (metricConfig.key == 'doorStatus') {
      return (min: -0.5, max: 1.5); // More padding to make 0 and 1 clearly visible
    }
    
    // For temperature metrics, use device-specific range from config
    if (metricConfig.key == 'temperatureC' || 
        metricConfig.key == 'temperatureC_air' || 
        metricConfig.key == 'temperatureC_mass' ||
        metricConfig.key == 'temperatureF') {
      final deviceConfig = widget.device.config;
      if (deviceConfig != null && deviceConfig.tMin != 0 && deviceConfig.tMax != 0) {
        // Use device config range with some padding
        final range = deviceConfig.tMax - deviceConfig.tMin;
        final padding = range * 0.1; // 10% padding
        return (min: deviceConfig.tMin - padding, max: deviceConfig.tMax + padding);
      }
    }
    
    // For other metrics, calculate from data
    final values = spots.map((s) => s.y).toList();
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    
    // Add dynamic padding based on data range
    final range = maxValue - minValue;
    final padding = range > 0 ? range * 0.15 : 1.0; // 15% padding or 1 unit
    
    return (min: minValue - padding, max: maxValue + padding);
  }

  double _calculateYAxisInterval(MetricConfig metricConfig) {
    if (_timeseriesData.isEmpty) {
      // Default intervals based on metric type - SUPER COMPACT
      return switch (metricConfig.key) {
        'temperatureC' || 'temperatureC_air' || 'temperatureC_mass' || 'temperatureF' => 20.0,  // 20° intervals
        'humidity' => 25.0,  // 25% intervals
        'co2Percent' || 'o2Percent' => 10.0,  // 10% intervals
        'vibRms' => 2.0,  // 2g intervals
        'doorStatus' => 1.0,  // Door status: 0 or 1
        _ => 20.0,
      };
    }
    
    // For door status, use fixed range 0-1
    if (metricConfig.key == 'doorStatus') {
      return 1.0;
    }
    
    final values = _timeseriesData.map((data) => _extractValue(data, metricConfig.key)).where((value) => value != 0.0).toList();
    
    if (values.isEmpty) {
      return switch (metricConfig.key) {
        'temperatureC' || 'temperatureC_air' || 'temperatureC_mass' || 'temperatureF' => 20.0,
        'humidity' => 25.0,
        'co2Percent' || 'o2Percent' => 10.0,
        'vibRms' => 2.0,
        'doorStatus' => 1.0,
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
      if (interval <= 5) {
        interval = 5.0;
      } else if (interval <= 10) interval = 10.0;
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
    required this.icon,
    required this.title,
    this.trailing,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.themeCardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.themeBorder.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: context.isDarkMode ? Colors.black.withOpacity(0.3) : Colors.black.withOpacity(0.05),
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
                Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: context.themeTextPrimary)),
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
              style: TextStyle(fontWeight: FontWeight.w500, color: context.themeTextSecondary),
            ),
          ),
          Expanded(child: Text(value, style: TextStyle(fontWeight: FontWeight.w600, color: context.themeTextPrimary))),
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
        border: Border.all(color: context.themeBorder.withOpacity(0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            icon: Icon(Icons.keyboard_arrow_down_rounded, color: context.themeTextSecondary),
            items: items.map((item) {
              if (item is String) {
                return DropdownMenuItem(
                  value: item,
                  child: Text(item, style: TextStyle(color: context.themeTextPrimary)),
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