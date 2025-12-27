import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/sources/rtdb_source.dart';
import '../../../state/auth/auth_provider.dart';
import '../../widgets/device_image_widget.dart';

class DeletedDevicesScreen extends StatefulWidget {
  const DeletedDevicesScreen({super.key});

  @override
  State<DeletedDevicesScreen> createState() => _DeletedDevicesScreenState();
}

class _DeletedDevicesScreenState extends State<DeletedDevicesScreen> {
  late RTDBSource _rtdbSource;
  bool _isRestoring = false;
  String? _restoringDeviceId;

  @override
  void initState() {
    super.initState();
    // Initialize RTDBSource with organizationId from AuthProvider
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    _rtdbSource = RTDBSource(organizationId: authProvider.activeOrgId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deleted Devices'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          final user = authProvider.user;
          final canRestore = authProvider.isOwner || authProvider.isAdmin;
          
          if (!canRestore) {
            return Center(
              child: Card(
                margin: const EdgeInsets.all(16),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock, size: 64, color: Colors.grey),
                      const SizedBox(height: 16),
                      const Text(
                        'Access Denied',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Only Owners and Admins can restore deleted devices.',
                        style: TextStyle(color: Colors.grey),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return StreamBuilder<List<Map<String, dynamic>>>(
            stream: _rtdbSource.getDeletedDevicesStream(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error_outline, size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text('Error: ${snapshot.error}'),
                    ],
                  ),
                );
              }

              final deletedDevices = snapshot.data ?? [];

              if (deletedDevices.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.delete_outline, size: 80, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text(
                        'No Deleted Devices',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Deleted devices will appear here',
                        style: TextStyle(color: Colors.grey.shade500),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: deletedDevices.length,
                itemBuilder: (context, index) {
                  final backup = deletedDevices[index];
                  final deviceId = backup['deviceId'] as String;
                  final deviceData = backup['deviceData'] as Map?;
                  final deletedAt = backup['deletedAt'] as String?;
                  final deleteTimeseries = backup['deleteTimeseries'] as bool? ?? false;
                  final restored = backup['restored'] as bool? ?? false;

                  if (deviceData == null) {
                    return const SizedBox.shrink();
                  }

                  final deviceName = deviceData['displayName'] ?? deviceData['profile']?['name'] ?? 'Unknown Device';
                  final deviceType = deviceData['type'] ?? 'unknown';
                  final isRestoring = _isRestoring && _restoringDeviceId == deviceId;

                  return Card(
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header
                          Row(
                            children: [
                              DeviceCardImage(
                                imageUrl: deviceData['imageUrl'],
                                deviceType: deviceType,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      deviceName,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      deviceType.toUpperCase(),
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (restored)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: Colors.green.shade200),
                                  ),
                                  child: const Text(
                                    'Restored',
                                    style: TextStyle(
                                      color: Colors.green,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const Divider(),
                          
                          // Info
                          Row(
                            children: [
                              Icon(Icons.schedule, size: 16, color: Colors.grey),
                              const SizedBox(width: 8),
                              Text(
                                deletedAt != null
                                    ? 'Deleted: ${_formatDate(deletedAt)}'
                                    : 'Deleted: Unknown',
                                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (deleteTimeseries)
                            Row(
                              children: [
                                Icon(Icons.warning, size: 16, color: Colors.orange),
                                const SizedBox(width: 8),
                                Text(
                                  'Timeseries data was permanently deleted',
                                  style: TextStyle(color: Colors.orange.shade700, fontSize: 12),
                                ),
                              ],
                            ),
                          
                          const SizedBox(height: 16),
                          
                          // Actions
                          if (!restored && !isRestoring)
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => _restoreDevice(deviceId),
                                    icon: const Icon(Icons.restore),
                                    label: const Text('Restore Device'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _showPermanentDeleteDialog(context, deviceId, deviceName),
                                    icon: const Icon(Icons.delete_forever),
                                    label: const Text('Permanently Delete'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                      side: const BorderSide(color: Colors.red),
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          
                          if (isRestoring)
                            const Row(
                              children: [
                                CircularProgressIndicator(),
                                SizedBox(width: 16),
                                Text('Restoring...'),
                              ],
                            ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('MMM dd, yyyy • hh:mm a').format(date);
    } catch (e) {
      return dateString;
    }
  }

  Future<void> _restoreDevice(String deviceId) async {
    setState(() {
      _isRestoring = true;
      _restoringDeviceId = deviceId;
    });

    try {
      await _rtdbSource.restoreDevice(deviceId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Device restored successfully!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to restore device: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRestoring = false;
          _restoringDeviceId = null;
        });
      }
    }
  }

  void _showPermanentDeleteDialog(BuildContext context, String deviceId, String deviceName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: Colors.red),
            const SizedBox(width: 12),
            const Text('Permanently Delete'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you absolutely sure?',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'This will permanently delete "$deviceName" from the backup. This action CANNOT be undone.',
              style: TextStyle(color: Colors.red.shade700),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _permanentlyDeleteDevice(deviceId);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );
  }

  Future<void> _permanentlyDeleteDevice(String deviceId) async {
    try {
      await _rtdbSource.permanentlyDeleteDevice(deviceId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Device permanently deleted'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
}

