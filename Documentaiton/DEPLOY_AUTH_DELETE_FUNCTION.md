# Deploy deleteDeviceAuthUser Cloud Function

## Quick Deploy Instructions

### Step 1: Navigate to Functions Directory

```powershell
cd "C:\Users\Ahmed Fouad\Desktop\Projects\Biotech Lab\biotech-lab-app\cloud-functions"
```

### Step 2: Install Dependencies (if not done)

```powershell
npm install firebase-functions firebase-admin
```

### Step 3: Deploy the Function

**Option A: If you have a `functions` directory in the root:**
```powershell
cd "C:\Users\Ahmed Fouad\Desktop\Projects\Biotech Lab\biotech-lab-app"
firebase deploy --only functions:deleteDeviceAuthUser
```

**Option B: If the function is in `cloud-functions` directory:**
You may need to move it to the standard `functions` directory or configure Firebase to use `cloud-functions`.

### Step 4: Verify Deployment

1. Go to [Firebase Console](https://console.firebase.google.com/project/biotech-lab-digital-twin/functions)
2. Check if `deleteDeviceAuthUser` appears in the functions list
3. Try deleting a device from the app and check the console logs

## Troubleshooting

**"Function not found" error:**
- Make sure the function is deployed: `firebase deploy --only functions:deleteDeviceAuthUser`
- Check Firebase Console → Functions to verify it's deployed

**"Permission denied" error:**
- Make sure you're logged in as admin/owner
- Check Firebase Console → Authentication → Users to verify your role

**"Function not deployed" error:**
- Make sure you have a `functions` directory with proper structure
- Run `firebase init functions` if needed
- Move `deleteDeviceAuthUser.js` to `functions/src/index.js` or configure exports properly

## Function Location

The Cloud Function file is located at:
- `biotech-lab-app/cloud-functions/deleteDeviceAuthUser.js`

You may need to:
1. Copy it to `functions/src/index.js` (if using TypeScript, convert to `.ts`)
2. Or configure Firebase to use the `cloud-functions` directory

## Testing

After deployment:
1. Delete a device from the app
2. Check console logs for:
   - `🔄 DeviceAuthService: Calling Cloud Function: deleteDeviceAuthUser`
   - `✅ DeviceAuthService: Cloud Function deleted user successfully`
3. Verify in Firebase Console → Authentication → Users that the device user is deleted

