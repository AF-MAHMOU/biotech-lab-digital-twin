import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/organization_model.dart';
import '../../data/models/membership_model.dart';
import '../../state/auth/auth_provider.dart';
import '../../data/sources/organization_source.dart';

class OrganizationSwitcher extends StatelessWidget {
  final bool showIcon;
  final bool compact;

  const OrganizationSwitcher({
    super.key,
    this.showIcon = true,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final userOrgs = authProvider.userOrganizations;
        final activeOrgId = authProvider.activeOrgId;
        final activeMembership = authProvider.activeMembership;

        // If user has no organizations, show "No Organization" state
        if (userOrgs.isEmpty) {
          return _buildNoOrganizationState(context, authProvider);
        }

        // Build organization switcher
        return _buildOrganizationSelector(
          context,
          authProvider,
          userOrgs,
          activeOrgId,
          activeMembership,
        );
      },
    );
  }

  Widget _buildNoOrganizationState(BuildContext context, AuthProvider authProvider) {
    return PopupMenuButton<String>(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.warning.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppColors.warning.withOpacity(0.3),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showIcon) ...[
              Icon(Icons.business, size: 16, color: AppColors.warning),
              const SizedBox(width: 6),
            ],
            Text(
              'No Organization',
              style: TextStyle(
                fontSize: compact ? 12 : 14,
                fontWeight: FontWeight.w500,
                color: AppColors.warning,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_down, size: 16, color: AppColors.warning),
          ],
        ),
      ),
      onSelected: (value) {
        if (value == 'create') {
          // TODO: Navigate to create organization screen
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Organization creation coming soon')),
          );
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'create',
          child: Row(
            children: [
              Icon(Icons.add_business, size: 20),
              SizedBox(width: 8),
              Text('Create Organization'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOrganizationSelector(
    BuildContext context,
    AuthProvider authProvider,
    Map<String, Membership> userOrgs,
    String? activeOrgId,
    Membership? activeMembership,
  ) {
    final orgSource = OrganizationSource();
    
    return FutureBuilder<Map<String, OrganizationProfile>>(
      future: _loadAllOrganizationProfiles(orgSource, userOrgs.keys.toList()),
      builder: (context, snapshot) {
        final orgProfiles = snapshot.data ?? {};
        final activeProfile = activeOrgId != null ? orgProfiles[activeOrgId] : null;
        final orgName = activeProfile?.name ?? 'Unknown Organization';
        final roleLabel = activeMembership?.roleDisplayName ?? 'Member';

        return PopupMenuButton<String>(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Colors.white.withOpacity(0.2),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showIcon) ...[
                  Icon(Icons.business, size: 16, color: Colors.white),
                  const SizedBox(width: 6),
                ],
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      orgName,
                      style: TextStyle(
                        fontSize: compact ? 12 : 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (!compact && roleLabel.isNotEmpty)
                      Text(
                        roleLabel,
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.white.withOpacity(0.8),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 4),
                Icon(Icons.arrow_drop_down, size: 16, color: Colors.white),
              ],
            ),
          ),
          onSelected: (orgId) async {
            if (orgId == 'create_new') {
              // TODO: Navigate to create organization screen
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Organization creation coming soon')),
                );
              }
              return;
            }
            
            if (orgId != activeOrgId) {
              final profile = orgProfiles[orgId];
              await authProvider.switchOrganization(orgId);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Switched to ${profile?.name ?? "organization"}'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            }
          },
          itemBuilder: (context) {
            final items = <PopupMenuEntry<String>>[];
            
            // Add all organizations as menu items
            for (var entry in userOrgs.entries) {
              final orgId = entry.key;
              final membership = entry.value;
              final isActive = orgId == activeOrgId;
              final profile = orgProfiles[orgId];

              items.add(
                PopupMenuItem<String>(
                  value: orgId,
                  child: Row(
                    children: [
                      Icon(
                        isActive ? Icons.check_circle : Icons.circle_outlined,
                        size: 20,
                        color: isActive ? AppColors.primary : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              profile?.name ?? 'Unknown Organization',
                              style: TextStyle(
                                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                                color: isActive ? AppColors.primary : AppColors.textPrimary,
                              ),
                            ),
                            if (membership.role.isNotEmpty)
                              Text(
                                membership.roleDisplayName,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            // Add divider and "Create Organization" option
            items.add(const PopupMenuDivider());
            items.add(
              const PopupMenuItem(
                value: 'create_new',
                child: Row(
                  children: [
                    Icon(Icons.add_business, size: 20),
                    SizedBox(width: 12),
                    Text('Create New Organization'),
                  ],
                ),
              ),
            );

            return items;
          },
        );
      },
    );
  }

  Future<Map<String, OrganizationProfile>> _loadAllOrganizationProfiles(
    OrganizationSource orgSource,
    List<String> orgIds,
  ) async {
    final profiles = <String, OrganizationProfile>{};
    for (var orgId in orgIds) {
      final profile = await orgSource.getOrganizationProfile(orgId);
      if (profile != null) {
        profiles[orgId] = profile;
      }
    }
    return profiles;
  }
}

/// Organization switcher button for use in AppBar (compact version)
class OrganizationSwitcherButton extends StatelessWidget {
  const OrganizationSwitcherButton({super.key});

  @override
  Widget build(BuildContext context) {
    return const OrganizationSwitcher(
      showIcon: true,
      compact: true,
    );
  }
}

