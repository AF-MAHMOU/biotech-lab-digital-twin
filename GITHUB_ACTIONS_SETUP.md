# GitHub Actions Setup for Logical Alerts

## ✅ What's Been Created

1. **`.github/workflows/logical-alerts.yml`** - GitHub Actions workflow
2. **`github-actions/logical-alerts/index.js`** - Node.js script that runs the checks
3. **`github-actions/logical-alerts/package.json`** - Dependencies

## ✅ Secrets You've Already Configured

Based on your message, you've already set up:
- ✅ `LOGICAL_ALERTS_BOT` - Service account JSON
- ✅ `FIREBASE_DATABASE_URL` - Database URL

## 🚀 How It Works

1. **GitHub Actions runs every 5 minutes** (cron schedule)
2. **Checks out your repository**
3. **Installs Node.js dependencies** (`firebase-admin`)
4. **Runs the script** with secrets as environment variables
5. **Script checks all devices** and creates alerts if needed

## 📋 Next Steps

### 1. Commit and Push

```bash
git add .github/workflows/logical-alerts.yml
git add github-actions/
git commit -m "Add GitHub Actions for logical alerts"
git push
```

### 2. Verify Secrets

Go to your GitHub repo → Settings → Secrets and variables → Actions

Verify you have:
- ✅ `LOGICAL_ALERTS_BOT` (the full JSON)
- ✅ `FIREBASE_DATABASE_URL` (your database URL)

### 3. Test the Workflow

1. Go to **Actions** tab in your GitHub repo
2. You should see **"Logical Alerts Service"** workflow
3. Click **"Run workflow"** → **"Run workflow"** (manual trigger)
4. Watch the logs to see it run!

### 4. Monitor

The workflow will:
- ✅ Run automatically every 5 minutes
- ✅ Show logs in the Actions tab
- ✅ Create alerts in Firebase when conditions are met

## 📊 Expected Output

When the workflow runs successfully, you'll see:

```
✅ Firebase Admin initialized with service account: logical-alerts-bot
🔍 Logical alerts cron started
📊 Found X devices
✅ Created alert for device-123: door_open_too_long
✅ Logical alerts cron finished
✅ Script completed successfully
```

## 🔧 Troubleshooting

### If secrets are missing:
- Go to Settings → Secrets → Actions
- Add `LOGICAL_ALERTS_BOT` and `FIREBASE_DATABASE_URL`

### If workflow fails:
- Check the Actions tab for error logs
- Verify the service account has proper permissions
- Make sure the database URL is correct

### To test locally:
```bash
cd github-actions/logical-alerts
npm install
export FIREBASE_SERVICE_ACCOUNT='{"type":"service_account",...}'
export FIREBASE_DATABASE_URL='https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app'
node index.js
```

## 🎯 Benefits Over Firebase Functions

- ✅ **No Blaze plan required** - GitHub Actions free tier is generous
- ✅ **Easy to monitor** - All logs in GitHub Actions tab
- ✅ **Manual triggers** - Can test anytime
- ✅ **Free for public repos** - Unlimited minutes
- ✅ **Same code logic** - Reuses your existing alert checks

---

**Ready to go!** Just commit and push, then check the Actions tab! 🚀

