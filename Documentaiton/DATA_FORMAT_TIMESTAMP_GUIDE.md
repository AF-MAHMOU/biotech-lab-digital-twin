# Data Format and Timestamp Guide

This guide explains the data formats, timestamp conventions, and data structure requirements in the Biotech Lab Digital Twin application.

## Overview

The application uses consistent data formats across all components. Understanding these formats is essential for:
- ESP32 device development
- Data import/export operations
- Debugging data issues
- Ensuring compatibility between components

## Timestamp Format

### Standard Format: Milliseconds (Unix Epoch)

**All timestamps in the system use milliseconds since Unix epoch (January 1, 1970 UTC).**

```javascript
// Correct: Milliseconds
timestamp: 1735689600000  // January 1, 2025, 00:00:00 UTC
```

### Common Mistakes

❌ **Incorrect: Seconds**
```javascript
timestamp: 1735689600  // Will be interpreted as year 1970!
```

❌ **Incorrect: Date Strings**
```javascript
timestamp: "2025-01-01T00:00:00Z"  // Not supported
```

### Implementation by Platform

#### JavaScript/Node.js
```javascript
// Use Date.now() - returns milliseconds
const timestamp = Date.now();  // 1735689600000
```

#### Dart/Flutter
```dart
// Use DateTime.now().millisecondsSinceEpoch
final timestamp = DateTime.now().millisecondsSinceEpoch;  // 1735689600000
```

#### C++/Arduino (ESP32)
```cpp
// Convert time_t to milliseconds
time_t t = time(nullptr);
uint64_t timestamp = (uint64_t)t * 1000ULL;  // Multiply by 1000
```

### Timestamp Validation

Timestamps should be validated to ensure they're reasonable:

```dart
bool isValidTimestamp(int timestamp) {
  // Check if timestamp is after 2020-01-01 and before 2100-01-01
  return timestamp >= 1577836800000 && timestamp < 4102444800000;
}
```

## Data Structures

### Live Data Structure

Current device sensor readings stored at `/devices/{deviceId}/liveData`:

```json
{
  "timestamp": 1735689600000,
  "status": "online",
  "temperature": {
    "air": -75.5,
    "mass": -75.2
  },
  "doorStatus": "closed",
  "sensors": {
    "sensor1": 25.5,
    "sensor2": 30.2
  }
}
```

**Required Fields**:
- `timestamp`: Milliseconds since epoch (required)
- `status`: Device status string (required)

**Optional Fields**:
- Device-specific sensor readings
- Door status
- Other sensor data

### Timeseries Data Structure

Historical data stored at `/devices/{deviceId}/timeseries/{YYYYMMDD}/{HHmm}`:

```json
{
  "timestamp": 1735689600000,
  "temperatureC": {
    "air": -75.5,
    "mass": -75.2
  },
  "doorStatus": "closed",
  "sensorReadings": {
    "sensor1": 25.5,
    "sensor2": 30.2
  }
}
```

**Path Format**: `{YYYYMMDD}/{HHmm}`
- Example: `20250101/1430` for January 1, 2025 at 14:30

**Required Fields**:
- `timestamp`: Milliseconds since epoch

**Data Organization**:
- Data is organized by date and minute for efficient querying
- Each minute key contains data for that specific minute
- Allows efficient time-range queries

### Alert Data Structure

See [Alert System Guide](./ALERT_SYSTEM_GUIDE.md) for detailed alert structure.

**Key Points**:
- `timestamp`: Milliseconds since epoch (required)
- `source`: `"telemetry"` or `"logical"` (recommended)
- `severity`: `"critical"` or `"warning"`
- `status`: `"active"`, `"acknowledged"`, or `"closed"`

### User Profile Structure

Stored at `/users/{userId}`:

```json
{
  "email": "user@example.com",
  "displayName": "User Name",
  "createdAt": 1735689600000,
  "lastLogin": 1735689600000
}
```

**Note**: In multi-organization setup, roles are stored per-organization, not in user profile.

### Organization Membership Structure

Stored at `/userOrgs/{userId}/{orgId}`:

```json
{
  "role": "owner",
  "joinedAt": 1735689600000
}
```

## NTP Time Synchronization (ESP32)

ESP32 devices must synchronize time via NTP before generating timestamps.

### Correct NTP Setup

```cpp
void initializeFirebase() {
  // STEP 1: Configure NTP
  configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
  
  // STEP 2: Wait for sync
  Serial.print("⏰ Waiting for NTP sync");
  time_t now = time(nullptr);
  int retries = 0;
  while (now < 1577836800 && retries < 50) {  // Wait until after 2020-01-01
    delay(1000);
    Serial.print(".");
    now = time(nullptr);
    retries++;
  }
  
  if (now >= 1577836800) {
    Serial.println("✅ NTP Time synced: " + String(now));
  } else {
    Serial.println("❌ NTP sync failed");
    return;
  }
  
  // STEP 3: Now you can use time for timestamps
}
```

### Timestamp Generation (ESP32)

```cpp
// Helper function to get epoch milliseconds
uint64_t nowMs() { 
  time_t t = time(nullptr); 
  
  // Validate time is reasonable
  if (t < 1577836800 || t > 4102444800) {
    Serial.println("⚠️ WARNING: System time appears invalid");
    // Handle error or use fallback
  }
  
  return (uint64_t)t * 1000ULL;  // Convert to milliseconds
}
```

## Common Timestamp Issues

### Issue: Timestamps Showing Future Dates

**Symptoms**: Timestamps appear to be in the future (e.g., December 2025).

**Causes**:
1. NTP sync failure on ESP32
2. System time not properly initialized
3. Timestamp calculation error (multiplying when should divide, or vice versa)

**Solutions**:
1. Verify NTP sync succeeds before using time
2. Add validation to check timestamp is reasonable
3. Use `nowMs()` helper function consistently
4. Check ESP32 Serial Monitor for NTP sync messages

### Issue: Timestamps Showing Very Old Dates

**Symptoms**: Timestamps show dates like "1970-01-01" or very old dates.

**Causes**:
1. Timestamp is in seconds instead of milliseconds
2. System time not set (defaults to Unix epoch)
3. Timestamp calculation error

**Solutions**:
1. Ensure timestamps are multiplied by 1000 (seconds → milliseconds)
2. Verify system time is synchronized
3. Check timestamp format matches expected milliseconds

### Issue: Inconsistent Timestamp Formats

**Symptoms**: Some timestamps work, others don't. Dates don't match.

**Causes**:
1. Mix of seconds and milliseconds in same system
2. Different code paths using different formats
3. Legacy code not updated

**Solutions**:
1. Standardize on milliseconds everywhere
2. Add conversion helpers where needed
3. Update legacy code to use milliseconds
4. Add validation to catch format mismatches

## Data Import/Export

### Importing Historical Data

When importing historical data:

1. **Ensure Timestamps are Milliseconds**:
   ```javascript
   // If your data has seconds, convert:
   const timestampMs = timestampSeconds * 1000;
   ```

2. **Validate Data Structure**: Match expected structure exactly

3. **Use Correct Path Format**: For timeseries, use `{YYYYMMDD}/{HHmm}` format

4. **Check Date Range**: Ensure dates are reasonable (not too old/future)

### Exporting Data

When exporting data:

1. **Preserve Timestamp Format**: Keep as milliseconds

2. **Include All Required Fields**: Don't omit required fields

3. **Maintain Data Relationships**: Preserve device IDs, organization IDs, etc.

## Best Practices

### For Developers

1. **Always Use Milliseconds**: Use platform-specific helpers (Date.now(), DateTime.now().millisecondsSinceEpoch, etc.)
2. **Validate Timestamps**: Add validation to ensure timestamps are reasonable
3. **Document Format**: Document timestamp format in code comments
4. **Use Helpers**: Create helper functions for timestamp operations
5. **Test Edge Cases**: Test with various dates (past, present, future)

### For ESP32 Development

1. **Sync NTP First**: Always sync NTP before generating timestamps
2. **Validate After Sync**: Verify time is reasonable after NTP sync
3. **Use Helper Functions**: Use `nowMs()` consistently
4. **Add Debug Logging**: Log timestamps for debugging
5. **Handle Sync Failures**: Have fallback behavior if NTP fails

### For Data Operations

1. **Verify Before Import**: Check timestamp format before importing
2. **Convert if Needed**: Convert seconds to milliseconds if necessary
3. **Preserve Original**: Keep original data for reference
4. **Test Import**: Test with small dataset first
5. **Validate After Import**: Verify imported data has correct timestamps

## Troubleshooting Checklist

When debugging timestamp issues:

- [ ] Verify timestamp is in milliseconds (should be 13 digits)
- [ ] Check NTP sync succeeded (ESP32)
- [ ] Validate timestamp is reasonable (after 2020, before 2100)
- [ ] Check for multiplication/division errors (should multiply seconds by 1000)
- [ ] Verify system time is correct
- [ ] Check for timezone issues (use UTC)
- [ ] Review code for mixed formats (seconds vs milliseconds)
- [ ] Test with known good timestamp for comparison

## Related Documentation

- [ESP32 Device Setup Guide](./ESP32_DEVICE_SETUP_GUIDE.md)
- [Alert System Guide](./ALERT_SYSTEM_GUIDE.md)
- [Import Timeseries Guide](./IMPORT_TIMESERIES_GUIDE.md)
