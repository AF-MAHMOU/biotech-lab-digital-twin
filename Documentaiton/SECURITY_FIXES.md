# Archived: Security Fixes Applied

> **Note**: This document is archived. For current security and permissions information, see [Security and Permissions Guide](./SECURITY_PERMISSIONS_GUIDE.md)

---

# Security Fixes Applied (Historical)

## Summary (Historical Context)

This document described security fixes applied during development. Current security model is documented in the user guide.

## Critical Fixes

### 1. ✅ Locked Initial Role Creation
**Problem**: New users could set themselves as `admin` or `owner` on first profile creation.

**Fix**: Updated Firebase rules to only allow `viewer` role on first creation:
```json
"role": {
  ".write": "auth != null && (
    (auth.uid === $userId && !data.exists() && newData.val() === 'viewer') ||
    (root.child('users').child(auth.uid).child('role').val() === 'owner' || 
     root.child('users').child(auth.uid).child('role').val() === 'admin')
  )"
}
```

**Impact**: New users can only create profiles with `viewer` role. Only existing `owner`/`admin` users can promote roles.

### 2. ✅ Restricted Users List Access
**Problem**: Any authenticated user could read all user data (emails, roles, names, etc.).

**Fix**: Restricted `/users` root read to `admin`/`owner` only:
```json
"users": {
  ".read": "auth != null && root.child('users').child(auth.uid).child('role').exists() && 
    (root.child('users').child(auth.uid).child('role').val() === 'owner' || 
     root.child('users').child(auth.uid).child('role').val() === 'admin')"
}
```

**Impact**: 
- Regular users can only read their own profile (`/users/{theirUid}`)
- Only `admin`/`owner` can access the full users list (for user management screens)
- Improved privacy protection

### 3. ✅ Simplified Role Loading in AuthProvider
**Problem**: `signIn()` and `_loadUserData()` called `getAllUsers()` which would fail for non-admin users.

**Fix**: Removed `getAllUsers()` fallback logic:
```dart
// Before: Complex fallback with getAllUsers()
// After: Simple direct role fetch
String? role = await _userRoleSource.getUserRole(uid);
role ??= 'viewer';
```

**Impact**: 
- Cleaner code
- No permission errors for regular users
- Faster login flow

## Edge Cases & Notes

### Owner Account Creation
**Issue**: The owner account special case (`AppConstants.ownerUuid`) currently upgrades to `owner` on the client side, but Firebase rules prevent setting `owner` on first creation.

**Solutions**:
1. **Recommended**: Pre-create the owner account via Firebase Admin SDK before first login
2. **Alternative**: Add email-based exception in rules (if owner email is known):
   ```json
   || (
     !data.exists() &&
     auth.token.email === 'lab.owner@yourdomain.com' &&
     newData.val() === 'owner'
   )
   ```

### User Management Screens
The `getAllUsers()` method is still used in:
- `settings_screen.dart` - User Management Dialog (admin/owner only)

This is correct - only admin/owner screens should call this method, and they have permission under the new rules.

## Testing Checklist

After applying these rules to Firebase Console:

- [ ] New user can sign up and is assigned `viewer` role
- [ ] New user cannot set themselves as `admin` or `owner`
- [ ] Regular user cannot read other users' data
- [ ] Admin/owner can read full users list
- [ ] Admin/owner can promote user roles
- [ ] Owner account can access all features (if pre-created)
- [ ] User management screen works for admin/owner only

## Next Steps

1. **Apply rules to Firebase Console**: Copy `Firebase Data/fixed_rules.json` to Firebase Console → Realtime Database → Rules
2. **Test thoroughly**: Follow the checklist above
3. **Pre-create owner account**: If using Admin SDK, create owner account before first login
4. **Monitor**: Watch for any permission denied errors in logs

