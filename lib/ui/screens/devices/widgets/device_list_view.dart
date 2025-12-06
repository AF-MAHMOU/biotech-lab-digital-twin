import 'package:flutter/material.dart';
import '../../../../data/models/device_model.dart';
import 'device_card.dart';
import 'device_delete_dialog.dart';
import '../utils/device_extensions.dart';

class DeviceListView extends StatelessWidget {
  final List<DeviceModel> devices;
  final bool showDeleteButton;

  const DeviceListView({
    super.key,
    required this.devices,
    this.showDeleteButton = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: devices.map((device) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DeviceCard(
            device: device,
            onDelete: showDeleteButton && device.canBeDeletedByUser(context)
                ? () => _showDeleteDialog(context, device)
                : null,
          ),
        );
      }).toList(),
    );
  }

  void _showDeleteDialog(BuildContext context, DeviceModel device) {
    showDialog(
      context: context,
      builder: (context) => DeviceDeleteDialog(device: device),
    );
  }
}

