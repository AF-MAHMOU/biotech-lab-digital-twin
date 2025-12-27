import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../state/auth/auth_provider.dart';

class DevicesViewModel {
  static bool canAddDevice(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    return authProvider.isOwner || authProvider.isAdmin;
  }

  static bool canConfigureDevice(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    return authProvider.isOwner || authProvider.isAdmin || authProvider.isTech;
  }

  static bool canViewDeviceControls(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    return !authProvider.isViewer;
  }
}

