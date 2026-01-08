# Firebase Authentication Troubleshooting Guide

This guide helps you troubleshoot common Firebase Authentication issues in the Biotech Lab Digital Twin application.

## Overview

The application uses Firebase Authentication for both user accounts and device authentication. Users authenticate with email/password, while ESP32 devices authenticate using device-specific email addresses (format: `{deviceId}@lab.local`).

## Common Authentication Issues

### Issue: "401 Permission Denied" After Login

**Symptoms**: 
- User successfully logs in
- App shows "Permission denied" errors when accessing data
- User can see login screen but not dashboard content

**Possible Causes**:
1. **Email Not Verified**: User account exists but email is not verified
2. **User Profile Missing**: User profile doesn't exist in Realtime Database
3. **Role Missing**: User profile exists but `role` field is missing
4. **Firebase Rules Mismatch**: Security rules don't match current database structure

**Solutions**:

#### Check Email Verification
- Verify your email address by checking your inbox for verification email
- If email is not verified, you'll be shown a "Waiting for Verification" screen
- Use the "Resend Verification Email" button if needed

#### Check User Profile in Firebase Console
1. Go to Firebase Console → Realtime Database → Data
2. Navigate to `/users/{yourUserId}`
3. Verify the profile exists with structure:
   ```json
   {
     "email": "your.email@example.com",
     "displayName": "Your Name",
     "createdAt": 1735689600000,
     "lastLogin": 1735689600000
   }
   ```
4. Note: In multi-organization setup, roles are stored per-organization, not in user profile

#### Check Organization Membership
1. Go to `/userOrgs/{yourUserId}/{orgId}`
2. Verify membership exists with structure:
   ```json
   {
     "role": "owner|admin|tech|viewer",
     "joinedAt": 1735689600000
   }
   ```

### Issue: "The supplied auth credential is incorrect, malformed or has expired"

**Symptoms**:
- Login fails with credential error
- Password reset doesn't work
- Device authentication fails

**Solutions**:

#### For User Accounts
1. **Verify Email Address**: Ensure you're using the correct email address
2. **Reset Password**: Use "Forgot Password" feature
3. **Check Account Status**: Go to Firebase Console → Authentication → Users → Check if account is disabled
4. **Verify Password**: Ensure no extra spaces or case sensitivity issues

#### For Device Accounts
1. **Verify Device Email Format**: Must be `{deviceId}@lab.local`
2. **Check Device Profile**: Ensure profile exists at `/devices/{deviceId}/profile`
3. **Verify Password Match**: ESP32 password must match Firebase Auth password exactly
4. **Check Device Auth Account**: Firebase Console → Authentication → Users → Verify device email exists

### Issue: Password Reset Email Not Received

**Symptoms**:
- Click "Forgot Password" but no email arrives
- Email sent confirmation appears but inbox is empty

**Solutions**:

1. **Check Spam/Junk Folder**: Firebase emails often go to spam
2. **Wait a Few Minutes**: Email delivery can be delayed
3. **Verify Email Address**: Ensure you're using the correct registered email
4. **Check Firebase Email Templates**: 
   - Go to Firebase Console → Authentication → Templates
   - Verify "Password reset" template is enabled
   - Check "From" email is configured
5. **Verify Email Action Links**: Ensure action links are properly configured
6. **Check Firebase Console Logs**: Look for email sending errors

**Note**: Firebase always returns success for password reset requests (for security), even if the email doesn't exist. This prevents email enumeration attacks.

### Issue: "Email Already in Use" When Creating Account

**Symptoms**:
- Sign up fails with "email already in use" error
- You don't remember creating the account

**Solutions**:

1. **Try Sign In Instead**: The account may already exist - try signing in
2. **Use Password Reset**: If you don't remember the password, use "Forgot Password"
3. **Check Firebase Console**: Firebase Console → Authentication → Users → Search for your email
4. **Contact Administrator**: If you cannot access the account, contact your organization admin

### Issue: Email Verification Not Working

**Symptoms**:
- Verification email sent but clicking link doesn't verify
- Email shows as "not verified" even after clicking link
- "Resend Verification Email" doesn't work

**Solutions**:

1. **Check Email Link**: Ensure the verification link hasn't expired (links expire after a period)
2. **Use Latest Link**: If you requested multiple verification emails, use the most recent one
3. **Check Browser**: Some email clients don't handle Firebase links well - copy link to browser directly
4. **Verify Account Status**: Firebase Console → Authentication → Users → Check if email is verified
5. **Clear App Cache**: Sometimes app cache causes issues - try restarting app

### Issue: Device Authentication Failing (ESP32)

**Symptoms**:
- ESP32 shows "Authentication failed" in Serial Monitor
- HTTP -1 or 401 errors from Firebase
- Device cannot send data

**Solutions**:

1. **Check Device Profile Exists**: See [ESP32 Device Setup Guide](./ESP32_DEVICE_SETUP_GUIDE.md)
2. **Verify Credentials Match**:
   - ESP32 `DEVICE_EMAIL` must match profile `deviceEmail`
   - ESP32 `DEVICE_PASSWORD` must match Firebase Auth password
   - Device ID in code must match Firebase path
3. **Check WiFi Connection**: Ensure ESP32 is connected to WiFi
4. **Verify NTP Time Sync**: Device time must be synchronized for SSL to work
5. **Check Firebase Rules**: Verify rules allow device writes

See [ESP32 Device Setup Guide](./ESP32_DEVICE_SETUP_GUIDE.md) for detailed device setup instructions.

### Issue: Token Expired / Session Expired

**Symptoms**:
- App suddenly requires re-login
- "Session expired" or "Token expired" errors
- Working app suddenly shows login screen

**Solutions**:

1. **Re-authenticate**: Simply log in again - this is normal behavior for expired tokens
2. **Check "Remember Me"**: If enabled, app will auto-login on next launch
3. **Verify Firebase Auth Settings**: Firebase Console → Authentication → Settings → Check token expiration settings
4. **Check App Lifecycle**: App may have been backgrounded for extended period

## Authentication Flow

### User Authentication Flow

1. **Sign Up**:
   - User enters email and password
   - Firebase creates authentication account
   - Verification email sent automatically
   - User profile created in Realtime Database
   - User must verify email before accessing app

2. **Sign In**:
   - User enters credentials
   - Firebase authenticates user
   - App checks email verification status
   - If verified: Load user profile and organizations
   - If not verified: Show verification waiting screen

3. **Session Management**:
   - Firebase maintains authentication state
   - Tokens automatically refreshed
   - "Remember Me" stores credentials securely
   - Auto-login works if "Remember Me" was enabled

### Device Authentication Flow

1. **Device Setup**:
   - Device profile created in Firebase
   - Device auth account created with `{deviceId}@lab.local`
   - ESP32 code configured with matching credentials

2. **Device Login**:
   - ESP32 connects to WiFi
   - Syncs time via NTP
   - Authenticates with Firebase using device email/password
   - Receives ID token for subsequent requests

3. **Token Management**:
   - ID token used for all Firebase requests
   - Token expires after set period (default 1 hour)
   - ESP32 refreshes token when expired

## Email Verification System

The application requires email verification for security. Users must verify their email before accessing the dashboard.

### Verification Process

1. **During Sign Up**: Verification email automatically sent
2. **Email Contains**: Link to verify email address
3. **After Verification**: User can access all app features
4. **If Not Verified**: User sees "Waiting for Verification" screen with:
   - Instructions to check email
   - "Resend Verification Email" button
   - "Sign Out" option

### Troubleshooting Verification

- **Email Not Received**: Check spam folder, wait a few minutes, try resending
- **Link Expired**: Request a new verification email
- **Link Doesn't Work**: Copy link directly to browser (some email clients block it)
- **Still Shows Not Verified**: Clear app cache and restart, or sign out and sign in again

## Security Best Practices

1. **Use Strong Passwords**: Minimum 6 characters, but recommend 8+ with mix of characters
2. **Verify Email Address**: Always verify your email for account security
3. **Don't Share Credentials**: Each user should have their own account
4. **Use "Remember Me" Carefully**: Only on trusted devices
5. **Regular Password Changes**: Change passwords periodically
6. **Monitor Account Activity**: Check Firebase Console for suspicious activity

## Related Documentation

- [ESP32 Device Setup Guide](./ESP32_DEVICE_SETUP_GUIDE.md)
- [Security and Permissions Guide](./SECURITY_PERMISSIONS_GUIDE.md)
- [Email Verification Waiting Screen](../lib/ui/screens/auth/email_verification_waiting_screen.dart)

## Getting Help

If you continue to experience authentication issues:

1. **Check Firebase Console**: Look for errors in Authentication → Users
2. **Review App Logs**: Check Flutter debug console for detailed error messages
3. **Verify Firebase Configuration**: Ensure `google-services.json` (Android) or `GoogleService-Info.plist` (iOS) is correctly configured
4. **Check Network Connectivity**: Ensure device has internet connection
5. **Contact Support**: Provide error messages and steps to reproduce
