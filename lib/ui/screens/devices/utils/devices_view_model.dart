import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../state/auth/auth_provider.dart';

class DevicesViewModel {
  static bool canAddDevice(BuildContext context) {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    return user?.isOwner == true || user?.isAdmin == true;
  }

  static bool canConfigureDevice(BuildContext context) {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    return user?.role == AppConstants.roleOwner ||
        user?.role == AppConstants.roleAdmin ||
        user?.role == AppConstants.roleTech;
  }

  static bool canViewDeviceControls(BuildContext context) {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    return user?.role != AppConstants.roleViewer;
  }
}

