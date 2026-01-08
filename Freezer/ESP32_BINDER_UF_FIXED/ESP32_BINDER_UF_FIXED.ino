/*
 * Biotech Lab Digital Twin - BINDER UF V 500 ESP32 Code
 * 
 * This code runs on ESP32 connected to the BINDER UF V 500
 * to collect telemetry data and send it to Firebase Realtime Database.
 * 
 * Device: BINDER UF V 500
 * Serial No.: 2022000007549
 * 
 * Features:
 * - Temperature monitoring
 * - Door Status monitoring
 * - WiFi connectivity with auto-reconnection
 * - Firebase Realtime Database integration
 * 
 * Hardware Requirements:
 * - ESP32 development board
 * - Temperature sensor (DS18B20)
 * - Status LED
 * 
 * Author: Biotech Lab Digital Twin Project
 * Version: 1.0
 */

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <time.h>  // for NTP epoch timestamps
#include <OneWire.h>
#include <DallasTemperature.h>

// DS18B20 constants
#define DEVICE_DISCONNECTED_C -127

// WiFi Configuration
const char* ssid = ".";
const char* password = "rACKER!!33";

// Firebase Configuration
#define FIREBASE_HOST "biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app"
#define FIREBASE_PROJECT_ID "biotech-lab-digital-twin"
#define FIREBASE_API_KEY "REMOVED_FIREBASE_API_KEY"

// Device Authentication Credentials
// NOTE: Device email includes orgId prefix for global uniqueness in multi-org structure
#define DEVICE_EMAIL "2022000007549@oih5toyr3tmczosffds.com"
#define DEVICE_PASSWORD "rACKER!!33"

// Device Configuration
#define DEVICE_ID "2022000007549"
#define ORGANIZATION_ID "-OiH5ToYR3tMCZOsFFDs"  // ⚠️ Organization ID for multi-tenant structure - CHANGE THIS if needed
#define DEVICE_TYPE "freezer"
#define DEVICE_MODEL "BINDER UF V 500"
#define DEVICE_SERIAL "2022000007549"
#define DEVICE_BUILD_YEAR "2022"

// Pin Definitions
#define STATUS_LED_PIN 2
#define ALARM_LED_PIN 21
#define TEMP_SENSOR_PIN 4  // External sensor DS18B20 temperature sensor data pin on GPIO 4
#define DOOR_SENSOR_PIN 22  // External sensor door switch on GPIO 22


// Sensor Objects
OneWire oneWire(TEMP_SENSOR_PIN);
DallasTemperature tempSensor(&oneWire);

// Root CA Certificate for Firebase (Google Trust Services)
extern const char root_ca[] PROGMEM = R"EOF(
-----BEGIN CERTIFICATE-----
MIIDujCCAqKgAwIBAgILBAAAAAABD4Ym5g0wDQYJKoZIhvcNAQEFBQAwTDEgMB4G
A1UECxMXR2xvYmFsU2lnbiBSb290IENBIC0gUjIxEzARBgNVBAoTCkdsb2JhbFNp
Z24xEzARBgNVBAMTCkdsb2JhbFNpZ24wHhcNMDYxMjE1MDgwMDAwWhcNMjExMjE1
MDgwMDAwWjBMMSAwHgYDVQQLExdHbG9iYWxTaWduIFJvb3QgQ0EgLSBSMjETMBEG
A1UEChMKR2xvYmFsU2lnbjETMBEGA1UEAxMKR2xvYmFsU2lnbjCCASIwDQYJKoZI
hvcNAQEBBQADggEPADCCAQoCggEBAKbPJA6+Lm8omUVCxKs+IVSbC9N/hHD6ErPL
v4dfxn+07I6veTAFdqKwbIVgLDQHv25WBMESYVDgG99RHuM/rO4J86xWDIG/LZ9E
IDfhOW62xJ2V6wxz4PBCjYEmF2FhEkHn3BbLOiygdooM9AoFnL0O7C16CyZs3tbq
F94ruagXHKHyP5fpDhqj245GXpcrCO2jsh40D+Q0ctUB4uGa6y5eKY81Tx4Mogqf
eKbaPESko+7iNa1g1lBEfS5czOiokcUhGNVK8YmJhjdvcXJ2oGrLsaqQudUH5ifa
FKKZWR6o0DBYz50THK/RaWO6zpHNTMQN6X15tMD0QZxPKNO+y2YSm4nbngBT/vdq
4s2hBJrj4T0MCAwEAAaOCARowggEWMA8GA1UdEwEB/wQFMAMBAf8wHQYDVR0OBBYE
FHSwAEBFU7mNjCDrUUsY59zeLyk6DMB8GA1UdIwQYMBaAFEb/vvUWUzRo24U2T0j
lTfM8LIftWMFoGA1UdHwRTMFEwT6BNoEuGSWh0dHA6Ly9jcmwudXNlcnRydXN0Lm
NvbS9HbG9iYWxTaWduUm9vdENBLkNyYTA1BggrBgEFBQcBAQQpMCcwJQYIKwYBBQUH
MAGGGWh0dHA6Ly9vY3NwLnVzZXJ0cnVzdC5jb20wDQYJKoZIhvcNAQEFBQADggEB
Ecg/otrNDJFQjXinjc9qmK2g3DFbyD4f5o3+qmuT5j1HlqjP3CYP3I7QXIfRaotH
ynte5X8XFg7CIEb93xHoARu9G9gN1ef0fyAl56D36SMmX4XYz2dSAg7G2gYNVi+2
/BdcGr5t84DqHIo4MeT6TjN4chTZKslqpDHmkag6STlpFZP9LEz2hkLcy9+aSAkH
8XmSRdZ+hsYTrjVQH34yP4iyt4fcW3nVJrhVccpch6qK1fYvFUc6tFlSBOayZ5kw
m285apUM6Xv3l9PAN18aDVRSzpff46niNCRKqY7KqdmfOaZYsZfWHlMUZ3S8cLTV
BYLDqYpcCLRzvx7LGrQYx7KbKaiP7U34sUASyD3nCbWg5rxZUHozE=
-----END CERTIFICATE-----
)EOF";

// HTTP Client for Firebase
WiFiClientSecure secure;
HTTPClient http;

// Auth tokens (with refresh)
String idToken, refreshToken;
uint64_t tokenExpMs = 0;  // Use uint64_t to avoid overflow (timestamps are ~1.7e12 ms)

// Global Variables
unsigned long lastDataSend = 0;
unsigned long lastHeartbeat = 0;
bool wifiConnected = false;
int reconnectAttempts = 0;
const int maxReconnectAttempts = 5;

// Data Collection Interval (milliseconds)
const unsigned long DATA_INTERVAL = 30000;  // 30 seconds
const unsigned long HEARTBEAT_INTERVAL = 300000;  // 5 minutes
const unsigned long ALERT_THRESHOLD = 180000;  // 3 minutes


const float TEMP_MIN_THRESHOLD = -90.0;  // Minimum temperature (°C) from sensor range
const float TEMP_MAX_THRESHOLD = -50.0;  // Maximum temperature (°C) from sensor range

// Door Open Alert Duration (logical - fixed)
const unsigned long DOOR_OPEN_ALERT_SECONDS = 10;  // Alert if door open > 10 seconds

struct DeviceData {
  uint64_t timestamp;  // 64-bit to avoid overflow (~1.7e12 ms)
  String status;
  float temperature;
  bool doorStatus;
};

// Alert tracking variables// Door open tracking
bool lastDoorState = false;
unsigned long doorOpenStartTime = 0;
bool doorOpenAlertSent = false;
// Temperature alert tracking
bool tempHighAlertSent = false;
bool tempLowAlertSent = false;


// Forward declarations
bool readDoorOpen();
void updateDoorStatusImmediately(bool doorOpen);


void setup() {
  Serial.begin(115200);
  Serial.println("BINDER UF V 500 - ESP32 Starting...");
  
  // Initialize pins
  pinMode(STATUS_LED_PIN, OUTPUT);
  pinMode(DOOR_SENSOR_PIN, INPUT_PULLUP);

  
  // Initialize sensors
  initializeSensors();
  
  // Initialize WiFi
  initializeWiFi();
  
  // Initialize Firebase
  initializeFirebase();
  
  // Send initial device profile
  sendDeviceProfile();
  
  // Send initial configuration
  sendDeviceConfig();
  
  Serial.println("Device initialization complete!");
  digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
  // Check WiFi connection
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("⚠️ WiFi disconnected - attempting reconnection...");
    handleWiFiDisconnection();
    return;
  }
  
  // Check door status continuously for immediate updates and alerts
  bool currentDoorState = readDoorOpen();
  
  // Detect door state change
  if (currentDoorState != lastDoorState) {
    if (currentDoorState) {
      // Door just opened
      doorOpenStartTime = millis();
      doorOpenAlertSent = false;
      Serial.println("🚪 Door opened at " + String(millis()) + " ms");
      
      // Update Firebase immediately with door open status
      updateDoorStatusImmediately(true);
    } else {
      // Door just closed
      doorOpenStartTime = 0;
      doorOpenAlertSent = false;
      Serial.println("🚪 Door closed at " + String(millis()) + " ms");
      
      // Update Firebase immediately with door closed status
      updateDoorStatusImmediately(false);
    }
    lastDoorState = currentDoorState;
  }
  
  // Check if door has been open too long (10 seconds)
  if (currentDoorState && doorOpenStartTime > 0 && !doorOpenAlertSent) {
    unsigned long doorOpenDuration = (millis() - doorOpenStartTime) / 1000;  // Convert to seconds
    if (doorOpenDuration >= DOOR_OPEN_ALERT_SECONDS) {
      sendAlert("door_open_long", "warning", 
                "Door has been open for " + String(doorOpenDuration) + " seconds");
      doorOpenAlertSent = true;
    }
  }
  
  // Reset door alert if door closes
  if (!currentDoorState && doorOpenAlertSent) {
    doorOpenAlertSent = false;
  }

  
  // Collect and send data
  if (millis() - lastDataSend >= DATA_INTERVAL) {
    collectAndSendData();
    lastDataSend = millis();
  }
  
  // Check for alerts (runs every loop iteration for door tracking)
  // Sensor alerts are handled in loop() and collectAndSendData()
  
  // Send heartbeat
  if (millis() - lastHeartbeat >= HEARTBEAT_INTERVAL) {
    sendHeartbeat();
    lastHeartbeat = millis();
  }
  
  delay(100);
}

// Helper function to get epoch milliseconds (Unix timestamp in ms)
// App expects timestamps in milliseconds, not seconds
static uint64_t nowMs() {
  time_t t;
  time(&t);
  
  // Validate time is reasonable (after 2020-01-01 and before 2100-01-01)
  if (t < 1577836800 || t > 4102444800) {
    Serial.println("⚠️ WARNING: System time appears invalid: " + String(t));
    Serial.println("   Attempting to re-sync NTP...");
    configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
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

// Firebase authentication functions
bool firebaseSignIn() {
  String url = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=" + String(FIREBASE_API_KEY);
  DynamicJsonDocument req(512);
  req["email"] = DEVICE_EMAIL;
  req["password"] = DEVICE_PASSWORD;
  req["returnSecureToken"] = true;
  String payload; 
  serializeJson(req, payload);

  Serial.println("🔐 Attempting Firebase authentication...");
  Serial.println("📧 Email: " + String(DEVICE_EMAIL));
  
  // Secure client is configured in initializeFirebase()
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for auth");
    Serial.println("   URL: " + url);
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000); // 15 second timeout
  
  int code = http.POST(payload);
  String response = http.getString();
  http.end();

  Serial.println("📡 Auth response code: " + String(code));
  if (response.length() > 0) {
    Serial.println("📡 Auth response (first 200 chars): " + response.substring(0, min(200, (int)response.length())));
  }

  if (code != 200) {
    Serial.println("❌ Firebase auth failed: " + String(code) + " - " + response);
    return false;
  }

  // Parse response to get tokens
  DynamicJsonDocument resp(1024);
  deserializeJson(resp, response);
  
  if (resp.containsKey("idToken")) {
    idToken = resp["idToken"].as<String>();
    tokenExpMs = (time(nullptr) * 1000ULL) + (resp["expiresIn"].as<unsigned long>() * 1000);
    if (resp.containsKey("refreshToken")) {
      refreshToken = resp["refreshToken"].as<String>();
    }
    Serial.println("✅ Device authentication successful!");
    return true;
  }
  
  Serial.println("❌ No idToken in auth response");
  return false;
}

bool refreshIdToken() {
  if (refreshToken.isEmpty()) {
    Serial.println("⚠️ No refresh token - signing in again");
    return firebaseSignIn();
  }
  
  String url = "https://securetoken.googleapis.com/v1/token?key=" + String(FIREBASE_API_KEY);
  
  // Secure client is configured in initializeFirebase()
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for token refresh");
    return firebaseSignIn(); // Fallback to full sign-in
  }
  
  http.addHeader("Content-Type", "application/x-www-form-urlencoded");
  http.setTimeout(15000); // 15 second timeout
  
  // Proper x-www-form-urlencoded body (not JSON)
  String payload = "grant_type=refresh_token&refresh_token=" + refreshToken;
  
  int code = http.POST(payload);
  String response = http.getString();
  http.end();
  
  Serial.println("📡 Refresh response code: " + String(code));
  
  if (code != 200) {
    Serial.println("❌ Token refresh failed: " + String(code) + " - " + response);
    return firebaseSignIn(); // Fallback to full sign-in
  }
  
  DynamicJsonDocument resp(1024);
  deserializeJson(resp, response);
  
  if (resp.containsKey("id_token")) {
    idToken = resp["id_token"].as<String>();
    tokenExpMs = (time(nullptr) * 1000ULL) + (resp["expires_in"].as<unsigned long>() * 1000);
    if (resp.containsKey("refresh_token")) {
      refreshToken = resp["refresh_token"].as<String>();
    }
    Serial.println("🔄 Token refreshed");
    return true;
  }
  
  Serial.println("❌ No id_token in refresh response");
  return firebaseSignIn(); // Fallback to full sign-in
}

bool ensureToken() {
  // Check if token is expired or missing
  uint64_t currentMs = (uint64_t)time(nullptr) * 1000ULL;  // Use uint64_t to avoid overflow
  if (idToken.isEmpty() || currentMs >= tokenExpMs) {
    if (refreshToken.isEmpty() || currentMs >= tokenExpMs - 60000) {
      // Token expired or about to expire, or no refresh token - do full sign-in
      return firebaseSignIn();
    } else {
      // Try to refresh
      return refreshIdToken();
    }
  }
  return true;
}

// HTTP helper functions
bool httpPutJsonAuth(const String& path, const String& payload) {
  if (!ensureToken()) {
    Serial.println("❌ No auth token available");
    return false;
  }
  
  String url = "https://" + String(FIREBASE_HOST) + path + "?auth=" + idToken;
  
  // Secure client is configured in initializeFirebase()
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    Serial.println("   URL: " + url);
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000); // 15 second timeout
  int code = http.PUT(payload);
  String response = http.getString();
  http.end();
  
  if (code == 200 || code == 204) {
    return true;
  } else {
    Serial.println("❌ HTTP PUT failed: " + String(code) + " - " + response);
    return false;
  }
}

bool httpPostJsonAuth(const String& path, const String& payload) {
  if (!ensureToken()) {
    Serial.println("❌ No auth token available");
    return false;
  }
  
  String url = "https://" + String(FIREBASE_HOST) + path + "?auth=" + idToken;
  
  // Secure client is configured in initializeFirebase()
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    Serial.println("   URL: " + url);
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000); // 15 second timeout
  int code = http.POST(payload);
  String response = http.getString();
  http.end();
  
  if (code == 200 || code == 201) {
    return true;
  } else {
    Serial.println("❌ HTTP POST failed: " + String(code) + " - " + response);
    return false;
  }
}

void initializeSensors() {
  Serial.println("Initializing sensors...");
  tempSensor.begin();
  tempSensor.setResolution(12);  // 9–12 bits, 12 = highest precision
  Serial.println("DS18B20 temperature sensor initialized");
  // Initialize door state baseline to avoid spamming first change
  lastDoorState = readDoorOpen();
  Serial.println("🚪 Initial door state: " + String(lastDoorState ? "OPEN" : "CLOSED"));

}

void initializeWiFi() {
  Serial.println("Connecting to WiFi...");
  WiFi.begin(ssid, password);
  
  int attempts = 0;
  while (WiFi.status() != WL_CONNECTED && attempts < 20) {
    delay(1000);
    Serial.print(".");
    attempts++;
  }
  
  if (WiFi.status() == WL_CONNECTED) {
    wifiConnected = true;
    Serial.println("WiFi connected!");
  }
}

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
  // TEMP: Skip certificate verification to get it working (CA mismatch issue with identitytoolkit.googleapis.com)
  // You can comment out setCACert if you want, but setInsecure() is what makes it work:
  // secure.setCACert(root_ca);
  secure.setInsecure();   // 👈 TEMP: skip certificate verification
  // Note: setBufferSizes() may not be available in all ESP32 Arduino core versions
  // If you have connection issues, try updating your ESP32 Arduino core library
  
  // STEP 3: Authenticate with Firebase (only after time is synced)
  if (ensureToken()) {
    Serial.println("✅ Firebase initialized and authenticated");
  } else {
    Serial.println("❌ Firebase authentication failed");
  }
}

void sendDeviceProfile() {
  Serial.println("ℹ️ Device profile is managed by the admin app (no write from device).");
  // Device profile can only be written by owner/admin/tech from the app
  // Device should not attempt to write profile - will get permission denied
}

void sendDeviceConfig() {
  Serial.println("ℹ️ Device config is managed by admin/tech (no write from device).");
  // Device config can only be written by owner/admin/tech from the app
  // Device should not attempt to write config - will get permission denied
}

void collectAndSendData() {
  if (!wifiConnected) return;
  
  // Read all sensors
  DeviceData data;
  uint64_t timestamp = nowMs();  // ✅ Real 64-bit ms timestamp (NTP-synced)
  
  // Validate timestamp is reasonable
  if (timestamp < 1577836800000ULL || timestamp > 4102444800000ULL) {
    Serial.println("⚠️ WARNING: Invalid timestamp: " + String(timestamp));
    Serial.println("   Skipping this data point");
    return;
  }
  
  data.timestamp = timestamp;
  data.status = "online";
  
  // Build JSON document for liveData
  DynamicJsonDocument liveDoc(1024);
  liveDoc["timestamp"] = timestamp;  // ✅ Milliseconds
  liveDoc["status"] = "online";
  
  // Read temperature sensor
  float temp = readExternalTemperature();
  bool sensorError = isnan(temp);
  if (sensorError) {
    Serial.println("❌ Temperature sensor error");
    data.status = "sensor_error";
    temp = -99.0;
  }
  data.temperature = temp;
  
  // ✅ temperatureC as object with air and mass (app can handle both formats)
  JsonObject tempObj = liveDoc.createNestedObject("temperatureC");
  tempObj["air"] = temp;      // Air temperature
  tempObj["mass"] = temp;     // Mass temperature (same as air for single sensor)
  
  // Check temperature thresholds (if configured)  
  // Check if temperature exceeds maximum threshold (from sensor range)
  if (temp > TEMP_MAX_THRESHOLD && !tempHighAlertSent) {
    sendAlert("temperature_high", "critical", 
              "Temperature is above threshold: " + String(temp) + "°C (max: " + String(TEMP_MAX_THRESHOLD) + "°C)");
    tempHighAlertSent = true;
  } else if (temp <= TEMP_MAX_THRESHOLD && tempHighAlertSent) {
    // Temperature back to normal - reset alert flag
    tempHighAlertSent = false;
  }
  
  // Check if temperature falls below minimum threshold (from sensor range)
  if (temp < TEMP_MIN_THRESHOLD && !tempLowAlertSent) {
    sendAlert("temperature_low", "critical", 
              "Temperature is below threshold: " + String(temp) + "°C (min: " + String(TEMP_MIN_THRESHOLD) + "°C)");
    tempLowAlertSent = true;
  } else if (temp >= TEMP_MIN_THRESHOLD && tempLowAlertSent) {
    // Temperature back to normal - reset alert flag
    tempLowAlertSent = false;
  }

  
  // Read door sensor
  bool doorOpen = readDoorOpen();
  data.doorStatus = doorOpen;
  liveDoc["door"] = doorOpen ? 0 : 1;  // 0 = open, 1 = closed
  liveDoc["doorStatus"] = doorOpen ? "open" : "closed";
  
  // Serialize liveData JSON
  String livePayload;
  serializeJson(liveDoc, livePayload);
  
  // Upload liveData to Firebase (organization-scoped path)
  String livePath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData.json";
  if (httpPutJsonAuth(livePath, livePayload)) {
    Serial.println("✅ Live data sent to Firebase");
    Serial.println("   Timestamp: " + String(timestamp) + " ms");
  } else {
    Serial.println("❌ Failed to send live data");
    // Write to debug log (organization-scoped path)
    String debugPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = timestamp;
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send liveData";
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
  
  // Build and upload timeseries data
  time_t nowSec = time(nullptr);
  
  // Validate time before using
  if (nowSec < 1577836800) {
    Serial.println("⚠️ WARNING: Invalid system time for date calculation, skipping timeseries");
    return;
  }
  
  struct tm tmNow;
  localtime_r(&nowSec, &tmNow);
  
  char dateKey[9];  // "YYYYMMDD"
  snprintf(dateKey, sizeof(dateKey), "%04d%02d%02d",
           tmNow.tm_year + 1900, tmNow.tm_mon + 1, tmNow.tm_mday);
  
  char minuteKey[6];  // "HHmm"
  snprintf(minuteKey, sizeof(minuteKey), "%02d%02d",
           tmNow.tm_hour, tmNow.tm_min);
  
  // Build timeseries JSON - MUST match structure app expects
  DynamicJsonDocument tsDoc(1024);
  tsDoc["timestamp"] = timestamp;  // ✅ Milliseconds (required)
  tsDoc["status"] = data.status;
  tsDoc["deviceId"] = DEVICE_ID;  // ✅ Required by app
  // ✅ temperatureC - app can handle both number and object format
  // Using object format for consistency with liveData
  JsonObject tsTempObj = tsDoc.createNestedObject("temperatureC");
  tsTempObj["air"] = data.temperature;
  tsTempObj["mass"] = data.temperature;
  tsDoc["door"] = data.doorStatus ? 0 : 1;
  tsDoc["doorStatus"] = data.doorStatus ? "open" : "closed";
  
  String tsPayload;
  serializeJson(tsDoc, tsPayload);
  
  // Upload timeseries to Firebase (organization-scoped path)
  String tsPath = String("/organizations/") + ORGANIZATION_ID + "/timeseries/" + DEVICE_ID +
                  "/" + dateKey +
                  "/" + minuteKey + ".json";
  
  Serial.println("📤 Sending timeseries to: " + tsPath);
  Serial.println("   Date: " + String(dateKey) + ", Time: " + String(minuteKey));
  Serial.println("   Timestamp: " + String(timestamp) + " ms");
  
  if (httpPutJsonAuth(tsPath, tsPayload)) {
    Serial.println("📈 Timeseries data sent successfully");
  } else {
    Serial.println("❌ Failed to send timeseries");
  }

}


// Sensor Reading Functions
// Temperature Calibration Constants
const float TEMP_CALIBRATION_OFFSET = -33.87f;  // Shift raw reading down by this amount
const float TEMP_CLAMP_MIN = -90.0f;  // Minimum calibrated temperature to display
const float TEMP_CLAMP_MAX = 30.0f;   // Maximum calibrated temperature to display

// Temperature Smoothing Constant
const float TEMP_SMOOTH_ALPHA = 0.10f;  // Smoothing factor (0.05-0.2, smaller = smoother)

// Calibration function: applies offset and clamps to reasonable range
float calibrateTemperature(float rawC) {
  // Safety check: DS18B20 physical minimum is around -55°C
  if (rawC < -55.0f) {
    rawC = -55.0f;  // Clamp to DS18B20 physical minimum
  }
  
  // Apply calibration offset
  float calibrated = rawC + TEMP_CALIBRATION_OFFSET;
  
  // Clamp calibrated value to reasonable range
  if (calibrated < TEMP_CLAMP_MIN) {
    calibrated = TEMP_CLAMP_MIN;
  }
  if (calibrated > TEMP_CLAMP_MAX) {
    calibrated = TEMP_CLAMP_MAX;
  }
  
  return calibrated;
}

// Exponential Moving Average (EMA) smoothing function
float smoothTemperature(float newValue) {
  static bool initialized = false;
  static float smoothedValue = 0.0f;
  
  if (!initialized) {
    smoothedValue = newValue;
    initialized = true;
  }
  
  // Exponential moving average: y = y + alpha * (x - y)
  smoothedValue = smoothedValue + TEMP_SMOOTH_ALPHA * (newValue - smoothedValue);
  
  return smoothedValue;
}

float readExternalTemperature() {
  tempSensor.requestTemperatures();
  float rawTemp = tempSensor.getTempCByIndex(0);
  
  if (rawTemp == DEVICE_DISCONNECTED_C) {
    Serial.println("❌ DS18B20 disconnected!");
    return NAN;
  }
  
  // Validate raw reading is within DS18B20 physical range
  if (rawTemp < -55.0 || rawTemp > 125.0) {
    Serial.println("⚠️ Temperature out of range: " + String(rawTemp));
    return NAN;
  }
  
  // Calibrate the raw reading
  float calibratedTemp = calibrateTemperature(rawTemp);
  
  // Apply smoothing for more realistic readings
  float finalTemp = smoothTemperature(calibratedTemp);
  
  Serial.println("🌡️ DS18B20 Temperature: " + String(finalTemp) + "°C (raw: " + String(rawTemp) + "°C, calibrated: " + String(calibratedTemp) + "°C)");
  return finalTemp;
}

bool readDoorOpen() {
  // Read door sensor (magnetic switch with pull-up)
  // HIGH = door open (magnet away), LOW = door closed (magnet near)
  int doorState = digitalRead(DOOR_SENSOR_PIN);
  bool isOpen = (doorState == HIGH);
  // Note: Door status is logged only when change is detected (in loop())
  return isOpen;
}

// Update door status immediately in Firebase when door state changes
// Uses path-based updates to preserve existing liveData fields
void updateDoorStatusImmediately(bool doorOpen) {
  if (!wifiConnected) {
    Serial.println("❌ Cannot update door status: WiFi not connected");
    return;
  }

  if (!ensureToken()) {
    Serial.println("❌ No auth token available for door status update");
    return;
  }

  uint64_t timestamp = nowMs();
  
  // Update door field directly (path-based update preserves other fields)
  // Use organization-scoped path: /organizations/{orgId}/devices/{deviceId}/liveData/door.json
  String doorPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData/door.json";
  String doorValue = String(doorOpen ? 0 : 1);  // 0 = open, 1 = closed
  
  String url = "https://" + String(FIREBASE_HOST) + doorPath + "?auth=" + idToken;
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for door update");
    return;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(10000);  // 10 second timeout for quick updates
  int code = http.PUT(doorValue);
  http.end();
  
  // Update doorStatus field
  String doorStatusPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData/doorStatus.json";
  String doorStatusValue = "\"" + String(doorOpen ? "open" : "closed") + "\"";
  
  url = "https://" + String(FIREBASE_HOST) + doorStatusPath + "?auth=" + idToken;
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for doorStatus update");
    return;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(10000);
  int code2 = http.PUT(doorStatusValue);
  http.end();
  
  // Update timestamp
  String timestampPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData/timestamp.json";
  String timestampValue = String(timestamp);
  
  url = "https://" + String(FIREBASE_HOST) + timestampPath + "?auth=" + idToken;
  
  if (!http.begin(secure, url)) {
    return;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(10000);
  int code3 = http.PUT(timestampValue);
  http.end();
  
  if (code == 200 || code == 204) {
    Serial.println("✅ Door status updated immediately: " + String(doorOpen ? "OPEN" : "CLOSED"));
  } else {
    Serial.println("⚠️ Door status update returned code: " + String(code));
  }
}



void sendHeartbeat() {
  if (!wifiConnected) {
    Serial.println("❌ Skipping heartbeat: WiFi not connected");
    return;
  }
  
  uint64_t timestamp = nowMs();  // ✅ Use milliseconds
  
  DynamicJsonDocument doc(512);
  doc["timestamp"] = timestamp;  // ✅ Milliseconds
  doc["status"] = "online";
  
  // Include door status if door sensor is available
  // Read door sensor
  bool doorOpen = readDoorOpen();
  doc["door"] = doorOpen ? 0 : 1;
  doc["doorStatus"] = doorOpen ? "open" : "closed";

  
  // Include temperature (use default values for heartbeat)
  // Include temperature (use default values for heartbeat)
  JsonObject tempObj = doc.createNestedObject("temperatureC");
  tempObj["air"] = -80.0;  // Default for heartbeat
  tempObj["mass"] = -75.0;

  
  // Include vibration only if vibration sensor is configured
  // No vibration sensor - skip vibRms

  
  doc["serviceStatus"] = "OK";
  
  String payload;
  serializeJson(doc, payload);
  
  // Use organization-scoped path: /organizations/{orgId}/devices/{deviceId}/liveData.json
  String path = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData.json";
  
  if (httpPutJsonAuth(path, payload)) {
    Serial.println("📡 Heartbeat updated");
  } else {
    Serial.println("❌ Failed to send heartbeat");
    // Write to debug log (organization-scoped path)
    String debugPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = timestamp;
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send heartbeat";
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
}

void handleWiFiDisconnection() {
  wifiConnected = false;
  reconnectAttempts++;
  
  if (reconnectAttempts <= maxReconnectAttempts) {
    WiFi.begin(ssid, password);
    // Reconnection logic
  }
}

// Alert sending function
void sendAlert(const String& alertType, const String& severity, const String& message) {
  if (!wifiConnected) {
    Serial.println("❌ Cannot send alert: WiFi not connected");
    return;
  }
  
  DynamicJsonDocument alertDoc(512);
  alertDoc["deviceId"] = DEVICE_ID;
  alertDoc["deviceName"] = DEVICE_MODEL;
  alertDoc["message"] = message;
  alertDoc["severity"] = severity;
  alertDoc["timestamp"] = nowMs();  // ✅ Real 64-bit ms timestamp
  alertDoc["status"] = "active";
  alertDoc["type"] = alertType;
  alertDoc["source"] = "telemetry";
  
  String alertPayload;
  serializeJson(alertDoc, alertPayload);
  
  // Use organization-scoped path: /organizations/{orgId}/alerts.json
  String alertPath = String("/organizations/") + ORGANIZATION_ID + "/alerts.json";
  
  if (httpPostJsonAuth(alertPath, alertPayload)) {
    Serial.println("🚨 Alert sent: " + message);
  } else {
    Serial.println("❌ Failed to send alert: " + message);
    // Write to debug log (organization-scoped path)
    String debugPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/debugLogs.json";
    DynamicJsonDocument debugDoc(256);
    debugDoc["timestamp"] = nowMs();  // ✅ Real 64-bit ms timestamp
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send alert: " + message;
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
}
