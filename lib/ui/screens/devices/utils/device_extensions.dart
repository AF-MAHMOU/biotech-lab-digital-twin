import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../data/models/device_model.dart';
import '../../../../state/auth/auth_provider.dart';

extension DeviceExtensions on DeviceModel {
  String get formattedLastSeen {
    if (lastSeen == null) return 'Never';

    final now = DateTime.now();
    final difference = now.difference(lastSeen!);

    if (difference.isNegative) return 'Never';

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  bool canBeDeletedByUser(BuildContext context) {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    return user?.isOwner == true || user?.isAdmin == true;
  }

  bool canBeConfiguredByUser(BuildContext context) {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    return user?.role == AppConstants.roleOwner ||
        user?.role == AppConstants.roleAdmin ||
        user?.role == AppConstants.roleTech;
  }
}

