import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart';
import '../auth/login_screen.dart';
import '../dashboard/enhanced_dashboard_screen.dart';
import '../devices/devices_screen.dart';
import '../maintenance/maintenance_homepage.dart';
import '../logs/logs_screen.dart';
import '../settings/settings_screen.dart';
import '../organization/organizations_homepage.dart';
import '../organization/organization_management_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const EnhancedDashboardScreen(), // Index 0: Dashboard
    const DevicesScreen(),           // Index 1: Devices  
    const MaintenanceHomepage(),       // Index 2: Maintenance
    const OrganizationManagementScreen(), // Index 3: Organization
    const LogsScreen(),              // Index 4: Logs
    const SettingsScreen(),         // Index 5: Settings
  ];

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final user = authProvider.user;
        if (user == null) {
          // Redirect to login screen when user is null
          WidgetsBinding.instance.addPostFrameCallback((_) {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (context) => const LoginScreen()),
              (route) => false,
            );
          });
          
          return Scaffold(
            backgroundColor: context.themeSurface,
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                    strokeWidth: 3,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Redirecting to login...',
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

        // Show organizations homepage if no active organization
        // Otherwise show the main app navigation with dashboard
        if (!authProvider.hasActiveOrganization) {
          return const OrganizationsHomepage();
        }

        return Scaffold(
          backgroundColor: context.themeSurface,
          body: IndexedStack(
            index: _currentIndex,
            children: _screens,
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(context.isDarkMode ? 0.3 : 0.1),
                  blurRadius: 16,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
              child: BottomNavigationBar(
                type: BottomNavigationBarType.fixed,
                currentIndex: _currentIndex,
                onTap: (index) {
                  setState(() {
                    _currentIndex = index;
                  });
                },
                selectedItemColor: AppColors.primary,
                unselectedItemColor: context.themeTextSecondary.withOpacity(0.6),
                backgroundColor: context.themeSurface,
                elevation: 0,
                selectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 12,
                ),
                showSelectedLabels: true,
                showUnselectedLabels: true,
                items: [
                  // Index 0: Dashboard
                  BottomNavigationBarItem(
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: _currentIndex == 0 
                            ? AppColors.primary.withOpacity(0.1)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        Icons.dashboard_rounded,
                        size: 24,
                        color: _currentIndex == 0 
                            ? AppColors.primary
                            : AppColors.textSecondary.withOpacity(0.6),
                      ),
                    ),
                    activeIcon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AppColors.primary.withOpacity(0.1),
                      ),
                      child: Icon(
                        Icons.dashboard_rounded,
                        size: 24,
                        color: AppColors.primary,
                      ),
                    ),
                    label: 'Dashboard',
                  ),
                  // Index 1: Devices
                  BottomNavigationBarItem(
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: _currentIndex == 1
                            ? AppColors.primary.withOpacity(0.1)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        Icons.devices_rounded,
                        size: 24,
                        color: _currentIndex == 1 
                            ? AppColors.primary
                            : AppColors.textSecondary.withOpacity(0.6),
                      ),
                    ),
                    activeIcon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AppColors.primary.withOpacity(0.1),
                      ),
                      child: Icon(
                        Icons.devices_rounded,
                        size: 24,
                        color: AppColors.primary,
                      ),
                    ),
                    label: 'Devices',
                  ),
                  // Index 2: Maintenance
                  BottomNavigationBarItem(
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: _currentIndex == 2
                            ? AppColors.primary.withOpacity(0.1)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        Icons.build_rounded,
                        size: 24,
                        color: _currentIndex == 2 
                            ? AppColors.primary
                            : AppColors.textSecondary.withOpacity(0.6),
                      ),
                    ),
                    activeIcon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AppColors.primary.withOpacity(0.1),
                      ),
                      child: Icon(
                        Icons.build_rounded,
                        size: 24,
                        color: AppColors.primary,
                      ),
                    ),
                    label: 'Maintenance',
                  ),
                  // Index 3: Organization
                  BottomNavigationBarItem(
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: _currentIndex == 3 
                            ? AppColors.primary.withOpacity(0.1)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        Icons.business_center_rounded,
                        size: 24,
                        color: _currentIndex == 3 
                            ? AppColors.primary
                            : AppColors.textSecondary.withOpacity(0.6),
                      ),
                    ),
                    activeIcon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AppColors.primary.withOpacity(0.1),
                      ),
                      child: Icon(
                        Icons.business_center_rounded,
                        size: 24,
                        color: AppColors.primary,
                      ),
                    ),
                    label: 'Organization',
                  ),
                  // Index 4: Logs
                  BottomNavigationBarItem(
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: _currentIndex == 4 
                            ? AppColors.primary.withOpacity(0.1)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        Icons.history_rounded,
                        size: 24,
                        color: _currentIndex == 4 
                            ? AppColors.primary
                            : AppColors.textSecondary.withOpacity(0.6),
                      ),
                    ),
                    activeIcon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AppColors.primary.withOpacity(0.1),
                      ),
                      child: Icon(
                        Icons.history_rounded,
                        size: 24,
                        color: AppColors.primary,
                      ),
                    ),
                    label: 'Logs',
                  ),
                  // Index 5: Settings
                  BottomNavigationBarItem(
                    icon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: _currentIndex == 5 
                            ? AppColors.primary.withOpacity(0.1)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        Icons.settings_rounded,
                        size: 24,
                        color: _currentIndex == 5 
                            ? AppColors.primary
                            : AppColors.textSecondary.withOpacity(0.6),
                      ),
                    ),
                    activeIcon: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AppColors.primary.withOpacity(0.1),
                      ),
                      child: Icon(
                        Icons.settings_rounded,
                        size: 24,
                        color: AppColors.primary,
                      ),
                    ),
                    label: 'Settings',
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}