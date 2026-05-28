# Predictive Maintenance Service

Weekly predictive maintenance analysis for all devices in the system.

## Overview

This service runs once per week (Monday 2 AM UTC) and performs:
- **Abnormal Behavior Detection**: Identifies anomalies in device operation
- **Probable Failures Analysis**: Calculates health index, RUL, and risk levels

## Features

- ✅ **Scalable**: Automatically works for all device types
- ✅ **Idempotent**: Safe to run multiple times
- ✅ **Efficient**: Only queries data from analysis period
- ✅ **Device-Type Aware**: Uses device-specific thresholds
- ✅ **Predictive Signals**: Recovery time, variance trends, sensor aging

## Output Structure

### Abnormal Events
```
/analytics/{deviceId}/abnormal/{eventId}
```

Each event contains:
- `type`: Event type (temperature_high, door_open_long, etc.)
- `severity`: critical, warning, or info
- `message`: Human-readable description
- `timestamp`: Event timestamp (milliseconds)
- `meta`: Additional context (values, thresholds, etc.)

### Probable Failures
```
/analytics/{deviceId}/probable
```

Contains:
- `healthIndex`: 0.0 - 1.0 (device health score)
- `rulDays`: Remaining Useful Life in days
- `riskLevel`: low, medium, high, or critical
- `predictions`: Array of maintenance recommendations
- `confidence`: Analysis confidence (0.0 - 1.0)
- `lastUpdate`: Last analysis timestamp
- `hiHistory`: Health index history by date
- `degradationRate`: Rate of health degradation

## Device Types Supported

1. **Freezer**: Temperature + Door sensors
2. **Incubator**: Temperature + Humidity + CO2 + O2 + Door sensors
3. **Centrifuge**: Vibration + Temperature + Door sensors
4. **Microscope**: Voltage + Temperature sensors
5. **Other**: Custom sensor combinations

## Configuration

Device-specific thresholds are defined in `device-config.js` and shared with the logical-alerts service.

To update thresholds, modify `device-config.js` and both services will use the new values.

## Setup

1. Configure GitHub secrets:
   - `PREDICTIVE_MAINTENANCE_BOT`: Service account JSON
   - `FIREBASE_DATABASE_URL`: Firebase Realtime Database URL

2. Install dependencies:
   ```bash
   npm install
   ```

3. Test locally (optional):
   ```bash
   FIREBASE_SERVICE_ACCOUNT=<SERVICE_ACCOUNT_JSON> FIREBASE_DATABASE_URL=<RTDB_URL> node index.js
   ```

## Analysis Period

By default, analyzes the last **7 days** of data.

## Idempotency

- **Probable failures**: Always overwritten (last run wins)
- **Abnormal events**: Old events from analysis period are cleaned before writing new ones
- Uses deterministic event IDs to avoid duplicates

## Predictive Signals

1. **Recovery Time**: Measures time to recover after door opening
2. **Variance Trends**: Detects increasing temperature instability
3. **Sensor Aging**: Identifies stuck or quantized sensors
4. **Cross-Feature Correlation**: Detects hardware degradation patterns

