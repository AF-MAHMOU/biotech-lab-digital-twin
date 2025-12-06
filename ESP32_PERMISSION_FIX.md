# ESP32 Permission Denied (401) Fix Guide

## Problem
Your ESP32 is getting `401 Permission denied` errors when trying to write to Firebase. This happens because Firebase security rules require the device profile to exist first.

## Root Cause
Firebase rules check:
1. Device email ends with `@lab.local` ✅ (Your code has this)
2. Device profile exists at `/devices/{deviceId}/profile/deviceEmail` ❌ (This is missing)
3. The `deviceEmail` in the profile matches the authenticated email ❌ (Can't match if profile doesn't exist)

## Solution Options

### Option 1: Add Device Through App (Recommended)
1. Open the Flutter app
2. Go to **Devices** tab
3. Click **Add Device** button
4. Fill in the device details:
   - **Device ID**: `20220000007549`
   - **Device Model**: `BINDER UF`
   - **Serial Number**: `20220000007549`
   - **Device Type**: `freezer`
   - **Build Year**: `2022`
   - **Device Email**: `20220000007549@lab.local` (must match ESP32 code)
   - **Device Password**: `Freezer!!33` (must match ESP32 code)
5. Complete the wizard - this will:
   - Create the device profile in Firebase
   - Create the device auth account
   - Set up the device configuration

### Option 2: Manually Create Device Profile in Firebase Console
If you can't use the app, manually create the device profile:

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Select your project: `biotech-lab-digital-twin`
3. Go to **Realtime Database**
4. Navigate to: `/devices/20220000007549/profile`
5. Create the following structure:
   ```json
   {
     "deviceEmail": "20220000007549@lab.local",
     "model": "BINDER UF",
     "name": "BINDER UF",
     "serialNo": "20220000007549",
     "type": "freezer"
   }
   ```

6. Also create the device auth account:
   - Go to **Authentication** → **Users**
   - Click **Add user**
   - Email: `20220000007549@lab.local`
   - Password: `Freezer!!33`
   - Click **Add user**

### Option 3: Verify Existing Device Profile
If the device was already added, verify the profile exists:

1. Go to Firebase Console → Realtime Database
2. Check: `/devices/20220000007549/profile/deviceEmail`
3. It should equal: `20220000007549@lab.local`
4. If it doesn't match, update it to match your ESP32 code

## Verification Steps

After creating the device profile:

1. **Check Firebase Console**:
   - `/devices/20220000007549/profile/deviceEmail` should exist and match `20220000007549@lab.local`

2. **Test ESP32 Authentication**:
   - Upload your ESP32 code
   - Open Serial Monitor (115200 baud)
   - Look for: `✅ Device authentication successful!`
   - If you see this, authentication is working

3. **Test Data Write**:
   - Wait for the ESP32 to send data (every 30 seconds)
   - Check Serial Monitor for: `✅ Live data sent to Firebase`
   - If you see this, permissions are working!

4. **Check Firebase Database**:
   - Go to Firebase Console → Realtime Database
   - Check: `/devices/20220000007549/liveData`
   - You should see data appearing every 30 seconds

## Common Issues

### Issue: "Device authentication successful" but still getting 401
**Solution**: The device profile doesn't exist or `deviceEmail` doesn't match. Check:
- `/devices/20220000007549/profile/deviceEmail` exists
- Value matches exactly: `20220000007549@lab.local` (case-sensitive)

### Issue: Device profile exists but still 401
**Solution**: Check the device ID matches:
- ESP32 code: `#define DEVICE_ID "20220000007549"`
- Firebase path: `/devices/20220000007549/...`
- They must match exactly

### Issue: Auth works but timeseries fails
**Solution**: Timeseries uses the same rules. If `liveData` works but `timeseries` doesn't, check:
- The date format in the path (YYYYMMDD/HHmm)
- The device profile still exists and matches

## Firebase Rules Reference

The rules that apply to your device:

```javascript
// Live Data Write Rule
"liveData": {
  ".write": "auth != null && 
             auth.token.email !== null && 
             auth.token.email.endsWith('@lab.local') && 
             root.child('devices').child($deviceId).child('profile').child('deviceEmail').val() === auth.token.email"
}

// Timeseries Write Rule
"timeseries": {
  "$deviceId": {
    "$date": {
      "$minuteKey": {
        ".write": "auth != null && 
                   auth.token.email !== null && 
                   auth.token.email.endsWith('@lab.local') && 
                   root.child('devices').child($deviceId).child('profile').child('deviceEmail').val() === auth.token.email"
      }
    }
  }
}

// Alerts Write Rule (devices can create alerts)
"alerts": {
  "$alertId": {
    ".write": "auth != null && 
               (root.child('users').child(auth.uid).child('role').exists() && 
                (root.child('users').child(auth.uid).child('role').val() === 'owner' || 
                 root.child('users').child(auth.uid).child('role').val() === 'admin' || 
                 root.child('users').child(auth.uid).child('role').val() === 'tech')) || 
               (auth.token.email !== null && auth.token.email.endsWith('@lab.local'))"
  }
}
```

## Quick Fix Checklist

- [ ] Device profile exists at `/devices/20220000007549/profile`
- [ ] `deviceEmail` field exists and equals `20220000007549@lab.local`
- [ ] Device auth account exists with email `20220000007549@lab.local`
- [ ] ESP32 code has matching `DEVICE_ID` and `DEVICE_EMAIL`
- [ ] ESP32 authentication succeeds (check Serial Monitor)
- [ ] Data appears in Firebase after 30 seconds

## Still Having Issues?

If you've verified all the above and still get 401 errors:

1. **Check Firebase Rules are Deployed**:
   - Go to Firebase Console → Realtime Database → Rules
   - Verify rules match `Firebase Data/fixed_rules.json`
   - Click **Publish** if you made changes

2. **Check Device Email in Auth Token**:
   - Add debug logging in ESP32 to print `auth.token.email`
   - Verify it matches exactly (case-sensitive)

3. **Check Device ID in Path**:
   - Verify ESP32 is writing to correct path
   - Path should be: `/devices/20220000007549/liveData.json`
   - Not: `/devices/20220000007549/liveData` (no `.json` in rules, but ESP32 code uses it)

4. **Test with Firebase Console**:
   - Try manually writing to `/devices/20220000007549/liveData` in Firebase Console
   - If that works, the issue is with ESP32 authentication
   - If that fails, the issue is with Firebase rules

