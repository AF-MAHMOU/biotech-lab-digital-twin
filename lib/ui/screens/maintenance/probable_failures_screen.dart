import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:async';
import '../../../core/constants/app_colors.dart';

class ProbableFailuresScreen extends StatefulWidget {
  const ProbableFailuresScreen({super.key});

  @override
  State<ProbableFailuresScreen> createState() => _ProbableFailuresScreenState();
}

/// Helper model for visual issue representation
class _IssueVisual {
  final IconData icon;
  final Color color;
  final String label;
  final String system; // e.g. 'Temperature', 'Door', 'Vibration'
  final bool animate;

  _IssueVisual({
    required this.icon,
    required this.color,
    required this.label,
    required this.system,
    this.animate = false,
  });
}

class _ProbableFailuresScreenState extends State<ProbableFailuresScreen> {
  Map<String, Map<String, dynamic>> _devicePredictions = {};
  Map<String, String> _deviceNames = {}; // Cache device names
  bool _isLoading = true;
  
  // Stream subscriptions for proper cleanup
  StreamSubscription<DatabaseEvent>? _analyticsSubscription;
  StreamSubscription<DatabaseEvent>? _devicesSubscription;
  
  // Debounce timer to prevent excessive rebuilds
  Timer? _debounceTimer;
  
  // Cache for mapped issues to avoid recalculation
  final Map<String, List<_IssueVisual>> _cachedIssues = {};

  @override
  void initState() {
    super.initState();
    // Automatically load data from database (GitHub Actions handles analysis)
    _loadDeviceNames();
    _loadProbableFailures();
  }
  
  /// Load device names from devices collection (optimized - only once)
  void _loadDeviceNames() {
    final database = FirebaseDatabase.instance.ref();
    // Use once() instead of onValue to avoid continuous updates
    database.child('devices').once().then((snapshot) {
      if (!mounted) return;
      
      final devicesData = snapshot.snapshot.value;
      
      if (devicesData == null || devicesData is! Map) {
        return;
      }
      
      final devices = devicesData as Map<dynamic, dynamic>;
      final newDeviceNames = <String, String>{};
      
      // Process in microtask to avoid blocking
      Future.microtask(() {
        devices.forEach((deviceId, deviceData) {
          if (deviceData is Map) {
            final device = Map<String, dynamic>.from(deviceData);
            final profile = device['profile'];
            
            String? name;
            
            // Try to get name from profile first
            if (profile is Map) {
              final profileData = Map<String, dynamic>.from(profile);
              name = profileData['name'] as String? ?? profileData['model'] as String?;
            }
            
            // Fallback to top-level device name if no profile name/model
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

  /// Load probable failures data from database
  /// GitHub Actions handles the analysis, we just read the results
  /// Optimized with debouncing to prevent excessive rebuilds
  void _loadProbableFailures() {
    print('🔍 ProbableFailures: Loading data from database...');
    
    // 🚨 Cancel previous listener if any (prevents subscription stacking on refresh)
    _analyticsSubscription?.cancel();
    _debounceTimer?.cancel();
    
    final database = FirebaseDatabase.instance.ref();
    _analyticsSubscription = database.child('analytics').onValue.listen((event) {
      if (!mounted) return;
      
      // Cancel previous debounce timer
      _debounceTimer?.cancel();
      
      // Debounce updates to prevent excessive rebuilds (300ms)
      _debounceTimer = Timer(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        
        final analyticsData = event.snapshot.value;
        
        // Guard against non-Map analytics snapshot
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
        
        // Process data in microtask to avoid blocking main thread
        Future.microtask(() {
          if (!mounted) return;
          
          final newPredictions = <String, Map<String, dynamic>>{};
          
          // Read probable data for each device
          data.forEach((deviceId, deviceAnalytics) {
            if (deviceAnalytics is Map) {
              final deviceData = Map<String, dynamic>.from(deviceAnalytics);
              final probableData = deviceData['probable'];
              
              // probable is a single object, not a map of failures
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
  
  /// Map prediction texts to visual issues
  List<_IssueVisual> _mapPredictionsToIssues(List<String> predictions) {
    final issues = <_IssueVisual>[];

    for (final p in predictions) {
      final text = p.toLowerCase();

      if (text.contains('temperature')) {
        issues.add(_IssueVisual(
          icon: Icons.device_thermostat,
          color: Colors.red,
          label: p,
          system: 'Temperature',
          animate: true,
        ));
      } else if (text.contains('door')) {
        issues.add(_IssueVisual(
          icon: Icons.door_front_door,
          color: Colors.orange,
          label: p,
          system: 'Door',
          animate: true,
        ));
      } else if (text.contains('vibration')) {
        issues.add(_IssueVisual(
          icon: Icons.vibration,
          color: Colors.orange,
          label: p,
          system: 'Vibration',
          animate: true,
        ));
      } else if (text.contains('humidity')) {
        issues.add(_IssueVisual(
          icon: Icons.water_drop,
          color: Colors.orange,
          label: p,
          system: 'Humidity',
          animate: true,
        ));
      } else if (text.contains('co₂') || text.contains('co2')) {
        issues.add(_IssueVisual(
          icon: Icons.bubble_chart,
          color: Colors.orange,
          label: p,
          system: 'CO₂',
          animate: true,
        ));
      } else if (text.contains('o₂') || text.contains('o2')) {
        issues.add(_IssueVisual(
          icon: Icons.air,
          color: Colors.orange,
          label: p,
          system: 'O₂',
          animate: true,
        ));
      } else if (text.contains('data') || text.contains('telemetry') || text.contains('missing')) {
        issues.add(_IssueVisual(
          icon: Icons.cloud_off,
          color: Colors.red,
          label: p,
          system: 'Telemetry',
          animate: true,
        ));
      } else if (text.contains('voltage') || text.contains('power')) {
        issues.add(_IssueVisual(
          icon: Icons.power,
          color: Colors.orange,
          label: p,
          system: 'Power',
          animate: true,
        ));
      } else if (text.contains('recovery') || text.contains('performance')) {
        issues.add(_IssueVisual(
          icon: Icons.speed,
          color: Colors.orange,
          label: p,
          system: 'Performance',
          animate: true,
        ));
      } else if (text.contains('sensor') && (text.contains('stuck') || text.contains('aging'))) {
        issues.add(_IssueVisual(
          icon: Icons.sensors_off,
          color: Colors.red,
          label: p,
          system: 'Sensor',
          animate: true,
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
        // Fallback generic issue
        issues.add(_IssueVisual(
          icon: Icons.warning,
          color: Colors.red,
          label: p,
          system: 'Other',
          animate: false,
        ));
      }
    }

    return issues;
  }
  
  /// Build maintenance recommendation card
  Widget _buildMaintenanceRecommendation(String riskLevel, double healthIndex, int rulDays, List<String> predictions) {
    final isCritical = riskLevel.toLowerCase() == 'critical';
    final isHigh = riskLevel.toLowerCase() == 'high';
    
    // Extract main reasons from predictions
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
      urgencyColor = Colors.red.shade800;
    } else if (isHigh || rulDays < 60) {
      recommendation = 'Schedule maintenance within ${rulDays} days';
      urgency = 'High Priority';
      urgencyColor = Colors.orange.shade700;
    } else {
      recommendation = 'Maintenance recommended within ${rulDays} days';
      urgency = 'Medium Priority';
      urgencyColor = Colors.orange;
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
  
  /// Build visual issue chips (with caching for performance)
  Widget _buildIssueVisuals(List<String> predictions) {
    // Create cache key from predictions
    final cacheKey = predictions.join('|');
    
    // Use cached issues if available
    List<_IssueVisual> issues;
    if (_cachedIssues.containsKey(cacheKey)) {
      issues = _cachedIssues[cacheKey]!;
    } else {
      issues = _mapPredictionsToIssues(predictions);
      _cachedIssues[cacheKey] = issues;
      // Limit cache size to prevent memory issues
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
            return _IssueChip(issue: issue);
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
    return Colors.red.shade800;
  }

  Color _getRiskLevelColor(String riskLevel) {
    switch (riskLevel.toLowerCase()) {
      case 'critical':
        return Colors.red.shade800;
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
          // Animated scanning icon
          TweenAnimationBuilder<double>(
            duration: const Duration(seconds: 2),
            tween: Tween(begin: 0.0, end: 1.0),
            builder: (context, value, child) {
              return Transform.rotate(
                angle: value * 2 * 3.14159,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        AppColors.primary.withOpacity(0.3),
                        AppColors.primary.withOpacity(0.1),
                        Colors.transparent,
                      ],
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.primary.withOpacity(0.5),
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
          
          // Main title with gradient
          ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              colors: [AppColors.primary, Colors.blue.shade300],
            ).createShader(bounds),
            child: Text(
              'BIOTECH LAB MONITORING',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: 2,
              ),
            ),
          ),
          const SizedBox(height: 16),
          
          // Subtitle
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
          
          // Status cards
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
          
          // Loading indicator with text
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
          
          // Info text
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withOpacity(0.1),
            color.withOpacity(0.05),
          ],
        ),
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
      // Add cacheExtent for better scrolling performance
      cacheExtent: 500,
      // Use addAutomaticKeepAlives to preserve state during scrolling
      addAutomaticKeepAlives: true,
      // Use addRepaintBoundaries to isolate expensive widgets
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

        // Wrap in RepaintBoundary to isolate expensive rebuilds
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
                // Device Header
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

                // Only show metrics if we have enough data
                if (riskLevel.toLowerCase() != 'unknown') ...[
                  // Health Index
                  _buildMetricCard(
                    'Health Index',
                    '${(healthIndex * 100).toStringAsFixed(1)}%',
                    Icons.favorite,
                    _getHealthIndexColor(healthIndex),
                    'Overall device health score',
                  ),
                  const SizedBox(height: 12),

                  // RUL
                  _buildMetricCard(
                    'Remaining Useful Life',
                    '$rulDays days',
                    Icons.schedule,
                    _getRULColor(rulDays),
                    _getRULStatus(rulDays),
                  ),
                  const SizedBox(height: 12),

                  // Confidence
                  _buildMetricCard(
                    'Prediction Confidence',
                    '${(confidence * 100).toStringAsFixed(1)}%',
                    Icons.analytics,
                    confidence >= 0.7 ? Colors.green : Colors.orange,
                    'Model confidence in predictions',
                  ),
                  const SizedBox(height: 16),
                ] else ...[
                  // Show insufficient data message
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.grey.shade600, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Insufficient Data',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Need at least 3 recent samples for reliable analysis',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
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

                // Maintenance Recommendation Section (shows why maintenance is needed)
                if (riskLevel.toLowerCase() != 'unknown' && riskLevel.toLowerCase() != 'low') ...[
                  _buildMaintenanceRecommendation(riskLevel, healthIndex, rulDays, predictions),
                  const SizedBox(height: 16),
                ],

                // Predictions - Visual issue chips (shows all detected issues)
                if (predictions.isNotEmpty) ...[
                  _buildIssueVisuals(predictions),
                  const SizedBox(height: 16),
                ],

                // Last Analysis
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
    // Handle both seconds and milliseconds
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

/// Visual issue chip with subtle animation
class _IssueChip extends StatefulWidget {
  final _IssueVisual issue;

  const _IssueChip({required this.issue});

  @override
  State<_IssueChip> createState() => _IssueChipState();
}

class _IssueChipState extends State<_IssueChip>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _scale = Tween<double>(begin: 1.0, end: 1.06).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    if (widget.issue.animate) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _IssueChip oldWidget) {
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

  @override
  Widget build(BuildContext context) {
    final issue = widget.issue;

    final bgColor = issue.color.withOpacity(0.08);
    final borderColor = issue.color.withOpacity(0.3);

    return ScaleTransition(
      scale: _scale,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              issue.icon,
              size: 20,
              color: issue.color,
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
                      color: issue.color,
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
