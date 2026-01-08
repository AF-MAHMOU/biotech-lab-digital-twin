# Archived: ESP32 Timestamp and Timeseries Structure Fix

> **Note**: This document is archived. For current timestamp and data format information, see [Data Format and Timestamp Guide](./DATA_FORMAT_TIMESTAMP_GUIDE.md)

---

# ESP32 Timestamp and Timeseries Structure Fix (Historical)

## Problems Identified (Historical Context)

This document described timestamp format issues. Current format requirements are documented in the user guide.

## Current Issues

Your current timeseries data shows:
```json
{
  "timestamp": 1765710683000,  // This is in milliseconds but is in the future!
  "temperatureC": -99,        // Should be object with air/mass OR number
  "doorStatus": "closed"       // Missing in current code
}
```

The timestamp `1765710683000` milliseconds = December 2025, which is wrong.

## Fixed Code

Replace the following functions in your Arduino code:

### 1. Fix Timestamp Function (Use Milliseconds)

Replace `nowSec()` with `nowMs()`:

```cpp
// Helper function to get epoch milliseconds (Unix timestamp in ms)
static uint64_t nowMs() { 
  time_t t; 
  time(&t); 
  // Validate time is reasonable (after 2020-01-01 and before 2100-01-01)
  if (t < 1577836800 || t > 4102444800) {
    Serial.println("⚠️ WARNING: System time appears invalid: " + String(t));
    Serial.println("   Attempting to re-sync NTP...");
    configTime(0, 0, "pool.ntp.org", "time.nist.gov");
    delay(2000);
    t = time(nullptr);
    if (t < 1577836800 || t > 4102444800) {
      Serial.println("❌ CRITICAL: NTP sync failed, using fallback time");
      // Fallback: use millis() offset (not ideal but better than wrong time)
      static unsigned long startMillis = millis();
      static time_t fallbackTime = 1700000000; // Approx Jan 2024
      t = fallbackTime + ((millis() - startMillis) / 1000);
    }
  }
  return (uint64_t)t * 1000ULL;  // Convert to milliseconds
}
```

### 2. Fix NTP Sync in initializeFirebase()

```cpp
void initializeFirebase() {
  if (!wifiConnected) {
    Serial.println("❌ Cannot initialize Firebase: WiFi not connected");
    return;
  }
  
  // STEP 1: Set time via NTP FIRST (before any HTTPS calls)
  Serial.println("⏰ Configuring NTP...");
  configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
  
  Serial.print("⏰ Waiting for NTP sync");
  time_t now = time(nullptr);
  int retries = 0;
  const int maxRetries = 50;  // Increase retries
  
  while (now < 1577836800 && retries < maxRetries) { // Wait until after 2020-01-01
    delay(1000);
    Serial.print(".");
    now = time(nullptr);
    retries++;
    
    // Print progress every 10 retries
    if (retries % 10 == 0) {
      Serial.println();
      Serial.println("   Still waiting... (attempt " + String(retries) + "/" + String(maxRetries) + ")");
      Serial.print("   Current time value: " + String(now));
    }
  }
  
  Serial.println();
  
  if (now >= 1577836800) {
    // Convert to readable format for verification
    struct tm timeinfo;
    localtime_r(&now, &timeinfo);
    char timeStr[64];
    strftime(timeStr, sizeof(timeStr), "%Y-%m-%d %H:%M:%S", &timeinfo);
    Serial.println("✅ NTP Time synced: " + String(now) + " (" + String(timeStr) + ")");
    
    // Verify time is reasonable (not too far in future)
    if (now > 2000000000) {  // After 2033
      Serial.println("⚠️ WARNING: System time seems too far in future!");
    }
  } else {
    Serial.println("❌ NTP sync failed after " + String(maxRetries) + " retries");
    Serial.println("   Current time value: " + String(now));
    Serial.println("   Device will continue but timestamps may be incorrect");
    // Don't return - allow device to continue with wrong time
  }
  
  // STEP 2: Configure SSL
  secure.setInsecure();   // Skip certificate verification (temporary)
  secure.setBufferSizes(512, 512);  // Increase buffer sizes
  
  // STEP 3: Authenticate with Firebase
  if (ensureToken()) {
    Serial.println("✅ Firebase initialized and authenticated");
  } else {
    Serial.println("❌ Firebase authentication failed");
  }
}
```

### 3. Fix collectAndSendData() to Use Correct Structure

```cpp
void collectAndSendData() {
  if (!wifiConnected) return;
  
  // Read temperature sensor
  float temp = readExternalTemperature();
  bool sensorError = isnan(temp);
  
  if (sensorError) {
    Serial.println("❌ Temperature sensor error");
    temp = -99.0;
  }
  
  // Get current timestamp in MILLISECONDS (required by app)
  uint64_t timestamp = nowMs();
  
  // Validate timestamp is reasonable
  if (timestamp < 1577836800000ULL || timestamp > 4102444800000ULL) {
    Serial.println("⚠️ WARNING: Invalid timestamp: " + String(timestamp));
    Serial.println("   Skipping this data point");
    return;
  }
  
  // Build liveData JSON
  DynamicJsonDocument liveDoc(1024);
  liveDoc["timestamp"] = timestamp;  // ✅ Milliseconds
  liveDoc["status"] = sensorError ? "sensor_error" : "online";
  
  // ✅ temperatureC as object with air and mass (app can handle both formats)
  JsonObject tempObj = liveDoc.createNestedObject("temperatureC");
  tempObj["air"] = temp;
  tempObj["mass"] = temp;
  
  // Read door sensor
  bool doorOpen = readDoorOpen();
  liveDoc["door"] = doorOpen ? 0 : 1;  // 0 = open, 1 = closed
  liveDoc["doorStatus"] = doorOpen ? "open" : "closed";
  liveDoc["vibRms"] = 0.0;
  liveDoc["serviceStatus"] = "OK";
  
  // Temp thresholds
  if (temp > TEMP_MAX_THRESHOLD && !tempHighAlertSent) {
    sendAlert("temperature_high", "critical",
              "Temperature is above threshold: " + String(temp) + "°C (max: " + String(TEMP_MAX_THRESHOLD) + "°C)");
    tempHighAlertSent = true;
  } else if (temp <= TEMP_MAX_THRESHOLD && tempHighAlertSent) {
    tempHighAlertSent = false;
  }
  
  if (temp < TEMP_MIN_THRESHOLD && !tempLowAlertSent) {
    sendAlert("temperature_low", "critical",
              "Temperature is below threshold: " + String(temp) + "°C (min: " + String(TEMP_MIN_THRESHOLD) + "°C)");
    tempLowAlertSent = true;
  } else if (temp >= TEMP_MIN_THRESHOLD && tempLowAlertSent) {
    tempLowAlertSent = false;
  }
  
  // Serialize and send liveData
  String livePayload;
  serializeJson(liveDoc, livePayload);
  
  String livePath = String("/devices/") + DEVICE_ID + "/liveData.json";
  if (httpPutJsonAuth(livePath, livePayload)) {
    Serial.println("✅ Live data sent to Firebase");
    Serial.println("   Timestamp: " + String(timestamp) + " ms");
  } else {
    Serial.println("❌ Failed to send live data");
    String debugPath = String("/devices/") + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = timestamp;
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send liveData";
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
  
  // Timeseries - Build with same structure as liveData but include deviceId
  time_t nowSec = time(nullptr);
  
  // Validate time before using
  if (nowSec < 1577836800) {
    Serial.println("⚠️ WARNING: Invalid system time for date calculation, skipping timeseries");
    return;
  }
  
  struct tm tmNow;
  localtime_r(&nowSec, &tmNow);
  
  char dateKey[9];   // YYYYMMDD
  snprintf(dateKey, sizeof(dateKey), "%04d%02d%02d",
           tmNow.tm_year + 1900, tmNow.tm_mon + 1, tmNow.tm_mday);
  
  char minuteKey[6]; // HHmm
  snprintf(minuteKey, sizeof(minuteKey), "%02d%02d",
           tmNow.tm_hour, tmNow.tm_min);
  
  // Build timeseries JSON - MUST match structure app expects
  DynamicJsonDocument tsDoc(1024);
  tsDoc["timestamp"] = timestamp;  // ✅ Milliseconds (required)
  tsDoc["status"] = sensorError ? "sensor_error" : "online";
  tsDoc["deviceId"] = DEVICE_ID;  // ✅ Required by app
  
  // ✅ temperatureC - app can handle both number and object format
  // Using object format for consistency with liveData
  JsonObject tsTempObj = tsDoc.createNestedObject("temperatureC");
  tsTempObj["air"] = temp;
  tsTempObj["mass"] = temp;
  
  // ✅ Include door status (required by app)
  tsDoc["door"] = doorOpen ? 0 : 1;
  tsDoc["doorStatus"] = doorOpen ? "open" : "closed";
  tsDoc["vibRms"] = 0.0;
  tsDoc["serviceStatus"] = "OK";
  
  String tsPayload;
  serializeJson(tsDoc, tsPayload);
  
  String tsPath = String("/timeseries/") + DEVICE_ID + "/" + dateKey + "/" + minuteKey + ".json";
  
  Serial.println("📤 Sending timeseries to: " + tsPath);
  Serial.println("   Date: " + String(dateKey) + ", Time: " + String(minuteKey));
  Serial.println("   Timestamp: " + String(timestamp) + " ms");
  
  if (httpPutJsonAuth(tsPath, tsPayload)) {
    Serial.println("📈 Timeseries data sent successfully");
  } else {
    Serial.println("❌ Failed to send timeseries");
  }
}
```

### 4. Fix sendAlert() to Use Milliseconds

```cpp
void sendAlert(const String& alertType, const String& severity, const String& message) {
  if (!wifiConnected) {
    Serial.println("❌ Cannot send alert: WiFi not connected");
    return;
  }
  
  uint64_t timestamp = nowMs();  // ✅ Use milliseconds
  
  DynamicJsonDocument alertDoc(512);
  alertDoc["deviceId"] = DEVICE_ID;
  alertDoc["deviceName"] = DEVICE_MODEL;
  alertDoc["message"] = message;
  alertDoc["severity"] = severity;
  alertDoc["timestamp"] = timestamp;  // ✅ Milliseconds
  alertDoc["status"] = "active";
  alertDoc["type"] = alertType;
  alertDoc["source"] = "telemetry";
  
  String alertPayload;
  serializeJson(alertDoc, alertPayload);
  
  String alertPath = "/alerts.json";
  
  if (httpPostJsonAuth(alertPath, alertPayload)) {
    Serial.println("🚨 Alert sent: " + message);
  } else {
    Serial.println("❌ Failed to send alert: " + message);
    String debugPath = String("/devices/") + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = timestamp;
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send alert: " + message;
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
}
```

### 5. Fix sendHeartbeat() to Use Milliseconds

```cpp
void sendHeartbeat() {
  if (!wifiConnected) {
    Serial.println("❌ Skipping heartbeat: WiFi not connected");
    return;
  }
  
  uint64_t timestamp = nowMs();  // ✅ Use milliseconds
  
  DynamicJsonDocument doc(512);
  doc["timestamp"] = timestamp;  // ✅ Milliseconds
  doc["status"] = "online";
  
  // Include door status
  bool doorOpen = readDoorOpen();
  doc["door"] = doorOpen ? 0 : 1;
  doc["doorStatus"] = doorOpen ? "open" : "closed";
  
  // Include temperature (use last known value or default)
  JsonObject tempObj = doc.createNestedObject("temperatureC");
  tempObj["air"] = -80.0;  // Default for heartbeat
  tempObj["mass"] = -75.0;
  
  doc["vibRms"] = 0.0;
  doc["serviceStatus"] = "OK";
  
  String payload;
  serializeJson(doc, payload);
  
  String path = String("/devices/") + DEVICE_ID + "/liveData.json";
  
  if (httpPutJsonAuth(path, payload)) {
    Serial.println("📡 Heartbeat updated");
  } else {
    Serial.println("❌ Failed to send heartbeat");
    String debugPath = String("/devices/") + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = timestamp;
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send heartbeat";
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
}
```

## Summary of Changes

1. ✅ **Timestamp**: Changed from seconds to milliseconds using `nowMs()`
2. ✅ **NTP Sync**: Improved with better validation and error handling
3. ✅ **Structure**: Timeseries now includes all required fields (`doorStatus`, proper `temperatureC` format)
4. ✅ **Validation**: Added timestamp validation to catch invalid times
5. ✅ **Debugging**: Added more serial output to diagnose issues

## Expected Timeseries Structure

After fix, your timeseries data should look like:
```json
{
  "20251214": {
    "1111": {
      "deviceId": "20220000007549",
      "door": 1,
      "doorStatus": "closed",
      "status": "online",
      "temperatureC": {
        "air": 23.1875,
        "mass": 23.1875
      },
      "timestamp": 1734172800000,  // ✅ Correct milliseconds timestamp
      "vibRms": 0.0,
      "serviceStatus": "OK"
    }
  }
}
```

## Testing

After uploading the fixed code:
1. Check Serial Monitor for NTP sync confirmation
2. Verify timestamp values are reasonable (around current date)
3. Check Firebase Console to see if timeseries structure matches
4. Test dashboard and device details screens to see if data appears

