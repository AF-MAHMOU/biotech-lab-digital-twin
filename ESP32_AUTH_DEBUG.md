# ESP32 Authentication Debugging Guide

## Current Status
- ✅ Firebase Auth user exists: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
- ✅ Profile `deviceEmail`: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
- ✅ ESP32 `DEVICE_EMAIL`: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
- ✅ Authentication succeeds: `✅ Device authentication successful!`
- ❌ Write operations fail: `401 Permission denied`

## Possible Causes

### 1. Token Not Being Sent Correctly
The ESP32 code uses `?auth={idToken}` in the URL. Verify:
- Token is not empty
- Token is being included in the request URL
- Token hasn't expired

### 2. Security Rules Not Matching
The rules check:
```javascript
auth.token.email === deviceEmail in profile
```

**Debug Steps:**
1. Decode the JWT token to verify it contains the email
   - Go to https://jwt.io/
   - Paste the `idToken` from ESP32
   - Check the `email` field in the decoded token

2. Verify the email in the token matches exactly:
   - Should be: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`
   - Check for any whitespace, case differences, etc.

### 3. Organization ID Mismatch
ESP32 uses:
- `ORGANIZATION_ID`: `-OiH5ToYR3tMCZOsFFDs` (with leading dash)

Firebase path uses:
- `/organizations/-OiH5ToYR3tMCZOsFFDs/...` (with leading dash)

This should match, but verify the wildcard `$orgId` in rules is capturing it correctly.

## Debugging Steps

### Step 1: Add Debugging to ESP32 Code
Add these print statements to see what's happening:

```cpp
// In httpPutJsonAuth function, before the PUT request:
Serial.println("🔍 DEBUG: Attempting PUT request");
Serial.println("   Path: " + path);
Serial.println("   Token length: " + String(idToken.length()));
Serial.println("   Token preview: " + idToken.substring(0, 20) + "...");
Serial.println("   Full URL: " + url);
```

### Step 2: Check Token Contents
Decode the JWT token to see what email it contains:
1. Copy the token from Serial Monitor (from the debug output above)
2. Go to https://jwt.io/
3. Paste the token
4. Check the payload - look for `email` field
5. Verify it matches exactly: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`

### Step 3: Test with Firebase Console
1. Go to Firebase Console → Realtime Database
2. Try to manually write to:
   `/organizations/-OiH5ToYR3tMCZOsFFDs/devices/20220000007549/liveData`
3. If manual write works but ESP32 doesn't, it's an authentication/token issue

### Step 4: Verify Rules are Deployed
1. Firebase Console → Realtime Database → Rules
2. Make sure rules are **Published** (not just saved)
3. Click "Publish" if needed

## Quick Test
Add this temporary test function to ESP32 code:

```cpp
void testAuthToken() {
  if (idToken.isEmpty()) {
    Serial.println("❌ No token available");
    return;
  }
  
  Serial.println("🔍 Token Debug Info:");
  Serial.println("   Token length: " + String(idToken.length()));
  Serial.println("   Token (first 50 chars): " + idToken.substring(0, 50));
  
  // Try to decode (you can also do this manually at jwt.io)
  // For now, just verify token exists and has reasonable length
  if (idToken.length() > 100) {
    Serial.println("✅ Token appears valid (length OK)");
  } else {
    Serial.println("⚠️ Token seems too short");
  }
}
```

Call this function right after `firebaseSignIn()` succeeds.

## Expected Behavior
After authentication:
1. Token should be ~800-1000 characters long
2. Token should contain the email in its payload
3. When decoded at jwt.io, the `email` field should show: `20220000007549@OiH5ToYR3tMCZOsFFDs.com`

## If Still Not Working
The issue might be with how Firebase Realtime Database REST API handles `auth.token.email`. 

**Alternative Solution:**
Consider using custom claims or storing the device-to-email mapping in a separate path for lookup.

## Next Steps
1. Add the debug code above
2. Run ESP32 and capture Serial Monitor output
3. Decode the JWT token at jwt.io
4. Share the decoded token payload (especially the `email` field) to verify it matches
