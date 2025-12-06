import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:animations/animations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart' as app_auth;
import '../../../state/devices/device_provider.dart';
import '../../../services/maintenance_service.dart';
import '../../../data/sources/user_role_source.dart';
import '../../../data/models/user_model.dart';
import '../../widgets/device_image_widget.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> with SingleTickerProviderStateMixin {
  String _statusFilter = 'all';
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  String _getFilterDisplayName(String filter) {
    switch (filter) {
      case 'all':
        return 'All Maintenance';
      case 'completed':
        return 'Completed';
      case 'completed_with_issues':
        return 'Completed with Issues';
      case 'in_progress':
        return 'In Progress';
      case 'on_hold':
        return 'On Hold';
      case 'other':
        return 'Other Status';
      default:
        return filter.replaceAll('_', ' ').toUpperCase();
    }
  }

  @override
  void initState() {
    super.initState();
    
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));
    
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    ));
    
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.themeBackground,
      appBar: AppBar(
        title: const Text('Maintenance'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            color: AppColors.primary,
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: Colors.white.withOpacity(0.2),
              border: Border.all(color: Colors.white.withOpacity(0.3)),
            ),
            child: PopupMenuButton<String>(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.3),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: const Icon(Icons.filter_list, color: Colors.white, size: 20),
              ),
              onSelected: (value) {
                setState(() {
                  _statusFilter = value;
                });
              },
              itemBuilder: (context) => [
                // Filter Header
                PopupMenuItem<String>(
                  enabled: false,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Icon(Icons.filter_alt, color: AppColors.primary, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          'Filter by Status',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const PopupMenuDivider(),
                
                // Standard Maintenance Status Filters
                PopupMenuItem(
                  value: 'all',
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: context.themeTextSecondary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.list_alt, size: 16, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      const Text('All Maintenance'),
                      if (_statusFilter == 'all') ...[
                        const Spacer(),
                        Icon(Icons.check, color: AppColors.primary, size: 16),
                      ],
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'completed',
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.success,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_circle, size: 16, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      const Text('Completed'),
                      if (_statusFilter == 'completed') ...[
                        const Spacer(),
                        Icon(Icons.check, color: AppColors.primary, size: 16),
                      ],
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'completed_with_issues',
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.warning,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.warning, size: 16, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      const Text('Completed with Issues'),
                      if (_statusFilter == 'completed_with_issues') ...[
                        const Spacer(),
                        Icon(Icons.check, color: AppColors.primary, size: 16),
                      ],
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'in_progress',
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.hourglass_empty, size: 16, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      const Text('In Progress'),
                      if (_statusFilter == 'in_progress') ...[
                        const Spacer(),
                        Icon(Icons.check, color: AppColors.primary, size: 16),
                      ],
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'on_hold',
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.pause_circle, size: 16, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      const Text('On Hold'),
                      if (_statusFilter == 'on_hold') ...[
                        const Spacer(),
                        Icon(Icons.check, color: AppColors.primary, size: 16),
                      ],
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'other',
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.more_horiz, size: 16, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      const Text('Other Status'),
                      if (_statusFilter == 'other') ...[
                        const Spacer(),
                        Icon(Icons.check, color: AppColors.primary, size: 16),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          decoration: BoxDecoration(
            color: context.themeBackground,
          ),
          child: RefreshIndicator(
            onRefresh: () async {
              await Future.delayed(const Duration(seconds: 1));
            },
            backgroundColor: AppColors.primary,
            color: Colors.white,
            child: Consumer<app_auth.AuthProvider>(
              builder: (context, authProvider, child) {
                final user = authProvider.user;
                final isTechOrAdmin = user?.role == AppConstants.roleTech || 
                                     user?.role == AppConstants.roleAdmin ||
                                     user?.role == AppConstants.roleOwner;

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Animated Header Card
                    SlideTransition(
                      position: _slideAnimation,
                      child: Card(
                        elevation: 8,
                        color: context.themeCardBackground,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withOpacity(0.5),
                                blurRadius: 20,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.2),
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.white.withOpacity(0.3),
                                          blurRadius: 10,
                                        ),
                                      ],
                                    ),
                                    child: const Icon(Icons.build_circle_outlined, 
                                        color: Colors.white, size: 28),
                                  ),
                                  const SizedBox(width: 16),
                                  const Expanded(
                                    child: Text(
                                      'Maintenance Management',
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        letterSpacing: 1.1,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Track scheduled maintenance and prevent device failures',
                                style: TextStyle(
                                  fontSize: 16,
                                  color: Colors.white.withOpacity(0.9),
                                  height: 1.4,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (isTechOrAdmin) ...[
                                const SizedBox(height: 20),
                                Center(
                                  child: Container(
                                    height: 45,
                                  decoration: BoxDecoration(
                                    color: context.themeSurface,
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.white.withOpacity(0.3),
                                        blurRadius: 10,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      _showScheduleMaintenanceDialog(context);
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: Icon(Icons.add, size: 20, color: AppColors.primary),
                                    label: Text(
                                      'Schedule Maintenance',
                                      style: TextStyle(
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 32),
                    
                    // Maintenance List
                    _buildMaintenanceList(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMaintenanceList() {
    return SlideTransition(
      position: _slideAnimation,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Center(
            child: Text(
              _statusFilter == 'all' ? 'All Maintenance' :
              _statusFilter == 'completed' ? 'Completed Maintenance' :
              _statusFilter == 'completed_with_issues' ? 'Completed with Issues' :
              _statusFilter == 'in_progress' ? 'In Progress Maintenance' :
              _statusFilter == 'on_hold' ? 'On Hold Maintenance' :
              _statusFilter == 'other' ? 'Other Status Maintenance' :
              'Maintenance Tasks',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: context.themeTextPrimary,
                letterSpacing: 1.0,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Consumer<app_auth.AuthProvider>(
            builder: (context, authProvider, child) {
              final user = authProvider.user;
              final assignedTo = user?.role == AppConstants.roleTech 
                  ? (user?.displayName.isNotEmpty == true ? user?.displayName : user?.email)
                  : null;
              
              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: MaintenanceService.getMaintenance(
                  statusFilter: _statusFilter,
                  assignedTo: assignedTo,
                ),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return _buildLoadingState();
                  }
                  
                  if (snapshot.hasError) {
                    return _buildErrorState(snapshot.error.toString());
                  }
                  
                  final maintenances = snapshot.data ?? [];
                  
                  if (maintenances.isEmpty) {
                    return _buildEmptyState();
                  }
                  
                  return Column(
                    children: maintenances.asMap().entries.map((entry) {
                      final index = entry.key;
                      final data = entry.value;
                      return AnimatedMaintenanceCard(
                        data: data,
                        index: index,
                        formatDate: _formatDate,
                        onComplete: _completeMaintenance,
                        onDelete: _deleteMaintenance,
                      );
                    }).toList(),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMaintenanceCardFromData(Map<String, dynamic> data) {
    final maintenance = MaintenanceItem(
      id: data['id'] as String,
      deviceId: data['deviceId'] as String,
      deviceName: data['deviceName'] as String,
      type: data['type'] as String,
      reason: data['reason'] as String,
      dueDate: data['dueDate'] as DateTime,
      status: data['status'] as String,
      priority: data['priority'] as String,
      createdAt: data['createdAt'] as DateTime,
      updatedAt: data['updatedAt'] as DateTime? ?? DateTime.now(),
      scheduledBy: data['scheduledBy'] ?? 'Unknown',
      createdBy: data['scheduledBy'] ?? 'Unknown',
    );
    return _buildMaintenanceCard(maintenance);
  }

  Widget _buildMaintenanceCard(MaintenanceItem maintenance) {
    final isCompleted = maintenance.status == 'completed';
    
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      color: context.themeCardBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.build,
                  color: isCompleted ? AppColors.success : AppColors.warning,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    maintenance.deviceName,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      color: context.themeTextPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isCompleted ? AppColors.success.withOpacity(0.1) : AppColors.warning.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isCompleted ? AppColors.success : AppColors.warning),
                  ),
                  child: Text(
                    maintenance.status.toUpperCase(),
                    style: TextStyle(
                      color: isCompleted ? AppColors.success : AppColors.warning,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              maintenance.type,
              style: TextStyle(
                fontSize: 14,
                color: context.themeTextPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              maintenance.reason,
              style: TextStyle(
                fontSize: 13,
                color: context.themeTextSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Due: ${_formatDate(maintenance.dueDate)}',
              style: TextStyle(color: context.themeTextSecondary, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Text(
              'Priority: ${maintenance.priority.toUpperCase()}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.themeTextSecondary,
              ),
            ),
            const SizedBox(height: 8),
            if (!isCompleted) ...[
              Consumer<app_auth.AuthProvider>(
                builder: (context, authProvider, child) {
                  final user = authProvider.user;
                  final canComplete = user?.role == AppConstants.roleTech || 
                                   user?.role == AppConstants.roleAdmin ||
                                   user?.role == AppConstants.roleOwner;
                  
                  if (canComplete) {
                    return SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _completeMaintenance(maintenance),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.check, size: 16),
                        label: const Text('Mark Complete'),
                      ),
                    );
                  }
                  return const SizedBox();
                },
              ),
            ] else ...[
              Consumer<app_auth.AuthProvider>(
                builder: (context, authProvider, child) {
                  final user = authProvider.user;
                  final canDelete = user?.role == AppConstants.roleAdmin ||
                                   user?.role == AppConstants.roleOwner;
                  
                  return SizedBox(
                    width: double.infinity,
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.success.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.success.withOpacity(0.3)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.check_circle, size: 16, color: AppColors.success),
                                const SizedBox(width: 8),
                                Text(
                                  'Completed',
                                  style: TextStyle(
                                    color: AppColors.success,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (canDelete) ...[
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: () => _deleteMaintenance(maintenance),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.error,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.delete, size: 16),
                            label: const Text('Delete'),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Container(
      height: 200,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: context.themeSurface,
        border: Border.all(color: context.themeBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary,
              ),
              child: const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                strokeWidth: 3,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Loading maintenance data...',
              style: TextStyle(
                color: context.themeTextSecondary,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: AppColors.error.withOpacity(0.1),
        border: Border.all(color: AppColors.error.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: AppColors.error.withOpacity(0.1),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.error,
            ),
            child: const Icon(Icons.error_outline, color: Colors.white, size: 32),
          ),
          const SizedBox(height: 20),
          Text(
            'Error loading maintenance data',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            error,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Card(
      elevation: 0,
      color: context.themeCardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: context.themeSurface,
          border: Border.all(color: context.themeBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryLight.withOpacity(0.2),
                ),
                child: Icon(
                  _statusFilter == 'completed' ? Icons.check_circle_outline : Icons.build_outlined, 
                  size: 48, 
                  color: context.themeTextSecondary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                _statusFilter == 'scheduled' ? 'No Scheduled Maintenance' :
                _statusFilter == 'all' ? 'No Maintenance Found' :
                'No Completed Maintenance',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: context.themeTextPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _statusFilter == 'scheduled' ? 'No maintenance tasks are currently scheduled' :
                _statusFilter == 'all' ? 'No maintenance records exist' :
                'No maintenance has been completed yet',
                style: TextStyle(
                  color: context.themeTextSecondary,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _completeMaintenance(MaintenanceItem maintenance) async {
    _showCompletionDialog(maintenance);
  }

  void _showCompletionDialog(MaintenanceItem maintenance) {
    showDialog(
      context: context,
      builder: (context) => _CompletionDialog(
        maintenance: maintenance,
        onCompleted: (completionType) {
          if (mounted) {
            String message;
            switch (completionType) {
              case 'completed':
                message = '✅ Maintenance completed successfully!';
                break;
              case 'completed_with_issues':
                message = '⚠️ Maintenance completed with issues noted!';
                break;
              case 'in_progress':
                message = '⏳ Maintenance marked as in progress!';
                break;
              case 'on_hold':
                message = '⏸️ Maintenance put on hold!';
                break;
              case 'custom':
                message = '✅ Maintenance updated!';
                break;
              default:
                message = '✅ Maintenance updated!';
            }
            
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(message),
                backgroundColor: AppColors.success,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            );
          }
        },
        onError: (error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('❌ Failed to complete maintenance: $error'),
                backgroundColor: AppColors.error,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _deleteMaintenance(MaintenanceItem maintenance) async {
    try {
      await MaintenanceService.deleteMaintenance(maintenance.id);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('🗑️ Maintenance record deleted!'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Failed to delete maintenance: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showScheduleMaintenanceDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => _ScheduleMaintenanceDialog(),
    );
  }
}

class AnimatedMaintenanceCard extends StatefulWidget {
  final Map<String, dynamic> data;
  final int index;
  final String Function(DateTime) formatDate;
  final Function(MaintenanceItem) onComplete;
  final Function(MaintenanceItem) onDelete;

  const AnimatedMaintenanceCard({
    super.key,
    required this.data,
    required this.index,
    required this.formatDate,
    required this.onComplete,
    required this.onDelete,
  });

  @override
  State<AnimatedMaintenanceCard> createState() => _AnimatedMaintenanceCardState();
}

class _AnimatedMaintenanceCardState extends State<AnimatedMaintenanceCard> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    
    _controller = AnimationController(
      duration: Duration(milliseconds: 600 + (widget.index * 200)),
      vsync: this,
    );
    
    _scaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.elasticOut,
    ));
    
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    ));
    
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maintenance = MaintenanceItem(
      id: widget.data['id'] as String,
      deviceId: widget.data['deviceId'] as String,
      deviceName: widget.data['deviceName'] as String,
      type: widget.data['type'] as String,
      reason: widget.data['reason'] as String,
      dueDate: widget.data['dueDate'] as DateTime,
      status: widget.data['status'] as String,
      priority: widget.data['priority'] as String,
      createdAt: widget.data['createdAt'] as DateTime,
      updatedAt: widget.data['updatedAt'] as DateTime? ?? DateTime.now(),
      scheduledBy: widget.data['scheduledBy'] ?? 'Unknown',
      createdBy: widget.data['scheduledBy'] ?? 'Unknown',
    );

    final isCompleted = maintenance.status == 'completed';
    
    // Get device image from DeviceProvider
    return Consumer<DeviceProvider>(
      builder: (context, deviceProvider, child) {
        final device = deviceProvider.devices.firstWhere(
          (d) => d.id == maintenance.deviceId,
          orElse: () => deviceProvider.devices.where((d) => 
            maintenance.deviceName.toLowerCase().contains(d.type?.toLowerCase() ?? '')
          ).firstOrNull ?? deviceProvider.devices.first,
        );
        
        final deviceImageUrl = device.imageUrl;
        final deviceType = maintenance.deviceName.toLowerCase().contains('incubator') ? 'incubator' : 'freezer';
    
    return ScaleTransition(
      scale: _scaleAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Card(
          elevation: 4,
          color: context.themeCardBackground,
          margin: const EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: context.themeSurface,
              border: Border.all(color: context.themeBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Row
                  Row(
                    children: [
                      DeviceCardImage(
                        imageUrl: deviceImageUrl,
                        deviceType: deviceType,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          maintenance.deviceName,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: context.themeTextPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: isCompleted 
                              ? AppColors.success
                              : AppColors.warning,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: (isCompleted ? AppColors.success : AppColors.warning).withOpacity(0.3),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: Text(
                          maintenance.status.toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 16),
                  
                  // Maintenance Details
                  _buildDetailRow('Type', maintenance.type, Icons.category_rounded),
                  _buildDetailRow('Reason', maintenance.reason, Icons.info_rounded),
                  _buildDetailRow('Due Date', widget.formatDate(maintenance.dueDate), Icons.calendar_today_rounded),
                  
                  const SizedBox(height: 12),
                  
                  // Priority Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getPriorityColor(maintenance.priority).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _getPriorityColor(maintenance.priority).withOpacity(0.5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.flag_rounded,
                          size: 14,
                          color: _getPriorityColor(maintenance.priority),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Priority: ${maintenance.priority.toUpperCase()}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _getPriorityColor(maintenance.priority),
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 16),
                  
                  // Action Buttons
                  Consumer<app_auth.AuthProvider>(
                    builder: (context, authProvider, child) {
                      final user = authProvider.user;
                      final canComplete = user?.role == AppConstants.roleTech || 
                                       user?.role == AppConstants.roleAdmin ||
                                       user?.role == AppConstants.roleOwner;
                      final canDelete = user?.role == AppConstants.roleAdmin ||
                                     user?.role == AppConstants.roleOwner;
                      
                      if (!isCompleted && canComplete) {
                        return Container(
                          height: 45,
                          decoration: BoxDecoration(
                            color: AppColors.success,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.success.withOpacity(0.3),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: ElevatedButton.icon(
                            onPressed: () => widget.onComplete(maintenance),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.check, size: 18, color: Colors.white),
                            label: const Text(
                              'Mark Complete',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        );
                      } else if (isCompleted) {
                        return Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 45,
                                decoration: BoxDecoration(
                                  color: AppColors.success.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.success.withOpacity(0.4)),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.check_circle, size: 18, color: AppColors.success),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Completed',
                                      style: TextStyle(
                                        color: AppColors.success,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (canDelete) ...[
                              const SizedBox(width: 12),
                              Container(
                                height: 45,
                                decoration: BoxDecoration(
                                  color: AppColors.error,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.error.withOpacity(0.3),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: ElevatedButton.icon(
                                  onPressed: () => widget.onDelete(maintenance),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(Icons.delete, size: 18, color: Colors.white),
                                  label: const Text(
                                    'Delete',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );
                      }
                      return const SizedBox();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
      },
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 14, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.themeTextSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    color: context.themeTextPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'high':
        return AppColors.error;
      case 'medium':
        return AppColors.warning;
      case 'low':
        return AppColors.primary;
      default:
        return AppColors.textSecondary;
    }
  }
}

class _ScheduleMaintenanceDialog extends StatefulWidget {
  @override
  State<_ScheduleMaintenanceDialog> createState() => _ScheduleMaintenanceDialogState();
}

class _ScheduleMaintenanceDialogState extends State<_ScheduleMaintenanceDialog> {
  final _formKey = GlobalKey<FormState>();
  final UserRoleSource _userRoleSource = UserRoleSource();
  String? _selectedDeviceId; // Changed to deviceId instead of device name string
  String? _selectedType;
  String? _selectedPriority;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 7));
  String _reason = '';
  String _customType = ''; // Add custom type field
  String _assignedTo = ''; // Add assigned to field
  String _customAssignedTo = ''; // Add custom assigned to field
  List<String> _techUsers = []; // List of tech users (display names)
  bool _isLoading = false;
  bool _isLoadingUsers = false;

  @override
  void initState() {
    super.initState();
    _loadTechUsers();
  }

  Future<void> _loadTechUsers() async {
    setState(() => _isLoadingUsers = true);
    try {
      print('🔄 Loading tech users for maintenance assignment...');
      final allUsers = await _userRoleSource.getAllUsers();
      print('📊 Total users loaded: ${allUsers.length}');
      
      // Debug: Print all users and their roles
      for (final user in allUsers) {
        print('👤 User: ${user.displayName} (${user.email}) - Role: "${user.role}"');
      }
      
      final techUsers = allUsers
          .where((user) {
            final role = user.role.toLowerCase().trim();
            final expectedRole = AppConstants.roleTech.toLowerCase();
            final isTech = role == expectedRole;
            print('🔍 Checking user ${user.email}: role="$role" (expected: "$expectedRole"), isTech=$isTech');
            return isTech;
          })
          .map((user) {
            final displayName = user.displayName.isNotEmpty ? user.displayName : user.email;
            print('✅ Adding tech user: $displayName');
            return displayName;
          })
          .toList();
      
      setState(() {
        _techUsers = techUsers;
      });
      
      print('✅ Loaded ${_techUsers.length} tech users for maintenance assignment');
      if (_techUsers.isEmpty) {
        print('⚠️ No tech users found! Check if users have role="tech" in database');
      }
    } catch (e, stackTrace) {
      print('❌ Error loading tech users: $e');
      print('❌ Stack trace: $stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading tech users: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingUsers = false);
      }
    }
  }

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
      backgroundColor: context.themeCardBackground,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.build, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Schedule Maintenance',
              style: TextStyle(color: context.themeTextPrimary),
            ),
          ),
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
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.warning.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, color: AppColors.warning, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'No devices available. Please add devices first.',
                                style: TextStyle(color: context.themeTextSecondary),
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    
                    return DropdownButtonFormField<String>(
                      value: _selectedDeviceId,
                      style: TextStyle(color: context.themeTextPrimary, fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Device',
                        labelStyle: TextStyle(color: context.themeTextSecondary),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        prefixIcon: Icon(Icons.devices, color: context.themeTextSecondary),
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
                            style: TextStyle(fontSize: 14, color: context.themeTextPrimary),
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
                  style: TextStyle(color: context.themeTextPrimary, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Maintenance Type',
                    labelStyle: TextStyle(color: context.themeTextSecondary),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: Icon(Icons.category, color: context.themeTextSecondary),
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
                                  color: AppColors.warning.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Icon(
                                  Icons.edit,
                                  size: 16,
                                  color: AppColors.warning,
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
                                  color: isCustom ? AppColors.warning : context.themeTextPrimary,
                                ),
                              ),
                            ),
                            if (isCustom) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.warning.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.warning.withOpacity(0.3)),
                                ),
                                child: const Text(
                                  'CUSTOM',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.warning,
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
                  style: TextStyle(color: context.themeTextPrimary, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Priority',
                    labelStyle: TextStyle(color: context.themeTextSecondary),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: Icon(Icons.flag, color: context.themeTextSecondary),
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
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today, size: 20, color: AppColors.primary),
                        const SizedBox(width: 12),
                        Text(
                          'Due: ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year} at ${_selectedDate.hour.toString().padLeft(2, '0')}:${_selectedDate.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Assigned To
                _isLoadingUsers
                    ? Container(
                        padding: const EdgeInsets.all(16),
                        child: const Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 12),
                            Text('Loading tech users...'),
                          ],
                        ),
                      )
                    : DropdownButtonFormField<String>(
                        style: TextStyle(color: context.themeTextPrimary, fontSize: 14),
                        decoration: InputDecoration(
                          labelText: 'Assigned To (Optional)',
                          labelStyle: TextStyle(color: context.themeTextSecondary),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          prefixIcon: Icon(Icons.person, color: context.themeTextSecondary),
                          hintText: _techUsers.isEmpty ? 'No tech users available' : 'Select a tech user',
                          hintStyle: TextStyle(color: context.themeTextHint),
                        ),
                        value: _assignedTo.isNotEmpty ? _assignedTo : null,
                        items: [
                          // Add tech users
                          ..._techUsers.map((tech) => DropdownMenuItem(
                                value: tech,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withOpacity(0.1),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(Icons.person, size: 16, color: AppColors.primary),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(child: Text(tech, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.themeTextPrimary))),
                                  ],
                                ),
                              )),
                          // Add custom option
                          DropdownMenuItem(
                      value: 'custom',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: AppColors.warning.withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.edit, size: 16, color: AppColors.warning),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Custom',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                                    color: AppColors.warning,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                                    color: AppColors.warning,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'CUSTOM',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _assignedTo = value ?? '';
                      if (value != 'custom') {
                        _customAssignedTo = '';
                      }
                    });
                  },
                ),
                
                // Custom assigned to field (shown when custom is selected)
                if (_assignedTo == 'custom') ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    style: TextStyle(color: context.themeTextPrimary),
                    decoration: InputDecoration(
                      labelText: 'Enter Name/Email',
                      labelStyle: TextStyle(color: context.themeTextSecondary),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      prefixIcon: Icon(Icons.edit, color: context.themeTextSecondary),
                      hintText: 'e.g., John Doe, john@company.com',
                      hintStyle: TextStyle(color: context.themeTextHint),
                    ),
                    onChanged: (value) => _customAssignedTo = value,
                    validator: (value) {
                      if (_assignedTo == 'custom' && (value == null || value.trim().isEmpty)) {
                        return 'Please enter a name or email';
                      }
                      return null;
                    },
                  ),
                ],
                
                const SizedBox(height: 16),
                
                // Reason
                TextFormField(
                  style: TextStyle(color: context.themeTextPrimary),
                  decoration: InputDecoration(
                    labelText: 'Reason/Notes',
                    labelStyle: TextStyle(color: context.themeTextSecondary),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: Icon(Icons.note, color: context.themeTextSecondary),
                    hintText: 'e.g., High vibration detected, Routine check',
                    hintStyle: TextStyle(color: context.themeTextHint),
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
          child: Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(12),
          ),
          child: ElevatedButton(
            onPressed: _isLoading ? null : _scheduleMaintenance,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isLoading 
                ? const SizedBox(
                    width: 16, 
                    height: 16, 
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Text(
                    'Schedule',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'high':
        return AppColors.error;
      case 'medium':
        return AppColors.warning;
      case 'low':
        return AppColors.primary;
      default:
        return AppColors.textSecondary;
    }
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
      
      // Use MaintenanceService to save to Firestore
      await MaintenanceService.scheduleMaintenance(
        deviceId: deviceId,
        deviceName: deviceName,
        deviceType: deviceType,
        maintenanceType: _selectedType == 'custom' ? _customType.trim() : _selectedType!,
        dueDate: _selectedDate,
        reason: _reason,
        scheduledBy: scheduledBy,
        priority: _selectedPriority!,
        assignedTo: _assignedTo == 'custom' ? _customAssignedTo.trim() : (_assignedTo.isNotEmpty ? _assignedTo : null),
      );
      
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Maintenance scheduled for $deviceName'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

class MaintenanceItem {
  final String id;
  final String deviceId;
  final String deviceName;
  final String type;
  final String reason;
  final DateTime dueDate;
  final String status;
  final String priority;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String scheduledBy;
  final String createdBy;

  MaintenanceItem({
    required this.id,
    required this.deviceId,
    required this.deviceName,
    required this.type,
    required this.reason,
    required this.dueDate,
    required this.status,
    required this.priority,
    required this.createdAt,
    required this.updatedAt,
    required this.scheduledBy,
    required this.createdBy,
  });
}

class _CompletionDialog extends StatefulWidget {
  final MaintenanceItem maintenance;
  final Function(String completionType) onCompleted;
  final Function(String error) onError;

  const _CompletionDialog({
    required this.maintenance,
    required this.onCompleted,
    required this.onError,
  });

  @override
  State<_CompletionDialog> createState() => _CompletionDialogState();
}

class _CompletionDialogState extends State<_CompletionDialog> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedCompletionType;
  String _customCompletionType = '';
  String _completionNotes = '';
  bool _isLoading = false;

  final List<String> _completionTypes = [
    'completed',           // Successfully completed
    'completed_with_issues', // Completed but with issues noted
    'in_progress',         // Partially completed - needs more work
    'on_hold',            // Requires follow-up - put on hold
    'custom',             // Custom completion type
  ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.success,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_circle, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(_getCompletionDialogTitle(_selectedCompletionType ?? 'completed')),
          ),
        ],
      ),
      content: Container(
        width: double.maxFinite,
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Maintenance Info
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.primary.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Maintenance Details',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Device: ${widget.maintenance.deviceName}'),
                      Text('Type: ${widget.maintenance.type}'),
                      Text('Due: ${DateFormat('MMM dd, yyyy').format(widget.maintenance.dueDate)}'),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                
                // Completion Type Selection
                DropdownButtonFormField<String>(
                  value: _selectedCompletionType,
                  decoration: InputDecoration(
                    labelText: 'Completion Type',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: const Icon(Icons.category),
                  ),
                  items: _completionTypes.map((type) {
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
                                  color: AppColors.warning.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Icon(
                                  Icons.edit,
                                  size: 16,
                                  color: AppColors.warning,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                _getCompletionTypeDisplayName(type),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: isCustom ? FontWeight.bold : FontWeight.normal,
                                  color: isCustom ? AppColors.warning : context.themeTextPrimary,
                                ),
                              ),
                            ),
                            if (isCustom) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.warning.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.warning.withOpacity(0.3)),
                                ),
                                child: const Text(
                                  'CUSTOM',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (value) => setState(() => _selectedCompletionType = value),
                  validator: (value) => value == null ? 'Please select completion type' : null,
                ),
                
                const SizedBox(height: 16),
                
                // Custom Completion Type (only show if "custom" is selected)
                if (_selectedCompletionType == 'custom') ...[
                  TextFormField(
                    style: TextStyle(color: context.themeTextPrimary),
                    decoration: InputDecoration(
                      labelText: 'Custom Completion Type',
                      labelStyle: TextStyle(color: context.themeTextSecondary),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      prefixIcon: Icon(Icons.edit, color: context.themeTextSecondary),
                      hintText: 'e.g., Completed with modifications, Completed early',
                      hintStyle: TextStyle(color: context.themeTextHint),
                    ),
                    onChanged: (value) => _customCompletionType = value,
                    validator: (value) {
                      if (_selectedCompletionType == 'custom' && (value == null || value.trim().isEmpty)) {
                        return 'Please enter a custom completion type';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                ],
                
                // Completion Notes
                TextFormField(
                  style: TextStyle(color: context.themeTextPrimary),
                  decoration: InputDecoration(
                    labelText: 'Completion Notes (Optional)',
                    labelStyle: TextStyle(color: context.themeTextSecondary),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: Icon(Icons.note_add, color: context.themeTextSecondary),
                    hintText: 'Add any notes about the completion...',
                    hintStyle: TextStyle(color: context.themeTextHint),
                  ),
                  maxLines: 3,
                  onChanged: (value) => _completionNotes = value,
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
        Container(
          decoration: BoxDecoration(
            color: AppColors.success,
            borderRadius: BorderRadius.circular(12),
          ),
          child: ElevatedButton(
            onPressed: _isLoading ? null : _completeMaintenance,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _getCompletionTypeIcon(_selectedCompletionType ?? 'completed'),
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _getCompletionButtonText(_selectedCompletionType ?? 'completed'),
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  String _getCompletionDialogTitle(String type) {
    switch (type) {
      case 'completed':
        return 'Mark as Complete';
      case 'completed_with_issues':
        return 'Mark as Complete';
      case 'in_progress':
        return 'Mark as In Progress';
      case 'on_hold':
        return 'Put On Hold';
      case 'custom':
        return 'Custom Completion';
      default:
        return 'Update Status';
    }
  }

  String _getCompletionTypeDisplayName(String type) {
    switch (type) {
      case 'completed':
        return 'Completed Successfully';
      case 'completed_with_issues':
        return 'Completed with Issues';
      case 'in_progress':
        return 'Mark as In Progress';
      case 'on_hold':
        return 'Put On Hold';
      case 'custom':
        return 'Custom';
      default:
        return type.replaceAll('_', ' ').toUpperCase();
    }
  }

  IconData _getCompletionTypeIcon(String type) {
    switch (type) {
      case 'completed':
        return Icons.check_circle;
      case 'completed_with_issues':
        return Icons.warning;
      case 'in_progress':
        return Icons.hourglass_empty;
      case 'on_hold':
        return Icons.pause_circle;
      case 'custom':
        return Icons.edit;
      default:
        return Icons.check;
    }
  }

  String _getCompletionButtonText(String type) {
    switch (type) {
      case 'completed':
        return 'Mark Complete';
      case 'completed_with_issues':
        return 'Mark Complete';
      case 'in_progress':
        return 'Mark In Progress';
      case 'on_hold':
        return 'Put On Hold';
      case 'custom':
        return 'Update Status';
      default:
        return 'Update Status';
    }
  }

  Future<void> _completeMaintenance() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final completionType = _selectedCompletionType == 'custom' 
          ? _customCompletionType.trim() 
          : _selectedCompletionType!;

      // Combine completion type and notes into a single notes field
      final combinedNotes = _completionNotes.isNotEmpty 
          ? 'Completion Type: $completionType\nNotes: $_completionNotes'
          : 'Completion Type: $completionType';

      // Determine status based on completion type
      String status;
      print('🔍 DEBUG: _selectedCompletionType = $_selectedCompletionType');
      print('🔍 DEBUG: _customCompletionType = "$_customCompletionType"');
      
      if (_selectedCompletionType == 'custom') {
        // For custom, use the custom text as the status
        status = _customCompletionType.trim().isNotEmpty ? _customCompletionType.trim() : 'completed';
        print('🔍 DEBUG: Custom status set to = "$status"');
      } else {
        // For standard types, map them to appropriate statuses
        switch (_selectedCompletionType) {
          case 'completed':
            status = 'completed';
            break;
          case 'completed_with_issues':
            status = 'completed';
            break;
          case 'in_progress':
            status = 'in_progress';
            break;
          case 'on_hold':
            status = 'on_hold';
            break;
          default:
            status = 'completed';
        }
      }
      
      print('🔍 DEBUG: Final status being sent to database = "$status"');

      await MaintenanceService.updateMaintenanceStatus(
        maintenanceId: widget.maintenance.id,
        status: status,
        notes: combinedNotes,
      );

      if (mounted) {
        Navigator.pop(context);
        widget.onCompleted(completionType);
      }
    } catch (e) {
      if (mounted) {
        widget.onError(e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
}
