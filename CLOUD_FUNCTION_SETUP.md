# Making Logical Alert Service Independent

## Current Limitation
The logical alert service currently only runs when a user is logged into the Flutter app. This means:
- Alerts won't be created if no one is logged in
- Service stops when the app is closed
- Depends on user's device being active

## Solution Options

### Option 1: Firebase Cloud Functions (⭐ RECOMMENDED)
Run the service as a **scheduled Cloud Function** that executes every 5 minutes on Firebase servers.

**Advantages:**
- ✅ Runs 24/7 independently of user activity
- ✅ No dependency on user devices
- ✅ Scales automatically
- ✅ Uses Firebase Admin SDK (bypasses security rules)
- ✅ Free tier: 2 million invocations/month

**Implementation:**
1. Create a Cloud Function that runs on a schedule (every 5 minutes)
2. Use Firebase Admin SDK to read all devices
3. Perform logical checks
4. Create alerts directly in Firebase

### Option 2: Flutter WorkManager (Limited)
Use Flutter's WorkManager plugin to run background tasks.

**Disadvantages:**
- ❌ Requires app to be installed on at least one device
- ❌ Battery drain on device
- ❌ May not run reliably on all platforms
- ❌ User can disable background tasks

### Option 3: Separate Backend Service
Deploy a Node.js/Python service that runs continuously.

**Advantages:**
- ✅ Runs independently
- ✅ Full control

**Disadvantages:**
- ❌ Requires server infrastructure
- ❌ Additional costs
- ❌ More complex to maintain

---

## Recommended: Firebase Cloud Function

### Step 1: Setup Firebase Functions

```bash
cd biotech-lab-app
firebase init functions
# Select: TypeScript, ESLint, Install dependencies
```

### Step 2: Create the Logical Alert Function

Create `functions/src/index.ts`:

```typescript
import * as functions from 'firebase-functions';
import * as admin from 'firebase-admin';

admin.initializeApp();

// Scheduled function that runs every 5 minutes
export const checkLogicalAlerts = functions.pubsub
  .schedule('every 5 minutes')
  .onRun(async (context) => {
    console.log('🔍 Running logical alert checks...');
    
    const db = admin.database();
    const devicesRef = db.ref('devices');
    
    try {
      // Get all devices
      const devicesSnapshot = await devicesRef.once('value');
      const devices = devicesSnapshot.val();
      
      if (!devices) {
        console.log('ℹ️ No devices found');
        return null;
      }
      
      const deviceIds = Object.keys(devices);
      console.log(`📊 Checking ${deviceIds.length} devices`);
      
      // Check each device
      for (const deviceId of deviceIds) {
        await checkDeviceConditions(db, deviceId, devices[deviceId]);
      }
      
      console.log('✅ Logical alert checks completed');
      return null;
    } catch (error) {
      console.error('❌ Error in logical alert checks:', error);
      return null;
    }
  });

async function checkDeviceConditions(
  db: admin.database.Database,
  deviceId: string,
  deviceData: any
) {
  try {
    const liveData = deviceData?.liveData;
    if (!liveData) return;
    
    // Check door conditions
    await checkDoorConditions(db, deviceId, deviceData, liveData);
    
    // Check temperature conditions
    await checkTemperatureConditions(db, deviceId, deviceData, liveData);
    
    // Add other checks...
    
  } catch (error) {
    console.error(`❌ Error checking device ${deviceId}:`, error);
  }
}

async function checkDoorConditions(
  db: admin.database.Database,
  deviceId: string,
  deviceData: any,
  liveData: any
) {
  const doorStatus = liveData.doorStatus;
  const timestamp = liveData.timestamp;
  
  if (!doorStatus || !timestamp) return;
  
  const now = Date.now() / 1000; // Convert to seconds
  const timeSinceUpdate = now - timestamp;
  
  // Check if door open too long (>30 minutes = 1800 seconds)
  if (doorStatus.toLowerCase() === 'open' && timeSinceUpdate >= 1800) {
    await createAlert(db, deviceId, deviceData, {
      type: 'door_open_too_long',
      severity: 'warning',
      message: `Door has been open for ${Math.floor(timeSinceUpdate / 60)} minutes. This may affect device performance.`,
    });
  }
  
  // Check if door closed too long (>4 days = 345600 seconds)
  if (doorStatus.toLowerCase() === 'closed' && timeSinceUpdate >= 345600) {
    await createAlert(db, deviceId, deviceData, {
      type: 'door_closed_too_long',
      severity: 'warning',
      message: `Door has been closed for ${Math.floor(timeSinceUpdate / 86400)} days. Device may not be in use or sensor may be faulty.`,
    });
  }
}

async function checkTemperatureConditions(
  db: admin.database.Database,
  deviceId: string,
  deviceData: any,
  liveData: any
) {
  const temperature = liveData.temperatureC;
  if (!temperature) return;
  
  const config = deviceData?.config;
  
  // Get temperature range from config or defaults
  let minTemp = -86.0;
  let maxTemp = -60.0;
  
  if (config?.tMin && config?.tMax) {
    minTemp = config.tMin;
    maxTemp = config.tMax;
  } else {
    // Use device type defaults
    const deviceType = deviceData?.type?.toLowerCase();
    if (deviceType === 'incubator') {
      minTemp = 35.0;
      maxTemp = 42.0;
    } else if (deviceType === 'centrifuge') {
      minTemp = 0.0;
      maxTemp = 40.0;
    }
  }
  
  // Check if out of range
  if (temperature < minTemp || temperature > maxTemp) {
    await createAlert(db, deviceId, deviceData, {
      type: 'temperature_out_of_range',
      severity: 'critical',
      message: `Temperature (${temperature.toFixed(1)}°C) is outside range (${minTemp}°C - ${maxTemp}°C).`,
    });
  }
}

async function createAlert(
  db: admin.database.Database,
  deviceId: string,
  deviceData: any,
  alertData: {
    type: string;
    severity: string;
    message: string;
  }
) {
  try {
    // Check if alert already exists
    const alertsRef = db.ref('alerts');
    const existingAlerts = await alertsRef
      .orderByChild('deviceId')
      .equalTo(deviceId)
      .once('value');
    
    const alerts = existingAlerts.val() || {};
    const existingAlert = Object.values(alerts).find((alert: any) => 
      alert.status === 'active' && 
      alert.message.toLowerCase().includes(alertData.type.replaceAll('_', ' '))
    );
    
    if (existingAlert) {
      return; // Alert already exists
    }
    
    // Create new alert
    const newAlertRef = alertsRef.push();
    await newAlertRef.set({
      deviceId: deviceId,
      deviceName: deviceData?.name || deviceId,
      message: alertData.message,
      severity: alertData.severity,
      timestamp: Math.floor(Date.now() / 1000), // Seconds
      status: 'active',
      type: alertData.type,
    });
    
    console.log(`✅ Created alert for ${deviceId}: ${alertData.type}`);
  } catch (error) {
    console.error(`❌ Error creating alert:`, error);
  }
}
```

### Step 3: Deploy the Function

```bash
cd functions
npm install
cd ..
firebase deploy --only functions:checkLogicalAlerts
```

### Step 4: Update Flutter App (Optional)

You can keep the Flutter service as a **backup** or **immediate check** when users are active, but the Cloud Function will handle the continuous monitoring.

In `device_provider.dart`, you can make the service optional:

```dart
void restartServices() {
  print('🔄 DeviceProvider: Restarting services for authenticated user');
  _listenToDevices();
  _listenToAlerts();
  _listenToSetupRequests();
  _startNotificationTimer();
  
  // Optional: Start logical alert service as backup
  // The Cloud Function will handle continuous monitoring
  // LogicalAlertService().start();
}
```

---

## Cost Considerations

**Firebase Cloud Functions:**
- Free tier: 2 million invocations/month
- After free tier: $0.40 per million invocations
- For 5-minute schedule: ~8,640 invocations/month (well within free tier)

**Data Reads:**
- Each check reads all devices: ~1-10 devices = ~10 reads
- Cloud Functions use Admin SDK (doesn't count against user quota)

---

## Testing

1. Deploy the function
2. Check Firebase Console → Functions → Logs
3. Wait 5 minutes and check if alerts are created
4. Verify alerts appear in the Flutter app

---

## Quick Setup Guide

### Prerequisites
- Firebase CLI installed: `npm install -g firebase-tools`
- Firebase project initialized: `firebase login` and `firebase use <your-project-id>`

### Step-by-Step Setup

1. **Initialize Functions (if not done)**
   ```bash
   cd biotech-lab-app
   firebase init functions
   # Select: TypeScript, ESLint, Install dependencies
   ```

2. **Install Dependencies**
   ```bash
   cd functions
   npm install
   ```

3. **Build the Function**
   ```bash
   npm run build
   ```

4. **Deploy the Function**
   ```bash
   # From biotech-lab-app directory
   firebase deploy --only functions:checkLogicalAlerts
   ```

5. **Verify Deployment**
   - Go to Firebase Console → Functions
   - You should see `checkLogicalAlerts` function
   - Check logs after 5 minutes to see if it's running

6. **Test Locally (Optional)**
   ```bash
   cd functions
   npm run serve
   # Function will be available at http://localhost:5001
   ```

### Monitoring

- **View Logs**: Firebase Console → Functions → checkLogicalAlerts → Logs
- **Check Alerts**: Firebase Console → Realtime Database → alerts
- **Function Status**: Firebase Console → Functions → checkLogicalAlerts

### Troubleshooting

**Function not running?**
- Check Firebase Console → Functions → Logs for errors
- Verify billing is enabled (required for scheduled functions)
- Check function permissions in Firebase Console

**No alerts created?**
- Verify devices exist in `/devices` path
- Check device `liveData` exists
- Review function logs for specific errors

---

## Next Steps

1. ✅ Fix compilation errors (done)
2. ✅ Create Cloud Function code (done)
3. ⏳ Set up Firebase Functions project (`firebase init functions`)
4. ⏳ Deploy the Cloud Function (`firebase deploy --only functions`)
5. ⏳ Test the function (wait 5 minutes and check logs/alerts)
6. ⏳ Optionally disable Flutter service or keep as backup for immediate checks

---

## Hybrid Approach (Recommended)

You can run **both** services:

- **Cloud Function**: Runs 24/7, handles continuous monitoring
- **Flutter Service**: Runs when users are active, provides immediate checks

This gives you:
- ✅ Continuous monitoring (Cloud Function)
- ✅ Immediate feedback when users are active (Flutter)
- ✅ Redundancy (if one fails, the other continues)

To keep both active, don't comment out `LogicalAlertService().start()` in `device_provider.dart`.

