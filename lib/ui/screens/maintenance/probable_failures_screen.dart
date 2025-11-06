import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:async';
import '../../../core/constants/app_colors.dart';
import '../../../services/predictive_analytics_service.dart';
import '../../widgets/device_architecture_map.dart';

class ProbableFailuresScreen extends StatefulWidget {
  const ProbableFailuresScreen({super.key});

  @override
  State<ProbableFailuresScreen> createState() => _ProbableFailuresScreenState();
}

class _ProbableFailuresScreenState extends State<ProbableFailuresScreen> {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  Map<String, Map<String, dynamic>> _analyticsData = {};
  Map<String, List<Map<String, dynamic>>> _timeseriesData = {};
  Map<String, Map<String, dynamic>> _devicePredictions = {};
  bool _isLoading = false;
  bool _hasRunDiagnostics = false;
  
  // Stream subscriptions for proper cleanup
  StreamSubscription<DatabaseEvent>? _analyticsSubscription;
  List<StreamSubscription<DatabaseEvent>> _timeseriesSubscriptions = [];

  @override
  void initState() {
    super.initState();
    // Don't load data automatically - wait for user to click "Run Diagnostics"
    // _loadAnalyticsData();
    // _loadTimeseriesData();
  }

  @override
  void dispose() {
    _analyticsSubscription?.cancel();
    for (final subscription in _timeseriesSubscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  void _loadAnalyticsData() {
    print('🔍 ProbableFailures: Starting analytics data load...');
    
    // Listen to analytics data for all devices
    _analyticsSubscription = _database.child('analytics').onValue.listen((event) {
      print('📊 ProbableFailures: Analytics data received: ${event.snapshot.value}');
      
      if (event.snapshot.value != null && mounted) {
        final data = event.snapshot.value as Map<dynamic, dynamic>;
        setState(() {
          _analyticsData.clear();
          data.forEach((key, value) {
            if (value is Map) {
              _analyticsData[key.toString()] = Map<String, dynamic>.from(value);
            }
          });
          print('📈 ProbableFailures: Loaded ${_analyticsData.length} analytics entries');
          _analyzePredictions();
        });
      } else {
        print('⚠️ ProbableFailures: No analytics data found');
      }
    });
  }


  void _loadTimeseriesData() {
    print('🔍 ProbableFailures: Starting timeseries data load...');
    
    // Listen to timeseries data for your actual devices
    final actualDeviceIds = ['20220000007549', '20220000001994'];
    
    for (final deviceId in actualDeviceIds) {
      final subscription = _database.child('timeseries').child(deviceId).onValue.listen((event) {
        print('📊 ProbableFailures: Timeseries data for $deviceId: ${event.snapshot.value != null ? 'Found' : 'Not found'}');
        
        if (event.snapshot.value != null && mounted) {
          final data = event.snapshot.value as Map<dynamic, dynamic>;
          setState(() {
            _timeseriesData[deviceId] = [];
            
            // Flatten timeseries data - handle both structures
            data.forEach((date, dateData) {
              if (dateData is Map) {
                dateData.forEach((hour, hourData) {
                  if (hourData is Map) {
                    hourData.forEach((minute, minuteData) {
                      if (minuteData is Map) {
                        // Check if it's a direct sample or has samples array
                        if (minuteData['samples'] != null) {
                          // Structure with samples array
                          final samples = minuteData['samples'] as List<dynamic>?;
                          if (samples != null) {
                            for (final sample in samples) {
                              if (sample is Map) {
                                _timeseriesData[deviceId]!.add(Map<String, dynamic>.from(sample));
                              }
                            }
                          }
                        } else if (minuteData['timestamp'] != null) {
                          // Direct sample structure (from your simulator)
                          _timeseriesData[deviceId]!.add(Map<String, dynamic>.from(minuteData));
                        }
                      }
                    });
                  }
                });
              }
            });
            
            print('📊 ProbableFailures: Loaded ${_timeseriesData[deviceId]?.length ?? 0} timeseries samples for $deviceId');
            _analyzePredictions();
          });
        } else {
          print('⚠️ ProbableFailures: No timeseries data for $deviceId');
        }
      });
      _timeseriesSubscriptions.add(subscription);
    }
    
  }

  void _analyzePredictions() {
    final actualDeviceIds = ['20220000007549', '20220000001994'];
    
    for (final deviceId in actualDeviceIds) {
      final timeseries = _timeseriesData[deviceId] ?? [];
      final analytics = _analyticsData[deviceId];
      
      print('🔍 Analyzing $deviceId: ${timeseries.length} samples');
      
      if (timeseries.isNotEmpty) {
        final prediction = PredictiveAnalyticsService.analyzeDeviceHealth(deviceId, timeseries, _analyticsData);
        _devicePredictions[deviceId] = prediction;
        print('📈 Prediction for $deviceId: Health=${prediction['healthIndex']}, RUL=${prediction['rulDays']}, Predictions=${prediction['predictions']}');
      }
    }
    
    setState(() {
      _isLoading = false;
    });
  }


  Color _getHealthIndexColor(double healthIndex) {
    if (healthIndex >= 0.8) return Colors.green;
    if (healthIndex >= 0.6) return Colors.orange;
    return Colors.red;
  }

  Map<String, dynamic> _getRealDeviceData(String deviceId) {
    // Get the latest analytics data for this device
    final analytics = _analyticsData[deviceId];
    final timeseries = _timeseriesData[deviceId] ?? [];
    
    // Get the most recent data point
    Map<String, dynamic> latestData = {};
    if (timeseries.isNotEmpty) {
      latestData = timeseries.last;
    }
    
    // Extract real device data
    // Support both doorStatus (string) and legacy door (integer) formats
    final deviceData = {
      'liveData': {
        'temperatureC': latestData['temperatureC'] ?? (deviceId == '20220000007549' ? -76.7 : 37.0),
        'temperatureF': latestData['temperatureF'],
        'humidity': latestData['humidity'],
        'co2Percent': latestData['co2Percent'],
        'o2Percent': latestData['o2Percent'],
        // Use doorStatus if available (string format), otherwise fall back to door (integer)
        if (latestData['doorStatus'] != null)
          'doorStatus': latestData['doorStatus']
        else if (latestData['door'] != null)
          'door': latestData['door'],
        'status': latestData['status'] ?? 'online',
        'timestamp': latestData['timestamp'] ?? DateTime.now().millisecondsSinceEpoch,
        'battery': latestData['battery'],
        'pressure': latestData['pressure'],
      },
      'analytics': analytics,
      'timeseries': timeseries,
    };
    
    print('🔍 DeviceArchitectureMap: Real data for $deviceId:');
    print('   LiveData: ${deviceData['liveData']}');
    print('   Analytics: ${analytics != null ? 'Available' : 'None'}');
    print('   Timeseries samples: ${timeseries.length}');
    
    // Debug the data types
    final liveData = deviceData['liveData'] as Map<String, dynamic>;
    liveData.forEach((key, value) {
      print('   $key: ${value.runtimeType} = $value');
    });
    
    return deviceData;
  }

  void _testDoorStatusToggle() async {
    print('🚪 Testing door status toggle...');
    
    try {
      // Toggle door status for testing
      for (final deviceId in _devicePredictions.keys) {
        final timeseries = _timeseriesData[deviceId] ?? [];
        if (timeseries.isNotEmpty) {
          // Get the latest data point
          final latestData = timeseries.last;
          // Toggle doorStatus: "open" <-> "closed"
          final currentStatus = latestData['doorStatus']?.toString().toLowerCase() ?? 
                               ((latestData['door'] ?? 0) == 1 ? 'closed' : 'open');
          final newDoorStatus = currentStatus == 'open' ? 'closed' : 'open';
          
          // Update Firebase database with doorStatus (string format)
          await _database.child('devices').child(deviceId).child('liveData').child('doorStatus').set(newDoorStatus);
          
          // Update timestamp
          await _database.child('devices').child(deviceId).child('liveData').child('timestamp').set(DateTime.now().millisecondsSinceEpoch);
          
          // Update local state
          timeseries[timeseries.length - 1] = {
            ...latestData,
            'door': newDoorStatus,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
          };
          
          print('🚪 Toggled door status for $deviceId: ${newDoorStatus == 1 ? 'OPEN' : 'CLOSED'}');
          print('✅ Updated Firebase database: /devices/$deviceId/liveData/door = $newDoorStatus');
          print('✅ Updated Firebase database: /devices/$deviceId/liveData/timestamp = ${DateTime.now().millisecondsSinceEpoch}');
        }
      }
      
      // Trigger rebuild
      setState(() {});
      
    } catch (e) {
      print('❌ Error updating door status: $e');
    }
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
          // Debug button to test door status changes
          IconButton(
            onPressed: () {
              _testDoorStatusToggle();
            },
            icon: const Icon(Icons.door_front_door),
            tooltip: 'Test Door Status',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                _isLoading = true;
              });
              _loadAnalyticsData();
            },
          ),
        ],
      ),
      body: !_hasRunDiagnostics
          ? _buildRunDiagnosticsPrompt()
          : _isLoading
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
  
  Widget _buildRunDiagnosticsPrompt() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Icon
            Container(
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
                Icons.dashboard,
                size: 80,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 32),
            
            // Title
            ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: [AppColors.primary, Colors.blue.shade300],
              ).createShader(bounds),
              child: Text(
                'PROBABLE FAILURES ANALYSIS',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 2,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
            
            // Subtitle
            Text(
              'Run predictive diagnostics to detect potential device failures',
              style: TextStyle(
                fontSize: 16,
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 40),
            
            // Run Diagnostics Button
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, Colors.purple.shade600],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.4),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: ElevatedButton.icon(
                onPressed: () {
                  _showMemoryWarningDialog();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.analytics, color: Colors.white, size: 28),
                label: const Text(
                  'Run Diagnostics',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            
            // Info card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.primary.withOpacity(0.3),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: AppColors.primary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'What this analyzes:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildInfoItem('📊 Health Index calculation'),
                  _buildInfoItem('⏱️ Remaining Useful Life (RUL)'),
                  _buildInfoItem('⚠️ Potential failure detection'),
                  _buildInfoItem('📈 Device architecture mapping'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildInfoItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: AppColors.success, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  void _showMemoryWarningDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.orange.shade400, Colors.red.shade400],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.warning, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Memory Warning',
                style: TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Running diagnostics will load and analyze large amounts of timeseries data.',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.shade300),
              ),
              child: Row(
                children: [
                  Icon(Icons.memory, color: Colors.orange.shade700, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Estimated memory usage: ~5-15 MB',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.orange.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Make sure you have sufficient device memory before proceeding.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primary, Colors.purple.shade600],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _startDiagnostics();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Proceed',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  void _startDiagnostics() {
    setState(() {
      _isLoading = true;
      _hasRunDiagnostics = true;
    });
    
    _loadAnalyticsData();
    _loadTimeseriesData();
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
            'ULT FREEZER & CO₂ INCUBATOR ANALYSIS',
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
                  'Predictive analysis will appear here once your ULT Freezer and CO₂ Incubator start sending data.',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Temperature, door status, and sensor readings will be analyzed for potential failures.',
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
      itemBuilder: (context, index) {
        final deviceId = _devicePredictions.keys.elementAt(index);
        final prediction = _devicePredictions[deviceId]!;

        final healthIndex = (prediction['healthIndex'] as num?)?.toDouble() ?? 0.0;
        final rulDays = (prediction['rulDays'] as num?)?.toInt() ?? 0;
        final confidence = (prediction['confidence'] as num?)?.toDouble() ?? 0.0;
        final predictions = (prediction['predictions'] as List<dynamic>?)?.cast<String>() ?? [];
        final riskLevel = prediction['riskLevel'] as String? ?? 'unknown';
        final lastAnalysis = (prediction['lastAnalysis'] as num?)?.toInt() ?? 0;

        return Card(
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
                      deviceId == '20220000007549' ? Icons.ac_unit : Icons.science,
                      color: AppColors.primary,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        deviceId == '20220000007549' 
                            ? 'Ultra-Low Temperature Freezer' 
                            : 'CO₂ Incubator',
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

                // Device Architecture Map (Default View)
                DeviceArchitectureMap(
                  deviceId: deviceId,
                  deviceType: deviceId == '20220000007549' ? 'ULT Freezer' : 'CO2 Incubator',
                  deviceData: _getRealDeviceData(deviceId),
                  detectedIssues: predictions,
                ),
                const SizedBox(height: 16),

                // Predictions
                if (predictions.isNotEmpty) ...[
                  Text(
                    'Detected Issues:',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...predictions.map((prediction) => Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.red.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.warning, color: Colors.red, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            prediction,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )),
                  const SizedBox(height: 16),
                ],

                // Last Analysis
                Text(
                  'Analysis based on last 24h data: ${_formatTimestamp(lastAnalysis)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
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
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return '${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }
}
