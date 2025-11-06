import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../services/maintenance_service.dart';

class AbnormalBehaviorScreen extends StatefulWidget {
  const AbnormalBehaviorScreen({super.key});

  @override
  State<AbnormalBehaviorScreen> createState() => _AbnormalBehaviorScreenState();
}

class _AbnormalBehaviorScreenState extends State<AbnormalBehaviorScreen> {
  List<Map<String, dynamic>> _anomaliesData = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    // Clear cache to ensure fresh data
    MaintenanceService.clearCache();
    _loadAnomaliesData();
  }

  void _loadAnomaliesData() {
    // Use MaintenanceService to get abnormal events
    MaintenanceService.getAbnormalEvents().listen((events) {
      if (mounted) {
        print('🔍 DEBUG: Received events type: ${events.runtimeType}');
        print('🔍 DEBUG: Events length: ${events.length}');
        setState(() {
          _anomaliesData = events;
          _isLoading = false;
        });
        print('🔍 DEBUG: Loaded ${events.length} abnormal events');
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
      case 'door_open_long':
        return 'Door open for extended period';
      case 'vibration_high':
        return 'High vibration detected';
      case 'humidity_low':
        return 'Humidity below normal range';
      case 'co2_high':
        return 'CO₂ concentration above normal';
      case 'co2_low':
        return 'CO₂ concentration below normal';
      case 'ml_anomaly':
        return 'Machine learning anomaly detected';
      default:
        return 'Anomaly detected';
    }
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
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No abnormal behavior detected in any of your devices.',
              style: TextStyle(
                fontSize: 16,
                color: AppColors.textSecondary,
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
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Your devices are being continuously monitored for anomalies.',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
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
    print('🔍 DEBUG: Total anomalies to display: ${_anomaliesData.length}');

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _anomaliesData.length,
      itemBuilder: (context, index) {
        final anomaly = _anomaliesData[index];
        final deviceId = anomaly['deviceId'] as String;
        final type = anomaly['type'] as String? ?? 'unknown';
        final message = anomaly['message'] as String? ?? 'Anomaly detected';
        final severity = anomaly['severity'] as String? ?? 'info';
        final timestamp = anomaly['timestamp'] is DateTime 
            ? (anomaly['timestamp'] as DateTime).millisecondsSinceEpoch ~/ 1000
            : (anomaly['timestamp'] as num?)?.toInt() ?? 0;
        final meta = anomaly['meta'] != null 
            ? Map<String, dynamic>.from(anomaly['meta'] as Map)
            : null;
        
        // Debug: Print severity to see what we're getting
        print('🚨 DEBUG: Severity = "$severity", Color = ${_getSeverityColor(severity)}');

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
                            deviceId == '20220000007549' 
                                ? 'Ultra-Low Temperature Freezer' 
                                : 'CO₂ Incubator',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            _getAnomalyTypeDescription(type),
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColors.textSecondary,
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

                // Message
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _getSeverityColor(severity).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _getSeverityColor(severity).withOpacity(0.4),
                      width: 2,
                    ),
                  ),
                  child: Text(
                    message,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),

                // Meta information if available
                if (meta != null && meta.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Details:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...meta.entries.map((entry) => Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 2),
                    child: Text(
                      '${entry.key}: ${entry.value}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )),
                ],

                const SizedBox(height: 12),

                // Timestamp
                Row(
                  children: [
                    Icon(
                      Icons.access_time,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _formatTimestamp(timestamp),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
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

  String _formatTimestamp(int timestamp) {
    if (timestamp == 0) return 'Unknown time';
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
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
