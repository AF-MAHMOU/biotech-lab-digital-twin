import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart' as app_auth;
import '../../../state/devices/device_provider.dart';
import '../../../services/settings_service.dart';
import '../../../services/theme_service.dart';
import '../../../services/maintenance_service.dart';
import '../../../services/real_notification_service.dart';
import '../../../services/global_interval_service.dart';
import '../../../data/sources/user_role_source.dart';
import '../../../data/models/user_model.dart';
import '../auth/login_screen.dart';
import '../owner/owner_management_screen.dart';
import '../devices/deleted_devices_screen.dart';
import '../../widgets/organization_switcher.dart';
import '../organization/invite_user_dialog.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settingsService = SettingsService();
  final UserRoleSource _userRoleSource = UserRoleSource();
  final GlobalIntervalService _globalIntervalService = GlobalIntervalService();
  
  bool _notificationsEnabled = true;
  bool _autoRefreshEnabled = true;
  int _refreshInterval = 30;
  int? _customNotificationInterval;
  UserModel? _currentUser;
  bool _isLoadingUser = false;
  bool _isUsingDeviceIntervals = false;
  bool _isUsingCustomNotificationInterval = false;

  @override
  void initState() {
    super.initState();
    // Set organization ID for GlobalIntervalService
    final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
    _globalIntervalService.setOrganizationId(authProvider.activeOrgId);
    _loadSettings();
    _loadCurrentUser();
  }

  Future<void> _loadSettings() async {
    final notifications = await _settingsService.notificationsEnabled;
    final autoRefresh = await _settingsService.autoRefreshEnabled;
    final interval = await _settingsService.refreshInterval;
    final customNotificationInterval = await _settingsService.getCustomNotificationInterval();
    
    // Refresh interval is now always personal preference
    final isUsingCustomNotificationInterval = customNotificationInterval != null;
    
    setState(() {
      _notificationsEnabled = notifications;
      _autoRefreshEnabled = autoRefresh;
      _refreshInterval = interval; // Always use personal settings
      _customNotificationInterval = customNotificationInterval;
      _isUsingDeviceIntervals = false; // No longer relevant for refresh
      _isUsingCustomNotificationInterval = isUsingCustomNotificationInterval;
    });
  }

  Future<void> _loadCurrentUser() async {
    setState(() => _isLoadingUser = true);
    
    try {
      final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
      final authUser = authProvider.user;
      
      if (authUser != null) {
        // Get the latest user data from database
        final users = await _userRoleSource.getAllUsers();
        final currentUser = users.firstWhere(
          (user) => user.uid == authUser.uid,
          orElse: () => authUser, // Fallback to auth user if not found in database
        );
        
        setState(() => _currentUser = currentUser);
        print('✅ Loaded current user: ${currentUser.displayName} (${currentUser.email})');
      }
    } catch (e) {
      print('❌ Error loading current user: $e');
    } finally {
      if (mounted) setState(() => _isLoadingUser = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 20,
            color: Colors.white,
          ),
        ),
        centerTitle: false,
        elevation: 2,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 8.0),
            child: OrganizationSwitcherButton(),
          ),
        ],
      ),
      body: Consumer<app_auth.AuthProvider>(
        builder: (context, authProvider, child) {
          final authUser = authProvider.user;
          if (authUser == null) {
            return const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            );
          }

          // Use current user from database if available, otherwise fallback to auth user
          final user = _currentUser ?? authUser;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // User Profile Section
                _buildUserProfileSection(user, authProvider),
                const SizedBox(height: 28),
                
                // App Settings Section
                _buildAppSettingsSection(),
                const SizedBox(height: 28),
                
                // Role-specific Settings
                // TODO: Update for multi-org - check activeMembership role
                if (authProvider.isOwner || authProvider.isAdmin) ...[
                  _buildInvitationSection(authProvider),
                  const SizedBox(height: 28),
                  _buildAdminSettingsSection(),
                ],
                
                const SizedBox(height: 28),
                
                // Account Actions Section
                _buildAccountActionsSection(context, user),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildUserProfileSection(UserModel user, app_auth.AuthProvider authProvider) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withOpacity(0.05),
            AppColors.primary.withOpacity(0.02),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.themeBorder.withOpacity(0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.person, color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  'User Profile',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: context.themeTextPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _getRoleColor(authProvider.activeRole ?? 'viewer'),
                        _getRoleColor(authProvider.activeRole ?? 'viewer').withOpacity(0.8),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: _getRoleColor(authProvider.activeRole ?? 'viewer').withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                  child: Text(
                    user.displayName.isNotEmpty 
                        ? user.displayName[0].toUpperCase()
                        : user.email[0].toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.displayName.isNotEmpty ? user.displayName : 'User',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: context.themeTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user.email,
                        style: TextStyle(
                          color: context.themeTextSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _getRoleColor(authProvider.activeRole ?? 'viewer').withOpacity(0.1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _getRoleColor(authProvider.activeRole ?? 'viewer').withOpacity(0.2),
                          ),
                        ),
                        child: Text(
                          authProvider.roleDisplayName.toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _getRoleColor(authProvider.activeRole ?? 'viewer'),
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppSettingsSection() {
    return Container(
      decoration: BoxDecoration(
        color: context.themeSurface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.settings, color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  'App Settings',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: context.themeTextPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildSettingItem(
              'Notifications',
              'Push notifications for alerts',
              Icons.notifications_active,
              _notificationsEnabled,
              (value) async {
                if (!value) {
                  // Show confirmation dialog when disabling notifications
                  final confirmed = await _showNotificationDisableDialog(context);
                  if (!confirmed) {
                    return; // User cancelled, don't disable notifications
                  }
                }
                
                setState(() {
                  _notificationsEnabled = value;
                });
                await _settingsService.setNotificationsEnabled(value);
                
                // Update notification service
                if (value) {
                  await RealNotificationService().subscribeToAlerts();
                } else {
                  await RealNotificationService().unsubscribeFromAlerts();
                }
              },
            ),
            const SizedBox(height: 12),
            _buildNotificationIntervalSetting(),
            const SizedBox(height: 12),
            _buildAutoRefreshCombinedSetting(),
            const SizedBox(height: 12),
            Consumer<ThemeService>(
              builder: (context, themeService, child) {
                return _buildSettingItem(
                  'Dark Mode',
                  'Switch between light and dark theme',
                  Icons.dark_mode,
                  themeService.isDarkMode,
                  (value) async {
                    await themeService.toggleTheme();
                  },
                );
              },
            ),
            const SizedBox(height: 12),
            _buildTutorialVideoSetting(),
          ],
        ),
      ),
    );
  }

  Widget _buildTutorialVideoSetting() {
    return Container(
      decoration: BoxDecoration(
        color: context.themeBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.themeBorder.withOpacity(0.3)),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.play_circle_outline, color: AppColors.primary, size: 20),
        ),
        title: Text(
          'Watch Tutorial',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: context.themeTextPrimary,
          ),
        ),
        subtitle: Text(
          'View the app tutorial video',
          style: TextStyle(
            color: context.themeTextSecondary,
            fontSize: 13,
          ),
        ),
        trailing: Icon(Icons.arrow_forward_ios, size: 16, color: context.themeTextSecondary),
        onTap: () {
          _showTutorialVideo(context);
        },
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
    );
  }

  void _showTutorialVideo(BuildContext context) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      barrierDismissible: false,
      builder: (context) => const _TutorialVideoDialog(),
    );
  }

  Widget _buildInvitationSection(app_auth.AuthProvider authProvider) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.group_add, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text(
                  'Team Invitations',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Invite users to join your organization',
              style: TextStyle(
                fontSize: 14,
                color: context.themeTextSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () async {
                final orgId = authProvider.activeOrgId;
                final userId = authProvider.user?.uid;
                if (orgId == null || userId == null) return;

                final result = await showDialog<bool>(
                  context: context,
                  builder: (context) => InviteUserDialog(
                    organizationId: orgId,
                    createdBy: userId,
                  ),
                );

                if (result == true && mounted) {
                  // Invitation sent successfully
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Invitation sent!'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.person_add),
              label: const Text('Invite User by Email'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdminSettingsSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.admin_panel_settings, color: AppColors.warning),
                const SizedBox(width: 8),
                const Text(
                  'Administrative Settings',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildAdminSettingItem(
              'System Maintenance',
              'Schedule system maintenance',
              Icons.build_circle,
              () => _showMaintenanceDialog(context),
            ),
            _buildAdminSettingItem(
              'Data Backup',
              'Create system backup',
              Icons.backup,
              () => _showBackupDialog(context),
            ),
            _buildAdminSettingItem(
              'User Management',
              'Manage user accounts',
              Icons.people_alt,
              () => _showUserManagementDialog(context),
            ),
            _buildAdminSettingItem(
              'Deleted Devices',
              'Restore or permanently delete devices',
              Icons.delete_sweep,
              () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const DeletedDevicesScreen(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountActionsSection(BuildContext context, user) {
    return Card(
      color: context.themeCardBackground,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.account_circle, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  'Account Actions',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: context.themeTextPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildActionItem(
              'Change Password',
              'Update your password',
              Icons.lock,
              () {
                _showChangePasswordDialog(context);
              },
            ),
            _buildActionItem(
              'Export Data',
              'Download your data',
              Icons.download,
              () {
                _showExportDataDialog(context, user);
              },
            ),
            _buildActionItem(
              'Sign Out',
              'Sign out of your account',
              Icons.logout,
              () {
                _showSignOutDialog(context);
              },
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingItem(String title, String subtitle, IconData icon, bool value, Function(bool) onChanged) {
    return Container(
      decoration: BoxDecoration(
        color: context.themeBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.themeBorder.withOpacity(0.3)),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: AppColors.primary, size: 20),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: context.themeTextPrimary,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            color: context.themeTextSecondary,
            fontSize: 13,
          ),
        ),
        trailing: Transform.scale(
          scale: 1.2,
          child: Switch(
        value: value,
        onChanged: onChanged,
        activeColor: AppColors.primary,
            activeTrackColor: AppColors.primary.withOpacity(0.3),
            thumbColor: WidgetStateProperty.all(Colors.white),
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
    );
  }

  Widget _buildAdminSettingItem(String title, String subtitle, IconData icon, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: AppColors.warning),
      title: Text(title, style: TextStyle(color: context.themeTextPrimary)),
      subtitle: Text(subtitle, style: TextStyle(color: context.themeTextSecondary)),
      trailing: Icon(Icons.arrow_forward_ios, size: 16, color: context.themeTextSecondary),
      onTap: onTap,
    );
  }

  Widget _buildActionItem(String title, String subtitle, IconData icon, VoidCallback onTap, {bool isDestructive = false}) {
    return ListTile(
      leading: Icon(icon, color: isDestructive ? AppColors.error : AppColors.primary),
      title: Text(
        title,
        style: TextStyle(
          color: isDestructive ? AppColors.error : context.themeTextPrimary,
        ),
      ),
      subtitle: Text(subtitle, style: TextStyle(color: context.themeTextSecondary)),
      trailing: Icon(Icons.arrow_forward_ios, size: 16, color: context.themeTextSecondary),
      onTap: onTap,
    );
  }

  Color _getRoleColor(String role) {
    // Handle both AppConstants format and string format
    final roleLower = role.toLowerCase();
    
    if (roleLower == 'owner' || roleLower == AppConstants.roleOwner.toLowerCase()) {
      return AppColors.error;
    } else if (roleLower == 'admin' || roleLower == AppConstants.roleAdmin.toLowerCase()) {
      return AppColors.warning;
    } else if (roleLower == 'tech' || roleLower == AppConstants.roleTech.toLowerCase()) {
      return AppColors.info;
    } else if (roleLower == 'viewer' || roleLower == AppConstants.roleViewer.toLowerCase()) {
      return AppColors.success;
    } else {
      return AppColors.textSecondary;
    }
  }

  Widget _buildAutoRefreshCombinedSetting() {
    return Container(
      decoration: BoxDecoration(
        color: context.themeBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.themeBorder.withOpacity(0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Auto Refresh Toggle
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.refresh, color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Auto Refresh',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: context.themeTextPrimary,
                        ),
                      ),
                      Text(
                        'Automatically refresh device data',
                        style: TextStyle(
                          color: context.themeTextSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Transform.scale(
                  scale: 1.2,
                  child: Switch(
                    value: _autoRefreshEnabled,
                    onChanged: (value) async {
                      setState(() {
                        _autoRefreshEnabled = value;
                      });
                      await _settingsService.setAutoRefreshEnabled(value);
                    },
                    activeColor: AppColors.primary,
                    activeTrackColor: AppColors.primary.withOpacity(0.3),
                    thumbColor: WidgetStateProperty.all(Colors.white),
                  ),
                ),
              ],
            ),
            // Refresh Interval (only when auto refresh is enabled)
            if (_autoRefreshEnabled) ...[
              const SizedBox(height: 16),
              Container(
                height: 1,
                color: context.themeBorder.withOpacity(0.3),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.timer, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Refresh Interval',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: context.themeTextPrimary,
                          ),
                        ),
                        Text(
                          'Auto refresh every $_refreshInterval seconds',
                          style: TextStyle(color: context.themeTextSecondary),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primary.withOpacity(0.3),
                      ),
                    ),
                    child: DropdownButton<int>(
                      value: _refreshInterval,
                      underline: const SizedBox(),
                      icon: Icon(
                        Icons.arrow_drop_down,
                        color: AppColors.primary,
                      ),
                      items: [10, 30, 60, 120, 300].map((seconds) {
                        return DropdownMenuItem(
                          value: seconds,
                          child: Text(
                            '${seconds}s',
                            style: TextStyle(
                              color: context.themeTextPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (value) async {
                        if (value != null) {
                          setState(() {
                            _refreshInterval = value;
                          });
                          await _settingsService.setRefreshInterval(value);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationIntervalSetting() {
    return Container(
      decoration: BoxDecoration(
        color: context.themeBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.themeBorder.withOpacity(0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.notifications_active, color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  'Notification Check Interval',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: context.themeTextPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _customNotificationInterval != null 
                  ? 'Check alerts every ${_customNotificationInterval}s' 
                  : 'Using device default (customizable)',
              style: TextStyle(
                color: context.themeTextSecondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _isUsingCustomNotificationInterval 
                    ? AppColors.success.withOpacity(0.1)
                    : AppColors.info.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _isUsingCustomNotificationInterval 
                      ? AppColors.success.withOpacity(0.3)
                      : AppColors.info.withOpacity(0.3)
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isUsingCustomNotificationInterval ? Icons.person : Icons.devices, 
                    color: _isUsingCustomNotificationInterval ? AppColors.success : AppColors.info, 
                    size: 12
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _isUsingCustomNotificationInterval 
                        ? 'Personal (overrides device)'
                        : 'Device default (tap to customize)',
                    style: TextStyle(
                      color: _isUsingCustomNotificationInterval ? AppColors.success : AppColors.info,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primary.withOpacity(0.3)),
                    ),
                    child: DropdownButton<int?>(
                      value: _customNotificationInterval,
                      isExpanded: true,
                      underline: const SizedBox(),
                      icon: Icon(Icons.arrow_drop_down, color: AppColors.primary, size: 20),
                      style: TextStyle(
                        color: context.themeTextPrimary,
                        fontSize: 14,
                      ),
                      hint: Text(
                        'Select interval',
                        style: TextStyle(
                          color: context.themeTextSecondary,
                          fontSize: 14,
                        ),
                      ),
                      items: [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            'Device Default',
                            style: TextStyle(
                              color: context.themeTextPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        ...([30, 60, 120, 300, 600]).map((seconds) {
                          return DropdownMenuItem<int?>(
                            value: seconds,
                            child: Text(
                              '$seconds seconds',
                              style: TextStyle(
                                color: context.themeTextPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          );
                        }),
                      ],
                      onChanged: (value) async {
                        setState(() {
                          _customNotificationInterval = value;
                          _isUsingCustomNotificationInterval = value != null;
                        });
                        await _settingsService.setCustomNotificationInterval(value);
                      },
                    ),
                  ),
                ),
                if (_customNotificationInterval != null) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () async {
                      setState(() {
                        _customNotificationInterval = null;
                        _isUsingCustomNotificationInterval = false;
                      });
                      await _settingsService.setCustomNotificationInterval(null);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.error.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.clear, color: AppColors.error, size: 18),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showExportDataDialog(BuildContext context, user) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Export Data'),
        content: const Text('This will export your user data and app settings to a text file.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _exportUserData(user);
            },
            child: const Text('Export'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportUserData(user) async {
    try {
      final userData = {
        'displayName': user.displayName,
        'email': user.email,
        'role': user.role,
        'createdAt': user.createdAt?.toIso8601String(),
        'lastLogin': user.lastLogin?.toIso8601String(),
      };
      
      final exportData = await _settingsService.exportUserData(userData);
      
      // Data exported successfully
      
      // In a real app, you would save this to a file
      print('EXPORTED DATA:\n$exportData');
      
    } catch (e) {
      // Export failed - error logged
      print('Export failed: $e');
    }
  }

  Future<bool> _showNotificationDisableDialog(BuildContext context) async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 24),
            const SizedBox(width: 8),
            const Text('Disable Notifications?'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'You will NOT receive critical lab alerts including:',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 12),
            _buildWarningItem('🚨 Temperature anomalies'),
            _buildWarningItem('🔴 Door left open alerts'),
            _buildWarningItem('⚠️ Service required notifications'),
            _buildWarningItem('💧 Humidity/temperature warnings'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.error.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.error.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AppColors.error, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Consider keeping notifications enabled for critical lab safety.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Keep Enabled', style: TextStyle(color: AppColors.success)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Disable'),
          ),
        ],
      ),
    ) ?? false;
  }

  Widget _buildWarningItem(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          const SizedBox(width: 8),
          Text(text, style: TextStyle(fontSize: 14)),
        ],
      ),
    );
  }

  void _showMaintenanceDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => _MaintenanceDialog(),
    );
  }

  void _showBackupDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => _BackupDialog(),
    );
  }

  // Change Password Dialog
  void _showChangePasswordDialog(BuildContext context) {
    final TextEditingController currentPasswordController = TextEditingController();
    final TextEditingController newPasswordController = TextEditingController();
    final TextEditingController confirmPasswordController = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    bool isLoading = false;
    bool obscureCurrentPassword = true;
    bool obscureNewPassword = true;
    bool obscureConfirmPassword = true;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Change Password'),
              content: SizedBox(
                width: 300,
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Enter your current password and choose a new one.',
                        style: TextStyle(fontSize: 14),
                      ),
                      const SizedBox(height: 16),
                      
                      // Current Password Field
                      TextFormField(
                        controller: currentPasswordController,
                        obscureText: obscureCurrentPassword,
                        decoration: InputDecoration(
                          labelText: 'Current Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () {
                              setState(() {
                                obscureCurrentPassword = !obscureCurrentPassword;
                              });
                            },
                            icon: Icon(
                              obscureCurrentPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            ),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please enter your current password';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      
                      // New Password Field
                      TextFormField(
                        controller: newPasswordController,
                        obscureText: obscureNewPassword,
                        decoration: InputDecoration(
                          labelText: 'New Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () {
                              setState(() {
                                obscureNewPassword = !obscureNewPassword;
                              });
                            },
                            icon: Icon(
                              obscureNewPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            ),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please enter a new password';
                          }
                          if (value.length < 6) {
                            return 'Password must be at least 6 characters';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      
                      // Confirm Password Field
                      TextFormField(
                        controller: confirmPasswordController,
                        obscureText: obscureConfirmPassword,
                        decoration: InputDecoration(
                          labelText: 'Confirm New Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () {
                              setState(() {
                                obscureConfirmPassword = !obscureConfirmPassword;
                              });
                            },
                            icon: Icon(
                              obscureConfirmPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            ),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please confirm your new password';
                          }
                          if (value != newPasswordController.text) {
                            return 'Passwords do not match';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isLoading ? null : () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isLoading ? null : () async {
                    if (!formKey.currentState!.validate()) return;

                    setState(() {
                      isLoading = true;
                    });

                    try {
                      final user = FirebaseAuth.instance.currentUser;
                      if (user == null) {
                        throw Exception('No user logged in');
                      }

                      // Re-authenticate user with current password
                      final credential = EmailAuthProvider.credential(
                        email: user.email!,
                        password: currentPasswordController.text,
                      );

                      await user.reauthenticateWithCredential(credential);

                      // Update password
                      await user.updatePassword(newPasswordController.text);

                      if (context.mounted) {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Password changed successfully!'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        setState(() {
                          isLoading = false;
                        });
                        
                        String errorMessage = 'Failed to change password';
                        if (e is FirebaseAuthException) {
                          switch (e.code) {
                            case 'wrong-password':
                              errorMessage = 'Current password is incorrect';
                              break;
                            case 'weak-password':
                              errorMessage = 'New password is too weak. Use at least 6 characters';
                              break;
                            case 'requires-recent-login':
                              errorMessage = 'Please sign out and sign in again before changing password';
                              break;
                            case 'too-many-requests':
                              errorMessage = 'Too many requests. Please try again later';
                              break;
                            default:
                              errorMessage = 'Error: ${e.message}';
                          }
                        }
                        
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(errorMessage),
                            backgroundColor: AppColors.error,
                          ),
                        );
                      }
                    }
                  },
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Change Password'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showSignOutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              
              // Show loading indicator
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Signing out...'),
                  backgroundColor: Colors.blue,
                  duration: Duration(seconds: 1),
                ),
              );
              
              try {
                await Provider.of<app_auth.AuthProvider>(context, listen: false).signOut();
                
                if (context.mounted) {
                  // Clear all routes and navigate to login
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (context) => const LoginScreen()),
                    (route) => false,
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error signing out: ${e.toString()}'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              }
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  void _showUserManagementDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => _UserManagementDialog(
        onUserUpdated: () {
          // Refresh current user data when user is updated
          _loadCurrentUser();
        },
      ),
    );
  }
}

class _MaintenanceDialog extends StatefulWidget {
  @override
  State<_MaintenanceDialog> createState() => _MaintenanceDialogState();
}

class _MaintenanceDialogState extends State<_MaintenanceDialog> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedDeviceId; // Changed to deviceId instead of device name string
  String? _selectedType;
  String? _selectedPriority;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 7));
  String _reason = '';
  String _customType = ''; // Add custom type field
  bool _isLoading = false;
  final List<String> _maintenanceTypes = [
    'compressor_service',
    'general_checkup',
    'calibration',
    'filter_change',
    'sensor_calibration',
    'preventive_maintenance',
    'emergency_repair',
    'custom', // Add custom option
  ];
  final List<String> _priorities = ['low', 'medium', 'high'];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.build, color: AppColors.primary, size: 24),
          const SizedBox(width: 8),
          const Text('Schedule Maintenance'),
        ],
      ),
      content: Container(
        width: double.maxFinite,
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // Device Selection - Load from DeviceProvider
              Consumer<DeviceProvider>(
                builder: (context, deviceProvider, child) {
                  final devices = deviceProvider.devices;
                  
                  if (devices.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.warning.withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: AppColors.warning, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No devices available. Please add devices first.',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  
                  return DropdownButtonFormField<String>(
                    value: _selectedDeviceId,
                    decoration: InputDecoration(
                      labelText: 'Device',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      prefixIcon: const Icon(Icons.devices),
                    ),
                    items: devices.map((device) {
                      final displayName = device.name ?? device.model ?? 'Unknown Device';
                      final location = device.location ?? 'Unknown Location';
                      final deviceType = device.type ?? 'other';
                      final displayText = '$displayName ($deviceType) - $location';
                      
                      return DropdownMenuItem(
                        value: device.id,
                        child: Text(
                          displayText,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                      );
                    }).toList(),
                    onChanged: (value) => setState(() => _selectedDeviceId = value),
                    validator: (value) => value == null ? 'Please select a device' : null,
                  );
                },
              ),
              
              const SizedBox(height: 16),
              
              // Maintenance Type
              DropdownButtonFormField<String>(
                value: _selectedType,
                decoration: InputDecoration(
                  labelText: 'Maintenance Type',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  prefixIcon: const Icon(Icons.category),
                ),
                items: _maintenanceTypes.map((type) {
                  final isCustom = type == 'custom';
                  return DropdownMenuItem(
                    value: type,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isCustom) ...[
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Icon(
                                Icons.edit,
                                size: 16,
                                color: Colors.orange,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: Text(
                              type.replaceAll('_', ' ').toUpperCase(),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: isCustom ? FontWeight.bold : FontWeight.normal,
                                color: isCustom ? Colors.orange : null,
                              ),
                            ),
                          ),
                          if (isCustom) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.orange.withOpacity(0.3)),
                              ),
                              child: const Text(
                                'CUSTOM',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (value) => setState(() => _selectedType = value),
                validator: (value) => value == null ? 'Please select maintenance type' : null,
              ),
              
                const SizedBox(height: 16),
                
                // Custom Maintenance Type (only show if "custom" is selected)
                if (_selectedType == 'custom') ...[
                  TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Custom Maintenance Type',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      prefixIcon: const Icon(Icons.edit),
                      hintText: 'e.g., Fan replacement, Software update',
                    ),
                    onChanged: (value) => _customType = value,
                    validator: (value) {
                      if (_selectedType == 'custom' && (value == null || value.trim().isEmpty)) {
                        return 'Please enter a custom maintenance type';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                ],
                
                // Priority Selection
              DropdownButtonFormField<String>(
                value: _selectedPriority,
                decoration: InputDecoration(
                  labelText: 'Priority',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  prefixIcon: const Icon(Icons.flag),
                ),
                items: _priorities.map((priority) {
                  return DropdownMenuItem(
                    value: priority,
                    child: Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: _getPriorityColor(priority),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          priority.toUpperCase(),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _getPriorityColor(priority),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (value) => setState(() => _selectedPriority = value),
                validator: (value) => value == null ? 'Please select priority' : null,
              ),
              
              const SizedBox(height: 16),
              
              // Due Date
              InkWell(
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (date != null) {
                    final time = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.fromDateTime(_selectedDate),
                    );
                    if (time != null) {
                      setState(() {
                        _selectedDate = DateTime(
                          date.year, date.month, date.day,
                          time.hour, time.minute,
                        );
                      });
                    }
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 20),
                      const SizedBox(width: 12),
                      Text(
                        'Due: ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year} at ${_selectedDate.hour.toString().padLeft(2, '0')}:${_selectedDate.minute.toString().padLeft(2, '0')}',
                      ),
                    ],
                  ),
                ),
              ),
              
              const SizedBox(height: 16),
              
              // Reason
              TextFormField(
                decoration: InputDecoration(
                  labelText: 'Reason/Notes',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  prefixIcon: const Icon(Icons.note),
                  hintText: 'e.g., High vibration detected, Routine check',
                ),
                maxLines: 3,
                onChanged: (value) => _reason = value,
                onSaved: (value) => _reason = value ?? '',
                validator: (value) => value == null || value.isEmpty ? 'Please provide a reason' : null,
              ),
            ],
          ),
        ),
      ),
    ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: TextStyle(color: context.themeTextSecondary)),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _scheduleMaintenance,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          child: _isLoading 
              ? const SizedBox(
                  width: 16, 
                  height: 16, 
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Text('Schedule'),
        ),
      ],
    );
  }

  Future<void> _scheduleMaintenance() async {
    if (!_formKey.currentState!.validate()) return;
    
    if (_selectedDeviceId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('❌ Please select a device'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    
    setState(() => _isLoading = true);
    
    try {
      // Get device from DeviceProvider
      final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
      final device = deviceProvider.getDeviceById(_selectedDeviceId!);
      
      if (device == null) {
        throw Exception('Device not found');
      }
      
      // Extract device info
      final deviceId = device.id;
      final deviceName = device.name ?? device.model ?? 'Unknown Device';
      final deviceType = device.type ?? 'other';
      
      // Get current user info
      final user = FirebaseAuth.instance.currentUser;
      final scheduledBy = user?.email ?? 'Unknown';
      final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
      
      // Use MaintenanceService to save to Firestore
      await MaintenanceService.scheduleMaintenance(
        organizationId: authProvider.activeOrgId,
        deviceId: deviceId,
        deviceName: deviceName,
        deviceType: deviceType,
        maintenanceType: _selectedType == 'custom' ? _customType.trim() : _selectedType!,
        dueDate: _selectedDate,
        reason: _reason,
        scheduledBy: scheduledBy,
        priority: _selectedPriority!,
      );
      
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Maintenance scheduled for $deviceName'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Failed to schedule maintenance: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'high':
        return Colors.red.shade400;
      case 'medium':
        return Colors.orange.shade400;
      case 'low':
        return Colors.blue.shade400;
      default:
        return Colors.grey.shade400;
    }
  }
}

class _BackupDialog extends StatefulWidget {
  @override
  State<_BackupDialog> createState() => _BackupDialogState();
}

class _BackupDialogState extends State<_BackupDialog> {
  bool _isCreatingBackup = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.backup, color: AppColors.info, size: 24),
          const SizedBox(width: 8),
          const Text('Create Backup'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.info.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.info.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: AppColors.info, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'This will create a complete backup of your Firebase Realtime Database including all devices, alerts, and maintenance records.',
                    style: TextStyle(color: AppColors.info, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Backup will be saved to: /backup_backup_${DateTime.now().millisecondsSinceEpoch}',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: TextStyle(color: context.themeTextSecondary)),
        ),
        ElevatedButton(
          onPressed: _isCreatingBackup ? null : _createBackup,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.info,
            foregroundColor: Colors.white,
          ),
          child: _isCreatingBackup 
              ? const SizedBox(
                  width: 16, 
                  height: 16, 
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Text('Create Backup'),
        ),
      ],
    );
  }

  Future<void> _createBackup() async {
    setState(() => _isCreatingBackup = true);
    
    try {
      final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
      // Use MaintenanceService to create real backup
      final backupResult = await MaintenanceService.createBackup(organizationId: authProvider.activeOrgId);
      
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('✅ Backup completed successfully!'),
                const SizedBox(height: 4),
                Text('📱 Devices: ${backupResult['size']['devices']}'),
                Text('🚨 Alerts: ${backupResult['size']['alerts']}'),
                Text('🔧 Maintenance: ${backupResult['size']['maintenance']}'),
                Text('📅 Created: ${backupResult['createdAt'].toString().substring(0, 16)}'),
                Text('🆔 ID: ${backupResult['backupId']}'),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Backup failed: $e'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCreatingBackup = false);
    }
  }
}

class _UserManagementDialog extends StatefulWidget {
  final VoidCallback? onUserUpdated;
  
  const _UserManagementDialog({this.onUserUpdated});
  
  @override
  State<_UserManagementDialog> createState() => _UserManagementDialogState();
}

class _UserManagementDialogState extends State<_UserManagementDialog> {
  bool _isLoading = false;
  List<UserModel> _users = [];
  final UserRoleSource _userRoleSource = UserRoleSource();

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    
    try {
      print('🔄 Loading users from database...');
      _users = await _userRoleSource.getAllUsers();
      print('✅ Loaded ${_users.length} users from database');
      
    } catch (e) {
      print('❌ Error loading users: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading users: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<app_auth.AuthProvider>(
      builder: (context, authProvider, child) {
        final currentUser = authProvider.user;
        final isOwner = authProvider.isOwner;
        
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.people, color: AppColors.primary),
              const SizedBox(width: 8),
              const Text('User Management'),
            ],
          ),
          content: SizedBox(
            width: MediaQuery.of(context).size.width * 0.8,
            height: MediaQuery.of(context).size.height * 0.6,
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _users.isEmpty
                    ? const Center(child: Text('No users found'))
                    : ListView.builder(
                        itemCount: _users.length,
                        itemBuilder: (context, index) {
                          final user = _users[index];
                          return _buildUserCard(user, isOwner);
                        },
                      ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            if (isOwner)
              ElevatedButton.icon(
                onPressed: _showAddUserDialog,
                icon: const Icon(Icons.add),
                label: const Text('Add User'),
              ),
          ],
        );
      },
    );
  }

  Widget _buildUserCard(UserModel user, bool isOwner) {
    final displayName = user.displayName.isNotEmpty ? user.displayName : user.email.split('@')[0];
    
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: AppColors.primary.withOpacity(0.1),
              child: Text(
                displayName[0].toUpperCase(),
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => _showEditNameDialog(user),
                    child: Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    user.email,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // TODO: Multi-org refactor - get role from organization membership for this user
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: _getRoleColor('viewer').withOpacity(0.1), // TEMP: placeholder
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'VIEWER', // TEMP: placeholder - TODO: get from org membership
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: _getRoleColor('viewer'), // TEMP: placeholder
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (isOwner) ...[
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit_role') {
                    _showEditRoleDialog(user);
                  } else if (value == 'delete') {
                    _showDeleteUserDialog(user);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit_role',
                    child: Row(
                      children: [
                        Icon(Icons.edit),
                        SizedBox(width: 8),
                        Text('Edit Role'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, color: Colors.red),
                        SizedBox(width: 8),
                        Text('Delete User', style: TextStyle(color: Colors.red)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _getRoleColor(String role) {
    final roleLower = role.toLowerCase();
    
    if (roleLower == 'owner' || roleLower == AppConstants.roleOwner.toLowerCase()) {
      return AppColors.error;
    } else if (roleLower == 'admin' || roleLower == AppConstants.roleAdmin.toLowerCase()) {
      return AppColors.warning;
    } else if (roleLower == 'tech' || roleLower == AppConstants.roleTech.toLowerCase()) {
      return AppColors.info;
    } else if (roleLower == 'viewer' || roleLower == AppConstants.roleViewer.toLowerCase()) {
      return AppColors.success;
    } else {
      return AppColors.textSecondary;
    }
  }

  void _showEditNameDialog(UserModel user) {
    final TextEditingController nameController = TextEditingController(text: user.displayName);
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit User Name'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'Display Name',
            border: OutlineInputBorder(),
            hintText: 'Enter display name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final updatedUser = UserModel(
                  uid: user.uid,
                  email: user.email,
                  displayName: nameController.text.trim(),
                  createdAt: user.createdAt,
                  lastLogin: user.lastLogin,
                );
                
                final success = await _userRoleSource.createOrUpdateUser(updatedUser);
                if (success) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Name updated to: ${nameController.text}'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                  _loadUsers(); // Refresh the list
                  widget.onUserUpdated?.call(); // Notify parent to refresh current user
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Failed to update name'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error updating name: $e'),
                    backgroundColor: AppColors.error,
                  ),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showEditRoleDialog(UserModel user) {
    // TODO: Refactor for multi-org - roles are now per-organization
    // Get role from activeMembership instead of user.role
    final authProvider = Provider.of<app_auth.AuthProvider>(context, listen: false);
    String? selectedRole = authProvider.activeRole;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit User Role'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Current role: ${(authProvider.activeRole ?? 'viewer').toUpperCase()}'),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: selectedRole,
              decoration: const InputDecoration(
                labelText: 'New Role',
                border: OutlineInputBorder(),
              ),
              items: ['owner', 'admin', 'tech', 'viewer'].map((role) {
                return DropdownMenuItem(
                  value: role,
                  child: Text(role.toUpperCase()),
                );
              }).toList(),
              onChanged: (value) {
                selectedRole = value;
              },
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
              // TODO: Refactor for multi-org - update organization membership role instead
              if (selectedRole != null && selectedRole != authProvider.activeRole) {
                try {
                  final success = await _userRoleSource.setUserRole(user.uid, selectedRole!);
                  if (success) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Role updated to: ${selectedRole!.toUpperCase()}'),
                        backgroundColor: AppColors.success,
                      ),
                    );
                    _loadUsers(); // Refresh the list
                    widget.onUserUpdated?.call(); // Notify parent to refresh current user
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Failed to update role'),
                        backgroundColor: AppColors.error,
                      ),
                    );
                  }
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error updating role: $e'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showDeleteUserDialog(UserModel user) {
    final displayName = user.displayName.isNotEmpty ? user.displayName : user.email.split('@')[0];
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete User'),
        content: Text('Are you sure you want to delete $displayName (${user.email})? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final success = await _userRoleSource.deleteUser(user.uid);
                if (success) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$displayName has been deleted'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                  _loadUsers(); // Refresh the list
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Failed to delete user'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error deleting user: $e'),
                    backgroundColor: AppColors.error,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showAddUserDialog() {
    // TODO: Implement add user dialog
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Add User functionality coming soon')),
    );
  }
}

// Helper class for string builder
class StringBuilder {
  final StringBuffer _buffer = StringBuffer();

  void writeln(String line) => _buffer.writeln(line);

  @override
  String toString() => _buffer.toString();
}

// Tutorial Video Dialog
class _TutorialVideoDialog extends StatefulWidget {
  const _TutorialVideoDialog();

  @override
  State<_TutorialVideoDialog> createState() => _TutorialVideoDialogState();
}

class _TutorialVideoDialogState extends State<_TutorialVideoDialog> {
  YoutubePlayerController? _controller;
  bool _isLoading = true;
  static const String _youtubeVideoUrl = 'https://www.youtube.com/watch?v=rWnG_lsKEm0';

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      // Extract video ID from YouTube URL
      final videoId = YoutubePlayer.convertUrlToId(_youtubeVideoUrl);
      
      if (videoId == null) {
        throw Exception('Invalid YouTube URL: $_youtubeVideoUrl');
      }
      
      print('🎬 Initializing YouTube video: $videoId');
      
      _controller = YoutubePlayerController(
        initialVideoId: videoId,
        flags: const YoutubePlayerFlags(
          autoPlay: true,
          mute: false,
          enableCaption: false,
          loop: false,
        ),
      );
      
      print('✅ YouTube player initialized');
      
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        
        // Listen for video completion
        _controller!.addListener(_videoListener);
      }
    } catch (e) {
      print('❌ Error initializing YouTube video: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading video: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _videoListener() {
    if (_controller != null) {
      final playerState = _controller!.value.playerState;
      // Video completed
      if (playerState == PlayerState.ended) {
        _closeDialog();
      }
    }
  }

  void _closeDialog() {
    if (_controller != null) {
      _controller!.removeListener(_videoListener);
      _controller!.pause();
      _controller!.dispose();
      _controller = null;
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: EdgeInsets.zero,
      child: Stack(
        children: [
          // YouTube video player
          if (_isLoading)
            Container(
              color: Colors.black,
              child: const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              ),
            )
          else if (_controller != null)
            Container(
              color: Colors.black,
              width: double.infinity,
              height: double.infinity,
              child: Center(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Use full width, maintain aspect ratio
                    final screenWidth = constraints.maxWidth;
                    final screenHeight = constraints.maxHeight;
                    
                    // Calculate aspect ratio - prefer 16:9 for landscape, but fill width
                    double aspectRatio = 16 / 9; // Default YouTube aspect ratio
                    
                    // If screen is portrait, use portrait-friendly aspect ratio
                    if (screenHeight > screenWidth) {
                      // Portrait mode - use wider aspect ratio to fill more screen
                      aspectRatio = screenWidth / (screenHeight * 0.8); // Fill 80% of height
                    }
                    
                    return SizedBox(
                      width: screenWidth,
                      child: AspectRatio(
                        aspectRatio: aspectRatio,
                        child: YoutubePlayer(
                          controller: _controller!,
                          showVideoProgressIndicator: true,
                          progressIndicatorColor: AppColors.primary,
                          progressColors: ProgressBarColors(
                            playedColor: AppColors.primary,
                            handleColor: AppColors.primary,
                            bufferedColor: AppColors.primary.withOpacity(0.3),
                            backgroundColor: Colors.grey.withOpacity(0.3),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          
          // Close button
          Positioned(
            top: MediaQuery.of(context).padding.top + 16,
            right: 16,
            child: SafeArea(
              child: Material(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: _closeDialog,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Close',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          
          // YouTube player has built-in controls, no need for custom controls
        ],
      ),
    );
  }
}

