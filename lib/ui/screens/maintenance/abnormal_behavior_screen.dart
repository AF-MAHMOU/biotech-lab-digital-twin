import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../services/maintenance_service.dart';
import '../../../state/auth/auth_provider.dart';

class AbnormalBehaviorScreen extends StatefulWidget {
  const AbnormalBehaviorScreen({super.key});

  @override
  State<AbnormalBehaviorScreen> createState() => _AbnormalBehaviorScreenState();
}

class _AbnormalBehaviorScreenState extends State<AbnormalBehaviorScreen> {
  List<Map<String, dynamic>> _anomaliesData = [];
  Map<String, String> _deviceNames = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    // Clear cache to ensure fresh data
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    MaintenanceService.clearCache(organizationId: authProvider.activeOrgId);
    _loadDeviceNames();
    _loadAnomaliesData();
  }

  /// Load device names from devices collection
  void _loadDeviceNames() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final database = FirebaseDatabase.instance.ref();
    final orgId = authProvider.activeOrgId;
    final devicesPath = orgId != null && orgId.isNotEmpty 
        ? database.child('organizations').child(orgId).child('devices')
        : database.child('devices');
    devicesPath.once().then((snapshot) {
      if (!mounted) return;
      
      final devicesData = snapshot.snapshot.value;
      
      if (devicesData == null || devicesData is! Map) {
        return;
      }
      
      final devices = devicesData;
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
      print('⚠️ AbnormalBehavior: Error loading device names: $error');
    });
  }

  void _loadAnomaliesData() {
    // Use MaintenanceService to get abnormal events
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    MaintenanceService.getAbnormalEvents(organizationId: authProvider.activeOrgId).listen((events) {
      if (mounted) {
        setState(() {
          _anomaliesData = events;
          _isLoading = false;
        });
      }
    });
  }

  Color _getSeverityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical':
        return Colors.red;
      case 'warning':
        return Colors.orange;
      case 'info':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  IconData _getSeverityIcon(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical':
        return Icons.error;
      case 'warning':
        return Icons.warning;
      case 'info':
        return Icons.info;
      default:
        return Icons.notification_important;
    }
  }

  String _getAnomalyTypeDescription(String type) {
    switch (type.toLowerCase()) {
      case 'temperature_high':
        return 'Temperature above normal range';
      case 'temperature_low':
        return 'Temperature below normal range';
      case 'temperature_rapid_change':
        return 'Rapid temperature change';
      case 'temperature_instability':
        return 'Temperature instability';
      case 'door_open_long':
        return 'Door open for extended period';
      case 'vibration_high':
        return 'High vibration detected';
      case 'humidity_low':
        return 'Humidity below normal range';
      case 'humidity_high':
        return 'Humidity above normal range';
      case 'co2_high':
        return 'CO₂ concentration above normal';
      case 'co2_low':
        return 'CO₂ concentration below normal';
      case 'o2_high':
        return 'O₂ concentration above normal';
      case 'o2_low':
        return 'O₂ concentration below normal';
      case 'sensor_stuck':
        return 'Sensor stuck or not responding';
      case 'sensor_aging':
        return 'Sensor degradation detected';
      case 'recovery_time_excessive':
        return 'Excessive recovery time';
      case 'ml_anomaly':
        return 'Machine learning anomaly detected';
      default:
        return 'Anomaly detected';
    }
  }

  /// Build a descriptive message from type and meta data if message/reason are missing
  String _buildMessageFromType(String type, Map<String, dynamic>? meta) {
    final typeLower = type.toLowerCase();
    
    // Temperature anomalies
    if (typeLower.contains('temperature')) {
      if (meta != null) {
        final value = meta['value'];
        final threshold = meta['threshold'];
        final average = meta['average'];
        
        if (typeLower.contains('high')) {
          if (value != null && threshold != null) {
            final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
            final thresh = threshold is num ? threshold.toDouble() : (double.tryParse(threshold.toString()) ?? 0);
            return 'Temperature reached ${val.toStringAsFixed(1)}°C (threshold: ${thresh.toStringAsFixed(1)}°C)';
          } else if (value != null) {
            final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
            return 'Temperature is high: ${val.toStringAsFixed(1)}°C';
          }
        } else if (typeLower.contains('low')) {
          if (value != null && threshold != null) {
            final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
            final thresh = threshold is num ? threshold.toDouble() : (double.tryParse(threshold.toString()) ?? 0);
            return 'Temperature dropped to ${val.toStringAsFixed(1)}°C (threshold: ${thresh.toStringAsFixed(1)}°C)';
          } else if (value != null) {
            final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
            return 'Temperature is low: ${val.toStringAsFixed(1)}°C';
          }
        } else if (typeLower.contains('rapid') || typeLower.contains('change')) {
          final change = meta['change'];
          final timeDiff = meta['timeDiff'];
          if (change != null && timeDiff != null) {
            final chg = change is num ? change.toDouble() : (double.tryParse(change.toString()) ?? 0);
            final td = timeDiff is num ? timeDiff.toDouble() : (double.tryParse(timeDiff.toString()) ?? 0);
            return 'Rapid temperature change: ${chg.toStringAsFixed(1)}°C in ${td.toStringAsFixed(1)} minutes';
          }
        } else if (typeLower.contains('instability')) {
          final range = meta['range'];
          if (range != null) {
            final rng = range is num ? range.toDouble() : (double.tryParse(range.toString()) ?? 0);
            return 'Temperature instability: range of ${rng.toStringAsFixed(1)}°C';
          }
        }
        
        if (value != null && average != null) {
          final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
          final avg = average is num ? average.toDouble() : (double.tryParse(average.toString()) ?? 0);
          return 'Temperature anomaly: ${val.toStringAsFixed(1)}°C (average: ${avg.toStringAsFixed(1)}°C)';
        }
      }
      return 'Temperature anomaly detected';
    }
    
    // Door anomalies
    if (typeLower.contains('door')) {
      if (meta != null) {
        final duration = meta['duration'];
        final minutes = meta['minutes'];
        if (duration != null || minutes != null) {
          final mins = minutes ?? (duration is num ? duration / 60 : null);
          if (mins != null) {
            return 'Door has been open for ${mins.toStringAsFixed(0)} minutes';
          }
        }
      }
      return 'Door anomaly detected';
    }
    
    // Vibration anomalies
    if (typeLower.contains('vibration')) {
      if (meta != null) {
        final value = meta['value'];
        final threshold = meta['threshold'];
        if (value != null && threshold != null) {
          final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
          final thresh = threshold is num ? threshold.toDouble() : (double.tryParse(threshold.toString()) ?? 0);
          return 'Vibration level: ${val.toStringAsFixed(3)} (threshold: ${thresh.toStringAsFixed(3)})';
        } else if (value != null) {
          final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
          return 'High vibration detected: ${val.toStringAsFixed(3)}';
        }
      }
      return 'Vibration anomaly detected';
    }
    
    // Humidity anomalies
    if (typeLower.contains('humidity')) {
      if (meta != null) {
        final value = meta['value'];
        final threshold = meta['threshold'];
        if (value != null && threshold != null) {
          final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
          final thresh = threshold is num ? threshold.toDouble() : (double.tryParse(threshold.toString()) ?? 0);
          final direction = typeLower.contains('high') ? 'above' : 'below';
          return 'Humidity $direction normal: ${val.toStringAsFixed(1)}% (threshold: ${thresh.toStringAsFixed(1)}%)';
        } else if (value != null) {
          final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
          return 'Humidity anomaly: ${val.toStringAsFixed(1)}%';
        }
      }
      return 'Humidity anomaly detected';
    }
    
    // CO2/O2 anomalies
    if (typeLower.contains('co2') || typeLower.contains('o2')) {
      if (meta != null) {
        final value = meta['value'];
        final threshold = meta['threshold'];
        final gas = typeLower.contains('co2') ? 'CO₂' : 'O₂';
        if (value != null && threshold != null) {
          final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
          final thresh = threshold is num ? threshold.toDouble() : (double.tryParse(threshold.toString()) ?? 0);
          final direction = typeLower.contains('high') ? 'above' : 'below';
          return '$gas concentration $direction normal: ${val.toStringAsFixed(1)}% (threshold: ${thresh.toStringAsFixed(1)}%)';
        } else if (value != null) {
          final val = value is num ? value.toDouble() : (double.tryParse(value.toString()) ?? 0);
          return '$gas anomaly: ${val.toStringAsFixed(1)}%';
        }
      }
      return 'Gas concentration anomaly detected';
    }
    
    // Sensor issues
    if (typeLower.contains('sensor')) {
      if (meta != null) {
        final sensorType = meta['sensorType'] ?? meta['sensor'];
        if (sensorType != null) {
          return '$sensorType sensor issue detected';
        }
      }
      return 'Sensor anomaly detected';
    }
    
    // Recovery time
    if (typeLower.contains('recovery')) {
      if (meta != null) {
        final time = meta['time'] ?? meta['recoveryTime'];
        final minutes = meta['minutes'];
        if (time != null || minutes != null) {
          final mins = minutes ?? (time is num ? time / 60 : null);
          if (mins != null) {
            final m = mins is num ? mins.toDouble() : (double.tryParse(mins.toString()) ?? 0);
            return 'Excessive recovery time: ${m.toStringAsFixed(1)} minutes';
          }
        }
      }
      return 'Recovery time anomaly detected';
    }
    
    // Fallback: use type description
    return _getAnomalyTypeDescription(type);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Abnormal Behavior'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh anomalies',
            enableFeedback: false,
            onPressed: () {
              setState(() {
                _isLoading = true;
              });
              _loadAnomaliesData();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _hasAnomalies()
              ? _buildAnomaliesList()
              : _buildEmptyState(),
    );
  }

  bool _hasAnomalies() {
    print('🔍 DEBUG: _hasAnomalies called, _anomaliesData type: ${_anomaliesData.runtimeType}');
    print('🔍 DEBUG: _anomaliesData length: ${_anomaliesData.length}');
    return _anomaliesData.isNotEmpty;
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_circle_outline,
                size: 64,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'All Systems Normal',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: context.themeTextPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No abnormal behavior detected in any of your devices.',
              style: TextStyle(
                fontSize: 16,
                color: context.themeTextSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.monitor_heart,
                      size: 48,
                      color: Colors.green,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Monitoring Active',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: context.themeTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Your devices are being continuously monitored for anomalies.',
                      style: TextStyle(
                        fontSize: 14,
                        color: context.themeTextSecondary,
                      ),
                      textAlign: TextAlign.center,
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

  Widget _buildAnomaliesList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _anomaliesData.length,
      itemBuilder: (context, index) {
        final anomaly = _anomaliesData[index];
        final deviceId = anomaly['deviceId'] as String? ?? 'unknown';
        final deviceName = _deviceNames[deviceId] ?? anomaly['deviceName'] as String? ?? 'Device $deviceId';
        final type = anomaly['type'] as String? ?? 'unknown';
        final severity = anomaly['severity'] as String? ?? 'info';
        
        // Handle timestamp - can be DateTime, int (milliseconds), or int (seconds)
        int timestampMs = 0;
        if (anomaly['timestamp'] is DateTime) {
          timestampMs = (anomaly['timestamp'] as DateTime).millisecondsSinceEpoch;
        } else if (anomaly['timestamp'] is int) {
          final ts = anomaly['timestamp'] as int;
          // If timestamp is too small (< year 2001 in milliseconds), assume seconds
          timestampMs = ts < 946684800000 ? ts * 1000 : ts;
        }
        
        final meta = anomaly['meta'] != null 
            ? Map<String, dynamic>.from(anomaly['meta'] as Map)
            : null;
        
        // Get message - check both 'message' and 'reason' fields, or build from type/meta
        String message = anomaly['message'] as String? ?? 
                        anomaly['reason'] as String? ?? 
                        _buildMessageFromType(type, meta);

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: _getSeverityColor(severity).withOpacity(0.3),
              width: 2,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Icon(
                      _getSeverityIcon(severity),
                      color: _getSeverityColor(severity),
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            deviceName,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: context.themeTextPrimary,
                            ),
                          ),
                          Text(
                            _getAnomalyTypeDescription(type),
                            style: TextStyle(
                              fontSize: 14,
                              color: context.themeTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _getSeverityColor(severity).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _getSeverityColor(severity).withOpacity(0.5),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        severity.toUpperCase(),
                        style: TextStyle(
                          color: _getSeverityColor(severity),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Message - Show prominently
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _getSeverityColor(severity).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _getSeverityColor(severity).withOpacity(0.5),
                      width: 2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message,
                        style: TextStyle(
                          fontSize: 15,
                          color: context.themeTextPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      // Show key values from meta prominently
                      if (meta != null && meta.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (meta['value'] != null)
                              _buildValueChip('Value', '${meta['value']}', _getSeverityColor(severity)),
                            if (meta['threshold'] != null)
                              _buildValueChip('Threshold', '${meta['threshold']}', Colors.grey),
                            if (meta['average'] != null)
                              _buildValueChip('Average', '${meta['average']}', Colors.blue),
                            if (meta['change'] != null)
                              _buildValueChip('Change', '${meta['change']}', _getSeverityColor(severity)),
                            if (meta['range'] != null)
                              _buildValueChip('Range', '${meta['range']}', Colors.orange),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // Additional meta information if available
                if (meta != null && meta.isNotEmpty && meta.length > 3) ...[
                  const SizedBox(height: 12),
                  ExpansionTile(
                    title: Text(
                      'Additional Details',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: context.themeTextSecondary,
                      ),
                    ),
                    children: [
                      ...meta.entries.where((e) => 
                        !['value', 'threshold', 'average', 'change', 'range'].contains(e.key)
                      ).map((entry) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${entry.key}: ',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: context.themeTextSecondary,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${entry.value}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.themeTextPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )),
                    ],
                  ),
                ],

                const SizedBox(height: 12),

                // Timestamp
                Row(
                  children: [
                    Icon(
                      Icons.access_time,
                      size: 16,
                      color: context.themeTextSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _formatTimestamp(timestampMs),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.themeTextSecondary,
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

  String _formatTimestamp(int timestampMs) {
    if (timestampMs == 0) return 'Unknown time';
    final date = DateTime.fromMillisecondsSinceEpoch(timestampMs);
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

  Widget _buildValueChip(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.themeTextSecondary,
            ),
          ),
          Text(
            value,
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
}
