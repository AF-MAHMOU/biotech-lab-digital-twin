import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../state/auth/auth_provider.dart' as app_auth;
import '../../../services/settings_service.dart';
import '../../../services/real_notification_service.dart';
import '../auth/login_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settingsService = SettingsService();
  
  bool _notificationsEnabled = true;
  bool _autoRefreshEnabled = true;
  int _refreshInterval = 30;
  

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final notifications = await _settingsService.notificationsEnabled;
    final autoRefresh = await _settingsService.autoRefreshEnabled;
    final interval = await _settingsService.refreshInterval;
    
    setState(() {
      _notificationsEnabled = notifications;
      _autoRefreshEnabled = autoRefresh;
      _refreshInterval = interval;
    });
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: Consumer<app_auth.AuthProvider>(
        builder: (context, authProvider, child) {
          final user = authProvider.user;
          if (user == null) {
            return const Center(child: CircularProgressIndicator());
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // User Profile Section
                _buildUserProfileSection(user),
                const SizedBox(height: 24),
                
                // App Settings Section
                _buildAppSettingsSection(),
                const SizedBox(height: 24),
                
                // Role-specific Settings
                if (user.role == AppConstants.roleOwner || 
                    user.role == AppConstants.roleAdmin)
                  _buildAdminSettingsSection(),
                
                const SizedBox(height: 24),
                
                // Account Actions Section
                _buildAccountActionsSection(context, user),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildUserProfileSection(user) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.person, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text(
                  'User Profile',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: _getRoleColor(user.role),
                  child: Text(
                    user.displayName.isNotEmpty 
                        ? user.displayName[0].toUpperCase()
                        : user.email[0].toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.displayName.isNotEmpty ? user.displayName : 'User',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        user.email,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _getRoleColor(user.role).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          user.roleDisplayName.toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _getRoleColor(user.role),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.settings, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text(
                  'App Settings',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildSettingItem(
              'Notifications',
              'Push notifications for alerts',
              Icons.notifications,
              _notificationsEnabled,
              (value) async {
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
            _buildSettingItem(
              'Auto Refresh',
              'Automatically refresh device data',
              Icons.refresh,
              _autoRefreshEnabled,
              (value) async {
                setState(() {
                  _autoRefreshEnabled = value;
                });
                await _settingsService.setAutoRefreshEnabled(value);
              },
            ),
            _buildRefreshIntervalSetting(),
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
              Icons.build,
              () {
                // Handle system maintenance
              },
            ),
            _buildAdminSettingItem(
              'Data Backup',
              'Create system backup',
              Icons.backup,
              () {
                // Handle data backup
              },
            ),
            _buildAdminSettingItem(
              'User Management',
              'Manage user accounts',
              Icons.people,
              () {
                // Handle user management
              },
            ),
            _buildAdminSettingItem(
              'Device Configuration',
              'Configure device settings',
              Icons.devices,
              () {
                // Handle device configuration
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountActionsSection(BuildContext context, user) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.account_circle, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text(
                  'Account Actions',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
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
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeColor: AppColors.primary,
      ),
    );
  }

  Widget _buildAdminSettingItem(String title, String subtitle, IconData icon, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: AppColors.warning),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: onTap,
    );
  }

  Widget _buildActionItem(String title, String subtitle, IconData icon, VoidCallback onTap, {bool isDestructive = false}) {
    return ListTile(
      leading: Icon(icon, color: isDestructive ? AppColors.error : AppColors.primary),
      title: Text(
        title,
        style: TextStyle(
          color: isDestructive ? AppColors.error : null,
        ),
      ),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: onTap,
    );
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case AppConstants.roleOwner:
        return AppColors.roleOwner;
      case AppConstants.roleAdmin:
        return AppColors.roleAdmin;
      case AppConstants.roleTech:
        return AppColors.roleTech;
      case AppConstants.roleViewer:
        return AppColors.roleViewer;
      default:
        return AppColors.textSecondary;
    }
  }

  void _showChangePasswordDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change Password'),
        content: const Text('Password change functionality will be implemented here.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildRefreshIntervalSetting() {
    return ListTile(
      leading: Icon(Icons.timer, color: AppColors.primary),
      title: const Text('Refresh Interval'),
      subtitle: Text('Auto refresh every $_refreshInterval seconds'),
      trailing: DropdownButton<int>(
        value: _refreshInterval,
        items: [10, 30, 60, 120, 300].map((seconds) {
          return DropdownMenuItem(
            value: seconds,
            child: Text('${seconds}s'),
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
              await Provider.of<app_auth.AuthProvider>(context, listen: false).signOut();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}
