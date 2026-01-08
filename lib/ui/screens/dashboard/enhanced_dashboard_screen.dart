import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_text.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';
import '../../../data/models/device_model.dart';
import '../../../data/models/alert_model.dart';
import '../../../services/global_interval_service.dart';
import '../../../data/sources/rtdb_source.dart';
import '../auth/login_screen.dart';
import '../owner/owner_management_screen.dart';
import '../device_detail/device_detail_screen.dart';
import '../logs/logs_screen.dart';
import '../tech/tech_setup_requests_screen.dart';
import '../maintenance/maintenance_screen.dart';
import '../settings/settings_screen.dart';
import '../organization/organizations_homepage.dart';
import '../../../services/maintenance_service.dart';

class EnhancedDashboardScreen extends StatefulWidget {
  const EnhancedDashboardScreen({super.key});

  @override
  State<EnhancedDashboardScreen> createState() => _EnhancedDashboardScreenState();
}

class _EnhancedDashboardScreenState extends State<EnhancedDashboardScreen> {
  String _selectedMetric = 'Temperature (°C)';
  String? _selectedDeviceId; // Changed to device ID instead of name
  List<Map<String, dynamic>> _timeseriesData = [];
  bool _isLoadingTimeseries = false;
  
  // Auto-refresh timer for live data
  Timer? _refreshTimer;
  final GlobalIntervalService _globalIntervalService = GlobalIntervalService();
  
  // Maintenance count for tech users
  int _pendingMaintenanceCount = 0;
  StreamSubscription<List<Map<String, dynamic>>>? _maintenanceSubscription;

  @override
  void initState() {
    super.initState();
    // Set organization ID for GlobalIntervalService
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    _globalIntervalService.setOrganizationId(authProvider.activeOrgId);
    _initializeDeviceSelection();
    _startAutoRefresh();
    _startMaintenanceCountListener();
  }
  
  void _startMaintenanceCountListener() {
    // Listen for maintenance count updates for tech users
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final user = authProvider.user;
      
      if (authProvider.isTech) {
        final techName = user?.displayName.isNotEmpty == true ? user?.displayName : user?.email;
        _maintenanceSubscription?.cancel();
        _maintenanceSubscription = MaintenanceService.getMaintenance(
          organizationId: authProvider.activeOrgId,
          statusFilter: 'all',
          assignedTo: techName,
        ).listen((maintenances) {
          final pendingCount = maintenances.where((m) {
            final status = m['status'] ?? 'unknown';
            return status != 'completed';
          }).length;
          
          if (mounted) {
            setState(() {
              _pendingMaintenanceCount = pendingCount;
            });
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _maintenanceSubscription?.cancel();
    super.dispose();
  }

  void _initializeDeviceSelection() {
    // Initialize with first available device that has liveData
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final devicesWithLiveData = _getDevicesWithLiveData(deviceProvider.devices);
      
      if (devicesWithLiveData.isNotEmpty && _selectedDeviceId == null) {
        setState(() {
          _selectedDeviceId = devicesWithLiveData.first.id;
          _selectedMetric = _getAvailableMetrics(devicesWithLiveData.first).first;
        });
        _loadTimeseriesData();
      }
    });
  }

  void _startAutoRefresh() async {
    // Use global interval service (device config overrides personal settings)
    final refreshInterval = await _globalIntervalService.getEffectiveRefreshInterval();
    _refreshTimer = Timer.periodic(Duration(seconds: refreshInterval), (timer) {
      if (mounted) {
        _loadTimeseriesData();
      }
    });
  }

  Future<void> _loadTimeseriesData() async {
    if (_selectedDeviceId == null) return;
    
    setState(() => _isLoadingTimeseries = true);

    try {
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      
      // Smart live tracking: Start from now and go back to find available data
      final now = DateTime.now();
      final oneHourAgo = now.subtract(const Duration(hours: 1));
      final twoHoursAgo = now.subtract(const Duration(hours: 2));
      
      // First try to get the last hour of data
      var data = await deviceProvider.getTimeseriesData(_selectedDeviceId!, oneHourAgo, now);
      
      // If no recent data, try getting data from last 2 hours
      if (data.isEmpty) {
        data = await deviceProvider.getTimeseriesData(_selectedDeviceId!, twoHoursAgo, now);
      }
      
      // If still no data, try getting any available data from today
      if (data.isEmpty) {
        final todayStart = DateTime(now.year, now.month, now.day);
        data = await deviceProvider.getTimeseriesData(_selectedDeviceId!, todayStart, now);
      }
      
      // If still no data, try getting all available data within last 24 hours
      if (data.isEmpty) {
        final yesterday = now.subtract(const Duration(hours: 24));
        data = await deviceProvider.getTimeseriesData(_selectedDeviceId!, yesterday, now);
      }
      
      if (data.isNotEmpty) {
        // Sort by timestamp and filter to show sensible window
        data.sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));
        
        // Determine smart tracking window based on data
        final latestTime = data.last['timestamp'] ?? now.millisecondsSinceEpoch;
        final earliestTime = data.first['timestamp'] ?? oneHourAgo.millisecondsSinceEpoch;
        
        final latestDate = DateTime.fromMillisecondsSinceEpoch(latestTime);
        final earliestDate = DateTime.fromMillisecondsSinceEpoch(earliestTime);
        final dataSpanHours = latestDate.difference(earliestDate).inHours;
        
        // Window selection logic (no logging)
        if (dataSpanHours < 1) {
          // Using flex tracking for recent data
        } else {
          // Using 1-hour window
        }
      }
      setState(() => _timeseriesData = data);
      
    } catch (e) {
      print('❌ Error loading timeseries data: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingTimeseries = false);
      }
    }
  }

  // Helper method to get devices with liveData
  List<DeviceModel> _getDevicesWithLiveData(List<DeviceModel> devices) {
    return devices.where((device) => device.liveData != null).toList();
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
      title: _buildAppBarTitle(),
      leading: null, // Remove leading, use title area instead
      automaticallyImplyLeading: false,
      actions: [
        // Tech Setup Requests button (only for tech users)
        _buildTechSetupRequestsButton(),
        // Back to Organizations Homepage button
        IconButton(
          icon: const Icon(Icons.business_center),
          onPressed: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const OrganizationsHomepage()),
            );
          },
          tooltip: 'Back to Organizations',
        ),
        // User menu - always visible
        _buildUserMenu(),
      ],
    );
  }

  Widget _buildAppBarTitle() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final user = authProvider.user;
        if (user == null) {
          return const Text(AppText.dashboard);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              AppText.dashboard,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(
                  Icons.person_outline,
                  size: 12,
                  color: Colors.white.withOpacity(0.8),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    user.displayName.isNotEmpty ? user.displayName : user.email,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withOpacity(0.8),
                      fontWeight: FontWeight.normal,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    authProvider.roleDisplayName,
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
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
            padding: const EdgeInsets.all(8),
            child: const Icon(Icons.more_vert, color: Colors.white, size: 20),
          ),
          onSelected: (value) {
            if (value == 'signout') {
              _showSignOutDialog(context);
            } else if (value == 'settings') {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsScreen()),
              );
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'profile',
              enabled: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.primary.withOpacity(0.1),
                        child: Text(
                          user.displayName.isNotEmpty 
                              ? user.displayName[0].toUpperCase()
                              : user.email[0].toUpperCase(),
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              user.displayName.isNotEmpty ? user.displayName : 'User',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              user.email,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.business, size: 14, color: AppColors.primary),
                        const SizedBox(width: 4),
                        Text(
                          authProvider.roleDisplayName,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: 'settings',
              child: Row(children: [
                Icon(Icons.settings, size: 20),
                SizedBox(width: 12),
                Text('Settings'),
              ]),
            ),
            const PopupMenuItem(
              value: 'signout',
              child: Row(children: [
                Icon(Icons.logout, size: 20, color: Colors.red),
                SizedBox(width: 12),
                Text('Sign Out', style: TextStyle(color: Colors.red)),
              ]),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTechSetupRequestsButton() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        // Only show for actual tech role, not owners/admins (even though they inherit tech permissions)
        if (authProvider.activeRole != 'tech') {
          return const SizedBox.shrink();
        }
        
        return Consumer<DeviceProvider>(
          builder: (context, deviceProvider, child) {
            final setupRequestsCount = deviceProvider.pendingSetupRequestsCount;
            final maintenanceRequestsCount = _getPendingMaintenanceCount(deviceProvider);
            final totalCount = setupRequestsCount + maintenanceRequestsCount;
            
            return Stack(
              children: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.build_circle),
                  tooltip: 'Tech Requests',
                  onSelected: (value) {
                    if (value == 'setup') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const TechSetupRequestsScreen()),
                      );
                    } else if (value == 'maintenance') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const MaintenanceScreen()),
                      );
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'setup',
                      child: Row(
                        children: [
                          const Icon(Icons.build_circle, size: 20, color: AppColors.primary),
                          const SizedBox(width: 12),
                          const Expanded(child: Text('View Setup Requests')),
                          if (setupRequestsCount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: const BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                setupRequestsCount > 9 ? '9+' : '$setupRequestsCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'maintenance',
                      child: Row(
                        children: [
                          const Icon(Icons.build, size: 20, color: AppColors.primary),
                          const SizedBox(width: 12),
                          const Expanded(child: Text('View Maintenance Requests')),
                          if (maintenanceRequestsCount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: const BoxDecoration(
                                color: Colors.orange,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                maintenanceRequestsCount > 9 ? '9+' : '$maintenanceRequestsCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (totalCount > 0)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      child: Text(
                        totalCount > 9 ? '9+' : '$totalCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  int _getPendingMaintenanceCount(DeviceProvider deviceProvider) {
    // Return the cached count maintained by the stream listener
    return _pendingMaintenanceCount;
  }

  Widget _buildOwnerManagementButton() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        if (!authProvider.isOwner) return const SizedBox.shrink();
        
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
                Text('No active alerts.', style: TextStyle(color: context.themeTextSecondary)),
              if (!deviceProvider.isLoading && deviceProvider.alerts.isNotEmpty) ...[
                ...deviceProvider.alerts.take(3).map((alert) {
                  deviceProvider.markAlertAsViewed(alert.id);
                  return _AlertItem(alert: alert);
                }),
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
      trailing: Row(
        children: [
          IconButton(
            icon: Icon(Icons.fullscreen, color: AppColors.primary),
            onPressed: () => _showExpandedChart(context),
            tooltip: 'Expand Chart',
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: AppColors.primary),
            onPressed: _loadTimeseriesData,
            tooltip: 'Refresh Live Data',
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          _buildDeviceMetricSelection(),
          const SizedBox(height: 16),
          Container(
            height: 200,
            decoration: BoxDecoration(
              color: context.themeBackground,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: context.themeBorder),
            ),
            child: _isLoadingTimeseries ? _buildLoadingIndicator() : _buildTemperatureChart(),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceMetricSelection() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        final devicesWithLiveData = _getDevicesWithLiveData(deviceProvider.devices);
        
        // Remove duplicate devices by ID (keep first occurrence)
        final uniqueDevices = <String, DeviceModel>{};
        for (final device in devicesWithLiveData) {
          if (!uniqueDevices.containsKey(device.id)) {
            uniqueDevices[device.id] = device;
          }
        }
        final deduplicatedDevices = uniqueDevices.values.toList();
        
        DeviceModel? selectedDevice;
        if (_selectedDeviceId != null) {
          try {
            selectedDevice = deduplicatedDevices.firstWhere((d) => d.id == _selectedDeviceId);
          } catch (e) {
            // Device not found in deduplicated list, try provider or use first available
            selectedDevice = deviceProvider.getDeviceById(_selectedDeviceId!) ?? 
                (deduplicatedDevices.isNotEmpty ? deduplicatedDevices.first : null);
          }
        }

        if (deduplicatedDevices.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.warning.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: AppColors.warning, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No devices with live data available',
                    style: TextStyle(color: context.themeTextSecondary),
                  ),
                ),
              ],
            ),
          );
        }

        // Ensure selected device ID is valid
        final validSelectedId = _selectedDeviceId != null && 
            deduplicatedDevices.any((d) => d.id == _selectedDeviceId)
            ? _selectedDeviceId
            : (deduplicatedDevices.isNotEmpty ? deduplicatedDevices.first.id : null);
        
        return Column(
          children: [
            DropdownButtonFormField<String>(
              value: validSelectedId,
              decoration: const InputDecoration(labelText: 'Device', border: OutlineInputBorder()),
              items: deduplicatedDevices.map((device) {
                final displayText = '${device.name ?? device.model ?? "Unknown"} (${device.location ?? "Unknown Location"})';
                return DropdownMenuItem(
                  value: device.id,
                  child: Text(displayText, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (value) => _handleDeviceChange(value!),
            ),
            const SizedBox(height: 16),
            if (selectedDevice != null)
              DropdownButtonFormField<String>(
                value: _selectedMetric,
                decoration: const InputDecoration(labelText: 'Metric', border: OutlineInputBorder()),
                items: _getAvailableMetrics(selectedDevice).map((metric) => 
                  DropdownMenuItem(value: metric, child: Text(metric, overflow: TextOverflow.ellipsis))
                ).toList(),
                onChanged: (value) => setState(() => _selectedMetric = value!),
              ),
          ],
        );
      },
    );
  }

  void _handleDeviceChange(String deviceId) {
    final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
    final device = deviceProvider.getDeviceById(deviceId);
    
    if (device == null) return;

    setState(() {
      _selectedDeviceId = deviceId;
      final availableMetrics = _getAvailableMetrics(device);
      _selectedMetric = availableMetrics.isNotEmpty ? availableMetrics.first : 'Temperature (°C)';
    });
    _loadTimeseriesData();
  }

  Widget _buildQuickDeviceAccess() {
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        final devicesWithLiveData = _getDevicesWithLiveData(deviceProvider.devices);
        
        return _DashboardCard(
          icon: Icons.devices,
          title: 'Quick Device Access',
          trailing: _buildOnlineDevicesBadge(deviceProvider),
          child: Column(
            children: [
              if (deviceProvider.isLoading) const Center(child: CircularProgressIndicator()),
              if (!deviceProvider.isLoading && devicesWithLiveData.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No devices with live data available',
                      style: TextStyle(color: context.themeTextSecondary),
                    ),
                  ),
                ),
              if (!deviceProvider.isLoading && devicesWithLiveData.isNotEmpty)
                _buildDeviceGrid(devicesWithLiveData),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDeviceGrid(List<DeviceModel> devices) {
    // For many devices, use compact grid layout
    if (devices.length > 2) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.5,
        ),
        itemCount: devices.length,
        itemBuilder: (context, index) => _DeviceCard(device: devices[index], compact: true),
      );
    } else {
      // For 1-2 devices, show in row format
      return Row(
        children: devices.map((device) => Expanded(child: _DeviceCard(device: device))).toList(),
      );
    }
  }

  Widget _buildOnlineDevicesBadge(DeviceProvider deviceProvider) {
    final onlineCount = deviceProvider.devices.where((d) => d.isDeviceOnline).length;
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


  Widget _buildLoadingIndicator() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary)),
          const SizedBox(height: 8),
          Text('Loading live data...', style: TextStyle(color: context.themeTextSecondary)),
          const SizedBox(height: 4),
          Text('Fetching last hour performance', style: TextStyle(color: context.themeTextSecondary, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildTemperatureChart() {
    if (_selectedDeviceId == null) {
      return _buildEmptyChartState();
    }
    
    final deviceData = _timeseriesData.where((data) => data['deviceId'] == _selectedDeviceId).toList();
    
    // Check if device is online
    final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
    final device = deviceProvider.getDeviceById(_selectedDeviceId!);
    
    if (device == null) {
      return _buildEmptyChartState();
    }
    
    final isDeviceOnline = device.isDeviceOnline;
    final now = DateTime.now();
    final oneHourAgo = now.subtract(const Duration(hours: 1));
    
    // Filter data to only include last hour
    final recentData = deviceData.where((data) {
      final timestamp = data['timestamp'] ?? 0;
      final dataTime = DateTime.fromMillisecondsSinceEpoch(timestamp);
      return dataTime.isAfter(oneHourAgo);
    }).toList();

    // If device is offline and no recent data, show offline status
    if (!isDeviceOnline && recentData.isEmpty) {
      return _buildOfflineChartState();
    }

    // If no data at all, show empty state
    if (deviceData.isEmpty) {
      return _buildEmptyChartState();
    }

    // Sort data with newest first (reverse chronological order)
    deviceData.sort((a, b) => (b['timestamp'] ?? 0).compareTo(a['timestamp'] ?? 0));
    
    final metricConfig = _getMetricConfig();
    final spots = _prepareChartSpots(deviceData, metricConfig.key);
    
    if (spots.isEmpty) {
      return Center(child: Text('No ${_selectedMetric.toLowerCase()} data available', style: TextStyle(color: context.themeTextSecondary)));
    }

    final yAxisRange = _calculateYAxisRange(spots, metricConfig);
    
    // Determine chart status based on device and data
    String chartStatus = 'Live Performance (Newest → Oldest)';
    Color statusColor = AppColors.success;
    
    if (!isDeviceOnline) {
      chartStatus = 'Historical Data (Device Offline)';
      statusColor = AppColors.warning;
    } else if (recentData.isEmpty) {
      chartStatus = 'Historical Data (No Recent Updates)';
      statusColor = AppColors.warning;
    }
    
    return Container(
      height: 220,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Chart header with status indicator
          _buildChartHeaderWithDensity(deviceData.length, chartStatus, statusColor),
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
                    gridData: _buildGridData(),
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
                    lineBarsData: [
                      _buildLineBarData(spots, metricConfig),
                    ],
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
            mainAxisSize: MainAxisSize.min,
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
        Expanded(
          child: Text(
            '$dataPoints data points • $description',
            style: TextStyle(
              fontSize: 12,
              color: context.themeTextSecondary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildChartHeaderWithDensity(int dataPoints, String description, Color statusColor) {
    final densityLevel = dataPoints <= 50 ? 'Low' : 
                        dataPoints <= 200 ? 'Medium' : 'High';
    final densityColor = dataPoints <= 50 ? AppColors.success : 
                        dataPoints <= 200 ? AppColors.warning : AppColors.error;
    
    return Row(
      children: [
        // Status indicator
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: statusColor.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                statusColor == AppColors.success ? 'LIVE' : 'OFFLINE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        
        // Data density indicator
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: densityColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '$densityLevel Density',
            style: TextStyle(
              fontSize: 10,
              color: densityColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 8),
        
        Expanded(
          child: Text(
            '$dataPoints points • $description',
            style: TextStyle(
              fontSize: 12,
              color: context.themeTextSecondary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildOfflineChartState() {
    return Container(
      height: 220,
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.error.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.error.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'OFFLINE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.error,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Icon(Icons.wifi_off, size: 40, color: AppColors.error.withOpacity(0.7)),
            const SizedBox(height: 8),
            Text(
              'No Data Available',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.error,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'No data available for the last hour.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: context.themeTextSecondary.withOpacity(0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyChartState() {
    return Container(
      height: 220,
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.auto_graph_rounded, size: 40, color: context.themeTextSecondary.withOpacity(0.5)),
            const SizedBox(height: 10),
            Text(
              'Awaiting Live Data',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.themeTextSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Live performance data will appear here\nwhen the device starts sending telemetry',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: context.themeTextSecondary.withOpacity(0.8),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _loadTimeseriesData,
              icon: Icon(Icons.refresh, size: 14),
              label: Text('Check for Data'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary.withOpacity(0.1),
                foregroundColor: AppColors.primary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Helper methods for chart data preparation
  
  // Chart spots preparation with smart aggregation
  List<FlSpot> _prepareChartSpots(List<Map<String, dynamic>> deviceData, String metricKey) {
    if (deviceData.isEmpty) return [];
    
    // Sort data by timestamp
    deviceData.sort((a, b) => (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));
    
    final values = deviceData.map((data) => _extractValue(data, metricKey)).toList();
    
    // Smart aggregation based on data density
    if (deviceData.length <= 50) {
      // For small datasets, show all points
      return deviceData.asMap().entries.map((entry) {
        final index = entry.key;
        final value = values[index];
        return FlSpot(index.toDouble(), value);
      }).toList();
    } else if (deviceData.length <= 200) {
      // For medium datasets, show every 2nd point
      return deviceData.asMap().entries.where((entry) => entry.key % 2 == 0).map((entry) {
        final index = entry.key;
        final value = values[index];
        return FlSpot((index / 2).toDouble(), value);
      }).toList();
    } else {
      // For large datasets, aggregate by time windows or use min/max/avg
      return _aggregateDataByTimeWindows(deviceData, metricKey);
    }
  }

  List<FlSpot> _aggregateDataByTimeWindows(List<Map<String, dynamic>> deviceData, String metricKey) {
    if (deviceData.isEmpty) return [];
    
    final aggregatedSpots = <FlSpot>[];
    final int maxPoints = 100; // Maximum points to display
    
    // Calculate time window size based on data density
    final timeRange = (deviceData.last['timestamp'] ?? 0) - (deviceData.first['timestamp'] ?? 0);
    final windowSize = (timeRange / maxPoints).ceil();
    
    if (windowSize <= 0) return [];
    
    Map<String, dynamic>? currentWindowStart;
    List<double> currentWindowValues = [];
    int spotIndex = 0;
    
    for (final data in deviceData) {
      final timestamp = data['timestamp'] ?? 0;
      final value = _extractValue(data, metricKey);
      
      currentWindowStart ??= data;
      
      final windowStartTime = currentWindowStart['timestamp'] ?? 0;
      
      // Check if we're still in the same time window
      if (timestamp - windowStartTime <= windowSize) {
        currentWindowValues.add(value);
      } else {
        // Time to aggregate and create a new spot
        if (currentWindowValues.isNotEmpty) {
          final avgValue = currentWindowValues.reduce((a, b) => a + b) / currentWindowValues.length;
          aggregatedSpots.add(FlSpot(spotIndex.toDouble(), avgValue));
          spotIndex++;
        }
        
        // Start new window
        currentWindowStart = data;
        currentWindowValues = [value];
      }
    }
    
    // Add the last window
    if (currentWindowValues.isNotEmpty) {
      final avgValue = currentWindowValues.reduce((a, b) => a + b) / currentWindowValues.length;
      aggregatedSpots.add(FlSpot(spotIndex.toDouble(), avgValue));
    }
    
    print('DATA: Aggregated ${deviceData.length} points → ${aggregatedSpots.length} points');
    return aggregatedSpots;
  }
  
  // Grid data (same as device detail)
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

  // Titles data with improved X-axis labeling
  FlTitlesData _buildTitlesData(DashboardMetricConfig metricConfig) {
    return FlTitlesData(
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: _calculateYAxisInterval(metricConfig),
          reservedSize: 40,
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
                      fontSize: 11,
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
          interval: _calculateXAxisInterval(), // NEW: Smart interval calculation
          getTitlesWidget: (value, meta) {
            final index = value.toInt();
            if (_selectedDeviceId == null) return const SizedBox();
            final deviceData = _timeseriesData.where((data) => data['deviceId'] == _selectedDeviceId).toList();
            
            if (index >= 0 && index < deviceData.length) {
              // Only show labels for selected intervals to avoid crowding
              final timestamp = DateTime.fromMillisecondsSinceEpoch(
                deviceData[index]['timestamp'] ?? 0,
              );
              
              // Show time in a cleaner format with better visibility
              final shouldShowLabel = _shouldShowXAxisLabel(index, deviceData.length);
              if (shouldShowLabel) {
                final startTime = deviceData.isNotEmpty 
                    ? DateTime.fromMillisecondsSinceEpoch(deviceData.first['timestamp'] ?? 0)
                    : timestamp;
                final endTime = deviceData.isNotEmpty
                    ? DateTime.fromMillisecondsSinceEpoch(deviceData.last['timestamp'] ?? 0)
                    : timestamp;
                final totalHours = endTime.difference(startTime).inHours;
                
                String label;
                if (totalHours <= 24) {
                  label = '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
                } else if (totalHours <= 168) {
                  label = '${timestamp.day}/${timestamp.month}\n${timestamp.hour.toString().padLeft(2, '0')}h';
                } else {
                  label = '${timestamp.day}/${timestamp.month}';
                }
                
                if (label.contains('\n')) {
                  final parts = label.split('\n');
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        parts[0],
                        style: TextStyle(
                          color: context.themeTextPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        parts[1],
                        style: TextStyle(
                          color: context.themeTextSecondary,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  );
                }
                
                return Text(
                  label,
                  style: TextStyle(
                    color: context.themeTextPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }
            }
            return const SizedBox(); // Return empty for skipped labels
          },
        ),
      ),
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    );
  }

  // Y-axis range calculation (same as device detail)
  ({double min, double max}) _calculateYAxisRange(List<FlSpot> spots, DashboardMetricConfig? metricConfig) {
    if (spots.isEmpty) return (min: 0, max: 10);
    
    // Special handling for door status: fixed range 0-1
    if (metricConfig?.key == 'doorStatus') {
      return (min: -0.1, max: 1.1); // Small padding for visibility
    }
    
    final values = spots.map((s) => s.y).toList();
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    
    // Add padding: 10% above and below the range
    final padding = (maxValue - minValue) * 0.1;
    final min = minValue - padding;
    final max = maxValue + padding;
    
    return (min: min, max: max);
  }

  double _calculateYAxisInterval(DashboardMetricConfig metricConfig) {
    if (_selectedDeviceId == null) {
      return switch (metricConfig.key) {
        'temperatureC' || 'temperatureF' => 20.0,
        'humidity' => 25.0,
        'co2Percent' || 'o2Percent' => 10.0,
        'vibRms' => 2.0,
        _ => 20.0,
      };
    }
    final deviceData = _timeseriesData.where((data) => data['deviceId'] == _selectedDeviceId).toList();
    
    if (deviceData.isEmpty) {
      // Default intervals based on metric type - SUPER COMPACT
      return switch (metricConfig.key) {
        'temperatureC' || 'temperatureF' => 20.0,  // 20° intervals
        'humidity' => 25.0,  // 25% intervals
        'co2Percent' || 'o2Percent' => 10.0,  // 10% intervals
        'vibRms' => 2.0,  // 2g intervals
        _ => 20.0,
      };
    }
    
    final values = deviceData.map((data) => _extractValue(data, metricConfig.key)).where((value) => value != 0.0).toList();
    
    if (values.isEmpty) {
      return switch (metricConfig.key) {
        'temperatureC' || 'temperatureF' => 20.0,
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

  // X-axis interval calculation for smart labeling
  double _calculateXAxisInterval() {
    if (_selectedDeviceId == null) return 1.0;
    final deviceData = _timeseriesData.where((data) => data['deviceId'] == _selectedDeviceId).toList();
    
    if (deviceData.length <= 10) return 1.0;
    if (deviceData.length <= 30) return 2.0;
    if (deviceData.length <= 100) return 5.0;
    if (deviceData.length <= 200) return 10.0;
    return (deviceData.length / 15).ceilToDouble(); // Max 15 labels
  }

  bool _shouldShowXAxisLabel(int index, int totalPoints) {
    if (totalPoints <= 15) return true; // Show all for small datasets
    
    final interval = _calculateXAxisInterval();
    return index % interval.toInt() == 0;
  }

  // Improved visual presentation with reduced clutter
  LineChartBarData _buildLineBarData(List<FlSpot> spots, DashboardMetricConfig metricConfig) {
    final bool isHighDensity = spots.length > 80;
    final bool isDoorStatus = metricConfig.key == 'doorStatus';
    final bool shouldShowDots = spots.length <= 50 || isDoorStatus; // Show dots for door status
    
    return LineChartBarData(
      spots: spots,
      isCurved: !isHighDensity && !isDoorStatus, // Door status should be straight lines
      color: metricConfig.color,
      gradient: isDoorStatus ? null : LinearGradient(
        colors: [metricConfig.color.withOpacity(0.8), metricConfig.color.withOpacity(0.3)],
        stops: const [0.0, 1.0],
      ),
      barWidth: isDoorStatus ? 4 : 2, // Thicker line for door status
      isStrokeCapRound: true,
      dotData: FlDotData(
        show: shouldShowDots, // Conditionally show dots
        getDotPainter: (spot, percent, barData, index) {
          // Show dots for door status changes
          if (isDoorStatus) {
            final prevY = index > 0 ? barData.spots[index - 1].y : spot.y;
            final nextY = index < barData.spots.length - 1 ? barData.spots[index + 1].y : spot.y;
            
            // Show dot if door status changes
            if ((spot.y - prevY).abs() > 0.1 || (spot.y - nextY).abs() > 0.1) {
              return FlDotCirclePainter(
                radius: 6,
                color: (spot.y - 1).abs() < 0.1 ? AppColors.error : AppColors.success,
                strokeWidth: 2,
                strokeColor: Colors.white,
              );
            }
            return FlDotCirclePainter(radius: 0);
          }
          
          // Only show dots for key points in large datasets
          if (!shouldShowDots) {
            final shouldShowKeyPoint = index == 0 || 
                                      index == barData.spots.length - 1 || 
                                      index % 20 == 0;
            if (!shouldShowKeyPoint) return FlDotCirclePainter(radius: 0);
          }
          
          return FlDotCirclePainter(
            radius: shouldShowDots ? 3 : 2,
            color: metricConfig.color,
            strokeWidth: shouldShowDots ? 2 : 1,
            strokeColor: Colors.white,
          );
        },
      ),
      belowBarData: BarAreaData(
        show: spots.length <= 100 && !isDoorStatus, // No area for door status
        gradient: isDoorStatus ? null : LinearGradient(
          colors: [metricConfig.color.withOpacity(0.3), metricConfig.color.withOpacity(0.1)],
          stops: const [0.0, 1.0],
          begin: Alignment.topCenter, 
          end: Alignment.bottomCenter,
        ),
      ),
    );
  }
  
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
    
    print('Chart span: ${dataSpanMinutes.toStringAsFixed(1)} minutes');
    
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
          color: context.themeBorder.withOpacity(0.15),
          strokeWidth: 0.8,
          dashArray: [3, 3], // Dashed lines for less visual noise
        );
      },
      getDrawingVerticalLine: (value) {
        return FlLine(
          color: context.themeBorder.withOpacity(0.1),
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
          style: TextStyle(fontSize: 12, color: context.themeTextSecondary),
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
                color: context.themeTextSecondary,
                fontWeight: value == 0 ? FontWeight.bold : FontWeight.normal,
              ),
            );
          },
        ),
      ),
      leftTitles: AxisTitles(
        axisNameWidget: Text(
          unit,
          style: TextStyle(fontSize: 12, color: context.themeTextSecondary),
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
                color: context.themeTextSecondary,
              ),
            );
          },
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


  DashboardMetricConfig _getMetricConfig() {
    const configs = {
      'Temperature (°C)': DashboardMetricConfig(key: 'temperatureC', unit: '°C', color: AppColors.warning),
      'Temperature Air (°C)': DashboardMetricConfig(key: 'temperatureC_air', unit: '°C', color: AppColors.warning),
      'Temperature Mass (°C)': DashboardMetricConfig(key: 'temperatureC_mass', unit: '°C', color: AppColors.warning),
      'Temperature (°F)': DashboardMetricConfig(key: 'temperatureF', unit: '°F', color: AppColors.warning),
      'Humidity (%)': DashboardMetricConfig(key: 'humidity', unit: '%', color: AppColors.info),
      'CO₂ (%)': DashboardMetricConfig(key: 'co2Percent', unit: '%', color: AppColors.error),
      'O₂ (%)': DashboardMetricConfig(key: 'o2Percent', unit: '%', color: AppColors.success),
      'Vibration (RMS)': DashboardMetricConfig(key: 'vibRms', unit: 'g', color: AppColors.secondary),
      'Door Status': DashboardMetricConfig(key: 'doorStatus', unit: '', color: AppColors.secondary),
    };
    
    return configs[_selectedMetric] ?? const DashboardMetricConfig(key: 'temperatureC', unit: '°C', color: AppColors.warning);
  }

  /// Detect available sensors from actual data (liveData or timeseries)
  Set<String> _detectAvailableSensors(DeviceModel device) {
    final sensors = <String>{};
    
    // Check liveData first
    final liveData = device.liveData;
    if (liveData != null) {
      // Temperature is always present (required field)
      sensors.add('temperature');
      
      // Check if temperature is nested (has air/mass) or flat
      final tempData = _timeseriesData.isNotEmpty ? _timeseriesData.first['temperatureC'] : null;
      if (tempData is Map) {
        sensors.add('temperature_air');
        sensors.add('temperature_mass');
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

  List<String> _getAvailableMetrics(DeviceModel device) {
    final availableSensors = _detectAvailableSensors(device);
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

  double _extractValue(Map<String, dynamic> data, String metricKey) {
    return switch (metricKey) {
      'temperatureC' => _extractTemperatureC(data),
      'temperatureC_air' => _extractTemperatureCAir(data),
      'temperatureC_mass' => _extractTemperatureCMass(data),
      'temperatureF' => (_extractTemperatureC(data) * 9/5) + 32,
      'doorStatus' => _extractDoorStatus(data),
      'humidity' => (data['humidity'] as num?)?.toDouble() ?? 0.0,
      'co2Percent' => (data['co2Percent'] as num?)?.toDouble() ?? (data['co2'] as num?)?.toDouble() ?? 0.0,
      'o2Percent' => (data['o2Percent'] as num?)?.toDouble() ?? (data['o2'] as num?)?.toDouble() ?? 0.0,
      'vibRms' => (data['vibRms'] as num?)?.toDouble() ?? 0.0,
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

  double _extractTemperatureCAir(Map<String, dynamic> data) {
    final temperatureC = data['temperatureC'];
    if (temperatureC is Map) {
      final tempData = Map<String, dynamic>.from(temperatureC as Map<Object?, Object?>);
      return (tempData['air'] as num?)?.toDouble() ?? 0.0;
    }
    return 0.0;
  }

  double _extractTemperatureCMass(Map<String, dynamic> data) {
    final temperatureC = data['temperatureC'];
    if (temperatureC is Map) {
      final tempData = Map<String, dynamic>.from(temperatureC as Map<Object?, Object?>);
      return (tempData['mass'] as num?)?.toDouble() ?? 0.0;
    }
    return 0.0;
  }

  double _extractDoorStatus(Map<String, dynamic> data) {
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

  void _showExpandedChart(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.95,
          height: MediaQuery.of(context).size.height * 0.8,
          decoration: BoxDecoration(
            color: context.themeSurface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.fullscreen, color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Consumer<DeviceProvider>(
                        builder: (context, deviceProvider, child) {
                          final device = _selectedDeviceId != null 
                              ? deviceProvider.getDeviceById(_selectedDeviceId!)
                              : null;
                          final deviceName = device?.name ?? 'Unknown Device';
                          return Text(
                            'Expanded Chart - $deviceName - $_selectedMetric',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          );
                        },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Chart controls
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(child: _buildDeviceMetricSelection()),
                    const SizedBox(width: 16),
                    IconButton(
                      icon: Icon(Icons.refresh, color: AppColors.primary),
                      onPressed: () {
                        _loadTimeseriesData();
                        Navigator.pop(context);
                        _showExpandedChart(context);
                      },
                      tooltip: 'Refresh Data',
                    ),
                  ],
                ),
              ),
              // Expanded chart
              Expanded(
                child: Container(
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: context.themeBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.themeBorder),
                  ),
                  child: _isLoadingTimeseries ? _buildLoadingIndicator() : _buildExpandedChart(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExpandedChart() {
    if (_selectedDeviceId == null) {
      return _buildEmptyChartState();
    }
    final deviceData = _timeseriesData.where((data) => data['deviceId'] == _selectedDeviceId).toList();
    
    if (deviceData.isEmpty) {
      return _buildEmptyChartState();
    }

    // Sort data with newest first (reverse chronological order)
    deviceData.sort((a, b) => (b['timestamp'] ?? 0).compareTo(a['timestamp'] ?? 0));
    
    final metricConfig = _getMetricConfig();
    final spots = _prepareChartSpots(deviceData, metricConfig.key);
    
    if (spots.isEmpty) {
      return Center(child: Text('No ${_selectedMetric.toLowerCase()} data available', style: TextStyle(color: context.themeTextSecondary)));
    }

    final yAxisRange = _calculateYAxisRange(spots, metricConfig);
    
    return Container(
      padding: const EdgeInsets.all(16),
      child: InteractiveViewer(
        boundaryMargin: const EdgeInsets.all(20),
        minScale: 0.5,
        maxScale: 4.0,
        child: LineChart(
          LineChartData(
            gridData: _buildGridData(),
            titlesData: _buildExpandedTitlesData(metricConfig, deviceData),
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
            lineBarsData: [
              _buildLineBarData(spots, metricConfig),
            ],
          ),
        ),
      ),
    );
  }

  FlTitlesData _buildExpandedTitlesData(DashboardMetricConfig metricConfig, List<Map<String, dynamic>> deviceData) {
    return FlTitlesData(
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: _calculateYAxisInterval(metricConfig),
          reservedSize: 60,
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
                      fontSize: 12,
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
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            );
          },
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 40,
          interval: deviceData.length > 20 ? (deviceData.length / 10).ceil().toDouble() : 1,
          getTitlesWidget: (value, meta) {
            final index = value.toInt();
            if (index >= 0 && index < deviceData.length) {
              final timestamp = DateTime.fromMillisecondsSinceEpoch(
                deviceData[index]['timestamp'] ?? 0,
              );
              final startTime = deviceData.isNotEmpty 
                  ? DateTime.fromMillisecondsSinceEpoch(deviceData.first['timestamp'] ?? 0)
                  : timestamp;
              final endTime = deviceData.isNotEmpty
                  ? DateTime.fromMillisecondsSinceEpoch(deviceData.last['timestamp'] ?? 0)
                  : timestamp;
              final totalHours = endTime.difference(startTime).inHours;
              
              String label;
              if (totalHours <= 24) {
                label = '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
              } else if (totalHours <= 168) {
                label = '${timestamp.day}/${timestamp.month}\n${timestamp.hour.toString().padLeft(2, '0')}h';
              } else {
                label = '${timestamp.day}/${timestamp.month}';
              }
              
              if (label.contains('\n')) {
                final parts = label.split('\n');
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      parts[0],
                      style: TextStyle(
                        color: context.themeTextPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      parts[1],
                      style: TextStyle(
                        color: context.themeTextSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                );
              }
              
              return Text(
                label,
                style: TextStyle(
                  color: context.themeTextPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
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
                Expanded(
                  child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                if (trailing != null) trailing!,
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
    final color = _getAlertColor(context, alert.severity);
    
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
                    Expanded(
                      child: Consumer<DeviceProvider>(
                        builder: (context, deviceProvider, child) {
                          final device = deviceProvider.getDeviceById(alert.deviceId);
                          final deviceName = device?.name ?? device?.model ?? 'Unknown Device';
                          return Text(
                            'Device: $deviceName',
                            style: TextStyle(fontSize: 12, color: context.themeTextSecondary),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _formatTimeAgo(alert.timestamp),
                        style: TextStyle(fontSize: 12, color: context.themeTextSecondary),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Flexible(
            child: Text(
              alert.severity.toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Consumer2<AuthProvider, DeviceProvider>(
            builder: (context, authProvider, deviceProvider, child) {
              final canDelete = authProvider.isOwner || authProvider.isAdmin;
              
              if (!canDelete) {
                return const SizedBox.shrink();
              }
              
              return IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                color: AppColors.error,
                onPressed: () async {
                  // Show confirmation dialog
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Delete Alert'),
                      content: Text('Are you sure you want to delete this alert?\n\n${alert.message}'),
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
                    final success = await deviceProvider.deleteAlert(alert.id);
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
    );
  }

  Color _getAlertColor(BuildContext context, String severity) {
    return switch (severity.toLowerCase()) {
      'critical' => AppColors.alertCritical,
      'warning' => AppColors.alertWarning,
      'info' => AppColors.alertInfo,
      _ => context.themeTextSecondary,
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

class _DeviceCard extends StatefulWidget {
  final DeviceModel device;
  final bool compact;

  const _DeviceCard({required this.device, this.compact = false});

  @override
  State<_DeviceCard> createState() => _DeviceCardState();
}

class _DeviceCardState extends State<_DeviceCard> {
  Map<String, dynamic>? _latestTimeseriesEntry;
  bool _isLoadingLatest = false;
  late RTDBSource _rtdbSource;

  @override
  void initState() {
    super.initState();
    // Initialize RTDBSource with organizationId from AuthProvider
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    _rtdbSource = RTDBSource(organizationId: authProvider.activeOrgId);
    // Load latest timeseries data if liveData is not available
    if (widget.device.liveData == null) {
      _loadLatestTimeseriesData();
    }
  }

  Future<void> _loadLatestTimeseriesData() async {
    setState(() => _isLoadingLatest = true);
    
    try {
      final latestEntry = await _rtdbSource.getLatestTimeseriesEntry(widget.device.id);
      
      if (latestEntry != null) {
        final timestamp = latestEntry['timestamp'] as int?;
        if (timestamp != null) {
          final dataTime = DateTime.fromMillisecondsSinceEpoch(timestamp);
          final oneHourAgo = DateTime.now().subtract(const Duration(hours: 1));
          
          // Only use if data is less than 1 hour old
          if (dataTime.isAfter(oneHourAgo)) {
            if (mounted) {
              setState(() {
                _latestTimeseriesEntry = latestEntry;
                _isLoadingLatest = false;
              });
            }
            return;
          }
        }
      }
      
      if (mounted) {
        setState(() {
          _latestTimeseriesEntry = null;
          _isLoadingLatest = false;
        });
      }
    } catch (e) {
      print('❌ Error loading latest timeseries for ${widget.device.id}: $e');
      if (mounted) {
        setState(() {
          _latestTimeseriesEntry = null;
          _isLoadingLatest = false;
        });
      }
    }
  }

  dynamic _getDisplayData() {
    // Priority: 1) device.liveData, 2) _latestTimeseriesEntry (if < 1 hour old), 3) null
    final liveData = widget.device.liveData;
    if (liveData != null) return liveData;
    
    if (_latestTimeseriesEntry != null) {
      // Convert timeseries entry to DeviceData-like format
      return _TimeseriesDataWrapper(
        temperatureC: (_latestTimeseriesEntry!['temperatureC'] as num?)?.toDouble(),
        humidity: (_latestTimeseriesEntry!['humidity'] as num?)?.toDouble(),
        co2: (_latestTimeseriesEntry!['co2'] as num?)?.toDouble(),
        o2: (_latestTimeseriesEntry!['o2'] as num?)?.toDouble(),
        door: (_latestTimeseriesEntry!['door'] as num?)?.toInt(),
        doorStatus: _latestTimeseriesEntry!['doorStatus'] as String?,
        status: _latestTimeseriesEntry!['status'] as String?,
        timestamp: (_latestTimeseriesEntry!['timestamp'] as int?),
      );
    }
    
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final displayData = _getDisplayData();
    final statusColor = widget.device.statusColor;
    final icon = widget.device.type == 'incubator' ? Icons.science : 
                widget.device.type == 'freezer' ? Icons.ac_unit : Icons.devices;
    
    final temperature = displayData != null ? '${displayData.temperatureC.toStringAsFixed(1)}°C' : 'N/A';
    final additionalInfo = _getAdditionalInfo(widget.device, displayData);
    final displayName = widget.compact 
        ? '${widget.device.name ?? widget.device.model ?? "Unknown"} (${widget.device.location ?? "N/A"})'
        : widget.device.name ?? widget.device.model ?? "Unknown Device";
    
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => DeviceDetailScreen(device: widget.device))),
      child: Container(
        padding: EdgeInsets.all(widget.compact ? 12 : 16),
        decoration: BoxDecoration(
          color: context.themeCardBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: statusColor.withOpacity(0.3), width: 2),
          boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), spreadRadius: 1, blurRadius: 3, offset: const Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: widget.compact ? MainAxisSize.min : MainAxisSize.max,
          children: [
            Row(
              children: [
                Icon(icon, size: widget.compact ? 20 : 24, color: AppColors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    displayName,
                    style: TextStyle(
                      fontSize: widget.compact ? 12 : 14,
                      fontWeight: FontWeight.bold,
                      color: context.themeTextPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: widget.compact ? 1 : 2,
                  ),
                ),
                if (!widget.compact) ...[
                  if (_latestTimeseriesEntry != null && widget.device.liveData == null)
                    Tooltip(
                      message: 'Data from timeseries (latest entry)',
                      child: Icon(Icons.history, color: context.themeTextSecondary, size: 14),
                    ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: statusColor.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
                      child: Text(widget.device.statusText, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor), overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: widget.compact ? 6 : 12),
            Text(
              temperature,
              style: TextStyle(fontSize: widget.compact ? 16 : 20, fontWeight: FontWeight.bold, color: context.themeTextPrimary),
            ),
            if (!widget.compact) ...[
              const SizedBox(height: 4),
              Text(additionalInfo, style: TextStyle(fontSize: 12, color: context.themeTextSecondary)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(displayData?.doorStatus == 'open' ? Icons.open_in_new : Icons.lock, size: 14, color: displayData?.doorStatus == 'open' ? AppColors.warning : AppColors.success),
                  const SizedBox(width: 4),
                  Text('Door: ${displayData?.doorStatus ?? 'Unknown'}', style: TextStyle(fontSize: 12, color: context.themeTextSecondary)),
                ],
              ),
            ],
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

/// Wrapper class to convert timeseries data to DeviceData-like format for dashboard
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
  final Color color;
  
  const DashboardMetricConfig({required this.key, required this.unit, required this.color});
}