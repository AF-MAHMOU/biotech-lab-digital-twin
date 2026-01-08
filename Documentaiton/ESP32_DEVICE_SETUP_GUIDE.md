# ESP32 Device Setup Guide

This guide explains how to set up ESP32 devices to communicate with the Firebase Realtime Database and troubleshoot common permission issues.

## Overview

ESP32 devices authenticate using Firebase Authentication with device-specific email addresses (format: `{deviceId}@lab.local`). They write telemetry data, timeseries data, and alerts to Firebase Realtime Database.

## Prerequisites

1. Device profile must exist in Firebase Realtime Database at `/devices/{deviceId}/profile`
2. Device authentication account must exist in Firebase Authentication
3. ESP32 code must match the device configuration in Firebase

## Setting Up a New Device

### Method 1: Using the Flutter App (Recommended)

1. Open the Flutter app
2. Navigate to the **Devices** tab
3. Click **Add Device** button
4. Fill in the device details:
   - **Device ID**: Your device identifier (e.g., `20220000007549`)
   - **Device Model**: Device model name (e.g., `BINDER UF`)
   - **Serial Number**: Device serial number
   - **Device Type**: `freezer`, `incubator`, `centrifuge`, `microscope`, or `other`
   - **Build Year**: Year the device was manufactured
   - **Device Email**: `{deviceId}@lab.local` (automatically generated)
   - **Device Password**: Strong password for device authentication
5. Complete the wizard - this will:
   - Create the device profile in Firebase Realtime Database
   - Create the device authentication account in Firebase Auth
   - Set up the device configuration with default intervals

### Method 2: Manual Setup via Firebase Console

If you cannot use the app, manually create the device:

#### Step 1: Create Device Profile

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Select your project: `biotech-lab-digital-twin`
3. Navigate to **Realtime Database → Data**
4. Create path: `/devices/{deviceId}/profile`
5. Add the following structure:
   ```json
   {
     "deviceEmail": "{deviceId}@lab.local",
     "model": "Device Model Name",
     "name": "Device Display Name",
     "serialNo": "Serial Number",
     "type": "freezer"
   }
   ```

**Important**: Replace `{deviceId}` with your actual device ID (e.g., `20220000007549`)

#### Step 2: Create Device Authentication Account

1. In Firebase Console, go to **Authentication → Users**
2. Click **Add user**
3. Email: `{deviceId}@lab.local` (must match the `deviceEmail` in profile)
4. Password: Strong password (must match ESP32 code)
5. Click **Add user**

#### Step 3: Configure Device Configuration

1. In Realtime Database, create path: `/devices/{deviceId}/config`
2. Add default configuration:
   ```json
   {
     "dataIntervalSeconds": 30,
     "heartbeatIntervalMinutes": 5,
     "alertThresholdMinutes": 3,
     "updatedAt": 1735689600000
   }
   ```

## ESP32 Code Configuration

Your ESP32 code must match the Firebase configuration:

```cpp
// Device ID must match the Firebase path
#define DEVICE_ID "20220000007549"

// Device email must match the profile deviceEmail
#define DEVICE_EMAIL "20220000007549@lab.local"

// Device password must match Firebase Authentication password
#define DEVICE_PASSWORD "YourSecurePassword123!"
```

## Common Issues and Solutions

### Issue: "401 Permission Denied" Errors

**Symptoms**: ESP32 successfully authenticates but cannot write data to Firebase.

**Root Cause**: Firebase security rules require:
1. Device email ends with `@lab.local` ✅
2. Device profile exists at `/devices/{deviceId}/profile` ❌
3. The `deviceEmail` in profile matches authenticated email ❌

**Solution Checklist**:
- [ ] Device profile exists at `/devices/{deviceId}/profile`
- [ ] `deviceEmail` field exists and equals `{deviceId}@lab.local` exactly (case-sensitive)
- [ ] Device auth account exists with email `{deviceId}@lab.local`
- [ ] ESP32 `DEVICE_ID` matches the Firebase path
- [ ] ESP32 `DEVICE_EMAIL` matches the profile `deviceEmail` exactly
- [ ] ESP32 `DEVICE_PASSWORD` matches Firebase Auth password

**Verification Steps**:
1. Check Firebase Console → Realtime Database → `/devices/{deviceId}/profile/deviceEmail`
   - Should exist and match exactly: `{deviceId}@lab.local`
2. Check Serial Monitor for: `✅ Device authentication successful!`
3. Wait 30 seconds and check for: `✅ Live data sent to Firebase`
4. Verify data appears in Firebase at `/devices/{deviceId}/liveData`

### Issue: Authentication Works but Timeseries Fails

**Symptoms**: `liveData` writes succeed but `timeseries` writes fail with 401.

**Solution**: Timeseries uses the same permission rules. Check:
- The date format in the path is correct (YYYYMMDD/HHmm)
- The device profile still exists and `deviceEmail` matches
- Device ID in timeseries path matches exactly

### Issue: Device Profile Exists but Still Getting 401

**Solution**: Verify exact matching:
- ESP32 code: `#define DEVICE_ID "20220000007549"`
- Firebase path: `/devices/20220000007549/...`
- Profile email: Must match exactly (case-sensitive, no extra spaces)

## Firebase Security Rules Reference

The rules that govern device write permissions:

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

## Testing Device Connection

1. **Upload ESP32 Code**: Ensure `DEVICE_ID`, `DEVICE_EMAIL`, and `DEVICE_PASSWORD` are correct
2. **Open Serial Monitor**: Set baud rate to 115200
3. **Check Authentication**: Look for `✅ Device authentication successful!`
4. **Check Data Transmission**: Wait 30 seconds, look for `✅ Live data sent to Firebase`
5. **Verify in Firebase**: Check `/devices/{deviceId}/liveData` for incoming data
6. **Check Timeseries**: Verify data appears at `/devices/{deviceId}/timeseries/{YYYYMMDD}/{HHmm}`

## Troubleshooting Checklist

If you've verified all the above and still get 401 errors:

- [ ] **Firebase Rules are Deployed**: Go to Firebase Console → Realtime Database → Rules → Verify and Publish
- [ ] **Device Email Match**: Add debug logging in ESP32 to print `auth.token.email` and verify exact match
- [ ] **Device ID Match**: Verify ESP32 is writing to correct path `/devices/{deviceId}/liveData.json`
- [ ] **Test with Firebase Console**: Try manually writing to `/devices/{deviceId}/liveData` - if it works, issue is with ESP32 auth; if it fails, issue is with rules

## Best Practices

1. **Always create devices through the Flutter app** when possible to ensure consistency
2. **Use strong passwords** for device authentication accounts
3. **Keep device IDs unique** across your organization
4. **Document device configurations** for future reference
5. **Test authentication** immediately after device setup
6. **Monitor Serial Monitor** for authentication and data transmission confirmations

## Related Documentation

- [Firebase Authentication Troubleshooting](./FIREBASE_AUTH_TROUBLESHOOTING.md)
- [Device Snapshot System](./DEVICE_SNAPSHOT_SYSTEM.md)
- [Security and Permissions Guide](./SECURITY_PERMISSIONS_GUIDE.md)
