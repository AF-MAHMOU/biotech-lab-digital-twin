# Multi-Organization Structure & Registration Flow

## Current Structure (Single-Tenant)

Right now, your database looks like this:
```
{
  "alerts": { ... },
  "analytics": { ... },
  "devices": { ... },
  "logs": { ... },
  "timeseries": { ... },
  "users": { ... }
}
```

All data is at the root level, shared across all users.

---

## New Structure (Multi-Tenant)

After the change, it will look like this:

```
{
  "organizations": {
    "{orgId1}": {
      "id": "{orgId1}",
      "name": "Lab A",
      "slug": "lab-a",
      "createdAt": timestamp,
      "createdBy": "{userId}",
      "settings": {},
      
      // All data nested under organization
      "users": {
        "{userId1}": { "email": "...", "role": "owner", ... },
        "{userId2}": { "email": "...", "role": "admin", ... }
      },
      "devices": {
        "{deviceId}": { "profile": {...}, "liveData": {...}, "config": {...} }
      },
      "alerts": {
        "{alertId}": { ... }
      },
      "timeseries": {
        "{deviceId}": { ... }
      },
      "logs": {
        "{logId}": { ... }
      },
      "analytics": {
        "{deviceId}": { ... }
      },
      "device_backup": { ... },
      "maintenance": { ... }
    },
    "{orgId2}": {
      // Organization 2's completely isolated data
      ...
    }
  }
}
```

**Key Point:** Each organization has its own isolated subtree. Users in Organization 1 cannot see any data from Organization 2.

---

## Registration Flow

### Step 1: User Fills Registration Form

The registration form will now ask for:
- **Email** (e.g., "john@example.com")
- **Password**
- **Display Name** (e.g., "John Doe")
- **Organization Name** (e.g., "BioTech Research Lab") ⬅️ NEW
- **Organization Slug** (e.g., "biotech-research-lab") ⬅️ NEW (auto-generated from name)

### Step 2: System Creates Organization and User

```
1. Create Firebase Auth user
   └─ Email: john@example.com
   └─ Password: (hashed by Firebase)
   └─ UID: "abc123xyz..."

2. Generate Organization ID
   └─ Use Firebase push() to generate unique ID
   └─ Example: "org_abc123xyz789"

3. Create Organization Record
   └─ Path: /organizations/org_abc123xyz789
   └─ Data:
      {
        "id": "org_abc123xyz789",
        "name": "BioTech Research Lab",
        "slug": "biotech-research-lab",
        "createdAt": 1766775481000,
        "createdBy": "abc123xyz...",
        "settings": {}
      }

4. Create User Record (nested under organization)
   └─ Path: /organizations/org_abc123xyz789/users/abc123xyz...
   └─ Data:
      {
        "email": "john@example.com",
        "displayName": "John Doe",
        "role": "owner",  // First user is always owner
        "createdAt": 1766775481000,
        "lastLogin": 1766775481000
      }

5. Initialize Organization Data Structure
   └─ Create empty nodes for future data:
      /organizations/org_abc123xyz789/devices (empty)
      /organizations/org_abc123xyz789/alerts (empty)
      /organizations/org_abc123xyz789/timeseries (empty)
      /organizations/org_abc123xyz789/logs (empty)
      /organizations/org_abc123xyz789/analytics (empty)
      ... etc
```

### Step 3: User is Logged In

After successful registration:
- User is automatically signed in
- App stores `organizationId` in user context
- All future data operations are scoped to that organization
- User sees only their organization's data

---

## Example: Two Organizations

### Organization 1: "BioTech Research Lab"
```
/organizations/org_abc123/
  ├── id: "org_abc123"
  ├── name: "BioTech Research Lab"
  ├── users/
  │   ├── user1/ (owner)
  │   └── user2/ (admin)
  ├── devices/
  │   └── device1/ (BINDER UF V 500)
  ├── alerts/
  │   └── alert1/
  └── timeseries/
      └── device1/
```

### Organization 2: "University Lab"
```
/organizations/org_xyz789/
  ├── id: "org_xyz789"
  ├── name: "University Lab"
  ├── users/
  │   └── user3/ (owner)
  ├── devices/
  │   └── device2/ (Different freezer)
  ├── alerts/
  └── timeseries/
      └── device2/
```

**Complete Isolation:** User1 in Organization 1 cannot see device2 or any data from Organization 2.

---

## Migration of Existing Data

For your current data, we'll create a "Default Organization" or "Legacy Organization":

```
/organizations/legacy_org_default/
  ├── id: "legacy_org_default"
  ├── name: "Default Organization"
  ├── users/
  │   ├── MI9BTPUws8W6opDLnbo2SA0PcO73/ (your current owner)
  │   └── ktPi9UftB9g9AKAKNAl2hcEacK13/
  ├── devices/
  │   └── 20220000007549/ (your current device)
  ├── alerts/ (all current alerts)
  ├── timeseries/
  │   └── 20220000007549/ (all current timeseries data)
  └── logs/ (all current logs)
```

**Migration Steps:**
1. Create `legacy_org_default` organization
2. Move all existing data under `/organizations/legacy_org_default/`
3. Update all existing users to have `organizationId: "legacy_org_default"`
4. Test that everything still works
5. Old root-level data can be archived/deleted later

---

## Registration UI Changes

### Current Registration Form:
```
- Email
- Password
- Display Name
- [Sign Up Button]
```

### New Registration Form:
```
- Email
- Password
- Display Name
- Organization Name ⬅️ NEW
  └─ Example: "BioTech Research Lab"
- Organization Slug (optional, auto-filled) ⬅️ NEW
  └─ Auto-generated: "biotech-research-lab"
  └─ User can edit if needed
- [Create Organization & Sign Up Button]
```

**Note:** The organization slug will be:
- Auto-generated from organization name (lowercase, replace spaces with hyphens)
- URL-friendly (e.g., "BioTech Lab" → "biotech-lab")
- Used for friendly URLs/sharing in the future

---

## How Login Works (After Multi-Org)

1. User signs in with email/password
2. System finds user record:
   - First checks: `/organizations/{orgId}/users/{userId}` (new structure)
   - Fallback: `/users/{userId}` (for migration period)
3. System loads `organizationId` from user record
4. All data queries are scoped to that organization:
   - Devices: `/organizations/{orgId}/devices`
   - Alerts: `/organizations/{orgId}/alerts`
   - Timeseries: `/organizations/{orgId}/timeseries`
   - etc.

---

## Security Rules (Simplified)

```json
{
  "rules": {
    "organizations": {
      "$orgId": {
        ".read": "auth != null && 
                  root.child('organizations').child($orgId)
                     .child('users').child(auth.uid).exists()",
        
        "users": {
          "$userId": {
            ".read": "auth != null && auth.uid === $userId",
            ".write": "auth != null && auth.uid === $userId"
          }
        },
        
        "devices": {
          ".read": "auth != null && 
                    root.child('organizations').child($orgId)
                       .child('users').child(auth.uid).exists()",
          ".write": "auth != null && 
                     root.child('organizations').child($orgId)
                        .child('users').child(auth.uid)
                        .child('role').val() === 'owner' || 
                     root.child('organizations').child($orgId)
                        .child('users').child(auth.uid)
                        .child('role').val() === 'admin'"
        },
        
        // Similar rules for alerts, timeseries, logs, etc.
      }
    }
  }
}
```

**Key Security Principle:** Users can only access data from organizations they belong to.

---

## Summary

### What Changes:
1. **Structure:** All data moves under `/organizations/{orgId}/`
2. **Registration:** Creates both user AND organization
3. **First User:** Automatically becomes organization owner
4. **Isolation:** Each organization's data is completely separate
5. **Security:** Rules enforce organization-level access control

### What Stays the Same:
1. **Device data structure:** Still has `profile`, `liveData`, `config`
2. **Alert structure:** Same fields
3. **Timeseries structure:** Same format
4. **User roles:** Still `owner`, `admin`, `tech`, `viewer` (but scoped to organization)
5. **Device authentication:** Still uses `{deviceId}@lab.local` (we'll add `organizationId` field to device profile)

### Benefits:
- ✅ Multiple labs/organizations can use the same Firebase project
- ✅ Complete data isolation between organizations
- ✅ Each organization manages its own users and devices
- ✅ Scalable architecture for future features (invitations, multi-org users, etc.)

---

## Next Steps

Once you confirm this structure, we'll implement:
1. Create `OrganizationModel` class
2. Update `UserModel` to include `organizationId`
3. Update registration screen UI
4. Update registration logic in `AuthProvider`
5. Update all data sources to use organization-scoped paths
6. Create migration script for existing data
7. Update security rules
8. Test thoroughly

Ready to proceed? 🚀

