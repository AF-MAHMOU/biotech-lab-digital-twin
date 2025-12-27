import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../data/models/device_model.dart';
import '../../../../data/sources/rtdb_source.dart';
import '../../../../state/auth/auth_provider.dart';

class DeviceDeleteDialog extends StatefulWidget {
  final DeviceModel device;

  const DeviceDeleteDialog({
    super.key,
    required this.device,
  });

  @override
  State<DeviceDeleteDialog> createState() => _DeviceDeleteDialogState();
}

class _DeviceDeleteDialogState extends State<DeviceDeleteDialog> {
  bool _deleteTimeseries = false;
  bool _isDeleting = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.warning, color: Colors.red),
          const SizedBox(width: 12),
          const Text('Delete Device'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Are you sure you want to delete "${widget.device.displayName}"?',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Device Backup',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'This device will be backed up to "device_backup" in the database. It can be restored later from the restore area.',
                  style: TextStyle(color: Colors.blue.shade900, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          CheckboxListTile(
            value: _deleteTimeseries,
            onChanged: _isDeleting
                ? null
                : (value) => setState(() => _deleteTimeseries = value ?? false),
            title: const Text(
              'Delete Timeseries Data',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text(
              '⚠️ This action cannot be undone. Historical data will be permanently lost.',
              style: TextStyle(color: Colors.red),
            ),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isDeleting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isDeleting ? null : () => _handleDelete(context),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          child: _isDeleting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Text('Delete'),
        ),
      ],
    );
  }

  Future<void> _handleDelete(BuildContext context) async {
    setState(() => _isDeleting = true);

    try {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Deleting device...'),
            ],
          ),
          duration: Duration(seconds: 2),
        ),
      );

      // Get organizationId from AuthProvider
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final rtdbSource = RTDBSource(organizationId: authProvider.activeOrgId);
      await rtdbSource.deleteDevice(
        widget.device.id,
        deleteTimeseries: _deleteTimeseries,
      );

      try {
        await rtdbSource.deleteDeviceSetupRequest(widget.device.id);
      } catch (e) {
        print('Note: device_setup not found for ${widget.device.id} (may not exist)');
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_deleteTimeseries
                ? 'Device deleted successfully (timeseries data permanently removed)'
                : 'Device deleted successfully (backed up and can be restored)'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDeleting = false);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete device: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
}

