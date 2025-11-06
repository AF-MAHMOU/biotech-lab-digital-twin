# Troubleshooting GitHub Actions Logical Alerts

## Common Issues

### Exit Code 1 (Failure)

The script exits with code 1 if there's an error. Common causes:

#### 1. Missing or Invalid Secrets

**Error:** `FIREBASE_SERVICE_ACCOUNT environment variable is not set`

**Solution:**
- Go to GitHub repo → Settings → Secrets and variables → Actions
- Check that `LOGICAL_ALERTS_BOT` secret exists
- Make sure it contains the full JSON (including all curly braces)

**Error:** `Failed to parse JSON`

**Solution:**
- The secret must be valid JSON
- Copy the entire JSON file content (including `{` and `}`)
- Make sure there are no extra quotes or escaping issues

#### 2. Database Connection Issues

**Error:** `Failed to get database reference` or `Permission denied`

**Solution:**
- Check that the service account has proper permissions
- Verify the database URL is correct in `FIREBASE_DATABASE_URL` secret
- Make sure the database rules allow the service account to read/write

#### 3. No Devices Found

**Behavior:** Script runs but exits quickly (this is OK!)
- If no devices are registered, the script will log "No devices found" and exit successfully
- This is expected behavior, not an error

## How to Debug

### Check GitHub Actions Logs

1. Go to your repo → **Actions** tab
2. Click on the failed workflow run
3. Expand the "Run logical alerts check" step
4. Look for error messages starting with `❌`

### Test Locally

```bash
cd github-actions/logical-alerts
npm install

# Set environment variables
export FIREBASE_SERVICE_ACCOUNT='{"type":"service_account",...}'
export FIREBASE_DATABASE_URL='https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app'

# Run the script
node index.js
```

### Verify Secrets Format

The `LOGICAL_ALERTS_BOT` secret should be the **entire JSON content**:

```json
{
  "type": "removed_service_account",
  "project_id": "biotech-lab-digital-twin",
  "private_key_id": "...",
  "private_key_removed": "REMOVED_PRIVATE_KEY_BEGIN\n...\nREMOVED_PRIVATE_KEY_END\n",
  "client_email_removed": "logical-alerts-bot@biotech-lab-digital-twin.iam.gserviceaccount.com",
  ...
}
```

**Important:** Don't wrap it in quotes or escape it - paste the raw JSON.

## Success Indicators

When the script runs successfully, you'll see:

```
✅ Firebase Admin initialized with service account: logical-alerts-bot
🔍 Logical alerts cron started
📊 Found X devices
✅ Logical alerts cron finished
✅ Script completed successfully
```

## Next Steps After Fix

1. Commit and push the improved error handling
2. Re-run the workflow manually from Actions tab
3. Check the logs to see the specific error message
4. Fix the issue based on the error message

