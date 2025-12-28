import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../services/maintenance_service.dart';
import 'maintenance_screen.dart';
import 'abnormal_behavior_screen.dart';
import 'probable_failures_screen.dart';

class MaintenanceHomepage extends StatefulWidget {
  const MaintenanceHomepage({super.key});

  @override
  State<MaintenanceHomepage> createState() => _MaintenanceHomepageState();
}

class _MaintenanceHomepageState extends State<MaintenanceHomepage> {
  int _scheduledCount = 0;
  int _anomaliesCount = 0;
  int _atRiskCount = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      
      // Load all non-completed maintenance count
      final maintenanceStream = MaintenanceService.getMaintenance(
        organizationId: authProvider.activeOrgId,
        statusFilter: 'all',
      );
      maintenanceStream.listen((maintenanceList) {
        if (mounted) {
          final nonCompletedCount = maintenanceList
              .where((m) => m['status'] != 'completed').length;
          setState(() => _scheduledCount = nonCompletedCount);
        }
      });

      // Load anomalies count
      final abnormalStream = MaintenanceService.getAbnormalEvents(
        organizationId: authProvider.activeOrgId,
      );
      abnormalStream.listen((abnormalList) {
        if (mounted) {
          setState(() => _anomaliesCount = abnormalList.length);
        }
      });

      // Load at-risk devices count
      final failuresStream = MaintenanceService.getProbableFailures(
        organizationId: authProvider.activeOrgId,
      );
      failuresStream.listen((failuresList) {
        if (mounted) {
          setState(() => _atRiskCount = failuresList.length);
        }
      });

      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _isLoading = false);
      });
    } catch (e) {
      print('Error loading maintenance data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Maintenance Center'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _isLoading = true);
              _loadData();
            },
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          final isTechOrAdmin = authProvider.isTech || 
                               authProvider.isAdmin || 
                               authProvider.isOwner;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Card(
                  color: AppColors.primary,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        const Icon(Icons.build, color: Colors.white, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Manage maintenance tasks and monitor device health',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withOpacity(0.9),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 24),
                
                // Options Section
                Text(
                  'Options',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: context.themeTextPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                
                _buildOptionCard(
                  title: 'Schedule Maintenance',
                  subtitle: 'Manage scheduled tasks',
                  icon: Icons.schedule,
                  color: Colors.blue,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const MaintenanceScreen()),
                  ),
                ),
                
                const SizedBox(height: 12),
                
                _buildOptionCard(
                  title: 'Abnormal Behavior',
                  subtitle: 'Monitor anomalies and issues',
                  icon: Icons.warning,
                  color: Colors.orange,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const AbnormalBehaviorScreen()),
                  ),
                ),
                
                const SizedBox(height: 12),
                
                _buildOptionCard(
                  title: 'Probable Failures',
                  subtitle: 'Predict failures (RUL, health index)',
                  icon: Icons.trending_down,
                  color: Colors.red,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const ProbableFailuresScreen()),
                  ),
                ),
                
                // Stats Section (only for tech/admin)
                if (isTechOrAdmin) ...[
                  const SizedBox(height: 32),
                  
                  Row(
                    children: [
                      Text(
                        'Overview',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: context.themeTextPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (_isLoading)
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                          ),
                        ),
                    ],
                  ),
                  
                  const SizedBox(height: 16),
                  
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          title: 'Active',
                          count: _scheduledCount,
                          icon: Icons.assignment,
                          color: Colors.blue,
                          isLoading: _isLoading,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          title: 'Anomalies',
                          count: _anomaliesCount,
                          icon: Icons.warning,
                          color: Colors.orange,
                          isLoading: _isLoading,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          title: 'At Risk',
                          count: _atRiskCount,
                          icon: Icons.trending_down,
                          color: Colors.red,
                          isLoading: _isLoading,
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Data Sources Info
                  Card(
                    color: context.themeCardBackground,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.info_outline, color: AppColors.primary, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                'Data Sources',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: context.themeTextPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildInfoRow('Active', 'Non-completed maintenance tasks'),
                          _buildInfoRow('Anomalies', 'Recent abnormal behavior events'),
                          _buildInfoRow('At Risk', 'Devices with probable failures (RUL < 30 days)'),
                        ],
                      ),
                    ),
                  ),
                ],
                
                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildOptionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 2,
      color: context.themeCardBackground,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: context.themeTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 14,
                        color: context.themeTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios,
                color: context.themeTextSecondary,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required int count,
    required IconData icon,
    required Color color,
    required bool isLoading,
  }) {
    return Card(
      color: context.themeCardBackground,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 12),
            isLoading
                ? SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  )
                : Text(
                    count.toString(),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: context.themeTextPrimary,
                    ),
                  ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                color: context.themeTextSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label:',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: context.themeTextPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                color: context.themeTextSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
