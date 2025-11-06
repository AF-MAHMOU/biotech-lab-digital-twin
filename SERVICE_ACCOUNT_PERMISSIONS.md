# Service Account Permissions Fix

## Issue
The GitHub Actions workflow is getting `PERMISSION_DENIED` when trying to create alerts, even though Firebase Admin SDK should bypass security rules.

## Solution

The Firebase Admin SDK should bypass security rules automatically, but we've also updated the rules as a fallback. However, you also need to ensure the service account has proper IAM permissions in Google Cloud Console.

### Option 1: Update Firebase Rules (Already Done)
The rules have been updated to allow the service account email. You need to deploy these rules:

```bash
firebase deploy --only database
```

### Option 2: Check IAM Permissions (REQUIRED)

The service account needs proper IAM roles in Google Cloud Console:

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Select project: `biotech-lab-digital-twin`
3. Go to **IAM & Admin** → **IAM**
4. Find the service account: `logical-alerts-bot@biotech-lab-digital-twin.iam.gserviceaccount.com`
5. Make sure it has one of these roles:
   - **Firebase Realtime Database Admin** (recommended)
   - **Firebase Admin** (full access)
   - **Owner** (too permissive, but works)

If it doesn't have these roles:
1. Click **Edit** (pencil icon)
2. Click **Add Another Role**
3. Select **Firebase Realtime Database Admin**
4. Click **Save**

### Option 3: Verify Admin SDK is Working

The Admin SDK should bypass rules, but if it's still failing, try running this test:

```javascript
const admin = require('firebase-admin');
const serviceAccount = require('./biotech-lab-digital-twin-d9ea04e91554.json');

admin.initializeApp({
  credential: admin.credential.cert(serviceAccount),
  databaseURL: 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app',
});

const db = admin.database();
db.ref('alerts/test').set({
  test: true,
  timestamp: Date.now()
}).then(() => {
  console.log('✅ Admin SDK works!');
}).catch((error) => {
  console.error('❌ Admin SDK error:', error);
});
```

## Why This Happens

Firebase Admin SDK should bypass security rules, but:
1. If the service account doesn't have proper IAM permissions, it might still be blocked
2. Some Firebase configurations require explicit IAM roles
3. The rules update is a fallback in case Admin SDK doesn't work as expected

## Next Steps

1. **Deploy the updated rules** (if you haven't already)
2. **Check IAM permissions** in Google Cloud Console
3. **Re-run the GitHub Actions workflow**
4. Check the logs - it should work now!

