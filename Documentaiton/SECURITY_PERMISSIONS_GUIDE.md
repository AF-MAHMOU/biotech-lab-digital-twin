# Security and Permissions Guide

This guide explains the security model, permissions system, and role-based access control (RBAC) in the Biotech Lab Digital Twin application.

## Overview

The application uses Firebase Realtime Database security rules to enforce access control. Users have roles within organizations, and permissions are granted based on these roles.

## Security Architecture

### Authentication Layer

- **User Authentication**: Email/password authentication via Firebase Auth
- **Device Authentication**: ESP32 devices authenticate with `{deviceId}@lab.local` email addresses
- **Email Verification**: Required for all user accounts before accessing the application
- **Session Management**: Firebase handles token management and refresh automatically

### Authorization Layer

- **Firebase Security Rules**: JSON-based rules that control read/write access to all data
- **Role-Based Access Control (RBAC)**: Permissions based on user roles within organizations
- **Organization-Scoped Data**: All data is scoped to organizations, ensuring multi-tenancy

## User Roles and Permissions

Roles are assigned per-organization. A user can have different roles in different organizations.

### Role Hierarchy

```
owner > admin > tech > viewer
```

### Role Permissions

#### Owner
- ✅ Full access to all organization data
- ✅ Manage organization settings and profile
- ✅ Create, update, and delete devices
- ✅ Manage organization members (add, remove, change roles)
- ✅ Send organization invites
- ✅ Access all maintenance records
- ✅ Access all logs
- ✅ Manage backups
- ✅ Access analytics
- ✅ Create, acknowledge, and close alerts
- ✅ Delete timeseries data
- ✅ Access device configurations

#### Admin
- ✅ Most permissions same as owner
- ✅ Manage organization members (cannot change owner role)
- ✅ Create, update, and delete devices
- ✅ Access all maintenance records
- ✅ Access all logs
- ✅ Create, acknowledge, and close alerts
- ✅ Delete timeseries data
- ✅ Access device configurations

#### Tech
- ✅ Read all organization data
- ✅ Acknowledge alerts
- ✅ Create and update maintenance records
- ✅ Access organization chat
- ✅ Access device configurations (read-only for some fields)
- ❌ Cannot delete devices
- ❌ Cannot manage members
- ❌ Cannot delete timeseries data
- ❌ Cannot close alerts
- ❌ Cannot manage backups

#### Viewer
- ✅ Read organization data
- ✅ Read devices, alerts, maintenance, logs
- ✅ Access organization chat
- ❌ Cannot write any data
- ❌ Cannot acknowledge alerts
- ❌ Cannot create maintenance records

## Organization Structure

All data in the application is scoped to organizations:

```
/organizations/{orgId}/
  ├── profile/              # Organization info (name, slug, createdBy)
  ├── members/{userId}/     # Member roles and join dates
  ├── devices/{deviceId}/   # Device data
  ├── timeseries/{deviceId}/# Historical sensor data
  ├── alerts/{alertId}/     # Alert records
  ├── maintenance/{id}/     # Maintenance records
  ├── logs/{logId}/         # Activity logs
  ├── chat/{messageId}/     # Organization chat
  ├── invites/{token}/      # Pending invitations
  └── analytics/{deviceId}/ # Predictive maintenance data
```

## Firebase Security Rules

Security rules enforce permissions at the database level. Key rule patterns:

### User Profile Rules

```json
"users": {
  "$userId": {
    ".read": "auth != null",
    ".write": "auth != null && auth.uid === $userId"
  }
}
```

- Any authenticated user can read user profiles (public info only)
- Users can only write their own profile

### Organization Access Rules

```json
"organizations": {
  "$orgId": {
    ".read": "auth != null && root.child('userOrgs').child(auth.uid).child($orgId).exists()"
  }
}
```

- Only organization members can read organization data

### Role-Based Write Rules

```json
"devices": {
  "$deviceId": {
    "profile": {
      ".write": "auth != null && 
                 root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').exists() && 
                 (root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'owner' || 
                  root.child('organizations').child($orgId).child('members').child(auth.uid).child('role').val() === 'admin')"
    }
  }
}
```

- Only owner/admin can create/update/delete device profiles

## Device Permissions

ESP32 devices authenticate using device-specific email addresses and can write:

- **Live Data**: Current sensor readings at `/devices/{deviceId}/liveData`
- **Timeseries Data**: Historical data at `/devices/{deviceId}/timeseries/{date}/{time}`
- **Alerts**: Device-generated alerts at `/devices/{deviceId}/alerts/{alertId}`
- **Snapshots**: Device images at `/devices/{deviceId}/snapshots/{timestamp}`

Device permissions are enforced by:
1. Email domain check: `auth.token.email.endsWith('@lab.local')`
2. Profile match: Device email must match profile `deviceEmail` field

## Email Verification

### Why It's Required

Email verification is required for security:
- Prevents unauthorized account creation
- Ensures users have access to their email
- Required before accessing any application features

### How It Works

1. **During Sign Up**: Verification email automatically sent
2. **Verification Link**: User clicks link in email
3. **Access Granted**: Once verified, user can access the application
4. **Unverified Users**: Shown "Waiting for Verification" screen

### Bypassing Verification (Not Recommended)

Firebase security rules cannot directly check `emailVerified`. The application enforces this at the UI level. For additional server-side enforcement, consider:

- Cloud Functions to validate email verification
- Custom claims set after email verification
- Additional middleware to check verification status

## Security Best Practices

### For Administrators

1. **Assign Appropriate Roles**: Only grant necessary permissions
2. **Regular Audits**: Review organization members periodically
3. **Monitor Logs**: Check activity logs for suspicious behavior
4. **Use Strong Passwords**: Enforce password policies
5. **Enable Email Verification**: Ensure all users verify emails
6. **Limit Owner Accounts**: Only trusted users should be owners

### For Developers

1. **Never Hardcode Credentials**: Use environment variables or secure storage
2. **Validate on Server**: Don't trust client-side validation alone
3. **Use Firebase Rules**: Enforce permissions at database level
4. **Test Security Rules**: Use Firebase Rules Simulator
5. **Regular Updates**: Keep Firebase SDK and rules updated
6. **Monitor Security Rules**: Review and update rules as needed

### For Users

1. **Use Strong Passwords**: Minimum 8 characters with mix of characters
2. **Verify Email**: Complete email verification process
3. **Don't Share Accounts**: Each user should have their own account
4. **Report Suspicious Activity**: Contact administrator if you notice issues
5. **Use "Remember Me" Carefully**: Only on trusted devices
6. **Sign Out on Shared Devices**: Always sign out when done

## Common Security Issues

### Issue: "Permission Denied" Errors

**Causes**:
- User doesn't have required role for the operation
- User is not a member of the organization
- Email not verified (UI-level restriction)
- Firebase rules mismatch

**Solutions**:
1. Check user's role in the organization
2. Verify organization membership exists
3. Ensure email is verified
4. Review Firebase rules for the data path

### Issue: Can't Access Organization Data

**Causes**:
- Not a member of the organization
- Membership was removed
- Organization doesn't exist

**Solutions**:
1. Request invitation from organization owner
2. Check `/userOrgs/{userId}/{orgId}` exists in Firebase
3. Verify organization exists in `/organizations/{orgId}`

### Issue: Can't Perform Admin Actions

**Causes**:
- User role is not owner/admin
- Role changed but app cache not refreshed
- Firebase rules don't allow the operation

**Solutions**:
1. Request role upgrade from organization owner
2. Sign out and sign in again to refresh role
3. Check Firebase rules for the specific operation

## Organization Limits

### Owner Limit

- Each user can own **maximum 3 organizations**
- This prevents abuse and resource exhaustion
- Limit enforced at `/userOrgs/{userId}` level in Firebase rules

### Bypassing Owner Limit

The limit only applies when **creating** organizations (becoming owner as creator). Users can:
- Join unlimited organizations via invitations
- Be assigned owner role in existing organizations (by existing owners)
- Accept invitations to organizations without limit

## Device Security

### Device Authentication

- Each device has unique email: `{deviceId}@lab.local`
- Devices use strong passwords stored securely in ESP32 code
- Device credentials should be kept confidential

### Device Data Access

- Devices can only write data for themselves (based on email match)
- Devices cannot read other devices' data
- Devices cannot access user data or organization settings

### Best Practices for Devices

1. **Secure Credentials**: Don't commit device passwords to version control
2. **Regular Updates**: Update device firmware with security patches
3. **Network Security**: Use secure WiFi networks
4. **Monitor Activity**: Review device logs for anomalies
5. **Disable Unused Devices**: Remove device profiles when devices are decommissioned

## Firebase Rules Maintenance

### Updating Rules

1. **Test Locally**: Use Firebase Rules Simulator first
2. **Review Changes**: Understand impact of rule changes
3. **Deploy Carefully**: Test in development environment first
4. **Monitor After Deployment**: Watch for permission errors
5. **Document Changes**: Update this guide when rules change

### Rule Structure

Rules are hierarchical - more specific rules override parent rules:
- Root level: Global settings
- Organization level: Organization-scoped rules
- Resource level: Specific resource rules (devices, alerts, etc.)

## Related Documentation

- [Firebase Authentication Troubleshooting](./FIREBASE_AUTH_TROUBLESHOOTING.md)
- [ESP32 Device Setup Guide](./ESP32_DEVICE_SETUP_GUIDE.md)
- [Organization Structure Explanation](./ORGANIZATION_STRUCTURE_EXPLANATION.md)
- [Database Rules File](../database.rules.json)

## Security Contacts

If you discover a security vulnerability:

1. **Do NOT** create a public issue
2. Contact the development team privately
3. Provide detailed information about the vulnerability
4. Allow time for the team to address the issue before disclosure
