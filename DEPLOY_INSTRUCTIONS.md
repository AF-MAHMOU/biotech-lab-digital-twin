# Quick Deploy Instructions for Logical Alert Cloud Function

## Step 1: Login to Firebase

```powershell
firebase login
```

This will open a browser window for authentication.

## Step 2: Verify Firebase Project

```powershell
cd "C:\Users\Ahmed Fouad\Desktop\Biotech Lab\biotech-lab-app"
firebase use biotech-lab-digital-twin
```

## Step 3: Build the Function

```powershell
cd functions
npm run build
```

## Step 4: Deploy the Function

```powershell
cd ..
firebase deploy --only functions:checkLogicalAlerts
```

## Verify Deployment

1. Go to [Firebase Console](https://console.firebase.google.com/project/biotech-lab-digital-twin/functions)
2. Check Functions → Logs
3. Wait 5 minutes for the first scheduled run
4. Check if alerts are being created in Realtime Database → alerts

## Troubleshooting

**"Failed to authenticate"**
- Run `firebase login` first

**Build errors**
- Make sure you're in the `functions` directory
- Run `npm install` if dependencies are missing

**Deploy errors**
- Check Firebase Console → Functions → checkLogicalAlerts
- Verify billing is enabled (required for scheduled functions)
- Check function logs for errors

## Notes

- The function runs every 5 minutes automatically
- It uses Firebase Admin SDK (bypasses security rules)
- Check logs in Firebase Console if alerts aren't being created

