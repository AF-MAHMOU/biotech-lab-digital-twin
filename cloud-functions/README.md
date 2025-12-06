# Cloud Functions

## Overview

This directory contains Firebase Cloud Functions for the Biotech Lab application.

## Functions

### 1. deleteDeviceAuthUser

Deletes Firebase Authentication users when devices are deleted from the system. This prevents stale authentication entries that could cause conflicts when a device is re-added with a different password.

## Problem

When a device is deleted from the database, its Firebase Authentication user (`{deviceId}@lab.local`) remains in Firebase Auth. If the device is later re-added with a different password, there will be a conflict because the old auth user still exists.

## Solution

This Cloud Function automatically deletes the device's Firebase Auth user when the device is deleted from the database.

## Deployment

### Prerequisites

1. Node.js installed (v14 or higher)
2. Firebase CLI installed: `npm install -g firebase-tools`
3. Firebase project initialized

### Steps

1. **Navigate to cloud-functions directory:**
   ```bash
   cd cloud-functions
   ```

2. **Install dependencies (if package.json exists):**
   ```bash
   npm install
   ```

3. **Login to Firebase:**
   ```bash
   firebase login
   ```

4. **Initialize Firebase Functions (if not already done):**
   ```bash
   firebase init functions
   ```
   - Select JavaScript or TypeScript
   - Install dependencies when prompted

5. **Copy the function code:**
   - Copy `deleteDeviceAuthUser.js` to your `functions/index.js` or add it to your existing functions file

6. **Deploy the function:**
   ```bash
   firebase deploy --only functions:deleteDeviceAuthUser
   ```

## Function Details

- **Name:** `deleteDeviceAuthUser`
- **Type:** Callable HTTPS function
- **Authentication:** Required (user must be authenticated)
- **Authorization:** Only admin/owner roles can call this function
- **Input:** `{ email: string }` - Device email (e.g., `20220000007549@lab.local`)
- **Output:** `{ success: boolean, email: string, uid?: string }`

## Security

- Only authenticated users can call this function
- Only users with `admin` or `owner` roles can delete device auth users
- Email must end with `@lab.local` (device email format)
- Uses Firebase Admin SDK for secure user deletion

## Testing

After deployment, test the function:

```javascript
// In your Flutter app, the DeviceAuthService will automatically call this
// Or test manually using Firebase Console > Functions > Test
```

## Troubleshooting

1. **Function not found (404):**
   - Ensure the function is deployed: `firebase deploy --only functions:deleteDeviceAuthUser`
   - Check the function name matches exactly: `deleteDeviceAuthUser`

2. **Permission denied:**
   - Ensure the calling user has `admin` or `owner` role in the database

3. **User not found:**
   - This is normal if the user was already deleted
   - The function returns success in this case

## Manual Deletion

If the Cloud Function is not deployed, device auth users must be manually deleted from:
- Firebase Console > Authentication > Users
- Search for `{deviceId}@lab.local` and delete

The app will log warnings and queue pending deletions in the database at:
`/admin_notifications/pending_auth_deletions/{deviceId}`

---

### 2. checkDeviceOnlineStatus

Scheduled function that runs every 5 minutes to check if devices are actually sending data.
If a device hasn't sent data for a certain period (based on its data interval), it marks the device as offline.

**Deployment:**
```bash
firebase deploy --only functions:checkDeviceOnlineStatus
```

**How it works:**
- Runs every 5 minutes automatically
- Checks all devices in the database
- For each device, checks:
  - `liveData.timestamp` - when live data was last sent
  - Timeseries data - most recent entry in the last hour
- If no data received for 3x the device's `dataIntervalSeconds` (or `heartbeatIntervalMinutes`, whichever is longer), marks device as offline
- Updates:
  - `/devices/{deviceId}/liveData/status` → 'offline'
  - `/devices/{deviceId}/profile/isOnline` → false
- If device starts sending data again, marks it back as online

**Configuration:**
- Default data interval: 30 seconds
- Default heartbeat interval: 5 minutes
- Threshold: 3x data interval or heartbeat interval (whichever is longer)

---

### 3. weeklyAlertReport

Scheduled function that runs every Monday at 8 AM UTC to send a weekly email report containing all alerts from the previous week.

**Deployment:**
```bash
firebase deploy --only functions:weeklyAlertReport
```

**Requirements:**
- Requires Blaze (pay-as-you-go) plan for scheduled functions
- Gmail account with App Password configured
- `nodemailer` package installed

**Configuration:**
- Gmail credentials are hardcoded in the function (should be moved to environment variables in production)
- Email: `REMOVED_GMAIL_USER`
- Recipients can be configured in the `REPORT_RECIPIENTS` array

**Email Report Includes:**
- Statistics: Total alerts, Critical/Warning counts, Active/Acknowledged/Closed counts
- Detailed list of all alerts with:
  - Device name
  - Severity (Critical/Warning)
  - Message
  - Timestamp
  - Status (Active/Acknowledged/Closed)
- HTML formatted email with styling
- Plain text fallback

**Note:** For free alternative, see GitHub Actions version below.

**Example:**
- Device with 30s data interval: Offline if no data for 90 seconds
- Device with 5min heartbeat: Offline if no data for 15 minutes

