import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:async';
import '../../../core/constants/app_colors.dart';

class ProbableFailuresScreen extends StatefulWidget {
  const ProbableFailuresScreen({super.key});

  @override
  State<ProbableFailuresScreen> createState() => _ProbableFailuresScreenState();
}

/// Enhanced helper model for visual issue representation with animations
class _IssueVisual {
  final IconData icon;
  final Color color;
  final String label;
  final String system; // e.g. 'Temperature', 'Door', 'Vibration'
  final bool animate;
  final AnimationType animationType;

  _IssueVisual({
    required this.icon,
    required this.color,
    required this.label,
    required this.system,
    this.animate = false,
    this.animationType = AnimationType.pulse,
  });
}

enum AnimationType {
  pulse,
  shake,
  temperatureRise,
  doorOpenClose,
  vibration,
  criticalFlash,
  humidityWave,
  gasBubble,
  powerSurge
}

class _ProbableFailuresScreenState extends State<ProbableFailuresScreen> {
  Map<String, Map<String, dynamic>> _devicePredictions = {};
  Map<String, String> _deviceNames = {};
  bool _isLoading = true;
  
  StreamSubscription<DatabaseEvent>? _analyticsSubscription;
  StreamSubscription<DatabaseEvent>? _devicesSubscription;
  Timer? _debounceTimer;
  final Map<String, List<_IssueVisual>> _cachedIssues = {};

  @override
  void initState() {
    super.initState();
    _loadDeviceNames();
    _loadProbableFailures();
  }
  
  void _loadDeviceNames() {
    final database = FirebaseDatabase.instance.ref();
    database.child('devices').once().then((snapshot) {
      if (!mounted) return;
      
      final devicesData = snapshot.snapshot.value;
      
      if (devicesData == null || devicesData is! Map) {
        return;
      }
      
      final devices = devicesData as Map<dynamic, dynamic>;
      final newDeviceNames = <String, String>{};
      
      Future.microtask(() {
        devices.forEach((deviceId, deviceData) {
          if (deviceData is Map) {
            final device = Map<String, dynamic>.from(deviceData);
            final profile = device['profile'];
            
            String? name;
            
            if (profile is Map) {
              final profileData = Map<String, dynamic>.from(profile);
              name = profileData['name'] as String? ?? profileData['model'] as String?;
            }
            
            name ??= device['name'] as String?;
            name ??= 'Device $deviceId';
            
            newDeviceNames[deviceId.toString()] = name;
          }
        });
        
        if (mounted) {
        setState(() {
            _deviceNames = newDeviceNames;
          });
        }
      });
    }).catchError((error) {
      print('⚠️ ProbableFailures: Error loading device names: $error');
    });
  }

  @override
  void dispose() {
    _analyticsSubscription?.cancel();
    _devicesSubscription?.cancel();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _loadProbableFailures() {
    print('🔍 ProbableFailures: Loading data from database...');
    
    _analyticsSubscription?.cancel();
    _debounceTimer?.cancel();
    
    final database = FirebaseDatabase.instance.ref();
    _analyticsSubscription = database.child('analytics').onValue.listen((event) {
      if (!mounted) return;
      
      _debounceTimer?.cancel();
      
      _debounceTimer = Timer(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        
        final analyticsData = event.snapshot.value;
        
        if (analyticsData == null || analyticsData is! Map) {
          if (mounted) {
            setState(() {
              _devicePredictions.clear();
              _isLoading = false;
            });
          }
          return;
        }
        
        final data = analyticsData as Map<dynamic, dynamic>;
        
        Future.microtask(() {
          if (!mounted) return;
          
          final newPredictions = <String, Map<String, dynamic>>{};
          
          data.forEach((deviceId, deviceAnalytics) {
            if (deviceAnalytics is Map) {
              final deviceData = Map<String, dynamic>.from(deviceAnalytics);
              final probableData = deviceData['probable'];
              
              if (probableData != null && probableData is Map) {
                final probable = Map<String, dynamic>.from(probableData);
                newPredictions[deviceId.toString()] = {
                  'deviceId': deviceId.toString(),
                  ...probable,
                };
              }
            }
          });
          
          if (mounted) {
    setState(() {
              _devicePredictions = newPredictions;
      _isLoading = false;
            });
          }
        });
      });
    }, onError: (error) {
      print('❌ ProbableFailures: Error loading data: $error');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    });
  }

  Color _getHealthIndexColor(double healthIndex) {
    if (healthIndex >= 0.8) return Colors.green;
    if (healthIndex >= 0.6) return Colors.orange;
    return Colors.red;
  }

  /// Enhanced mapping with specific animations for different issues
  List<_IssueVisual> _mapPredictionsToIssues(List<String> predictions) {
    final issues = <_IssueVisual>[];

    for (final p in predictions) {
      final text = p.toLowerCase();

      if (text.contains('temperature') && (text.contains('high') || text.contains('overheat'))) {
        issues.add(_IssueVisual(
          icon: Icons.device_thermostat,
          color: Colors.red,
          label: p,
          system: 'Temperature',
          animate: true,
          animationType: AnimationType.temperatureRise,
        ));
      } else if (text.contains('temperature') && text.contains('low')) {
        issues.add(_IssueVisual(
          icon: Icons.ac_unit,
          color: Colors.blue,
          label: p,
          system: 'Temperature',
          animate: true,
          animationType: AnimationType.pulse,
        ));
      } else if (text.contains('door')) {
        issues.add(_IssueVisual(
          icon: Icons.door_front_door,
          color: Colors.orange,
          label: p,
          system: 'Door',
          animate: true,
          animationType: AnimationType.doorOpenClose,
        ));
      } else if (text.contains('vibration')) {
        issues.add(_IssueVisual(
          icon: Icons.vibration,
          color: Colors.deepOrange,
          label: p,
          system: 'Vibration',
          animate: true,
          animationType: AnimationType.vibration,
        ));
      } else if (text.contains('humidity')) {
        issues.add(_IssueVisual(
          icon: Icons.water_drop,
          color: Colors.lightBlue,
          label: p,
          system: 'Humidity',
          animate: true,
          animationType: AnimationType.humidityWave,
        ));
      } else if (text.contains('co₂') || text.contains('co2')) {
        issues.add(_IssueVisual(
          icon: Icons.bubble_chart,
          color: Colors.brown,
          label: p,
          system: 'CO₂',
          animate: true,
          animationType: AnimationType.gasBubble,
        ));
      } else if (text.contains('o₂') || text.contains('o2')) {
        issues.add(_IssueVisual(
          icon: Icons.air,
          color: Colors.cyan,
          label: p,
          system: 'O₂',
          animate: true,
          animationType: AnimationType.gasBubble,
        ));
      } else if (text.contains('critical') || text.contains('immediate') || text.contains('urgent')) {
        issues.add(_IssueVisual(
          icon: Icons.error,
          color: AppColors.error,
          label: p,
          system: 'Critical',
          animate: true,
          animationType: AnimationType.criticalFlash,
        ));
      } else if (text.contains('data') || text.contains('telemetry') || text.contains('missing')) {
        issues.add(_IssueVisual(
          icon: Icons.cloud_off,
          color: Colors.red,
          label: p,
          system: 'Telemetry',
          animate: true,
          animationType: AnimationType.pulse,
        ));
      } else if (text.contains('voltage') || text.contains('power')) {
        issues.add(_IssueVisual(
          icon: Icons.power,
          color: Colors.amber,
          label: p,
          system: 'Power',
          animate: true,
          animationType: AnimationType.powerSurge,
        ));
      } else if (text.contains('recovery') || text.contains('performance')) {
        issues.add(_IssueVisual(
          icon: Icons.speed,
          color: Colors.orange,
          label: p,
          system: 'Performance',
          animate: true,
          animationType: AnimationType.pulse,
        ));
      } else if (text.contains('sensor') && (text.contains('stuck') || text.contains('aging'))) {
        issues.add(_IssueVisual(
          icon: Icons.sensors_off,
          color: Colors.red,
          label: p,
          system: 'Sensor',
          animate: true,
          animationType: AnimationType.shake,
        ));
      } else if (text.contains('all systems normal') || text.contains('normal')) {
        issues.add(_IssueVisual(
          icon: Icons.check_circle,
          color: Colors.green,
          label: p,
          system: 'Status',
          animate: false,
        ));
      } else {
        issues.add(_IssueVisual(
          icon: Icons.warning,
          color: Colors.orange,
          label: p,
          system: 'Other',
          animate: true,
          animationType: AnimationType.pulse,
        ));
      }
    }

    return issues;
  }
  
  Widget _buildMaintenanceRecommendation(String riskLevel, double healthIndex, int rulDays, List<String> predictions) {
    final isCritical = riskLevel.toLowerCase() == 'critical';
    final isHigh = riskLevel.toLowerCase() == 'high';
    
    final criticalIssues = predictions.where((p) => 
      p.toLowerCase().contains('critical') || 
      p.toLowerCase().contains('immediate') ||
      p.toLowerCase().contains('urgent')
    ).toList();
    
    final warningIssues = predictions.where((p) => 
      p.toLowerCase().contains('warning') || 
      p.toLowerCase().contains('degrading') ||
      p.toLowerCase().contains('instability')
    ).toList();
    
    String recommendation;
    String urgency;
    Color urgencyColor;
    
    if (isCritical || criticalIssues.isNotEmpty) {
      recommendation = 'Immediate maintenance required';
      urgency = 'Urgent';
      urgencyColor = AppColors.error;
    } else if (isHigh || rulDays < 60) {
      recommendation = 'Schedule maintenance within ${rulDays} days';
      urgency = 'High Priority';
      urgencyColor = AppColors.warning;
    } else {
      recommendation = 'Maintenance recommended within ${rulDays} days';
      urgency = 'Medium Priority';
      urgencyColor = AppColors.warning;
    }
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: urgencyColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: urgencyColor.withOpacity(0.4), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.build_circle,
                color: urgencyColor,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Maintenance Recommendation',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: urgencyColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      recommendation,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: urgencyColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  urgency,
                  style: TextStyle(
                    color: urgencyColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          if (criticalIssues.isNotEmpty || warningIssues.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Reasons:',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            ...criticalIssues.take(3).map((issue) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error, color: Colors.red, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      issue,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            )),
            ...warningIssues.take(2).map((issue) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning, color: Colors.orange, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      issue,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            )),
          ],
        ],
      ),
    );
  }
  
  Widget _buildIssueVisuals(List<String> predictions) {
    final cacheKey = predictions.join('|');
    
    List<_IssueVisual> issues;
    if (_cachedIssues.containsKey(cacheKey)) {
      issues = _cachedIssues[cacheKey]!;
    } else {
      issues = _mapPredictionsToIssues(predictions);
      _cachedIssues[cacheKey] = issues;
      if (_cachedIssues.length > 50) {
        _cachedIssues.remove(_cachedIssues.keys.first);
      }
    }

    if (issues.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Detected Issues',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: issues.map((issue) {
            return _AnimatedIssueChip(issue: issue);
          }).toList(),
        ),
      ],
    );
  }

  String _getHealthStatus(double healthIndex) {
    if (healthIndex >= 0.8) return 'Excellent';
    if (healthIndex >= 0.6) return 'Good';
    if (healthIndex >= 0.4) return 'Fair';
    return 'Poor';
  }

  String _getRULStatus(int rulDays) {
    if (rulDays >= 180) return 'No immediate concern';
    if (rulDays >= 90) return 'Monitor closely';
    if (rulDays >= 30) return 'Schedule maintenance';
    return 'Urgent maintenance needed';
  }

  Color _getRULColor(int rulDays) {
    if (rulDays >= 180) return Colors.green;
    if (rulDays >= 90) return Colors.orange;
    if (rulDays >= 30) return Colors.red;
    return AppColors.error;
  }

  Color _getRiskLevelColor(String riskLevel) {
    switch (riskLevel.toLowerCase()) {
      case 'critical':
        return AppColors.error;
      case 'high':
        return Colors.red;
      case 'medium':
        return Colors.orange;
      case 'low':
        return Colors.green;
      case 'unknown':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  List<Widget> _buildAnimationPreviews() {
    // Sample error messages for each animation type
    final sampleErrors = [
      _IssueVisual(
        icon: Icons.device_thermostat,
        color: Colors.red,
        label: 'Temperature instability detected: possible compressor performance degradation',
        system: 'Temperature',
        animate: true,
        animationType: AnimationType.temperatureRise,
      ),
      _IssueVisual(
        icon: Icons.door_front_door,
        color: Colors.orange,
        label: 'Excessive door openings: loading/unloading behavior may affect stability',
        system: 'Door',
        animate: true,
        animationType: AnimationType.doorOpenClose,
      ),
      _IssueVisual(
        icon: Icons.vibration,
        color: Colors.deepOrange,
        label: 'Vibration level elevated: check compressor mounting and balance',
        system: 'Vibration',
        animate: true,
        animationType: AnimationType.vibration,
      ),
      _IssueVisual(
        icon: Icons.water_drop,
        color: Colors.lightBlue,
        label: 'Humidity fluctuations detected: possible sensor drift or environmental changes',
        system: 'Humidity',
        animate: true,
        animationType: AnimationType.humidityWave,
      ),
      _IssueVisual(
        icon: Icons.bubble_chart,
        color: Colors.brown,
        label: 'CO₂ level instability: check gas supply and sensor calibration',
        system: 'CO₂',
        animate: true,
        animationType: AnimationType.gasBubble,
      ),
      _IssueVisual(
        icon: Icons.air,
        color: Colors.cyan,
        label: 'O₂ concentration variations: monitor gas mixing and flow rates',
        system: 'O₂',
        animate: true,
        animationType: AnimationType.gasBubble,
      ),
      _IssueVisual(
        icon: Icons.error,
        color: AppColors.error,
        label: 'Critical failure imminent: immediate maintenance required',
        system: 'Critical',
        animate: true,
        animationType: AnimationType.criticalFlash,
      ),
      _IssueVisual(
        icon: Icons.power,
        color: Colors.amber,
        label: 'Voltage fluctuations detected: check power supply stability',
        system: 'Power',
        animate: true,
        animationType: AnimationType.powerSurge,
      ),
      _IssueVisual(
        icon: Icons.cloud_off,
        color: Colors.red,
        label: 'Intermittent telemetry gaps: check network or ESP reliability',
        system: 'Telemetry',
        animate: true,
        animationType: AnimationType.pulse,
      ),
      _IssueVisual(
        icon: Icons.sensors_off,
        color: Colors.red,
        label: 'Sensor aging detected: temperature sensor showing drift patterns',
        system: 'Sensor',
        animate: true,
        animationType: AnimationType.shake,
      ),
    ];

    return sampleErrors.map((issue) => _AnimatedIssueChip(issue: issue)).toList();
  }

  void _showDebugErrorTypes() {
    // Collect all unique error types from all devices
    final Map<String, List<String>> errorTypesByDevice = {};
    final Set<String> allErrorTypes = {};
    
    _devicePredictions.forEach((deviceId, prediction) {
      final predictions = (prediction['predictions'] as List<dynamic>?)?.cast<String>() ?? [];
      final deviceName = _deviceNames[deviceId] ?? 'Device $deviceId';
      
      if (predictions.isNotEmpty) {
        errorTypesByDevice[deviceName] = predictions;
        allErrorTypes.addAll(predictions);
      }
    });
    
    // Group by system type
    final Map<String, List<String>> errorsBySystem = {};
    allErrorTypes.forEach((error) {
      final issues = _mapPredictionsToIssues([error]);
      if (issues.isNotEmpty) {
        final system = issues.first.system;
        errorsBySystem.putIfAbsent(system, () => []).add(error);
      }
    });
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.bug_report, color: Colors.orange),
            const SizedBox(width: 8),
            const Text('Debug: Error Types'),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Summary
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Summary',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Total Devices: ${_devicePredictions.length}'),
                      Text('Devices with Errors: ${errorTypesByDevice.length}'),
                      Text('Total Unique Errors: ${allErrorTypes.length}'),
                      Text('Error Systems: ${errorsBySystem.length}'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                
                // Animation Preview Section
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.primaryLight.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.play_circle_outline, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Text(
                            'Animation Previews',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Preview all error types with their animations:',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _buildAnimationPreviews(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                
                // Errors by System
                if (errorsBySystem.isNotEmpty) ...[
                  Text(
                    'Errors by System',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...errorsBySystem.entries.map((entry) {
                    final system = entry.key;
                    final errors = entry.value;
                    final issues = _mapPredictionsToIssues([errors.first]);
                    final icon = issues.isNotEmpty ? issues.first.icon : Icons.warning;
                    final color = issues.isNotEmpty ? issues.first.color : Colors.orange;
                    
                    return ExpansionTile(
                      leading: Icon(icon, color: color),
                      title: Text(
                        system,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('${errors.length} error${errors.length == 1 ? '' : 's'}'),
                      children: errors.map((error) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.arrow_right, size: 16, color: Colors.grey),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                error,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      )).toList(),
                    );
                  }),
                  const SizedBox(height: 16),
                ],
                
                // Errors by Device
                if (errorTypesByDevice.isNotEmpty) ...[
                  Text(
                    'Errors by Device',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...errorTypesByDevice.entries.map((entry) {
                    final deviceName = entry.key;
                    final errors = entry.value;
                    
                    return ExpansionTile(
                      leading: const Icon(Icons.devices, color: AppColors.primary),
                      title: Text(
                        deviceName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('${errors.length} error${errors.length == 1 ? '' : 's'}'),
                      children: errors.map((error) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.arrow_right, size: 16, color: Colors.grey),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                error,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      )).toList(),
                    );
                  }),
                ],
                
                if (allErrorTypes.isEmpty) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: Text(
                      'No errors detected',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Probable Failures'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.bug_report),
            tooltip: 'Debug: Show Error Types',
            onPressed: _showDebugErrorTypes,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () {
              setState(() {
                _isLoading = true;
              });
              _loadProbableFailures();
            },
          ),
        ],
      ),
      body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _devicePredictions.isEmpty
                  ? _buildEmptyState()
                  : Column(
                      children: [
                        Expanded(
                          child: _buildPredictionsList(),
                        ),
                      ],
                    ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TweenAnimationBuilder<double>(
            duration: const Duration(seconds: 2),
            tween: Tween(begin: 0.0, end: 1.0),
            builder: (context, value, child) {
              return Transform.rotate(
                angle: value * 2 * 3.14159,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.primary.withOpacity(0.3),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.biotech,
                    size: 64,
                    color: AppColors.primary,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 32),
          
          Text(
            'BIOTECH LAB MONITORING',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: AppColors.primary,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 16),
          
          Text(
            'PREDICTIVE MAINTENANCE ANALYSIS',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w300,
              color: AppColors.textSecondary,
              letterSpacing: 3,
            ),
          ),
          const SizedBox(height: 32),
          
          Row(
            children: [
              Expanded(
                child: _buildStatusCard(
                  'ULT Freezer',
                  'BINDER UF V 500',
                  Icons.ac_unit,
                  Colors.blue,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildStatusCard(
                  'CO₂ Incubator',
                  'BINDER CB 170',
                  Icons.science,
                  Colors.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              ),
              const SizedBox(width: 16),
              Text(
                'Monitoring lab equipment...',
                style: TextStyle(
                  fontSize: 16,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.primary.withOpacity(0.3),
                width: 1,
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.info_outline,
                  color: AppColors.primary,
                  size: 24,
                ),
                const SizedBox(height: 8),
                Text(
                  'Predictive maintenance analysis runs automatically via GitHub Actions (weekly).',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Results will appear here once analysis is complete. Check back after the next scheduled run.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary.withOpacity(0.7),
                    fontStyle: FontStyle.italic,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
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

  Widget _buildPredictionsList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _devicePredictions.length,
      cacheExtent: 500,
      addAutomaticKeepAlives: true,
      addRepaintBoundaries: true,
      itemBuilder: (context, index) {
        final deviceId = _devicePredictions.keys.elementAt(index);
        final prediction = _devicePredictions[deviceId]!;

        final healthIndex = (prediction['healthIndex'] as num?)?.toDouble() ?? 0.0;
        final rulDays = (prediction['rulDays'] as num?)?.toInt() ?? 0;
        final confidence = (prediction['confidence'] as num?)?.toDouble() ?? 0.0;
        final predictions = (prediction['predictions'] as List<dynamic>?)?.cast<String>() ?? [];
        final riskLevel = prediction['riskLevel'] as String? ?? 'unknown';
        final lastAnalysis = (prediction['lastAnalysis'] as num?)?.toInt() ?? 0;

        return RepaintBoundary(
          child: Card(
          margin: const EdgeInsets.only(bottom: 16),
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.devices,
                      color: AppColors.primary,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _deviceNames[deviceId] ?? 'Device $deviceId',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _getRiskLevelColor(riskLevel).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        riskLevel.toLowerCase() == 'unknown' ? 'NOT ENOUGH DATA' : riskLevel.toUpperCase(),
                        style: TextStyle(
                          color: _getRiskLevelColor(riskLevel),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                if (riskLevel.toLowerCase() != 'unknown') ...[
                  _buildMetricCard(
                    'Health Index',
                    '${(healthIndex * 100).toStringAsFixed(1)}%',
                    Icons.favorite,
                    _getHealthIndexColor(healthIndex),
                    'Overall device health score',
                  ),
                  const SizedBox(height: 12),

                  _buildMetricCard(
                    'Remaining Useful Life',
                    '$rulDays days',
                    Icons.schedule,
                    _getRULColor(rulDays),
                    _getRULStatus(rulDays),
                  ),
                  const SizedBox(height: 12),

                  _buildMetricCard(
                    'Prediction Confidence',
                    '${(confidence * 100).toStringAsFixed(1)}%',
                    Icons.analytics,
                    confidence >= 0.7 ? Colors.green : Colors.orange,
                    'Model confidence in predictions',
                  ),
                  const SizedBox(height: 16),

                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, color: AppColors.textSecondary, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Insufficient Data',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Need at least 3 recent samples for reliable analysis',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                ],

                if (riskLevel.toLowerCase() != 'unknown' && riskLevel.toLowerCase() != 'low') ...[
                  _buildMaintenanceRecommendation(riskLevel, healthIndex, rulDays, predictions),
                const SizedBox(height: 16),

                ],

                if (predictions.isNotEmpty) ...[
                  _buildIssueVisuals(predictions),
                  const SizedBox(height: 16),

                ],

                if (lastAnalysis > 0)
                Text(
                    'Last analysis: ${_formatTimestamp(lastAnalysis)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _formatTimestamp(int timestamp) {
    if (timestamp == 0) return 'Never';
    final ts = timestamp < 1000000000000 ? timestamp * 1000 : timestamp;
    final date = DateTime.fromMillisecondsSinceEpoch(ts);
    final now = DateTime.now();
    final difference = now.difference(date);
    
    if (difference.inDays > 0) {
      return '${difference.inDays} day${difference.inDays == 1 ? '' : 's'} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} hour${difference.inHours == 1 ? '' : 's'} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} minute${difference.inMinutes == 1 ? '' : 's'} ago';
    } else {
      return 'Just now';
    }
  }
}

/// Enhanced animated issue chip with specialized animations
class _AnimatedIssueChip extends StatefulWidget {
  final _IssueVisual issue;

  const _AnimatedIssueChip({required this.issue});

  @override
  State<_AnimatedIssueChip> createState() => _AnimatedIssueChipState();
}

class _AnimatedIssueChipState extends State<_AnimatedIssueChip>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _getAnimationDuration(),
    );

    _animation = _createAnimation();
    
    if (widget.issue.animate) {
      _controller.repeat(reverse: true);
    }
  }

  Duration _getAnimationDuration() {
    switch (widget.issue.animationType) {
      case AnimationType.criticalFlash:
        return const Duration(milliseconds: 500);
      case AnimationType.temperatureRise:
        return const Duration(milliseconds: 1200);
      case AnimationType.doorOpenClose:
        return const Duration(milliseconds: 1500); // Slower for realistic door motion
      case AnimationType.vibration:
        return const Duration(milliseconds: 100);
      case AnimationType.powerSurge:
        return const Duration(milliseconds: 600);
      default:
        return const Duration(milliseconds: 900);
    }
  }

  Animation<double> _createAnimation() {
    switch (widget.issue.animationType) {
      case AnimationType.temperatureRise:
        return Tween<double>(begin: 1.0, end: 1.15).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
        );
      case AnimationType.criticalFlash:
        return Tween<double>(begin: 0.3, end: 1.0).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeIn),
        );
      case AnimationType.powerSurge:
        return Tween<double>(begin: 1.0, end: 1.2).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
        );
      default:
        return Tween<double>(begin: 1.0, end: 1.08).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
        );
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedIssueChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.issue.animate && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.issue.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _build3DDoorAnimation(Widget child) {
    // Enhanced door animation - rotation + scale to simulate door opening/closing
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final controllerValue = _controller.value;
        if (!controllerValue.isFinite) {
          return child;
        }
        
        // Create a swinging door effect: rotate slightly and scale
        final angle = (controllerValue * 0.15).clamp(0.0, 0.15); // 0 to ~8.6 degrees
        final scale = (0.98 + controllerValue * 0.04).clamp(0.98, 1.02); // Slight scale change
        
        return Transform(
          alignment: Alignment.centerLeft,
          transform: Matrix4.identity()
            ..rotateZ(angle)
            ..scale(scale),
          child: Opacity(
            opacity: (0.85 + controllerValue * 0.15).clamp(0.85, 1.0),
            child: child,
          ),
        );
      },
    );
  }

  Widget _buildAnimatedContent(Widget child) {
    switch (widget.issue.animationType) {
      case AnimationType.doorOpenClose:
        return _build3DDoorAnimation(child);
      case AnimationType.vibration:
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0),
            end: const Offset(0.02, 0),
          ).animate(
            CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
          ),
          child: child,
        );
      case AnimationType.humidityWave:
        final controllerValue = _controller.value;
        final opacity = (controllerValue.isFinite 
          ? (0.8 + controllerValue * 0.2).clamp(0.0, 1.0)
          : 0.9);
        return ScaleTransition(
          scale: _animation,
          child: Opacity(
            opacity: opacity,
            child: child,
          ),
        );
      case AnimationType.gasBubble:
        return ScaleTransition(
          scale: _animation,
          child: child,
        );
      case AnimationType.criticalFlash:
        final animationValue = _animation.value;
        final opacity = (animationValue.isFinite ? animationValue : 0.5).clamp(0.0, 1.0);
        return Opacity(
          opacity: opacity,
          child: child,
        );
      default:
        return ScaleTransition(
          scale: _animation,
          child: child,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final issue = widget.issue;

    // Safe color calculations with NaN guards
    Color safeColor;
    try {
      safeColor = issue.color;
      if (!safeColor.value.isFinite) {
        safeColor = Colors.red; // Fallback color
      }
    } catch (e) {
      safeColor = Colors.red; // Fallback color
    }

    final bgOpacity = 0.08.clamp(0.0, 1.0);
    final borderOpacity = 0.3.clamp(0.0, 1.0);
    final bgColor = safeColor.withOpacity(bgOpacity);
    final borderColor = safeColor.withOpacity(borderOpacity);

    // Special background for temperature issues
    BoxDecoration decoration;
    if (issue.animationType == AnimationType.temperatureRise) {
      decoration = BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: borderColor,
          width: 1.5,
        ),
      );
    } else if (issue.animationType == AnimationType.criticalFlash) {
      final controllerValue = _controller.value;
      final borderOpacityValue = (controllerValue.isFinite 
        ? (controllerValue * 0.8).clamp(0.0, 1.0)
        : 0.5);
      decoration = BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: safeColor.withOpacity(borderOpacityValue),
          width: 2,
        ),
      );
    } else {
      decoration = BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: borderColor,
          width: 1,
        ),
      );
    }

    // Simplified layout without OverflowBox to avoid infinite size errors
    return _buildAnimatedContent(
      Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.all(10),
        decoration: decoration,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              issue.icon,
              size: 20,
              color: safeColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    issue.system,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: safeColor,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    issue.label,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
