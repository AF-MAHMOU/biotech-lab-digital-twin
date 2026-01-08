# Multi-Organization Architecture - Final Plan (Multi-Org Membership Support)

## ✅ Final Structure (Multi-Org, Secure, Free)

### Key Principle
- **Users are global** (one profile, can belong to multiple orgs)
- **Memberships are per-organization** (role stored at org level)
- **All org data is nested** under `/organizations/{orgId}/`

---

## Database Structure

```
{
  // Global user profiles (one per user, regardless of orgs)
  "users": {
    "{uid}": {
      "email": "user@example.com",
      "displayName": "User Name",
      "createdAt": timestamp,
      "lastLogin": timestamp
    }
  },

  // Fast index for org switcher UI
  "userOrgs": {
    "{uid}": {
      "{orgId}": {
        "role": "owner|admin|tech|viewer",
        "joinedAt": timestamp
      }
    }
  },

  // Organizations with all nested data
  "organizations": {
    "{orgId}": {
      // Organization profile/metadata
      "profile": {
        "id": "{orgId}",
        "name": "Organization Name",
        "slug": "org-slug",
        "createdAt": timestamp,
        "createdBy": "{uid}"
      },

      // Memberships (role per user per org)
      "members": {
        "{uid}": {
          "role": "owner|admin|tech|viewer",
          "joinedAt": timestamp
        }
      },

      // Invitation system
      "invites": {
        "{token}": {
          "email": "someone@mail.com",
          "role": "viewer|tech|admin",
          "status": "pending|accepted|revoked",
          "createdAt": timestamp,
          "expiresAt": timestamp,
          "createdBy": "{uid}",
          "claimedBy": "{uid}" // Set when invite is accepted
        }
      },

      // Organization data (all nested)
      "devices": { ... },
      "alerts": { ... },
      "timeseries": { ... },
      "logs": { ... },
      "analytics": { ... },
      "maintenance": { ... },
      "device_backup": { ... },
      "backups": { ... },
      "device_setup": { ... },
      "system": { ... }
    }
  }
}
```

---

## Registration Flows

### Flow 1: Register + Create Organization
1. Create Firebase Auth user
2. Generate `orgId` using `push().key`
3. Write organization:
   - `/organizations/{orgId}/profile`
   - `/organizations/{orgId}/members/{uid}` = `{role: 'owner', joinedAt: now}`
   - `/userOrgs/{uid}/{orgId}` = `{role: 'owner', joinedAt: now}`
4. Write user profile:
   - `/users/{uid}` = `{email, displayName, createdAt, lastLogin}`

### Flow 2: Register Only (No Org)
1. Create Firebase Auth user
2. Write user profile:
   - `/users/{uid}` = `{email, displayName, createdAt, lastLogin}`
3. `userOrgs/{uid}` is empty → Show "No org yet" dashboard
4. User can:
   - Create organization
   - Join via invite link

---

## Invitation System (Free + Secure)

### Creating Invite (Owner/Admin)
1. Owner/admin enters email + role
2. Generate random token (32+ chars)
3. Write invite:
   ```
   /organizations/{orgId}/invites/{token} = {
     email: "...",
     role: "viewer|tech|admin",
     status: "pending",
     createdAt: now,
     expiresAt: now + 7 days,
     createdBy: {uid}
   }
   ```
4. Send email with join link: `https://yourapp.com/join?orgId={orgId}&token={token}`

### Accepting Invite (Invited User)
1. User must be logged in
2. Read invite node (validate pending + not expired + email matches)
3. Atomic multi-location update:
   ```
   /organizations/{orgId}/members/{uid} = {role, joinedAt: now}
   /userOrgs/{uid}/{orgId} = {role, joinedAt: now}
   /organizations/{orgId}/invites/{token}/status = "accepted"
   /organizations/{orgId}/invites/{token}/claimedBy = {uid}
   ```

---

## Security Rules (Org-Based, Multi-Org)

```json
{
  "rules": {
    "users": {
      "$uid": {
        ".read": "auth != null && auth.uid === $uid",
        ".write": "auth != null && auth.uid === $uid"
      }
    },

    "userOrgs": {
      "$uid": {
        ".read": "auth != null && auth.uid === $uid",
        ".write": false  // Only written via invite accept / org create
      }
    },

    "organizations": {
      "$orgId": {
        ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
        ".write": false,

        "profile": {
          ".write": "auth != null && (
            root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'owner' ||
            root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'admin'
          )"
        },

        "members": {
          ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
          "$memberUid": {
            ".write": "auth != null && auth.uid === $memberUid && root.child('organizations').child($orgId).child('invites').orderByChild('claimedBy').equalTo(auth.uid).exists()"
          }
        },

        "invites": {
          "$token": {
            ".read": "auth != null && data.exists() && data.child('status').val() === 'pending' && data.child('expiresAt').val() > now && data.child('email').val() === auth.token.email",
            ".write": "auth != null && (
              // Create invite (owner/admin only)
              (!data.exists() &&
               root.child('organizations').child($orgId).child('members').child(auth.uid).exists() &&
               (root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'owner' ||
                root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'admin') &&
               newData.child('status').val() === 'pending'
              )
              ||
              // Accept invite (invited user only)
              (data.exists() &&
               data.child('status').val() === 'pending' &&
               data.child('email').val() === auth.token.email &&
               newData.child('status').val() === 'accepted' &&
               newData.child('claimedBy').val() === auth.uid
              )
              ||
              // Revoke invite (owner/admin only)
              (data.exists() &&
               root.child('organizations').child($orgId).child('members').child(auth.uid).exists() &&
               (root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'owner' ||
                root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'admin') &&
               newData.child('status').val() === 'revoked'
              )
            )"
          }
        },

        "devices": {
          ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
          ".write": "auth != null && (
            root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'owner' ||
            root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'admin'
          )",
          "$deviceId": {
            "config": {
              ".write": "auth != null && (
                root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'owner' ||
                root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'admin' ||
                root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'tech'
              )"
            },
            "liveData": {
              ".write": "auth != null && auth.token.email != null && auth.token.email.endsWith('@lab.local') &&
                root.child('organizations').child($orgId).child('devices').child($deviceId).child('profile').child('deviceEmail').val() === auth.token.email"
            }
          }
        },

        "alerts": {
          ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
          ".write": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()"
        },

        "timeseries": {
          ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
          "$deviceId": {
            "$date": {
              "$minuteKey": {
                ".write": "auth != null && auth.token.email != null && auth.token.email.endsWith('@lab.local') &&
                  root.child('organizations').child($orgId).child('devices').child($deviceId).child('profile').child('deviceEmail').val() === auth.token.email"
              }
            }
          }
        },

        "logs": {
          ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
          ".write": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()"
        },

        "analytics": {
          ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
          ".write": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'owner'"
        },

        "maintenance": {
          ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
          ".write": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()"
        },

        "device_backup": {
          ".read": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).exists()",
          ".write": "auth != null && root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'owner'"
        }
      }
    }
  }
}
```

---

## Implementation Phases

### Phase A: Prepare Models + State ✅
- [x] Create `OrganizationProfile` model
- [x] Create `Membership` model
- [x] Update `UserModel` (remove `organizationId`, keep global)
- [x] In `AuthProvider`: load `userOrgs/{uid}` on login
- [x] Store `activeOrgId` in state
- [x] Add org switcher UI (dropdown/modal)
- [x] Add "No org yet" dashboard

### Phase B: Registration Updates
- [ ] Flow 1: Register + Create org
- [ ] Flow 2: Register only (no org)
- [ ] Update registration UI

### Phase C: Migrate Existing Data
- [ ] Create `legacy_org_default` organization
- [ ] Move all existing data under `/organizations/legacy_org_default/`
- [ ] Create `userOrgs/{uid}/legacy_org_default` for existing users
- [ ] Test migration

### Phase D: Update Database Paths
- [ ] Update `RTDBSource` - all paths include `{activeOrgId}`
- [ ] Update `DeviceProvider` - scope to active org
- [ ] Update `AlertProvider` - scope to active org
- [ ] Update all other providers

### Phase E: Invitation System
- [ ] Invite creation (owner/admin UI)
- [ ] Invite acceptance (join screen)
- [ ] Email sending (GitHub Actions/Nodemailer)
- [ ] Invite management UI

### Phase F: Security Rules
- [ ] Write complete security rules
- [ ] Test rules thoroughly
- [ ] Deploy rules

---

## Models

### OrganizationProfile
```dart
class OrganizationProfile {
  final String id;
  final String name;
  final String slug;
  final String createdBy;
  final DateTime createdAt;
  
  // ... fromMap, toMap, etc.
}
```

### Membership
```dart
class Membership {
  final String userId;
  final String organizationId;
  final String role; // owner, admin, tech, viewer
  final DateTime joinedAt;
  
  // ... fromMap, toMap, etc.
}
```

### UserModel (Updated)
```dart
class UserModel {
  final String uid;
  final String email;
  final String displayName;
  final DateTime createdAt;
  final DateTime lastLogin;
  // NO organizationId - users can belong to multiple orgs
  
  // ... existing methods
}
```

---

## Benefits of This Structure

✅ **Multi-org support**: Users can belong to multiple organizations  
✅ **No duplication**: User profile stored once, globally  
✅ **Fast org switching**: `userOrgs` index enables quick UI  
✅ **Secure**: Rules enforce org-level access control  
✅ **Free**: Uses existing Firebase free tier  
✅ **Scalable**: Clean separation of concerns  
✅ **Invitation system**: Built-in, secure, RTDB-only  

---

## Migration Strategy

1. Create `legacy_org_default` organization
2. Move all existing data:
   - `/devices` → `/organizations/legacy_org_default/devices`
   - `/alerts` → `/organizations/legacy_org_default/alerts`
   - `/timeseries` → `/organizations/legacy_org_default/timeseries`
   - `/logs` → `/organizations/legacy_org_default/logs`
   - `/analytics` → `/organizations/legacy_org_default/analytics`
   - etc.
3. Add existing users to `/organizations/legacy_org_default/members`
4. Create `/userOrgs/{uid}/legacy_org_default` entries
5. Test thoroughly
6. Archive/delete old root-level data (optional)

---

## Next Steps

Starting with **Phase A: Models + State**
1. Create `OrganizationProfile` model
2. Create `Membership` model  
3. Update `UserModel`
4. Update `AuthProvider` to handle `activeOrgId` and `userOrgs`
5. Create org switcher UI component

