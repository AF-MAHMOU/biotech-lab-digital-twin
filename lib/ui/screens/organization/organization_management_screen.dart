import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../data/sources/organization_source.dart';
import '../../../data/models/organization_model.dart';
import '../../../data/models/membership_model.dart';
import '../../../data/models/user_model.dart';
import '../../../data/models/invitation_model.dart';
import 'invite_user_dialog.dart';
import 'organization_chat_tab.dart';

class OrganizationManagementScreen extends StatefulWidget {
  const OrganizationManagementScreen({super.key});

  @override
  State<OrganizationManagementScreen> createState() => _OrganizationManagementScreenState();
}

class _OrganizationManagementScreenState extends State<OrganizationManagementScreen> with SingleTickerProviderStateMixin {
  final OrganizationSource _orgSource = OrganizationSource();
  TabController? _tabController;
  
  OrganizationProfile? _orgProfile;
  Map<String, Membership> _members = {};
  Map<String, UserModel> _userProfiles = {};
  List<Invitation> _pendingInvites = [];
  bool _isLoading = true;

  int _currentTabIndex = 0;
  String? _lastLoadedOrgId; // Track which org we last loaded data for

  TabController get _getTabController {
    if (_tabController == null || _tabController!.length != 4) {
      // Dispose old controller if it exists but is wrong length
      _tabController?.dispose();
      
      // Initialize if null or invalid (handles hot reload scenarios)
      _tabController = TabController(length: 4, vsync: this, initialIndex: _currentTabIndex.clamp(0, 3));
      _tabController!.addListener(() {
        if (_tabController != null && mounted && (_tabController!.indexIsChanging || _tabController!.index != _currentTabIndex)) {
          setState(() {
            _currentTabIndex = _tabController!.index;
          });
        }
      });
    }
    return _tabController!;
  }

  @override
  void initState() {
    super.initState();
    // Always create TabController - we'll handle viewer mode in build method
    // This prevents issues if role isn't loaded yet during initState
    _tabController = TabController(length: 4, vsync: this, initialIndex: 0);
    _tabController!.addListener(() {
      if (_tabController != null && (_tabController!.indexIsChanging || _tabController!.index != _currentTabIndex)) {
        if (mounted) {
          setState(() {
            _currentTabIndex = _tabController!.index;
          });
        }
      }
    });
    _loadData();
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    
    setState(() => _isLoading = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId;
    if (orgId == null) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
      _lastLoadedOrgId = null;
      return;
    }
    
    // Update last loaded org ID
    _lastLoadedOrgId = orgId;
    
    // Clear previous data
    if (mounted) {
      setState(() {
        _orgProfile = null;
        _members = {};
        _userProfiles = {};
        _pendingInvites = [];
      });
    }

    try {
      // Add timeout to prevent infinite hanging
      await Future.wait([
        _loadOrganizationProfile(orgId),
        _loadMembers(orgId),
        _loadPendingInvites(orgId),
      ]).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          print('⚠️ Timeout loading organization data');
          throw TimeoutException('Loading organization data timed out after 30 seconds');
        },
      );
    } catch (e, stackTrace) {
      print('❌ Error loading organization data: $e');
      print('Stack trace: $stackTrace');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadOrganizationProfile(String orgId) async {
    final profile = await _orgSource.getOrganizationProfile(orgId);
    setState(() => _orgProfile = profile);
  }

  Future<void> _loadMembers(String orgId) async {
    final database = FirebaseDatabase.instance.ref();
    final snapshot = await database.child('organizations/$orgId/members').get();
    
    if (snapshot.exists) {
      final membersData = Map<String, dynamic>.from(snapshot.value as Map);
      final members = <String, Membership>{};
      final userProfiles = <String, UserModel>{};
      
      for (var entry in membersData.entries) {
        final userId = entry.key;
        final memberData = Map<String, dynamic>.from(entry.value as Map);
        members[userId] = Membership.fromMap(memberData, userId, orgId);
        
        final userProfile = await _orgSource.getUserProfile(userId);
        if (userProfile != null) {
          userProfiles[userId] = userProfile;
        }
      }
      
      setState(() {
        _members = members;
        _userProfiles = userProfiles;
      });
    }
  }

  Future<void> _loadPendingInvites(String orgId) async {
    final database = FirebaseDatabase.instance.ref();
    final snapshot = await database.child('organizations/$orgId/invites').get();
    
    if (snapshot.exists) {
      final invitesData = Map<String, dynamic>.from(snapshot.value as Map);
      final pendingInvites = <Invitation>[];
      
      for (var entry in invitesData.entries) {
        final token = entry.key;
        final inviteData = Map<String, dynamic>.from(entry.value as Map);
        
        if (inviteData['status'] == 'pending') {
          final invite = Invitation.fromMap(inviteData, token, orgId);
          if (!invite.isExpired) {
            pendingInvites.add(invite);
          }
        }
      }
      
      setState(() => _pendingInvites = pendingInvites);
    }
  }

  Future<void> _sendInvite() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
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
      await _loadPendingInvites(orgId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Invitation sent successfully!'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    }
  }

  Future<void> _updateMemberRole(String userId, String newRole) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId;
    if (orgId == null) return;

    try {
      final database = FirebaseDatabase.instance.ref();
      
      await database.child('organizations/$orgId/members/$userId').update({
        'role': newRole,
      });
      
      await database.child('userOrgs/$userId/$orgId').update({
        'role': newRole,
      });

      await _loadMembers(orgId);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Role updated to ${_getRoleDisplayName(newRole)}'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating role: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    }
  }

  Future<void> _removeMember(String userId) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId;
    if (orgId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Member'),
        content: const Text('Are you sure you want to remove this member from the organization?'),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final database = FirebaseDatabase.instance.ref();
      
      // Get user info before removing (for chat message)
      final userSnapshot = await database.child('users/$userId').get();
      String userName = 'Member';
      if (userSnapshot.exists) {
        final userData = Map<String, dynamic>.from(userSnapshot.value as Map);
        userName = userData['displayName'] ?? userData['email']?.toString().split('@')[0] ?? 'Member';
      }
      
      await database.child('organizations/$orgId/members/$userId').remove();
      await database.child('userOrgs/$userId/$orgId').remove();

      // Send system message to chat
      final chatRef = database.child('organizations/$orgId/chat').push();
      final now = DateTime.now();
      await chatRef.set({
        'organizationId': orgId,
        'userId': 'system',
        'userName': 'System',
        'message': '$userName left the organization.',
        'timestamp': now.millisecondsSinceEpoch,
        'isSystem': true,
      });

      await _loadMembers(orgId);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Member removed successfully'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error removing member: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    }
  }

  Future<void> _revokeInvite(String token) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId;
    if (orgId == null) return;

    try {
      await _orgSource.revokeInvite(orgId, token);
      await _loadPendingInvites(orgId);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Invitation revoked'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error revoking invitation: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        // Check if organization has changed and reload data if needed
        final currentOrgId = authProvider.activeOrgId;
        if (currentOrgId != null && currentOrgId != _lastLoadedOrgId) {
          // Organization changed - reload data
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _lastLoadedOrgId = currentOrgId;
              _loadData();
            }
          });
        }
        
        if (!authProvider.isOwner && !authProvider.isAdmin) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Organization'),
              elevation: 0,
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.lock_rounded,
                        size: 48,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Access Restricted',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: context.themeTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Only organization owners and admins can manage the organization.',
                      style: TextStyle(
                        color: context.themeTextSecondary,
                        fontSize: 16,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (_isLoading) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Organization'),
              elevation: 0,
            ),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Loading organization...',
                    style: TextStyle(
                      color: context.themeTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // For viewers: show only Info tab (read-only)
        // For non-viewers: show all tabs
        // Check role directly - isViewer getter returns true for all roles due to hierarchy
        final activeRole = authProvider.activeRole;
        final isViewer = activeRole == 'viewer';
        
        // Debug: Print role info
        print('🔍 OrganizationManagementScreen: activeOrgId=${authProvider.activeOrgId}, activeRole=$activeRole, isViewer=$isViewer, activeMembership=${authProvider.activeMembership?.role}');
        
        if (isViewer) {
          return Scaffold(
            appBar: AppBar(
              title: Text(
                _orgProfile?.name ?? 'Organization',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              elevation: 0,
            ),
            body: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    context.themeSurface,
                    context.themeBackground,
                  ],
                ),
              ),
              child: _buildInfoTab(),
            ),
          );
        }
        
        // Non-viewers: show all tabs
        return Scaffold(
          appBar: AppBar(
            title: Text(
              _orgProfile?.name ?? 'Organization',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            elevation: 0,
            bottom: TabBar(
              controller: _getTabController,
              indicatorColor: Colors.white,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white.withOpacity(0.7),
              indicatorSize: TabBarIndicatorSize.label,
              labelStyle: const TextStyle(fontWeight: FontWeight.w600),
              tabs: [
                Tab(
                  icon: Icon(FeatherIcons.users, color: Colors.white),
                  text: 'Members',
                ),
                Tab(
                  icon: Icon(FeatherIcons.mail, color: Colors.white),
                  text: 'Invites',
                ),
                Tab(
                  icon: Icon(FeatherIcons.messageCircle, color: Colors.white),
                  text: 'Org Chat',
                ),
                Tab(
                  icon: Icon(FeatherIcons.info, color: Colors.white),
                  text: 'Info',
                ),
              ],
            ),
          ),
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  context.themeSurface,
                  context.themeBackground,
                ],
              ),
            ),
            child: TabBarView(
              controller: _getTabController,
              children: [
                _buildMembersTab(),
                _buildInvitationsTab(),
                _buildChatTab(),
                _buildInfoTab(),
              ],
            ),
          ),
          floatingActionButton: _currentTabIndex == 1
              ? FloatingActionButton.extended(
                  onPressed: _sendInvite,
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white, // Keep white for primary button
                  icon: const Icon(Icons.person_add_alt_rounded),
                  label: const Text('Invite User'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _buildMembersTab() {
    return RefreshIndicator(
      onRefresh: () async {
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        if (authProvider.activeOrgId != null) {
          await _loadMembers(authProvider.activeOrgId!);
        }
      },
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverToBoxAdapter(
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.people_alt_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Total Members: ${_members.length}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: context.themeTextPrimary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_members.values.where((m) => m.role == 'owner').length} owners',
                        style: TextStyle(
                          color: context.themeTextSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_members.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.people_outline_rounded,
                      size: 64,
                      color: AppColors.textSecondary.withOpacity(0.3),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No members yet',
                      style: TextStyle(
                        color: context.themeTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final entry = _members.entries.toList()[index];
                    return _buildMemberCard(entry.key, entry.value);
                  },
                  childCount: _members.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMemberCard(String userId, Membership membership) {
    final user = _userProfiles[userId];
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.user?.uid;
    final isCurrentUser = userId == currentUserId;
    final canManage = authProvider.isOwner && !isCurrentUser;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.themeCardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.themeBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(context.isDarkMode ? 0.3 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withOpacity(0.8),
                    AppColors.primary,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Center(
                child: Text(
                  (user?.displayName.isNotEmpty == true
                          ? user!.displayName[0]
                          : user?.email[0] ?? '?')
                      .toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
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
                    user?.displayName.isNotEmpty == true ? user!.displayName : user?.email ?? 'Unknown User',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: context.themeTextPrimary,
                      fontSize: 16,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user?.email ?? '',
                    style: TextStyle(
                      color: context.themeTextSecondary,
                      fontSize: 14,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getRoleColor(membership.role).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getRoleIcon(membership.role),
                          size: 14,
                          color: _getRoleColor(membership.role),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          membership.roleDisplayName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _getRoleColor(membership.role),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (canManage)
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: context.themeTextSecondary,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onSelected: (value) {
                  if (value.startsWith('role_')) {
                    final newRole = value.replaceFirst('role_', '');
                    _updateMemberRole(userId, newRole);
                  } else if (value == 'remove') {
                    _removeMember(userId);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'role_viewer',
                    child: Row(
                      children: [
                        Icon(FeatherIcons.eye, color: AppColors.textSecondary, size: 18),
                        const SizedBox(width: 12),
                        const Text('Set as Viewer'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'role_tech',
                    child: Row(
                      children: [
                        Icon(FeatherIcons.settings, color: AppColors.warning, size: 18),
                        const SizedBox(width: 12),
                        const Text('Set as Tech'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'role_admin',
                    child: Row(
                      children: [
                        Icon(FeatherIcons.shield, color: AppColors.secondary, size: 18),
                        const SizedBox(width: 12),
                        const Text('Set as Admin'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(FeatherIcons.userMinus, color: AppColors.error, size: 18),
                        const SizedBox(width: 12),
                        Text('Remove Member', style: TextStyle(color: AppColors.error)),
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

  Widget _buildInvitationsTab() {
    return RefreshIndicator(
      onRefresh: () async {
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        if (authProvider.activeOrgId != null) {
          await _loadPendingInvites(authProvider.activeOrgId!);
        }
      },
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverToBoxAdapter(
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        FeatherIcons.clock,
                        color: AppColors.warning,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Pending Invitations: ${_pendingInvites.length}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: context.themeTextPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_pendingInvites.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      FeatherIcons.mail,
                      size: 64,
                      color: AppColors.textSecondary.withOpacity(0.3),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No pending invitations',
                      style: TextStyle(
                        color: context.themeTextSecondary,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap the + button to invite someone',
                      style: TextStyle(
                        color: AppColors.textSecondary.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    return _buildInviteCard(_pendingInvites[index]);
                  },
                  childCount: _pendingInvites.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInviteCard(Invitation invite) {
    final daysLeft = invite.expiresAt.difference(DateTime.now()).inDays;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.themeCardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primary.withOpacity(0.1),
          width: 1.5,
        ),
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            FeatherIcons.mail,
            color: AppColors.primary,
            size: 20,
          ),
        ),
        title: Text(
          invite.email,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: context.themeTextPrimary,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: _getRoleColor(invite.role).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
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
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: daysLeft <= 1 ? AppColors.error.withOpacity(0.1) : 
                           daysLeft <= 3 ? AppColors.warning.withOpacity(0.1) : 
                           AppColors.success.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${daysLeft}d left',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: daysLeft <= 1 ? AppColors.error : 
                             daysLeft <= 3 ? AppColors.warning : 
                             AppColors.success,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Expires: ${_formatDate(invite.expiresAt)}',
              style: TextStyle(
                fontSize: 12,
                color: context.themeTextSecondary,
              ),
            ),
          ],
        ),
        trailing: IconButton(
          icon: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.error.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.close_rounded,
              color: AppColors.error,
              size: 18,
            ),
          ),
          onPressed: () => _revokeInvite(invite.token),
          tooltip: 'Revoke',
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      ),
    );
  }

  Widget _buildChatTab() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId;
    if (orgId == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              FeatherIcons.messageCircle,
              size: 64,
              color: AppColors.textSecondary.withOpacity(0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No organization selected',
              style: TextStyle(
                color: context.themeTextSecondary,
              ),
            ),
          ],
        ),
      );
    }
    return OrganizationChatTab(organizationId: orgId);
  }

  Widget _buildInfoTab() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final isOwner = authProvider.isOwner;

        return SingleChildScrollView(
          child: Column(
            children: [
              // Organization Header
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primary.withOpacity(0.8),
                      AppColors.primary,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Center(
                        child: Text(
                          (_orgProfile?.name[0] ?? 'O').toUpperCase(),
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _orgProfile?.name ?? 'Organization',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (_orgProfile?.slug != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '@${_orgProfile!.slug}',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withOpacity(0.8),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              
              // Organization Stats
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                child: Row(
                  children: [
                    _buildStatCard(
                      icon: FeatherIcons.users,
                      value: _members.length.toString(),
                      label: 'Members',
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 12),
                    _buildStatCard(
                      icon: FeatherIcons.mail,
                      value: _pendingInvites.length.toString(),
                      label: 'Invites',
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 12),
                    _buildStatCard(
                      icon: FeatherIcons.calendar,
                      value: _formatDateShort(_orgProfile?.createdAt ?? DateTime.now()),
                      label: 'Created',
                      color: AppColors.success,
                    ),
                  ],
                ),
              ),
              
              // Organization Details
              Padding(
                padding: const EdgeInsets.all(16),
                child: Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              FeatherIcons.info,
                              color: AppColors.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Organization Details',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: context.themeTextPrimary,
                              ),
                            ),
                            const Spacer(),
                            if (isOwner)
                              InkWell(
                                onTap: () => _showEditOrganizationDialog(),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    FeatherIcons.edit2,
                                    color: AppColors.primary,
                                    size: 18,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        _buildInfoRow(
                          icon: FeatherIcons.hash,
                          label: 'Organization ID',
                          value: authProvider.activeOrgId ?? 'N/A',
                          isCopyable: true,
                        ),
                        const SizedBox(height: 16),
                        _buildInfoRow(
                          icon: FeatherIcons.globe,
                          label: 'Slug',
                          value: '@${_orgProfile?.slug ?? 'N/A'}',
                          isCopyable: true,
                        ),
                        const SizedBox(height: 16),
                        _buildInfoRow(
                          icon: FeatherIcons.calendar,
                          label: 'Created Date',
                          value: _formatDate(_orgProfile?.createdAt ?? DateTime.now()),
                        ),
                        const SizedBox(height: 16),
                        _buildInfoRow(
                          icon: FeatherIcons.userCheck,
                          label: 'Your Role',
                          value: authProvider.activeRole?.toUpperCase() ?? 'N/A',
                          valueColor: _getRoleColor(authProvider.activeRole ?? ''),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              
              // Danger Zone
              if (isOwner)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: AppColors.error.withOpacity(0.1),
                        width: 1.5,
                      ),
                    ),
                    color: AppColors.error.withOpacity(0.05),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                FeatherIcons.alertTriangle,
                                color: AppColors.error,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Danger Zone',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.error,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Actions in this section are irreversible. Please proceed with caution.',
                            style: TextStyle(
                              color: context.themeTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: () => _showDeleteOrganizationDialog(),
                            icon: Icon(
                              FeatherIcons.trash2,
                              color: Colors.white,
                              size: 18,
                            ),
                            label: const Text('Delete Organization'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.error,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              
              const SizedBox(height: 32),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const Spacer(),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                color: color.withOpacity(0.8),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
    bool isCopyable = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          color: context.themeTextSecondary,
          size: 18,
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
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 16,
                        color: valueColor ?? context.themeTextPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (isCopyable)
                    IconButton(
                      icon: Icon(
                        FeatherIcons.copy,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      onPressed: () {
                        // Copy to clipboard logic here
                      },
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showEditOrganizationDialog() async {
    if (_orgProfile == null) return;

    final nameController = TextEditingController(text: _orgProfile!.name);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId;
    if (orgId == null) return;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      FeatherIcons.edit2,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Edit Organization',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: 'Organization Name',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: context.themeBorder),
                  ),
                  filled: true,
                  fillColor: context.themeCardBackground,
                  prefixIcon: Icon(FeatherIcons.briefcase, color: AppColors.primary),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                ),
                textCapitalization: TextCapitalization.words,
                autofocus: true,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              Text(
                'Note: The organization slug (@${_orgProfile!.slug}) cannot be changed after creation.',
                style: TextStyle(
                  fontSize: 13,
                  color: context.themeTextSecondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        side: BorderSide(color: context.themeBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        if (nameController.text.trim().isNotEmpty) {
                          Navigator.of(context).pop(true);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: const Text('Save Changes'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (result == true && nameController.text.trim().isNotEmpty) {
      try {
        final database = FirebaseDatabase.instance.ref();
        final newName = nameController.text.trim();

        await database.child('organizations/$orgId/profile/name').set(newName);
        await _loadOrganizationProfile(orgId);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Organization name updated successfully'),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error updating organization: $e'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          );
        }
      }
    }
  }

  void _showDeleteOrganizationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Organization'),
        content: const Text(
          'This action cannot be undone. All data, members, and chats will be permanently deleted.',
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              // Implement delete organization logic here
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'owner':
        return AppColors.primary;
      case 'admin':
        return AppColors.secondary;
      case 'tech':
        return AppColors.warning;
      case 'viewer':
        return AppColors.textSecondary;
      default:
        return AppColors.textSecondary;
    }
  }

  IconData _getRoleIcon(String role) {
    switch (role) {
      case 'owner':
        return FeatherIcons.star;
      case 'admin':
        return FeatherIcons.shield;
      case 'tech':
        return FeatherIcons.settings;
      case 'viewer':
        return FeatherIcons.eye;
      default:
        return FeatherIcons.user;
    }
  }

  String _getRoleDisplayName(String role) {
    switch (role) {
      case 'owner':
        return 'Owner';
      case 'admin':
        return 'Admin';
      case 'tech':
        return 'Tech';
      case 'viewer':
        return 'Viewer';
      default:
        return role;
    }
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'N/A';
    return '${date.day}/${date.month}/${date.year}';
  }

  String _formatDateShort(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$month/$day';
  }
}