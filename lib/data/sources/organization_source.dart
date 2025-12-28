import 'dart:math';
import 'package:firebase_database/firebase_database.dart';
import '../models/organization_model.dart';
import '../models/membership_model.dart';
import '../models/user_model.dart';
import '../models/invitation_model.dart';

class OrganizationSource {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  /// Get user's organizations from userOrgs index
  Future<Map<String, Membership>> getUserOrganizations(String userId) async {
    try {
      final snapshot = await _database.child('userOrgs').child(userId).get();
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        final memberships = <String, Membership>{};
        
        data.forEach((orgId, orgData) {
          final orgDataMap = Map<String, dynamic>.from(orgData as Map);
          memberships[orgId] = Membership.fromMap(orgDataMap, userId, orgId);
        });
        
        return memberships;
      }
      return {};
    } catch (e) {
      print('❌ Error getting user organizations: $e');
      return {};
    }
  }

  /// Get organization profile
  Future<OrganizationProfile?> getOrganizationProfile(String orgId) async {
    try {
      final snapshot = await _database
          .child('organizations')
          .child(orgId)
          .child('profile')
          .get();
      
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return OrganizationProfile.fromMap(data, orgId);
      }
      return null;
    } catch (e) {
      print('❌ Error getting organization profile: $e');
      return null;
    }
  }

  /// Get user's membership in a specific organization
  Future<Membership?> getMembership(String userId, String orgId) async {
    try {
      final snapshot = await _database
          .child('organizations')
          .child(orgId)
          .child('members')
          .child(userId)
          .get();
      
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return Membership.fromMap(data, userId, orgId);
      }
      return null;
    } catch (e) {
      print('❌ Error getting membership: $e');
      return null;
    }
  }

  /// Create a new organization
  /// Returns the generated organization ID
  Future<String?> createOrganization({
    required String name,
    required String slug,
    required String createdBy,
    Map<String, dynamic>? settings,
  }) async {
    try {
      // Generate organization ID
      final orgRef = _database.child('organizations').push();
      final orgId = orgRef.key!;
      
      final now = DateTime.now();
      final timestamp = now.millisecondsSinceEpoch;
      
      // Create organization profile
      final profile = OrganizationProfile(
        id: orgId,
        name: name,
        slug: slug,
        createdBy: createdBy,
        createdAt: now,
        settings: settings,
      );
      
      // Use multi-path update for atomic operation
      // This ensures all writes happen together or not at all
      final updates = <String, dynamic>{
        // Organization profile
        'organizations/$orgId/profile': profile.toMap(),
        
        // Add creator as owner in members
        'organizations/$orgId/members/$createdBy': {
          'role': 'owner',
          'joinedAt': timestamp,
        },
        
        // Update userOrgs index
        'userOrgs/$createdBy/$orgId': {
          'role': 'owner',
          'joinedAt': timestamp,
        },
        
        // Initialize empty data structures
        'organizations/$orgId/devices': {},
        'organizations/$orgId/alerts': {},
        'organizations/$orgId/timeseries': {},
        'organizations/$orgId/logs': {},
        'organizations/$orgId/analytics': {},
        'organizations/$orgId/maintenance': {},
        'organizations/$orgId/device_backup': {},
      };
      
      await _database.update(updates);
      
      // Get user name for system message
      final userSnapshot = await _database.child('users/$createdBy').get();
      String userName = 'Owner';
      if (userSnapshot.exists) {
        final userData = Map<String, dynamic>.from(userSnapshot.value as Map);
        userName = userData['displayName'] ?? userData['email']?.toString().split('@')[0] ?? 'Owner';
      }
      
      // Send system message to chat (organization created)
      await _sendSystemMessage(
        organizationId: orgId,
        message: '$userName created the organization and joined as Owner.',
        userName: userName,
      );
      
      print('✅ Organization created: $orgId');
      return orgId;
    } catch (e, stackTrace) {
      print('❌ Error creating organization: $e');
      print('Stack trace: $stackTrace');
      return null;
    }
  }

  /// Check if organization slug is available
  Future<bool> isSlugAvailable(String slug) async {
    try {
      final snapshot = await _database.child('organizations').get();
      if (!snapshot.exists) return true;
      
      // Properly convert Firebase's Map<Object?, Object?> to Map<String, dynamic>
      final rawData = snapshot.value;
      if (rawData == null) return true;
      
      final data = Map<String, dynamic>.from(rawData as Map);
      for (var orgEntry in data.entries) {
        final orgDataRaw = orgEntry.value;
        if (orgDataRaw == null) continue;
        
        // Convert nested map properly
        final orgData = Map<String, dynamic>.from(orgDataRaw as Map);
        final profileRaw = orgData['profile'];
        
        if (profileRaw != null) {
          // Convert profile map properly
          final profile = Map<String, dynamic>.from(profileRaw as Map);
          if (profile['slug'] == slug) {
            return false; // Slug already exists
          }
        }
      }
      return true; // Slug is available
    } catch (e, stackTrace) {
      print('❌ Error checking slug availability: $e');
      print('Stack trace: $stackTrace');
      // On error, return true to allow creation (let database rules handle duplicates)
      return true;
    }
  }

  /// Stream user's organizations
  Stream<Map<String, Membership>> watchUserOrganizations(String userId) {
    return _database
        .child('userOrgs')
        .child(userId)
        .onValue
        .map((event) {
      if (event.snapshot.exists) {
        final data = Map<String, dynamic>.from(event.snapshot.value as Map);
        final memberships = <String, Membership>{};
        
        data.forEach((orgId, orgData) {
          final orgDataMap = Map<String, dynamic>.from(orgData as Map);
          memberships[orgId] = Membership.fromMap(orgDataMap, userId, orgId);
        });
        
        return memberships;
      }
      return <String, Membership>{};
    });
  }

  /// Stream organization profile
  Stream<OrganizationProfile?> watchOrganizationProfile(String orgId) {
    return _database
        .child('organizations')
        .child(orgId)
        .child('profile')
        .onValue
        .map((event) {
      if (event.snapshot.exists) {
        final data = Map<String, dynamic>.from(event.snapshot.value as Map);
        return OrganizationProfile.fromMap(data, orgId);
      }
      return null;
    });
  }

  /// Create or update global user profile
  /// Users are global (not per-organization)
  Future<void> createOrUpdateUser(UserModel user) async {
    try {
      final userData = user.toMap();
      print('📝 Attempting to write user profile to RTDB:');
      print('   Path: users/${user.uid}');
      print('   Data: $userData');
      
      await _database.child('users/${user.uid}').set(userData);
      print('✅ User profile created/updated: ${user.uid}');
    } catch (e, stackTrace) {
      print('❌ Error creating/updating user profile:');
      print('   Error: $e');
      print('   Stack trace: $stackTrace');
      print('   User UID: ${user.uid}');
      print('   User email: ${user.email}');
      rethrow;
    }
  }

  /// Get global user profile
  Future<UserModel?> getUserProfile(String uid) async {
    try {
      final snapshot = await _database.child('users/$uid').get();
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        return UserModel.fromMap(data, uid);
      }
      return null;
    } catch (e) {
      print('❌ Error getting user profile: $e');
      return null;
    }
  }

  /// Get all pending invitations for a user's email
  Future<List<Invitation>> getPendingInvitesByEmail(String email) async {
    try {
      final snapshot = await _database.child('organizations').get();
      if (!snapshot.exists) return [];

      // Correctly cast the top-level map
      final organizations = Map<String, dynamic>.from(snapshot.value as Map<Object?, Object?>);
      final pendingInvites = <Invitation>[];

      for (var orgEntry in organizations.entries) {
        final orgId = orgEntry.key;
        // Correctly cast the nested map
        final orgData = Map<String, dynamic>.from(orgEntry.value as Map<Object?, Object?>);
        final invitesRaw = orgData['invites'];
        
        // Check if invites exists and is a map, then cast it properly
        Map<String, dynamic>? invites;
        if (invitesRaw != null && invitesRaw is Map) {
          invites = Map<String, dynamic>.from(invitesRaw as Map<Object?, Object?>);
        }

        if (invites != null) {
          for (var inviteEntry in invites.entries) {
            final token = inviteEntry.key;
            // Correctly cast the invite data map
            final inviteData = Map<String, dynamic>.from(inviteEntry.value as Map<Object?, Object?>);

            // Only include pending invites matching the email
            if (inviteData['email'] == email && inviteData['status'] == 'pending') {
              final invite = Invitation.fromMap(inviteData, token, orgId);
              // Check if not expired
              if (!invite.isExpired) {
                pendingInvites.add(invite);
              }
            }
          }
        }
      }

      return pendingInvites;
    } catch (e, stackTrace) {
      print('❌ Error getting pending invites: $e');
      print('Stack trace: $stackTrace');
      return [];
    }
  }

  /// Stream pending invitations for a user's email
  Stream<List<Invitation>> watchPendingInvitesByEmail(String email) {
    return _database.child('organizations').onValue.map((event) {
      if (!event.snapshot.exists) return <Invitation>[];

      try {
        // Correctly cast the top-level map
        final organizations = Map<String, dynamic>.from(event.snapshot.value as Map<Object?, Object?>);
        final pendingInvites = <Invitation>[];

        for (var orgEntry in organizations.entries) {
          final orgId = orgEntry.key;
          // Correctly cast the nested map
          final orgData = Map<String, dynamic>.from(orgEntry.value as Map<Object?, Object?>);
          final invitesRaw = orgData['invites'];
          
          // Check if invites exists and is a map, then cast it properly
          Map<String, dynamic>? invites;
          if (invitesRaw != null && invitesRaw is Map) {
            invites = Map<String, dynamic>.from(invitesRaw as Map<Object?, Object?>);
          }

          if (invites != null) {
            for (var inviteEntry in invites.entries) {
              final token = inviteEntry.key;
              // Correctly cast the invite data map
              final inviteData = Map<String, dynamic>.from(inviteEntry.value as Map<Object?, Object?>);

              if (inviteData['email'] == email && inviteData['status'] == 'pending') {
                final invite = Invitation.fromMap(inviteData, token, orgId);
                if (!invite.isExpired) {
                  pendingInvites.add(invite);
                }
              }
            }
          }
        }

        return pendingInvites;
      } catch (e) {
        print('❌ Error parsing pending invites stream: $e');
        return <Invitation>[];
      }
    });
  }

  /// Generate a random token for invitations
  String _generateInviteToken() {
    const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return List.generate(32, (_) => chars[random.nextInt(chars.length)]).join();
  }

  /// Create an invitation to join an organization
  Future<String?> createInvite({
    required String organizationId,
    required String email,
    required String role,
    required String createdBy,
    Duration expiration = const Duration(days: 7),
  }) async {
    try {
      final token = _generateInviteToken();
      final now = DateTime.now();
      final expiresAt = now.add(expiration);

      final invite = {
        'email': email.toLowerCase().trim(),
        'role': role,
        'status': 'pending',
        'createdAt': now.millisecondsSinceEpoch,
        'expiresAt': expiresAt.millisecondsSinceEpoch,
        'createdBy': createdBy,
      };

      await _database
          .child('organizations')
          .child(organizationId)
          .child('invites')
          .child(token)
          .set(invite);

      print('✅ Invitation created: $token for $email');
      return token;
    } catch (e) {
      print('❌ Error creating invitation: $e');
      return null;
    }
  }

  /// Accept an invitation
  Future<bool> acceptInvite(String organizationId, String token, String userId) async {
    try {
      // Get the invite
      final inviteSnapshot = await _database
          .child('organizations')
          .child(organizationId)
          .child('invites')
          .child(token)
          .get();

      if (!inviteSnapshot.exists) {
        print('❌ Invitation not found');
        return false;
      }

      final inviteData = Map<String, dynamic>.from(inviteSnapshot.value as Map<Object?, Object?>);

      // Validate invite
      if (inviteData['status'] != 'pending') {
        print('❌ Invitation is not pending');
        return false;
      }

      final expiresAt = DateTime.fromMillisecondsSinceEpoch((inviteData['expiresAt'] ?? 0) as int);
      if (DateTime.now().isAfter(expiresAt)) {
        print('❌ Invitation has expired');
        return false;
      }

      final role = inviteData['role'] ?? 'viewer';
      final now = DateTime.now();

      // Use multi-path update for atomicity
      // Note: The order matters - we update invite status first, then add to members/userOrgs
      // This ensures the invite validation passes before adding the user
      final updates = <String, dynamic>{
        'organizations/$organizationId/invites/$token/status': 'accepted',
        'organizations/$organizationId/invites/$token/claimedBy': userId,
        'organizations/$organizationId/members/$userId': {
          'role': role,
          'joinedAt': now.millisecondsSinceEpoch,
        },
        'userOrgs/$userId/$organizationId': {
          'role': role,
          'joinedAt': now.millisecondsSinceEpoch,
        },
      };

      await _database.update(updates);

      // Get user name for system message
      final userSnapshot = await _database.child('users/$userId').get();
      String userName = 'Member';
      if (userSnapshot.exists) {
        final userData = Map<String, dynamic>.from(userSnapshot.value as Map);
        userName = userData['displayName'] ?? userData['email']?.toString().split('@')[0] ?? 'Member';
      }

      // Send system message to chat
      await _sendSystemMessage(
        organizationId: organizationId,
        message: '$userName joined the organization as ${_getRoleDisplayName(role)}.',
        userName: userName,
      );

      print('✅ Invitation accepted: $token');
      return true;
    } catch (e) {
      print('❌ Error accepting invitation: $e');
      return false;
    }
  }

  /// Send a system message to organization chat
  Future<void> _sendSystemMessage({
    required String organizationId,
    required String message,
    required String userName,
  }) async {
    try {
      final chatRef = _database.child('organizations/$organizationId/chat').push();
      final now = DateTime.now();

      await chatRef.set({
        'organizationId': organizationId,
        'userId': 'system',
        'userName': 'System',
        'message': message,
        'timestamp': now.millisecondsSinceEpoch,
        'isSystem': true,
      });
    } catch (e) {
      // Don't fail the main operation if chat message fails
      print('⚠️ Failed to send system message to chat: $e');
    }
  }

  String _getRoleDisplayName(String role) {
    switch (role.toLowerCase()) {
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

  /// Revoke an invitation
  Future<bool> revokeInvite(String organizationId, String token) async {
    try {
      await _database
          .child('organizations')
          .child(organizationId)
          .child('invites')
          .child(token)
          .child('status')
          .set('revoked');

      print('✅ Invitation revoked: $token');
      return true;
    } catch (e) {
      print('❌ Error revoking invitation: $e');
      return false;
    }
  }
}

