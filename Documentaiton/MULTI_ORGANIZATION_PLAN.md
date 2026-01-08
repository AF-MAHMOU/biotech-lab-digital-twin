# Multi-Organization Architecture Plan

## Overview
Convert the single-tenant application into a multi-tenant system where each organization has isolated data.

---

## Database Structure

### Proposed New Structure

```
{
  "organizations": {
    "{orgId}": {
      "id": "{orgId}",
      "name": "Organization Name",
      "slug": "org-slug",  // URL-friendly identifier
      "createdAt": timestamp,
      "createdBy": "{userId}",
      "settings": {
        // Organization-specific settings
      }
    }
  },
  "users": {
    "{userId}": {
      "email": "user@example.com",
      "displayName": "User Name",
      "role": "owner",  // Role within the organization
      "organizationId": "{orgId}",  // NEW: Links user to organization
      "createdAt": timestamp,
      "lastLogin": timestamp
    }
  },
  "data": {  // NEW: Root node for all organization data
    "{orgId}": {  // Scoped by organization ID
      "devices": {
        "{deviceId}": { /* device data */ }
      },
      "alerts": {
        "{alertId}": { /* alert data */ }
      },
      "timeseries": {
        "{deviceId}": { /* timeseries data */ }
      },
      "logs": {
        "{logId}": { /* log data */ }
      },
      "analytics": {
        "{deviceId}": { /* analytics data */ }
      },
      "maintenance": {
        "{maintenanceId}": { /* maintenance data */ }
      },
      "device_backup": {
        "{backupId}": { /* backup data */ }
      },
      "backups": {
        "{backupId}": { /* backup data */ }
      }
    }
  }
}
```

### Alternative Structure (Nested Organizations)

```
{
  "organizations": {
    "{orgId}": {
      "id": "{orgId}",
      "name": "Organization Name",
      "slug": "org-slug",
      "createdAt": timestamp,
      "createdBy": "{userId}",
      "settings": {},
      
      // Nested data directly under organization
      "users": {
        "{userId}": { /* user data */ }
      },
      "devices": {
        "{deviceId}": { /* device data */ }
      },
      "alerts": {
        "{alertId}": { /* alert data */ }
      },
      "timeseries": {
        "{deviceId}": { /* timeseries data */ }
      },
      "logs": { /* logs */ },
      "analytics": { /* analytics */ },
      "maintenance": { /* maintenance */ },
      "device_backup": { /* backups */ }
    }
  }
}
```

**RECOMMENDATION: Use the nested structure (Alternative)** because:
- Cleaner data isolation
- Easier security rules enforcement
- Simpler queries (no need to join with organizationId)
- Better performance (all org data in one subtree)

---

## Registration Flow

### New User Registration with Organization Creation

1. **User fills out registration form:**
   - Email
   - Password
   - Display Name
   - **Organization Name** (NEW)
   - **Organization Slug** (NEW, optional, auto-generated from name)

2. **Registration Process:**
   ```
   a. Create Firebase Auth user (email/password)
   b. Generate organization ID (Firebase push() or custom ID)
   c. Create organization record:
      - id: orgId
      - name: user-provided name
      - slug: sanitized name (or auto-generated)
      - createdAt: now
      - createdBy: userId
   
   d. Create user record:
      - uid: Firebase Auth UID
      - email: user email
      - displayName: user name
      - organizationId: orgId (NEW)
      - role: "owner" (first user is owner)
      - createdAt: now
      - lastLogin: now
   
   e. Initialize organization data structure:
      - Create empty nodes: devices, alerts, timeseries, logs, etc.
      - (Optional) Create default settings
   ```

3. **Registration Success:**
   - User is automatically logged in
   - User is set as organization owner
   - App loads with organization context

### Existing User Joining Organization (Future Enhancement)

For now, we'll focus on organization creation. Joining can be added later via:
- Invitation system (owner/admin invites users)
- Organization code/key system
- Direct join with organization slug

---

## Data Model Changes

### UserModel
```dart
class UserModel {
  final String uid;
  final String email;
  final String displayName;
  final String role;  // Role within organization
  final String organizationId;  // NEW: Required field
  final DateTime createdAt;
  final DateTime lastLogin;
  
  // ... existing methods
}
```

### OrganizationModel (NEW)
```dart
class OrganizationModel {
  final String id;
  final String name;
  final String slug;  // URL-friendly identifier
  final String createdBy;  // userId of creator
  final DateTime createdAt;
  final Map<String, dynamic>? settings;
  
  // Methods...
}
```

### DeviceModel
- No structural changes needed
- Path changes from `/devices/{deviceId}` to `/organizations/{orgId}/devices/{deviceId}`

---

## Code Changes Required

### 1. Models
- ✅ Add `OrganizationModel` classa
- ✅ Update `UserModel` to include `organizationId`
- ✅ Update all `fromMap`/`toMap` methods

### 2. Data Sources
All data sources need to accept `organizationId` parameter:

**Before:**
```dart
getDevices() {
  return _database.child('devices').get();
}
```

**After:**
```dart
getDevices(String organizationId) {
  return _database.child('organizations').child(organizationId).child('devices').get();
}
```

**Affected Sources:**
- `RTDBSource` - devices, alerts, timeseries, logs, analytics
- `UserRoleSource` - users (but users are at root level, scoped by organizationId field)
- `DeviceProvider` - all device operations
- `AlertProvider` - all alert operations
- Any other data sources

### 3. State Management (Providers)

**AuthProvider:**
- Store current user's `organizationId` after login
- Update registration to create organization
- Load organization data on login

**DeviceProvider:**
- Accept `organizationId` in constructor
- Filter all queries by organization
- Update all database paths

**AlertProvider, LogProvider, etc.:**
- Similar changes as DeviceProvider

### 4. UI Screens

**Registration Screen:**
- Add "Organization Name" input field
- Add "Organization Slug" input (optional, auto-filled from name)
- Update registration logic

**All Data Screens:**
- No UI changes needed if providers handle organizationId correctly
- Screens should work transparently once organizationId is in context

**User Management Screen:**
- Filter users by current organization
- Only show users from same organization

### 5. Firebase Security Rules

Major rewrite needed to enforce organization isolation:

```json
{
  "rules": {
    "organizations": {
      "$orgId": {
        ".read": "auth != null && root.child('users').child(auth.uid).child('organizationId').val() === $orgId",
        ".write": false,  // Only via Cloud Functions or admin
        
        "users": {
          "$userId": {
            ".read": "auth != null && root.child('users').child(auth.uid).child('organizationId').val() === $orgId",
            ".write": "auth != null && auth.uid === $userId && root.child('users').child(auth.uid).child('organizationId').val() === $orgId"
          }
        },
        
        "devices": {
          ".read": "auth != null && root.child('users').child(auth.uid).child('organizationId').val() === $orgId",
          ".write": "auth != null && root.child('users').child(auth.uid).child('organizationId').val() === $orgId && (root.child('users').child(auth.uid).child('role').val() === 'owner' || root.child('users').child(auth.uid).child('role').val() === 'admin')"
        },
        
        // Similar rules for alerts, timeseries, logs, etc.
      }
    },
    
    "users": {
      "$userId": {
        ".read": "auth != null && (auth.uid === $userId || root.child('users').child(auth.uid).child('organizationId').val() === root.child('users').child($userId).child('organizationId').val() && (root.child('users').child(auth.uid).child('role').val() === 'owner' || root.child('users').child(auth.uid).child('role').val() === 'admin'))",
        ".write": "auth != null && auth.uid === $userId"
      }
    }
  }
}
```

---

## Migration Strategy

### Option 1: Create Default Organization for Existing Data
1. Create a default organization (e.g., "Default Organization" or "Legacy Organization")
2. Assign all existing users to this organization
3. Move all existing data under `organizations/{defaultOrgId}/`
4. Update all user records to include `organizationId`

### Option 2: Clean Slate
1. Export existing data (optional backup)
2. Start fresh with new structure
3. Users re-register with organizations

**RECOMMENDATION: Option 1** - Preserves existing data and allows gradual migration.

---

## Implementation Steps

### Phase 1: Core Models & Organization Creation
1. ✅ Create `OrganizationModel`
2. ✅ Update `UserModel` to include `organizationId`
3. ✅ Create organization creation logic in registration
4. ✅ Test organization creation

### Phase 2: Update Data Sources
1. ✅ Update all database paths to include `organizationId`
2. ✅ Update `RTDBSource` methods
3. ✅ Update `UserRoleSource` methods
4. ✅ Update all providers to accept/use `organizationId`

### Phase 3: Update Authentication & Context
1. ✅ Update `AuthProvider` to store/load `organizationId`
2. ✅ Update registration flow
3. ✅ Update login flow to load organization context
4. ✅ Pass `organizationId` to all providers

### Phase 4: Security Rules
1. ✅ Rewrite Firebase security rules for multi-tenant
2. ✅ Test security rules thoroughly
3. ✅ Deploy rules

### Phase 5: Migration (if needed)
1. ✅ Create migration script/function
2. ✅ Run migration
3. ✅ Verify data integrity

### Phase 6: Testing
1. ✅ Test registration creates organization
2. ✅ Test login loads organization context
3. ✅ Test data isolation (users can't see other org data)
4. ✅ Test all CRUD operations
5. ✅ Test security rules

---

## Key Considerations

### Organization ID Generation
- Use Firebase `push()` for unique IDs
- Or use UUID/slug-based system
- **Recommendation**: Use Firebase `push()` for simplicity

### Organization Slug
- URL-friendly version of organization name
- Auto-generated from name (lowercase, replace spaces with hyphens)
- Must be unique (check before creation)
- Used for friendly URLs/sharing (future feature)

### User Roles
- Roles are now scoped to organization
- A user can be "owner" in one organization and "viewer" in another (if multi-org support is added later)
- For now, each user belongs to exactly one organization

### Device Email Format
- Current: `{deviceId}@lab.local`
- Consider: `{deviceId}@{orgSlug}.lab.local` for multi-org support
- Or keep current format if device IDs are globally unique

### Data Isolation
- Critical: Users must NEVER see data from other organizations
- Security rules must enforce this at database level
- App-level filtering is not sufficient (security through obscurity)

---

## Questions to Answer

1. **Can users belong to multiple organizations?**
   - **Decision**: No (for now). One user = one organization.
   - Future: Add multi-org support if needed.

2. **How to handle organization deletion?**
   - Soft delete (mark as deleted, don't remove data)
   - Hard delete (remove all data) - risky, need confirmation
   - **Recommendation**: Soft delete with owner/admin confirmation

3. **How to handle user leaving organization?**
   - For now: Only owner/admin can remove users
   - Future: User-initiated leave with data transfer

4. **Device authentication with organizations?**
   - Devices authenticate with `@lab.local` email
   - Need to link device to organization
   - Options:
     a. Device email includes org: `{deviceId}@{orgSlug}.lab.local`
     b. Device record includes `organizationId` field
   - **Recommendation**: Option B (simpler, backward compatible)

---

## Next Steps

1. Review this plan and confirm structure
2. Start with Phase 1 (Core Models & Organization Creation)
3. Implement registration flow with organization creation
4. Test thoroughly before moving to Phase 2

