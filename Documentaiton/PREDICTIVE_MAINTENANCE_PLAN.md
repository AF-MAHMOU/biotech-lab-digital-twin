# Predictive Maintenance Migration Plan

## Overview
Migrate predictive maintenance from Flutter app (trained models) to GitHub Actions for scalable, device-type-agnostic analysis that runs weekly.

---

## Current System Analysis

### Current Structure
- **Location**: Flutter app (`PredictiveAnalyticsService`)
- **Data Source**: Trained model registry in `/analytics/model_registry`
- **Output**: 
  - `/analytics/{deviceId}/abnormal/{eventId}` - Abnormal behavior events
  - `/analytics/{deviceId}/probable/` - Probable failures (health index, RUL, predictions)
- **Issues**:
  - Hardcoded device IDs (`20220000007549` = freezer, `20220000001994` = incubator)
  - Requires trained models (not scalable)
  - Device-specific thresholds hardcoded
  - Only works for specific devices

### Device Types Supported
1. **Freezer** - Temperature + Door sensors
2. **Incubator** - Temperature + Humidity + CO2 + O2 + Door sensors
3. **Centrifuge** - Vibration + Temperature + Door sensors
4. **Microscope** - Voltage + Temperature sensors
5. **Other** - Custom sensor combinations

### Device Profile Structure
```json
{
  "/devices/{deviceId}/profile": {
    "type": "freezer" | "incubator" | "centrifuge" | "microscope" | "other",
    "model": "BINDER UF V 500",
    "name": "Device Name",
    "serialNo": "20220000007549"
  }
}
```

---

## New System Design

### Architecture
```
GitHub Actions (Weekly Cron)
  ↓
Node.js Script (predictive-maintenance/index.js)
  ↓
1. Fetch all devices from Firebase
2. For each device:
   a. Get device type from profile
   b. Collect timeseries data (last 7 days)
   c. Collect alerts (last 7 days)
   d. Run device-type-specific analysis
   e. Write results to /analytics/{deviceId}/
```

### Output Structure
```json
{
  "/analytics/{deviceId}/abnormal/{eventId}": {
    "type": "temperature_high" | "temperature_low" | "door_open_long" | "vibration_high" | ...,
    "severity": "critical" | "warning" | "info",
    "message": "Human-readable description",
    "timestamp": 1234567890000,
    "meta": {
      "value": 37.5,
      "threshold": 38.0,
      "deviceType": "incubator"
    }
  },
  "/analytics/{deviceId}/probable": {
    "healthIndex": 0.85,
    "rulDays": 150,
    "confidence": 0.75,
    "riskLevel": "low" | "medium" | "high" | "critical",
    "predictions": [
      "Temperature stability within normal range",
      "Door usage patterns normal"
    ],
    "lastUpdate": 1234567890000,
    "modelVer": {
      "anomaly": "v2.0",
      "rul": "v2.0"
    },
    "hiHistory": {
      "2025-01-15": 0.85,
      "2025-01-22": 0.87
    },
    "degradationRate": 0.02
  }
}
```

---

## Implementation Plan

### Phase 1: Create GitHub Actions Workflow
**File**: `.github/workflows/predictive-maintenance.yml`

```yaml
name: Predictive Maintenance

on:
  schedule:
    # Run once per week: Every Monday at 2 AM UTC
    - cron: '0 2 * * 1'
  workflow_dispatch: # Allow manual triggering

jobs:
  run-predictive-maintenance:
    runs-on: ubuntu-latest
    
    steps:
    - name: Checkout repository
      uses: actions/checkout@v3
    
    - name: Setup Node.js
      uses: actions/setup-node@v3
      with:
        node-version: '18'
    
    - name: Install dependencies
      working-directory: ./github-actions/predictive-maintenance
      run: npm install
    
    - name: Run predictive maintenance
      working-directory: ./github-actions/predictive-maintenance
      env:
        FIREBASE_SERVICE_ACCOUNT: ${{ secrets.LOGICAL_ALERTS_BOT }}
        FIREBASE_DATABASE_URL: ${{ secrets.FIREBASE_DATABASE_URL }}
      run: node index.js
```

### Phase 2: Create Node.js Script
**File**: `github-actions/predictive-maintenance/index.js`

**Key Functions**:
1. `main()` - Entry point, fetches all devices
2. `analyzeDevice(deviceId, deviceData)` - Main analysis orchestrator
3. `getDeviceType(deviceData)` - Extract device type from profile
4. `collectTimeseriesData(deviceId, days)` - Get last N days of timeseries
5. `collectAlerts(deviceId, days)` - Get last N days of alerts
6. `analyzeAbnormalBehavior(deviceId, deviceType, timeseries, alerts)` - Detect anomalies
7. `analyzeProbableFailures(deviceId, deviceType, timeseries, alerts)` - Calculate health/RUL
8. `writeAnalytics(deviceId, abnormalEvents, probableData)` - Write to Firebase

### Phase 3: Device-Type-Specific Analysis

#### Device Type Configuration
```javascript
const DEVICE_TYPE_CONFIG = {
  freezer: {
    sensors: ['temperature', 'door'],
    temperatureRange: { min: -90, max: -50 },
    normalTempRange: { min: -86, max: -60 },
    thresholds: {
      tempHigh: -70,
      tempWarning: -75,
      doorOpenMaxMinutes: 30
    }
  },
  incubator: {
    sensors: ['temperature', 'humidity', 'co2', 'o2', 'door'],
    temperatureRange: { min: 35, max: 42 },
    humidityRange: { min: 80, max: 95 },
    co2Range: { min: 0, max: 20 },
    thresholds: {
      tempHigh: 38.5,
      tempLow: 36.0,
      humidityLow: 80,
      co2High: 5.2
    }
  },
  centrifuge: {
    sensors: ['vibration', 'temperature', 'door'],
    temperatureRange: { min: 0, max: 40 },
    vibrationRange: { min: 0, max: 50 },
    thresholds: {
      vibrationHigh: 0.05,
      vibrationWarning: 0.03
    }
  },
  microscope: {
    sensors: ['voltage', 'temperature'],
    temperatureRange: { min: 15, max: 35 },
    voltageRange: { min: 100, max: 240 },
    thresholds: {
      voltageLow: 100,
      voltageHigh: 240
    }
  },
  other: {
    // Generic thresholds - will use device config if available
    sensors: [],
    thresholds: {}
  }
};
```

### Phase 4: Analysis Algorithms

#### Abnormal Behavior Detection
1. **Temperature Anomalies**
   - Out of normal range (device-type-specific)
   - Rapid temperature changes (>2°C in 5 minutes)
   - Temperature drift (gradual increase/decrease over time)
   - Temperature instability (high variance)

2. **Door Anomalies**
   - Door open too long (device-type-specific threshold)
   - Excessive door events (frequency analysis)
   - Door sensor stuck (no changes for extended period)

3. **Sensor-Specific Anomalies**
   - **Humidity** (incubator): Below normal range
   - **CO2** (incubator): Above/below normal range
   - **O2** (incubator): Out of normal range
   - **Vibration** (centrifuge): High vibration levels
   - **Voltage** (microscope): Voltage fluctuations

4. **Cross-Feature Anomalies**
   - Door open + temperature drift
   - Temperature + humidity correlation issues
   - Vibration + temperature correlation

#### Probable Failures Analysis
1. **Health Index Calculation** (0.0 - 1.0)
   - Start at 1.0 (perfect health)
   - Deduct points for:
     - Temperature anomalies: -0.1 per occurrence
     - Sensor failures: -0.2 per sensor
     - Alert frequency: -0.05 per critical alert
     - Door issues: -0.1 per excessive door event
   - Clamp to 0.0 - 1.0

2. **Remaining Useful Life (RUL)** Calculation
   - Base RUL: 180 days
   - Adjust based on:
     - Health index: `RUL = healthIndex * 180`
     - Degradation rate: `RUL = RUL - (degradationRate * daysSinceLastCheck)`
   - Minimum RUL: 30 days

3. **Risk Level**
   - `critical`: healthIndex < 0.4 OR critical anomalies
   - `high`: healthIndex < 0.6 OR high-frequency warnings
   - `medium`: healthIndex < 0.8
   - `low`: healthIndex >= 0.8

4. **Predictions Generation**
   - Based on detected anomalies
   - Pattern-based predictions (e.g., "Temperature drift suggests compressor degradation")
   - Time-based predictions (e.g., "Maintenance recommended within 30 days")

### Phase 5: Data Collection

#### Timeseries Data Collection
```javascript
async function collectTimeseriesData(db, deviceId, days = 7) {
  const timeseriesRef = db.ref(`timeseries/${deviceId}`);
  const snapshot = await timeseriesRef.once('value');
  
  // Flatten timeseries structure: /timeseries/{deviceId}/{date}/{hour}/{minute}
  const allSamples = [];
  const data = snapshot.val();
  
  if (!data) return [];
  
  // Iterate through date/hour/minute structure
  Object.keys(data).forEach(date => {
    Object.keys(data[date] || {}).forEach(hour => {
      Object.keys(data[date][hour] || {}).forEach(minute => {
        const sample = data[date][hour][minute];
        if (sample && sample.timestamp) {
          allSamples.push(sample);
        }
      });
    });
  });
  
  // Filter by date range (last N days)
  const cutoffTime = Date.now() - (days * 24 * 60 * 60 * 1000);
  return allSamples.filter(s => {
    const ts = s.timestamp < 1000000000000 ? s.timestamp * 1000 : s.timestamp;
    return ts >= cutoffTime;
  }).sort((a, b) => {
    const tsA = a.timestamp < 1000000000000 ? a.timestamp * 1000 : a.timestamp;
    const tsB = b.timestamp < 1000000000000 ? b.timestamp * 1000 : b.timestamp;
    return tsA - tsB;
  });
}
```

#### Alerts Collection
```javascript
async function collectAlerts(db, deviceId, days = 7) {
  const alertsRef = db.ref('alerts');
  const snapshot = await alertsRef.once('value');
  const alerts = snapshot.val() || {};
  
  const cutoffTime = Date.now() - (days * 24 * 60 * 60 * 1000);
  
  return Object.entries(alerts)
    .filter(([alertId, alert]) => {
      if (alert.deviceId !== deviceId) return false;
      const ts = alert.timestamp < 1000000000000 ? alert.timestamp * 1000 : alert.timestamp;
      return ts >= cutoffTime;
    })
    .map(([alertId, alert]) => ({ id: alertId, ...alert }))
    .sort((a, b) => {
      const tsA = a.timestamp < 1000000000000 ? a.timestamp * 1000 : a.timestamp;
      const tsB = b.timestamp < 1000000000000 ? b.timestamp * 1000 : b.timestamp;
      return tsB - tsA; // Most recent first
    });
}
```

---

## Scalability Features

### 1. Automatic Device Discovery
- Script automatically finds all devices in `/devices`
- No hardcoded device IDs
- Works for any new device added to system

### 2. Device Type Detection
- Reads device type from `/devices/{deviceId}/profile/type`
- Falls back to sensor-based detection if type missing
- Handles "other" type with generic analysis

### 3. Sensor-Based Analysis
- Analysis adapts to available sensors
- Missing sensors don't break analysis
- Graceful degradation for incomplete data

### 4. Configurable Thresholds
- Device-type-specific thresholds
- Can be overridden by device config if available
- Defaults for unknown device types

---

## Migration Steps

1. **Create directory structure**
   ```
   github-actions/
     predictive-maintenance/
       index.js
       package.json
       README.md
   ```

2. **Create GitHub Actions workflow**
   - Weekly schedule (Monday 2 AM UTC)
   - Manual trigger support

3. **Implement Node.js script**
   - Firebase Admin SDK initialization
   - Device discovery
   - Data collection
   - Analysis algorithms
   - Results writing

4. **Test with existing devices**
   - Verify output structure matches Flutter app expectations
   - Test with all device types
   - Validate analytics data format

5. **Update Flutter app (optional)**
   - Remove dependency on trained models
   - Keep `MaintenanceService` reading from `/analytics`
   - No changes needed to UI screens

6. **Clean up old analytics**
   - Delete `/analytics/model_registry` (if exists)
   - Delete device-specific hardcoded analytics
   - Let new system populate fresh data

---

## Benefits

1. **Scalable**: Works for any device type automatically
2. **Maintainable**: Single source of truth (GitHub Actions)
3. **No Training Required**: Rule-based analysis (no ML models)
4. **Device-Type Agnostic**: Adapts to device configuration
5. **Consistent**: Weekly analysis schedule
6. **Independent**: Runs without user interaction
7. **Extensible**: Easy to add new device types or analysis rules

---

## Testing Checklist

- [ ] Script runs successfully for all device types
- [ ] Abnormal events are created correctly
- [ ] Probable failures data structure matches Flutter expectations
- [ ] Health index calculation is accurate
- [ ] RUL calculation is reasonable
- [ ] Device-type-specific thresholds work correctly
- [ ] Missing sensors don't break analysis
- [ ] New devices are automatically included
- [ ] Flutter app can read new analytics structure
- [ ] Weekly cron schedule works

---

## Next Steps

1. Review and approve this plan
2. Create GitHub Actions workflow file
3. Implement Node.js script with device-type-specific analysis
4. Test with existing devices
5. Deploy and monitor first run
6. Clean up old analytics data

