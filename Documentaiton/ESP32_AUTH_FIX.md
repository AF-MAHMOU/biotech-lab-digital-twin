# Archived: ESP32 HTTP -1 Authentication Fix

> **Note**: This document is archived. For current ESP32 authentication troubleshooting, see [ESP32 Device Setup Guide](./ESP32_DEVICE_SETUP_GUIDE.md) and [Firebase Authentication Troubleshooting](./FIREBASE_AUTH_TROUBLESHOOTING.md)

---

# ESP32 HTTP -1 Authentication Fix (Historical)

## Problem (Historical Context)
ESP32 returned HTTP code -1 when attempting Firebase authentication. Solutions are now documented in the user guides.

## Root Causes
1. **WiFiClientSecure reuse issues** - The secure client may not be properly reset between requests
2. **WiFi connection instability** - Connection drops during HTTPS handshake
3. **DNS resolution failure** - Can't resolve `identitytoolkit.googleapis.com`
4. **Memory fragmentation** - ESP32 running out of heap memory
5. **SSL buffer size** - Default buffer may be too small for Firebase responses

## Solutions

### Fix 1: Reinitialize WiFiClientSecure for each request
The secure client should be reinitialized or properly reset before each HTTPS request.

### Fix 2: Add connection stability checks
Verify WiFi is stable before attempting authentication.

### Fix 3: Increase SSL buffer size
Set larger buffer for SSL operations.

### Fix 4: Add retry logic with delays
Retry failed connections with exponential backoff.

### Fix 5: Better error diagnostics
Add detailed logging to identify the exact failure point.

## Fixed Code

Replace your `firebaseSignIn()` function with this improved version:

```cpp
bool firebaseSignIn() {
  // Verify WiFi is connected and stable
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("❌ WiFi not connected - cannot authenticate");
    return false;
  }
  
  // Print WiFi status for debugging
  Serial.println("📶 WiFi Status: " + String(WiFi.status()));
  Serial.println("📶 WiFi RSSI: " + String(WiFi.RSSI()) + " dBm");
  Serial.println("📶 WiFi IP: " + WiFi.localIP().toString());
  
  // Test DNS resolution first
  IPAddress ip;
  if (!WiFi.hostByName("identitytoolkit.googleapis.com", ip)) {
    Serial.println("❌ DNS resolution failed for identitytoolkit.googleapis.com");
    return false;
  }
  Serial.println("✅ DNS resolved: identitytoolkit.googleapis.com -> " + ip.toString());
  
  String url = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=" + String(FIREBASE_API_KEY);
  DynamicJsonDocument req(512);
  req["email"] = DEVICE_EMAIL;
  req["password"] = DEVICE_PASSWORD;
  req["returnSecureToken"] = true;
  String payload; 
  serializeJson(req, payload);

  Serial.println("🔐 Attempting Firebase authentication...");
  Serial.println("📧 Email: " + String(DEVICE_EMAIL));
  Serial.println("🌐 URL: " + url);
  
  // CRITICAL: Reinitialize secure client for each request
  secure.stop();  // Stop any existing connection
  delay(100);      // Give it time to close
  
  // Configure SSL with larger buffer
  secure.setInsecure();  // Skip certificate verification (temporary)
  secure.setBufferSizes(512, 512);  // Increase buffer sizes
  
  // Create new HTTP client instance
  HTTPClient http;
  http.setReuse(false);  // Don't reuse connections
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for auth");
    Serial.println("   URL: " + url);
    http.end();
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(30000);  // Increase timeout to 30 seconds
  
  // Add connection keep-alive header
  http.addHeader("Connection", "close");
  
  Serial.println("📤 Sending POST request...");
  int code = http.POST(payload);
  String response = http.getString();
  http.end();
  secure.stop();  // Ensure connection is closed

  Serial.println("📡 Auth response code: " + String(code));
  if (response.length() > 0) {
    Serial.println("📡 Auth response (first 300 chars): " + response.substring(0, min(300, (int)response.length())));
  } else {
    Serial.println("⚠️ Empty response received");
  }

  if (code != 200) {
    Serial.println("❌ Firebase auth failed: " + String(code));
    if (code == -1) {
      Serial.println("   Error: Connection failed (HTTP -1)");
      Serial.println("   Possible causes:");
      Serial.println("   - WiFi connection unstable");
      Serial.println("   - DNS resolution failure");
      Serial.println("   - SSL handshake failure");
      Serial.println("   - Firewall blocking HTTPS");
      Serial.println("   - Insufficient memory");
    }
    Serial.println("   Response: " + response);
    return false;
  }

  // Parse response to get tokens
  DynamicJsonDocument resp(2048);  // Increase buffer size
  DeserializationError error = deserializeJson(resp, response);
  
  if (error) {
    Serial.println("❌ JSON parse error: " + String(error.c_str()));
    return false;
  }
  
  if (resp.containsKey("idToken")) {
    idToken = resp["idToken"].as<String>();
    tokenExpMs = (time(nullptr) * 1000ULL) + (resp["expiresIn"].as<unsigned long>() * 1000);
    if (resp.containsKey("refreshToken")) {
      refreshToken = resp["refreshToken"].as<String>();
    }
    Serial.println("✅ Device authentication successful!");
    Serial.println("   Token expires in: " + String(resp["expiresIn"].as<unsigned long>()) + " seconds");
    return true;
  }
  
  Serial.println("❌ No idToken in auth response");
  if (resp.containsKey("error")) {
    Serial.println("   Error message: " + resp["error"]["message"].as<String>());
  }
  return false;
}
```

## Additional Fixes

### 1. Update initializeFirebase() to set SSL buffer size:

```cpp
void initializeFirebase() {
  if (!wifiConnected) {
    Serial.println("❌ Cannot initialize Firebase: WiFi not connected");
    return;
  }
  
  // STEP 1: Set time via NTP FIRST (before any HTTPS calls)
  configTime(0, 0, "pool.ntp.org", "time.nist.gov");
  Serial.print("⏰ Waiting for NTP sync");
  
  time_t now = time(nullptr);
  int retries = 0;
  while (now < 1000000000 && retries < 30) {
    delay(500);
    Serial.print(".");
    now = time(nullptr);
    retries++;
  }
  
  Serial.println("");
  if (now >= 1000000000) {
    Serial.println("✅ NTP Time synced: " + String(now));
  } else {
    Serial.println("❌ NTP sync failed after 30 retries");
    return;
  }
  
  // STEP 2: Configure SSL with larger buffers
  secure.setInsecure();  // Skip certificate verification (temporary)
  secure.setBufferSizes(512, 512);  // Increase SSL buffer sizes
  
  // STEP 3: Authenticate with Firebase
  if (ensureToken()) {
    Serial.println("✅ Firebase initialized and authenticated");
  } else {
    Serial.println("❌ Firebase authentication failed");
  }
}
```

### 2. Add memory check before authentication:

```cpp
bool firebaseSignIn() {
  // Check available memory
  Serial.println("💾 Free heap: " + String(ESP.getFreeHeap()) + " bytes");
  if (ESP.getFreeHeap() < 20000) {
    Serial.println("⚠️ Low memory warning - may cause connection issues");
  }
  
  // ... rest of the function
}
```

### 3. Verify device account exists in Firebase Console:
1. Go to Firebase Console → Authentication → Users
2. Verify `20220000007549@lab.local` exists
3. If not, create it with password `Racker!!33`
4. Verify the password matches exactly (case-sensitive)

## Testing Steps

1. Upload the fixed code
2. Open Serial Monitor (115200 baud)
3. Check for:
   - WiFi connection status
   - DNS resolution success
   - Memory availability
   - Detailed error messages
4. If still failing, check:
   - Router firewall settings
   - WiFi signal strength (RSSI should be > -70 dBm)
   - Internet connectivity from ESP32

## Common HTTP -1 Causes Summary

| Cause | Symptom | Fix |
|-------|---------|-----|
| WiFi unstable | Intermittent -1 errors | Check RSSI, move closer to router |
| DNS failure | -1 immediately | Check DNS resolution, use IP if needed |
| Memory low | -1 after some time | Increase heap, reduce buffer sizes |
| SSL buffer too small | -1 on large responses | Increase `setBufferSizes()` |
| Firewall blocking | -1 consistently | Check router/firewall rules |
| Time not synced | -1 on SSL handshake | Ensure NTP sync succeeds |

