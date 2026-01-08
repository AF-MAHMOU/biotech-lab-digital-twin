import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../services/theme_service.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../data/sources/organization_source.dart';
import '../../../data/models/invitation_model.dart';
import '../../../data/models/organization_model.dart';
import '../../../data/models/user_model.dart';
import '../main/main_navigation_screen.dart';
import '../auth/login_screen.dart';
import '../auth/email_verification_waiting_screen.dart';
import '../account/account_settings_screen.dart';
import 'create_organization_dialog.dart';

class OrganizationsHomepage extends StatefulWidget {
  const OrganizationsHomepage({super.key});

  @override
  State<OrganizationsHomepage> createState() => _OrganizationsHomepageState();
}

class _OrganizationsHomepageState extends State<OrganizationsHomepage> {
  final OrganizationSource _orgSource = OrganizationSource();
  List<Invitation> _pendingInvites = [];
  bool _loadingInvites = true;
  bool _expandedInvites = true;
  bool _expandedOrganizations = true;

  @override
  void initState() {
    super.initState();
    _loadPendingInvites();
  }

  Future<void> _loadPendingInvites() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;
    if (user == null) {
      setState(() => _loadingInvites = false);
      return;
    }

    setState(() => _loadingInvites = true);
    try {
      final invites = await _orgSource.getPendingInvitesByEmail(user.email);
      setState(() {
        _pendingInvites = invites;
        _loadingInvites = false;
      });
    } catch (e) {
      print('❌ Error loading pending invites: $e');
      setState(() => _loadingInvites = false);
    }
  }

  Future<void> _acceptInvite(Invitation invite) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;
    if (user == null) return;

    try {
      final success = await _orgSource.acceptInvite(
        invite.organizationId,
        invite.token,
        user.uid,
      );

      if (success && mounted) {
        await authProvider.refreshUserOrganizations();
        await authProvider.switchOrganization(invite.organizationId);

        _showSuccessSnackbar('Successfully joined organization!');
        
        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
          );
        }
      } else if (mounted) {
        _showErrorSnackbar('Failed to accept invitation. Please try again.');
      }
    } catch (e) {
      print('❌ Error accepting invite: $e');
      if (mounted) {
        _showErrorSnackbar('Error: $e');
      }
    }
  }

  Future<void> _showCreateOrganizationDialog() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final ownedOrgCount = authProvider.ownedOrganizationsCount;
    
    if (ownedOrgCount >= 3) {
      _showWarningSnackbar(
        'You have reached the maximum limit of 3 organizations you can own. '
        'You can still join other organizations, but cannot create more.',
      );
      return;
    }

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => const CreateOrganizationDialog(),
    );

    if (result != null && mounted) {
      final user = authProvider.user;
      if (user == null) return;

      try {
        final orgName = result['name']!;
        final slug = result['slug']!;

        final orgId = await _orgSource.createOrganization(
          name: orgName,
          slug: slug,
          createdBy: user.uid,
        );

        if (orgId != null) {
          await authProvider.refreshUserOrganizations();
          await authProvider.switchOrganization(orgId);

          _showSuccessSnackbar('Organization created successfully!');

          if (mounted) {
            // Use post frame callback to avoid Navigator errors during build
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
                );
              }
            });
          }
        } else {
          _showErrorSnackbar('Failed to create organization. Please try again.');
        }
      } catch (e) {
        print('❌ Error creating organization: $e');
        if (mounted) {
          _showErrorSnackbar('Error: $e');
        }
      }
    }
  }

  Future<void> _openOrganization(String orgId) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    await authProvider.switchOrganization(orgId);

    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      );
    }
  }

  void _showSuccessSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(FeatherIcons.checkCircle, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(FeatherIcons.alertCircle, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showWarningSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(FeatherIcons.info, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: AppColors.warning,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        // Check if email is verified - show waiting screen if not
        if (!authProvider.isEmailVerified) {
          return const EmailVerificationWaitingScreen();
        }
        
        return Scaffold(
          backgroundColor: context.themeBackground,
          appBar: AppBar(
        title: const Text(
          'Homepage',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        elevation: 0,
        backgroundColor: context.themeSurface,
        foregroundColor: context.themeTextPrimary,
        centerTitle: false,
        actions: [
          Consumer<ThemeService>(
            builder: (context, themeService, child) {
              return IconButton(
                icon: Icon(
                  themeService.isDarkMode ? FeatherIcons.sun : FeatherIcons.moon,
                  size: 20,
                ),
                onPressed: () => themeService.toggleTheme(),
                tooltip: themeService.isDarkMode ? 'Switch to Light Mode' : 'Switch to Dark Mode',
              );
            },
          ),
          IconButton(
            icon: Icon(FeatherIcons.refreshCw, size: 20),
            onPressed: () async {
              final authProvider = Provider.of<AuthProvider>(context, listen: false);
              await authProvider.refreshUserOrganizations();
              await _loadPendingInvites();
            },
            tooltip: 'Refresh',
          ),
          Consumer<AuthProvider>(
            builder: (context, authProvider, child) {
              final user = authProvider.user;
              return PopupMenuButton<String>(
                icon: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.primary,
                        AppColors.primary.withOpacity(0.8),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withOpacity(0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      user?.displayName.isNotEmpty == true
                          ? user!.displayName[0].toUpperCase()
                          : user?.email[0].toUpperCase() ?? 'U',
                      style: TextStyle(
                        color: Colors.white, // Keep white for avatar text
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                color: context.themeSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: context.themeBorder, width: 1),
                ),
                elevation: 4,
                onSelected: (value) async {
                  if (value == 'logout') {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => Dialog(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  color: AppColors.error.withOpacity(0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  FeatherIcons.logOut,
                                  color: AppColors.error,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                'Sign Out',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Are you sure you want to sign out?',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.textSecondary),
                              ),
                              const SizedBox(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => Navigator.of(context).pop(false),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.textSecondary,
                                        side: BorderSide(color: Colors.grey.shade300),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                      ),
                                      child: const Text('Cancel'),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: ElevatedButton(
                                      onPressed: () => Navigator.of(context).pop(true),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.error,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                      ),
                                      child: const Text('Sign Out'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                    if (confirm == true && mounted) {
                      await authProvider.signOut();
                      if (mounted) {
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (context) => const LoginScreen()),
                          (route) => false,
                        );
                      }
                    }
                  } else if (value == 'profile') {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const AccountSettingsScreen(),
                      ),
                    );
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'profile',
                    child: Row(
                      children: [
                        Icon(FeatherIcons.user, size: 18, color: AppColors.primary),
                        const SizedBox(width: 12),
                        const Text('View Profile'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'logout',
                    child: Row(
                      children: [
                        Icon(FeatherIcons.logOut, size: 18, color: AppColors.error),
                        const SizedBox(width: 12),
                        const Text('Sign Out', style: TextStyle(color: AppColors.error)),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          final user = authProvider.user;
          final userOrgs = authProvider.userOrganizations;

          return RefreshIndicator(
            onRefresh: () async {
              await authProvider.refreshUserOrganizations();
              await _loadPendingInvites();
            },
            color: AppColors.primary,
            backgroundColor: context.themeSurface,
            child: CustomScrollView(
              slivers: [
                // Welcome Section
                SliverToBoxAdapter(
                  child: _buildWelcomeSection(user, userOrgs.length),
                ),

                // Create Organization Card (moved to top)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: _buildCreateOrganizationCard(),
                  ),
                ),

                // Pending Invites Section
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildSectionHeader(
                      title: 'Pending Invitations',
                      count: _pendingInvites.length,
                      icon: FeatherIcons.mail,
                      initiallyExpanded: _expandedInvites && _pendingInvites.isNotEmpty,
                      onExpansionChanged: (expanded) => setState(() => _expandedInvites = expanded),
                    ),
                  ),
                ),

                if (_expandedInvites)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: _buildInvitesList(),
                  ),

                // Your Organizations Section
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildSectionHeader(
                      title: 'Your Organizations',
                      count: userOrgs.length,
                      icon: FeatherIcons.briefcase,
                      initiallyExpanded: _expandedOrganizations,
                      onExpansionChanged: (expanded) => setState(() => _expandedOrganizations = expanded),
                    ),
                  ),
                ),

                if (_expandedOrganizations)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: _buildOrganizationsList(userOrgs),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
          );
        },
      ),
        );
      },
    );
  }

  Widget _buildWelcomeSection(UserModel? user, int orgCount) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            context.themeSurface,
            context.themeBackground,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.primary,
                          AppColors.primary.withOpacity(0.7),
                        ],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        user?.displayName.isNotEmpty == true
                            ? user!.displayName[0].toUpperCase()
                            : user?.email[0].toUpperCase() ?? 'U',
                        style: const TextStyle(
                          color: Colors.white, // Keep white for avatar text
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  if (_pendingInvites.isNotEmpty)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            _pendingInvites.length > 9 ? '9+' : '${_pendingInvites.length}',
                            style: const TextStyle(
                              color: Colors.white, // Keep white for badge text
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome back,',
                      style: TextStyle(
                        fontSize: 14,
                        color: context.themeTextSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user?.displayName.isNotEmpty == true
                          ? user!.displayName
                          : 'Valued Member',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: context.themeTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(FeatherIcons.briefcase, size: 14, color: AppColors.primary),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    '$orgCount ${orgCount == 1 ? 'Organization' : 'Organizations'}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (user?.email != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: context.themeCardBackground,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: context.themeBorder),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(FeatherIcons.mail, size: 14, color: context.themeTextSecondary),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      user!.email.split('@').first,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: context.themeTextSecondary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Manage your organizations, join new ones, or create your own workspace',
            style: TextStyle(
              fontSize: 14,
              color: context.themeTextSecondary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required int count,
    required IconData icon,
    required bool initiallyExpanded,
    required Function(bool) onExpansionChanged,
  }) {
    return GestureDetector(
      onTap: () => onExpansionChanged(!initiallyExpanded),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: context.themeDivider, width: 1),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: context.themeTextPrimary,
                ),
              ),
            ),
            if (count > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            const SizedBox(width: 12),
            AnimatedRotation(
              turns: initiallyExpanded ? 0.25 : 0.75,
              duration: const Duration(milliseconds: 300),
              child: Icon(
                FeatherIcons.chevronRight,
                size: 20,
                color: context.themeTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInvitesList() {
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (_loadingInvites) {
            return Container(
              height: 200,
              alignment: Alignment.center,
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }
          
          if (_pendingInvites.isEmpty) {
            return _buildEmptyState(
              icon: FeatherIcons.mail,
              title: 'No pending invitations',
              subtitle: 'You don\'t have any organization invitations at the moment.',
              padding: const EdgeInsets.symmetric(vertical: 40),
            );
          }
          
          return _buildInviteCard(_pendingInvites[index]);
        },
        childCount: _loadingInvites ? 1 : (_pendingInvites.isEmpty ? 1 : _pendingInvites.length),
      ),
    );
  }

  Widget _buildCreateOrganizationCard() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final ownedOrgCount = authProvider.ownedOrganizationsCount;
        final isDisabled = ownedOrgCount >= 3;
        
        return Opacity(
          opacity: isDisabled ? 0.5 : 1.0,
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: context.themeBorder, width: 1),
            ),
            child: InkWell(
              onTap: isDisabled ? null : _showCreateOrganizationDialog,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primary,
                                AppColors.primary.withOpacity(0.8),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            FeatherIcons.plus,
                            color: context.themeSurface,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Create New Organization',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: context.themeTextPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Start a new workspace to manage devices, users, and data',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: context.themeTextSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            FeatherIcons.arrowRight,
                            color: AppColors.primary,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                    if (isDisabled) ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.only(left: 66),
                        child: Text(
                          'You have reached the limit of 3 organizations you can own',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.error,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOrganizationsList(Map<String, dynamic> userOrgs) {
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (userOrgs.isEmpty) {
            return _buildEmptyState(
              icon: FeatherIcons.briefcase,
              title: 'No organizations yet',
              subtitle: 'Create your first organization or accept an invitation to get started',
              actionText: 'Create Organization',
              onAction: _showCreateOrganizationDialog,
              padding: const EdgeInsets.symmetric(vertical: 40),
            );
          }
          
          final entry = userOrgs.entries.toList()[index];
          return _buildOrganizationCard(entry.key, entry.value);
        },
        childCount: userOrgs.isEmpty ? 1 : userOrgs.length,
      ),
    );
  }

  Widget _buildInviteCard(Invitation invite) {
    return FutureBuilder<OrganizationProfile?>(
      future: _orgSource.getOrganizationProfile(invite.organizationId),
      builder: (context, snapshot) {
        final orgProfile = snapshot.data;
        final isLoading = snapshot.connectionState == ConnectionState.waiting;

        if (isLoading) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.themeSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.themeBorder),
            ),
            child: const Center(child: CircularProgressIndicator()),
          );
        }

        final orgName = orgProfile?.name ?? 'Unknown Organization';
        final orgInitials = orgName.split(' ').map((word) => word[0]).take(2).join();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          child: Card(
            elevation: 0,
            color: context.themeCardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: context.themeBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.orange.shade600,
                          Colors.orange.shade400,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        orgInitials,
                        style: const TextStyle(
                          color: Colors.white, // Keep white for org initials
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          orgName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.themeTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _getRoleColor(invite.role).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: _getRoleColor(invite.role).withOpacity(0.2),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                invite.roleDisplayName,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _getRoleColor(invite.role),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              FeatherIcons.clock,
                              size: 12,
                              color: context.themeTextSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${invite.expiresAt.difference(DateTime.now()).inDays}d left',
                              style: TextStyle(
                                fontSize: 11,
                                color: context.themeTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () => _acceptInvite(invite),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      elevation: 0,
                    ),
                    child: const Text('Join'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOrganizationCard(String orgId, dynamic membership) {
    return FutureBuilder<OrganizationProfile?>(
      future: _orgSource.getOrganizationProfile(orgId),
      builder: (context, snapshot) {
        final orgProfile = snapshot.data;
        final isLoading = snapshot.connectionState == ConnectionState.waiting;

        if (isLoading) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.themeSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.themeBorder),
            ),
            child: const Center(child: CircularProgressIndicator()),
          );
        }

        if (orgProfile == null) {
          return const SizedBox.shrink();
        }

        final orgInitials = orgProfile.name.split(' ').map((word) => word[0]).take(2).join();
        final isOwner = membership.role == 'owner';

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          child: Card(
            elevation: 0,
            color: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: InkWell(
              onTap: () => _openOrganization(orgId),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      context.themeCardBackground,
                      context.themeCardBackground.withOpacity(0.8),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.themeBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Stack(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  AppColors.primary,
                                  AppColors.primary.withOpacity(0.8),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withOpacity(0.2),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                orgInitials,
                                style: const TextStyle(
                                  color: Colors.white, // Keep white for org initials
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          if (isOwner)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(
                                  color: Colors.amber,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black12,
                                      blurRadius: 2,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  FeatherIcons.star,
                                  size: 10,
                                  color: Colors.white, // Keep white for star icon
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    orgProfile.name,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: context.themeTextPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isOwner)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: Colors.amber.withOpacity(0.3)),
                                    ),
                                    child: Text(
                                      'Owner',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.amber.shade700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: _getRoleColor(membership.role).withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: _getRoleColor(membership.role).withOpacity(0.2),
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    membership.roleDisplayName,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: _getRoleColor(membership.role),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (orgProfile.slug.isNotEmpty)
                                  Row(
                                    children: [
                                      Icon(FeatherIcons.hash, size: 12, color: context.themeTextSecondary),
                                      const SizedBox(width: 4),
                                      Text(
                                        orgProfile.slug,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: context.themeTextSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          FeatherIcons.arrowRight,
                          color: AppColors.primary,
                          size: 16,
                        ),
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

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionText,
    VoidCallback? onAction,
    EdgeInsetsGeometry? padding,
  }) {
    return Container(
      padding: padding ?? const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200, width: 1),
      ),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 28,
              color: AppColors.primary.withOpacity(0.5),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.themeTextPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: context.themeTextSecondary,
                height: 1.5,
              ),
            ),
          ),
          if (actionText != null && onAction != null) ...[
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: Text(actionText),
            ),
          ],
        ],
      ),
    );
  }


  Color _getRoleColor(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
        return Colors.amber.shade700;
      case 'admin':
        return Colors.blue.shade700;
      case 'tech':
        return Colors.green.shade700;
      case 'viewer':
        return Colors.purple.shade700;
      default:
        return AppColors.primary;
    }
  }

  AuthProvider get authProvider => Provider.of<AuthProvider>(context, listen: false);
}