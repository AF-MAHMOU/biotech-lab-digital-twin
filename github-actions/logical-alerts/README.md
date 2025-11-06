# Logical Alerts GitHub Action

This GitHub Action runs every 5 minutes to check for logical alert conditions across all devices in your Firebase database.

## Setup

### 1. GitHub Secrets

Make sure you have these secrets configured in your GitHub repository:

- **`LOGICAL_ALERTS_BOT`**: The full JSON content of your service account key
- **`FIREBASE_DATABASE_URL`**: Your Firebase Realtime Database URL (e.g., `https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app`)

### 2. Installation

Dependencies are installed automatically by the GitHub Action. For local testing:

```bash
cd github-actions/logical-alerts
npm install
```

### 3. Local Testing

```bash
export FIREBASE_SERVICE_ACCOUNT='{"type":"service_account",...}'
export FIREBASE_DATABASE_URL='https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app'
node index.js
```

## What It Does

The action checks the following conditions for all devices:

1. **Door Conditions**
   - Door open for more than 30 minutes
   - Door closed for more than 4 days

2. **Temperature Conditions**
   - Temperature outside configured/device-specific range
   - Freezer temperature critically high (> -20°C)

3. **Missing Data**
   - No telemetry data received
   - Data missing for longer than expected interval

4. **Device-Specific Conditions**
   - **Incubator**: CO₂ levels, humidity
   - **Centrifuge**: Vibration levels

## Schedule

The action runs:
- **Automatically**: Every 5 minutes via cron (`*/5 * * * *`)
- **Manually**: Can be triggered from GitHub Actions UI

## Output

Check the Actions tab in your GitHub repository to see:
- ✅ Success logs
- ❌ Error logs
- 📊 Number of devices checked
- 🚨 Alerts created

