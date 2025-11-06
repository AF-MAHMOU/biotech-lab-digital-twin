# Bootstrap Fix for Owner Account

## Problem
The owner account cannot create their profile on first login because:
1. Firebase rules prevent setting `role='owner'` on first creation (only `'viewer'` allowed)
2. Without a role, the user cannot read `/devices`, `/alerts`, etc.
3. This creates a bootstrap deadlock

## Solution Applied

### 1. Updated Firebase Rules
Modified the `role` write rule to allow the specific owner UID to set itself as `'owner'` on first creation:

```json
"role": {
  ".write": "auth != null && (
    (
      auth.uid === $userId && 
      !data.exists() && 
      (
        newData.val() === 'viewer' || 
        (auth.uid === 'MI9BTPUws8W6opDLnbo2SA0PcO73' && newData.val() === 'owner')
      )
    )
    || 
    (
      root.child('users').child(auth.uid).child('role').exists() && 
      (
        root.child('users').child(auth.uid).child('role').val() === 'owner' || 
        root.child('users').child(auth.uid).child('role').val() === 'admin'
      )
    )
  )"
}
```

**Key Change**: Added exception for owner UID: `(auth.uid === 'MI9BTPUws8W6opDLnbo2SA0PcO73' && newData.val() === 'owner')`

### 2. UserRoleSource.getUserRole()
The method already reads correctly from `/users/{userId}/role`, which uses the `$userId` read rule that allows users to read their own profile.

### 3. Compilation Fix
Fixed `await _initializeAuthSource()` error - removed `await` since the method is synchronous.

## What Happens Now

### First Login Flow (Owner Account):
1. ✅ User authenticates with Firebase Auth
2. ✅ `getUserRole(uid)` returns `null` (profile doesn't exist yet)
3. ✅ Code detects owner UID and sets `role = 'owner'`
4. ✅ `createOrUpdateUser()` writes profile with `role='owner'`
5. ✅ Firebase rules allow this because of the owner UID exception
6. ✅ Profile created successfully
7. ✅ `getUserRole(uid)` now returns `'owner'`
8. ✅ All read rules pass: `root.child('users').child(auth.uid).child('role').exists()` = true
9. ✅ User can now read `/devices`, `/alerts`, `/maintenance`, etc.

### First Login Flow (Regular User):
1. ✅ User authenticates with Firebase Auth
2. ✅ `getUserRole(uid)` returns `null`
3. ✅ Code sets `role = 'viewer'` (default)
4. ✅ `createOrUpdateUser()` writes profile with `role='viewer'`
5. ✅ Firebase rules allow this (viewer is always allowed)
6. ✅ Profile created successfully
7. ✅ User can read `/devices`, `/alerts`, etc. (with role='viewer')

## Next Steps

1. **Apply the updated rules** to Firebase Console:
   - Go to Firebase Console → Realtime Database → Rules
   - Copy contents from `Firebase Data/fixed_rules.json`
   - Paste and click "Publish"

2. **Restart the app** (full restart, not hot reload):
   ```bash
   flutter run
   ```

3. **Test the owner login**:
   - Sign in with the owner account
   - Should successfully create profile with `role='owner'`
   - Should be able to read devices, alerts, etc.

4. **Test regular user login**:
   - Sign in with a new user account
   - Should create profile with `role='viewer'`
   - Should be able to read data (but limited write permissions)

## Alternative: Manual Owner Setup

If you want to test immediately without waiting for rules update:

1. Go to Firebase Console → Realtime Database → Data
2. Create this path manually:
   ```
   /users/MI9BTPUws8W6opDLnbo2SA0PcO73
   ```
3. Set the value:
   ```json
   {
     "email": "ahmed.mahmoud03092004@gmail.com",
     "displayName": "Ahmed",
     "role": "owner",
     "createdAt": 1735689600000
   }
   ```
4. This will allow the owner to log in immediately and access all features

## Notes

- The owner UID is hardcoded in the rules: `'MI9BTPUws8W6opDLnbo2SA0PcO73'`
- This matches `AppConstants.ownerUuid` in the Flutter code
- For production, consider using Firebase Admin SDK to create owner account instead of hardcoding in rules

