# Service Account Setup for Cloud Functions

## Using Service Account in Same Project

Yes! You can use the service account (`biotech-lab-digital-twin-d9ea04e91554.json`) in the same repository.

### How It Works

**When Deployed to Firebase:**
- Firebase Functions automatically use the **default service account** for your project
- No need to include the JSON file in deployment
- Functions have full access via Admin SDK

**For Local Development/Testing:**
- You can include the service account file in `functions/` directory
- The code will automatically detect and use it if available
- Falls back to default credentials if not found

### Security Note

⚠️ **Important:** The service account file contains sensitive credentials.

**Already Protected:**
- ✅ Added to `.gitignore` (won't be committed to git)
- ✅ File is in `functions/` directory (not in root)

**Best Practices:**
1. **Never commit** the service account JSON to git
2. **Never share** the private key publicly
3. **Rotate** the key if it's ever exposed
4. **Use environment variables** in CI/CD if needed

### Current Setup

The Cloud Function code:
1. ✅ Checks if service account file exists locally
2. ✅ Uses it if available (for local testing)
3. ✅ Falls back to default credentials (for deployed Functions)
4. ✅ Works with your existing Firebase project: `biotech-lab-digital-twin`

### File Location

```
biotech-lab-app/
├── biotech-lab-digital-twin-d9ea04e91554.json  (root - for reference)
└── functions/
    └── biotech-lab-digital-twin-d9ea04e91554.json  (for local testing)
```

### Testing Locally

```bash
cd functions
npm run serve
# Function will use service account file if available
```

### Deploying

```bash
firebase deploy --only functions:checkLogicalAlerts
# Deployed function uses default service account automatically
# No need to include JSON file in deployment
```

---

## What the Service Account Does

The service account (`logical-alerts-bot@biotech-lab-digital-twin.iam.gserviceaccount.com`):
- ✅ Bypasses Firebase security rules (Admin SDK)
- ✅ Can read/write all data in your database
- ✅ Perfect for scheduled functions that need system-level access

This is exactly what you need for the logical alert service that runs independently!

