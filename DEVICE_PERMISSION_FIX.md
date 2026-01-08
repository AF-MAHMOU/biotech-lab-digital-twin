# Device Permission Fix Guide

## Problem
ESP32 device is getting `401 - Permission denied` when trying to write to Firebase:
- `/organizations/-OiH5ToYR3tMCZOsFFDs/timeseries/20220000007549/...`
- `/organizations/-OiH5ToYR3tMCZOsFFDs/devices/20220000007549/liveData`

## Root Cause
The Firebase security rules check that `auth.token.email` (device's authentication email) **exactly matches** the `deviceEmail` stored in the device's profile.

If they don't match, the write operation is denied.

## Solution

### Step 1: Check Device Email in ESP32 Code
1. Open your ESP32 Arduino code
2. Find the `DEVICE_EMAIL` definition:
   ```cpp
   #define DEVICE_EMAIL "20220000007549@{sanitizedOrgId}.com"
   ```
3. **Note down the exact email** (including the domain)

### Step 2: Check Device Email in Firebase Profile
1. Go to Firebase Console → Realtime Database
2. Navigate to: `/organizations/-OiH5ToYR3tMCZOsFFDs/devices/20220000007549/profile/deviceEmail`
3. Check the value stored there

### Step 3: Compare and Fix
The two emails **must match exactly** (case-sensitive, no extra spaces).

**If they don't match:**
1. Update the `deviceEmail` in Firebase to match your ESP32 code:
   - Path: `/organizations/-OiH5ToYR3tMCZOsFFDs/devices/20220000007549/profile/deviceEmail`
   - Value: Set it to exactly what's in your ESP32 `DEVICE_EMAIL`

2. OR update your ESP32 code to match Firebase:
   - Change `#define DEVICE_EMAIL` to match the Firebase value

### Step 4: Verify Firebase Auth User Exists
1. Go to Firebase Console → Authentication → Users
2. Search for the device email (from Step 1)
3. If it doesn't exist, you need to create it:
   - Use the Add Device Wizard in the app
   - OR manually create it using Firebase Admin SDK

## Quick Fix via App
1. Open the Biotech Lab app
2. Go to Devices → Find your device (20220000007549)
3. Use "Edit Device" or "Re-upload Device" option
4. This will automatically update `deviceEmail` in the profile

## Expected Email Format
For organization `-OiH5ToYR3tMCZOsFFDs`:
- **Format**: `{deviceId}@{sanitizedOrgId}.com`
- **Example**: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
- **⚠️ Important**: Leading dashes are removed during sanitization (NO dash before `OiH5ToYR3tMCZOsFFDs`)
- **Note**: The orgId is sanitized (underscores → hyphens, leading/trailing hyphens removed)

## Verification
After fixing, check Serial Monitor for:
- ✅ `Device authentication successful!`
- ✅ `Live data sent to Firebase`
- ✅ `Timeseries data sent to Firebase`

## Still Not Working? (Auth User Exists)

### Current Status Check
Based on your error, the profile shows:
- ✅ `deviceEmail`: `20220000007549@OiH5ToYR3tMCZOsFFDs.com` (correct)
- ✅ Firebase Auth user exists
- ✅ ESP32 authentication succeeds
- ❌ Write operations fail with 401

### Most Likely Issue: Token Email Not Matching
If auth succeeds but writes fail, the JWT token's email might not match the profile email.

**Debug Steps:**

1. **Decode the JWT Token:**
   - Copy the `idToken` from ESP32 Serial Monitor (after successful auth)
   - Go to https://jwt.io/
   - Paste the token
   - Check the `email` field in the decoded payload
   - It should be exactly: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`

2. **Add Debug Code to ESP32:**
   ```cpp
   // In httpPutJsonAuth, add before PUT:
   Serial.println("🔍 Token length: " + String(idToken.length()));
   Serial.println("🔍 Full URL: " + url);
   ```

3. **Verify Rules are Published:**
   - Firebase Console → Realtime Database → Rules
   - Click "Publish" to ensure latest rules are active

4. **Test Manually:**
   - Try writing to the path manually in Firebase Console
   - If it works manually, the issue is with how ESP32 sends the token

### Debug Checklist
1. **Check Firebase Rules are Deployed**: Go to Firebase Console → Realtime Database → Rules → Click "Publish"
2. **Check Device Profile Exists**: ✅ Verified - exists at `/organizations/-OiH5ToYR3tMCZOsFFDs/devices/20220000007549/profile`
3. **Check deviceEmail Field Exists**: ✅ Verified - value is `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
4. **Check Firebase Auth User**: ⚠️ **CHECK THIS** - Go to Authentication → Users and verify user exists
5. **Check ESP32 Authentication**: Check Serial Monitor for `✅ Device authentication successful!`
   - If you see authentication errors, the auth user doesn't exist
