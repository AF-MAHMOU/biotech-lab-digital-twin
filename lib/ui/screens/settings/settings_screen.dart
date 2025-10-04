import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../state/auth/auth_provider.dart' as app_auth;
import '../../../services/settings_service.dart';
import '../../../services/maintenance_service.dart';
import '../../../services/real_notification_service.dart';
import '../auth/login_screen.dart';
import '../owner/owner_management_screen.dart';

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
              Icons.people,
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const OwnerManagementScreen(initialIndex: 1)), // Users tab
              ),
            ),
            _buildAdminSettingItem(
              'Device Configuration',
              'Configure device settings',
              Icons.devices,
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const OwnerManagementScreen(initialIndex: 2)), // Devices tab
              ),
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

class _MaintenanceDialog extends StatefulWidget {
  @override
  State<_MaintenanceDialog> createState() => _MaintenanceDialogState();
}

class _MaintenanceDialogState extends State<_MaintenanceDialog> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedDevice;
  String? _selectedType;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 7));
  String _reason = '';
  bool _isLoading = false;

  final List<String> _deviceTypes = ['Freezer (20220000007549)', 'Incubator (20220000001994)'];
  final List<String> _maintenanceTypes = [
    'compressor_service',
    'general_checkup',
    'calibration',
    'filter_change',
    'sensor_calibration',
    'preventive_maintenance',
    'emergency_repair'
  ];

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
              // Device Selection
              DropdownButtonFormField<String>(
                value: _selectedDevice,
                decoration: InputDecoration(
                  labelText: 'Device',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  prefixIcon: const Icon(Icons.devices),
                ),
                items: _deviceTypes.map((device) {
                  return DropdownMenuItem(
                    value: device,
                    child: Text(
                      device,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                  );
                }).toList(),
                onChanged: (value) => setState(() => _selectedDevice = value),
                validator: (value) => value == null ? 'Please select a device' : null,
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
                  return DropdownMenuItem(
                    value: type,
                    child: Text(
                      type.replaceAll('_', ' ').toUpperCase(),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                  );
                }).toList(),
                onChanged: (value) => setState(() => _selectedType = value),
                validator: (value) => value == null ? 'Please select maintenance type' : null,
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
          child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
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
    
    setState(() => _isLoading = true);
    
    try {
      final deviceId = _selectedDevice!.contains('20220000007549') ? '20220000007549' : '20220000001994';
      final deviceType = _selectedDevice!.toLowerCase().contains('freezer') ? 'freezer' : 'incubator';
      
      // Get current user info
      final user = FirebaseAuth.instance.currentUser;
      final scheduledBy = user?.email ?? 'Unknown';
      
      // Use MaintenanceService to save to Firestore
      await MaintenanceService.scheduleMaintenance(
        deviceId: deviceId,
        deviceName: _selectedDevice!,
        deviceType: deviceType,
        maintenanceType: _selectedType!,
        dueDate: _selectedDate,
        reason: _reason,
        scheduledBy: scheduledBy,
      );
      
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Maintenance scheduled for $_selectedDevice'),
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
          child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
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
      // Use MaintenanceService to create real backup
      final backupResult = await MaintenanceService.createBackup();
      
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

// Helper class for string builder
class StringBuilder {
  StringBuffer _buffer = StringBuffer();

  void writeln(String line) => _buffer.writeln(line);

  @override
  String toString() => _buffer.toString();
}
