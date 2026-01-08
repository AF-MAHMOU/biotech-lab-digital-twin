import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../data/models/device_model.dart';
import '../../../../data/models/device_snapshot_model.dart';
import '../../../../data/sources/rtdb_source.dart';
import '../../../../state/auth/auth_provider.dart';
import '../../../widgets/device_image_widget.dart';
import '../../device_detail/device_detail_screen.dart';
import '../../device_config/device_configuration_screen.dart';
import '../snapshot_setup_dialog.dart';
import '../utils/device_control_builder.dart';
import '../utils/device_extensions.dart';

class DeviceCard extends StatelessWidget {
  final DeviceModel device;
  final VoidCallback? onDelete;

  const DeviceCard({
    super.key,
    required this.device,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: device.isDeviceOnline 
              ? Colors.green.shade100 
              : Colors.grey.shade200,
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context),
            const SizedBox(height: 16),
            _buildStatusSection(),
            const SizedBox(height: 16),
            _buildControls(context),
            const SizedBox(height: 16),
            _buildActionButtons(context),
            if (device.canBeConfiguredByUser(context)) ...[
              const SizedBox(height: 12),
              _buildSnapshotButton(context),
            ],
            if (onDelete != null) ...[
              const SizedBox(height: 12),
              _buildDeleteButton(context),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Device image with status badge
        Stack(
          children: [
            DeviceCardImage(
              imageUrl: device.imageUrl,
              deviceType: device.type ?? 'unknown',
            ),
            if (!device.isDeviceOnline)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.cloud_off,
                    size: 14,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                device.displayName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                device.model ?? 'Unknown Model',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 12,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    device.location ?? 'No location',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatusSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: device.isDeviceOnline 
            ? Colors.green.shade50 
            : Colors.red.shade50.withOpacity(0.8),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: device.isDeviceOnline 
              ? Colors.green.shade200 
              : Colors.red.shade200,
        ),
      ),
      child: Row(
        children: [
          if (device.isDeviceOnline)
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.green,
              ),
            )
          else
            Icon(
              Icons.cloud_off_rounded,
              size: 16,
              color: Colors.red.shade700,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.isDeviceOnline ? 'Device Online' : 'Device Offline',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: device.isDeviceOnline 
                        ? Colors.green.shade800 
                        : Colors.red.shade700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  device.isDeviceOnline 
                      ? 'Sending live data'
                      : 'Last connection: ${device.formattedLastSeen}',
                  style: TextStyle(
                    fontSize: 12,
                    color: device.isDeviceOnline 
                        ? Colors.green.shade600 
                        : Colors.red.shade600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(BuildContext context) {
    final controls = DeviceControlBuilder.buildControlsForGrid(device);
    
    if (controls.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            'No sensor data available',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 2.5,
      ),
      itemCount: controls.length,
      itemBuilder: (context, index) => controls[index],
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => DeviceDetailScreen(device: device),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.visibility, size: 18),
                SizedBox(width: 8),
                Text('View Details'),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        if (device.canBeConfiguredByUser(context))
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => DeviceConfigurationScreen(device: device),
                  ),
                );
              },
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.settings, size: 18),
                  SizedBox(width: 8),
                  Text('Configure'),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSnapshotButton(BuildContext context) {
    final deviceId = device.id;
    if (deviceId == null) {
      return const SizedBox.shrink();
    }

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId;
    if (orgId == null) {
      return const SizedBox.shrink();
    }

    final rtdbSource = RTDBSource(organizationId: orgId);
    final snapshotAgentId = '${deviceId}_snapshot';

    // Check if snapshot agent device exists AND if snapshots exist
    return StreamBuilder<DeviceModel?>(
      stream: rtdbSource.getDeviceStream(snapshotAgentId),
      builder: (context, agentSnapshot) {
        // Also check for snapshots
        return StreamBuilder<List<DeviceSnapshot>>(
          stream: rtdbSource.getSnapshotsStream(deviceId),
          builder: (context, snapshotsSnapshot) {
            final hasSnapshotAgent = agentSnapshot.data != null;
            final snapshots = snapshotsSnapshot.data ?? [];
            final hasSnapshots = snapshots.isNotEmpty;
            final count = snapshots.length;

            // If snapshots exist OR snapshot agent exists, show "View Snapshots" button
            if (hasSnapshots || hasSnapshotAgent) {
              return Column(
                children: [
                  _buildSnapshotButtonWidget(
                    context,
                    hasSnapshots: hasSnapshots,
                    count: count,
                  ),
                  if (hasSnapshotAgent) ...[
                    const SizedBox(height: 8),
                    _buildViewStreamButton(context),
                  ],
                ],
              );
            } else {
              // No snapshots and no snapshot agent - show setup button
              return _buildSnapshotButtonWidget(
                context,
                hasSnapshots: false,
                count: 0,
              );
            }
          },
        );
      },
    );
  }

  Widget _buildViewStreamButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () {
          _showStreamDialog(context);
        },
        icon: const Icon(Icons.videocam_rounded),
        label: const Text('View Stream'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );
  }

  void _showStreamDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.videocam_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            const Text('View Live Stream'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This feature will open the device\'s live video stream in your browser.',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This will only work if you are connected to the same WiFi network as the device.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.orange.shade900,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'The stream will open at:',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(4),
              ),
              child: SelectableText(
                'http://10.220.48.148',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final url = Uri.parse('http://10.220.48.148');
              if (await canLaunchUrl(url)) {
                await launchUrl(url, mode: LaunchMode.externalApplication);
                Navigator.of(context).pop();
              } else {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not open stream URL'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Open Stream'),
          ),
        ],
      ),
    );
  }

  Widget _buildSnapshotButtonWidget(
    BuildContext context, {
    required bool hasSnapshots,
    required int count,
  }) {
    if (hasSnapshots) {
      // View Snapshots button
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => DeviceDetailScreen(device: device),
              ),
            ).then((_) {
              // Scroll to snapshots section after navigation
              // The snapshots section is already visible in DeviceDetailScreen
            });
          },
          icon: const Icon(Icons.camera_alt_rounded),
          label: Text('View Snapshots${count > 0 ? ' ($count)' : ''}'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
    } else {
      // Setup Snapshot button
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () {
            showDialog(
              context: context,
              builder: (context) => SnapshotSetupDialog(device: device),
            );
          },
          icon: const Icon(Icons.camera_alt_rounded),
          label: const Text('Setup Snapshot'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      );
    }
  }

  Widget _buildDeleteButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onDelete,
        icon: const Icon(Icons.delete_outline, color: Colors.red),
        label: const Text('Delete Device', style: TextStyle(color: Colors.red)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Colors.red, width: 1.5),
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );
  }
}
