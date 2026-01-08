# Predictive Maintenance Implementation Summary

## ✅ What Was Implemented

### 1. GitHub Actions Workflow
- **File**: `.github/workflows/predictive-maintenance.yml`
- **Schedule**: Weekly (Monday 2 AM UTC)
- **Manual Trigger**: Supported via `workflow_dispatch`
- **Secrets**: Uses `PREDICTIVE_MAINTENANCE_BOT` and `FIREBASE_DATABASE_URL`

### 2. Node.js Script
- **File**: `github-actions/predictive-maintenance/index.js`
- **Features**:
  - ✅ Idempotent (overwrites probable, cleans old abnormal events)
  - ✅ Efficient (only queries last 7 days of data)
  - ✅ Device-type aware (reads type from profile)
  - ✅ Simple health index calculation (start simple, iterate later)
  - ✅ Extra predictive signals (recovery time, variance trends, sensor aging)

### 3. Shared Configuration
- **File**: `github-actions/predictive-maintenance/device-config.js`
- **Purpose**: Centralized device type thresholds
- **Usage**: Shared between logical-alerts and predictive-maintenance
- **Device Types**: freezer, incubator, centrifuge, microscope, other

### 4. Firebase Security Rules
- **Updated**: `Firebase Data/fixed_rules.json`
- **Changes**:
  - Added `predictive-maintenance-bot` read access to:
    - `/devices` and `/devices/{deviceId}`
    - `/timeseries/{deviceId}`
    - `/alerts`
    - `/analytics` and `/analytics/{deviceId}`
  - Added `predictive-maintenance-bot` write access to:
    - `/analytics/{deviceId}/abnormal`
    - `/analytics/{deviceId}/probable`

## 📊 Analysis Features

### Abnormal Behavior Detection
1. **Temperature Anomalies**
   - Out of range (device-type-specific)
   - Rapid temperature changes (>2°C in 5 min)
   - Temperature instability (high variance)

2. **Door Anomalies**
   - Door open too long
   - Excessive door events

3. **Sensor-Specific Anomalies**
   - Humidity (incubator)
   - CO2/O2 (incubator)
   - Vibration (centrifuge)
   - Voltage (microscope)

4. **Cross-Feature Anomalies**
   - Door + Temperature correlation
   - Temperature + Humidity correlation

5. **Extra Predictive Signals** ⭐
   - **Recovery Time**: Measures time to recover after door opening
   - **Variance Trends**: Detects increasing temperature instability
   - **Sensor Aging**: Identifies stuck or quantized sensors

### Probable Failures Analysis
- **Health Index**: 0.0 - 1.0 (simple calculation: -0.15 per critical alert, -0.05 per warning)
- **RUL**: Remaining Useful Life in days (based on health index)
- **Risk Level**: low, medium, high, critical
- **Predictions**: Maintenance recommendations
- **History**: Tracks health index over time

## 🔧 Next Steps

### 1. Deploy Firebase Rules
```bash
cd "C:\Users\Ahmed Fouad\Desktop\Biotech Lab\biotech-lab-app"
firebase deploy --only database
```

### 2. Verify Service Account Permissions
- Ensure `predictive-maintenance-bot@biotech-lab-digital-twin.iam.gserviceaccount.com` has:
  - **Firebase Realtime Database Admin** role** (for read/write access)
  - Service account key added to GitHub secret `PREDICTIVE_MAINTENANCE_BOT`

### 3. Test the Workflow
- Go to GitHub Actions → "Predictive Maintenance" → "Run workflow"
- Check logs for any errors
- Verify data appears in `/analytics/{deviceId}/`

### 4. Verify Flutter App Compatibility
- The Flutter app should automatically read from `/analytics/{deviceId}/abnormal` and `/analytics/{deviceId}/probable`
- No changes needed to `MaintenanceService` - it already reads from these paths
- UI screens (`AbnormalBehaviorScreen`, `ProbableFailuresScreen`) should work automatically

### 5. Clean Up Old Analytics (Optional)
- Delete `/analytics/model_registry` if it exists (old trained model data)
- Delete device-specific hardcoded analytics if any
- Let the new system populate fresh data

## 📝 Output Structure

### Abnormal Events
```
/analytics/{deviceId}/abnormal/{eventId}
```
- `eventId`: Deterministic ID based on date + type + message hash
- Prevents duplicates across runs
- Old events from analysis period are cleaned before writing new ones

### Probable Failures
```
/analytics/{deviceId}/probable
```
- Always overwritten (last run wins)
- Contains: healthIndex, rulDays, riskLevel, predictions, hiHistory, etc.

## 🎯 Key Improvements Implemented

1. ✅ **Idempotent**: Safe to run multiple times
2. ✅ **Efficient**: Only queries last 7 days
3. ✅ **Shared Config**: Thresholds in one place
4. ✅ **Simple Health Index**: Start simple, iterate later
5. ✅ **Extra Signals**: Recovery time, variance, sensor aging
6. ✅ **Device-Type Aware**: Works for all types automatically
7. ✅ **Scalable**: New devices automatically included

## 🔍 Monitoring

After first run, check:
- GitHub Actions logs for errors
- Firebase `/analytics` path for new data
- Flutter app screens for displayed analytics
- Health index values (should be 0.0 - 1.0)
- Risk levels (should match device health)

## 📚 Documentation

- **Plan**: `PREDICTIVE_MAINTENANCE_PLAN.md`
- **Script README**: `github-actions/predictive-maintenance/README.md`
- **This Summary**: `PREDICTIVE_MAINTENANCE_IMPLEMENTATION.md`

