# Debug Device Authentication Issue

## Current Status
- ✅ Profile `deviceEmail`: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
- ✅ ESP32 `DEVICE_EMAIL`: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
- ✅ Emails match exactly

## Most Likely Issue
The Firebase Authentication user does not exist with email `20220000007549@OiH5ToYR3tMCZOsFFDs.com`.

## How to Fix

### Method 1: Use App's Add Device Wizard (RECOMMENDED)
1. Open the Biotech Lab app
2. Go to Devices
3. Find device `20220000007549`
4. Use "Edit Device" or "Re-upload Device" option
5. This will automatically create the Firebase Auth user if it doesn't exist

### Method 2: Verify Auth User Manually
1. Go to Firebase Console → Authentication → Users
2. Search for: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
3. If not found:
   - The auth user needs to be created
   - Use Method 1 (app's Add Device Wizard) to create it automatically

### Method 3: Check Serial Monitor Output
Look for these messages in ESP32 Serial Monitor:

**Good (Authentication Working):**
```
🔐 Attempting Firebase authentication...
📧 Email: 20220000007549@OiH5ToYR3tMCZOsFFDs.com
📡 Auth response code: 200
✅ Device authentication successful!
```

**Bad (Authentication Failed):**
```
🔐 Attempting Firebase authentication...
📧 Email: 20220000007549@OiH5ToYR3tMCZOsFFDs.com
📡 Auth response code: 400
❌ Firebase auth failed: 400 - { "error": { "message": "EMAIL_NOT_FOUND" } }
```

If you see `EMAIL_NOT_FOUND`, the Firebase Auth user doesn't exist.

## Why This Happens
When a device is created:
1. Device profile is created in Realtime Database ✅ (Working)
2. Firebase Auth user should be created ✅ (May be missing)

If step 2 failed or was skipped, the device profile exists but the auth user doesn't, causing 401 errors.

## Solution
Re-run the device upload process using the app's Add Device Wizard. It will:
1. Detect the existing device profile
2. Create/update the Firebase Auth user
3. Ensure everything is in sync
