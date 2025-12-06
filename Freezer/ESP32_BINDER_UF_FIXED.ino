/*
 * Biotech Lab Digital Twin - BINDER UF ESP32 Code (DS18B20 Version)
 *
 * This code runs on ESP32 connected to the BINDER UF
 * to collect telemetry data and send it to Firebase Realtime Database.
 *
 * Device: BINDER UF
 * Serial No.: 20220000007549
 *
 * Features:
 * - Temperature monitoring (DS18B20 digital sensor)
 * - WiFi connectivity with auto-reconnection
 * - Firebase Realtime Database integration
 *
 * Hardware Requirements:
 * - ESP32 development board
 * - Temperature sensor (DS18B20)
 * - Status LED
 *
 * Author: Biotech Lab Digital Twin Project
 * Version: 1.2 (Fixed data format to match simulator)
 */

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <time.h>  // for NTP epoch timestamps

// 🔹 DS18B20 libraries
#include <OneWire.h>
#include <DallasTemperature.h>

// WiFi Configuration
const char* ssid = ".";
const char* password = "Racker!!33";

// Firebase Configuration
#define FIREBASE_HOST "biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app"
#define FIREBASE_PROJECT_ID "biotech-lab-digital-twin"
#define FIREBASE_API_KEY "REMOVED_FIREBASE_API_KEY"

// Device Authentication Credentials
#define DEVICE_EMAIL "20220000007549@lab.local"
#define DEVICE_PASSWORD "Freezer!!33"

// Device Configuration
#define DEVICE_ID "20220000007549"
#define DEVICE_TYPE "freezer"
#define DEVICE_MODEL "BINDER UF"
#define DEVICE_SERIAL "20220000007549"
#define DEVICE_BUILD_YEAR "2022"

// Pin Definitions
#define STATUS_LED_PIN 2
// ⬇️ DS18B20 DATA pin (change this to your actual data pin)
#define TEMP_SENSOR_PIN 14      // DS18B20 digital data pin

// 🔹 OneWire + DallasTemperature setup
OneWire oneWire(TEMP_SENSOR_PIN);
DallasTemperature ds18b20(&oneWire);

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
uint64_t tokenExpMs = 0;  // timestamps are ~1.7e12 ms

// Global Variables
unsigned long lastDataSend = 0;
unsigned long lastHeartbeat = 0;
bool wifiConnected = false;
int reconnectAttempts = 0;
const int maxReconnectAttempts = 5;

// Data Collection Interval (milliseconds)
const unsigned long DATA_INTERVAL = 30000;       // 30 seconds
const unsigned long HEARTBEAT_INTERVAL = 300000; // 5 minutes
const unsigned long ALERT_THRESHOLD = 180000;    // 3 minutes (currently unused)

// For thresholds – adjust as needed
const float TEMP_MIN_THRESHOLD = 0.0;   // °C
const float TEMP_MAX_THRESHOLD = 40.0;  // °C

// Alert tracking variables
bool tempHighAlertSent = false;
bool tempLowAlertSent = false;

// Helper function to get epoch seconds (Unix timestamp)
static uint64_t nowSec() {
  time_t t;
  time(&t);
  return (uint64_t)t;
}

// ===================== Firebase Auth =====================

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

  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for auth");
    Serial.println("   URL: " + url);
    return false;
  }

  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000);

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

  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection for token refresh");
    return firebaseSignIn();
  }

  http.addHeader("Content-Type", "application/x-www-form-urlencoded");
  http.setTimeout(15000);

  String payload = "grant_type=refresh_token&refresh_token=" + refreshToken;

  int code = http.POST(payload);
  String response = http.getString();
  http.end();

  Serial.println("📡 Refresh response code: " + String(code));

  if (code != 200) {
    Serial.println("❌ Token refresh failed: " + String(code) + " - " + response);
    return firebaseSignIn();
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
  return firebaseSignIn();
}

bool ensureToken() {
  uint64_t currentMs = (uint64_t)time(nullptr) * 1000ULL;

  if (idToken.isEmpty() || currentMs >= tokenExpMs) {
    if (refreshToken.isEmpty() || currentMs >= tokenExpMs - 60000) {
      return firebaseSignIn();
    } else {
      return refreshIdToken();
    }
  }
  return true;
}

// ===================== HTTP Helpers =====================

bool httpPutJsonAuth(const String& path, const String& payload) {
  if (!ensureToken()) {
    Serial.println("❌ No auth token available");
    return false;
  }

  String url = "https://" + String(FIREBASE_HOST) + path + "?auth=" + idToken;

  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    Serial.println("   URL: " + url);
    return false;
  }

  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000);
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

  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    Serial.println("   URL: " + url);
    return false;
  }

  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000);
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

// ===================== Setup Helpers =====================

void initializeSensors() {
  Serial.println("Initializing sensors (DS18B20)...");
  ds18b20.begin();
  ds18b20.setResolution(12);  // 9–12 bits, 12 = highest precision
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
    Serial.println("\nWiFi connected!");
  } else {
    Serial.println("\n❌ WiFi connection failed");
  }
}

void initializeFirebase() {
  if (!wifiConnected) {
    Serial.println("❌ Cannot initialize Firebase: WiFi not connected");
    return;
  }

  // STEP 1: NTP time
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

  Serial.println();
  if (now >= 1000000000) {
    Serial.println("✅ NTP Time synced: " + String(now));
  } else {
    Serial.println("❌ NTP sync failed after 30 retries");
    return;
  }

  // STEP 2: SSL
  // secure.setCACert(root_ca);
  secure.setInsecure();   // TEMP: skip certificate verification

  // STEP 3: Auth
  if (ensureToken()) {
    Serial.println("✅ Firebase initialized and authenticated");
  } else {
    Serial.println("❌ Firebase authentication failed");
  }
}

void sendDeviceProfile() {
  Serial.println("ℹ️ Device profile is managed by the admin app (no write from device).");
}

void sendDeviceConfig() {
  Serial.println("ℹ️ Device config is managed by admin/tech (no write from device).");
}

// ===================== Sensor Read Functions =====================

float readExternalTemperature() {
  ds18b20.requestTemperatures();
  float t = ds18b20.getTempCByIndex(0);

  if (t == DEVICE_DISCONNECTED_C) {
    Serial.println("❌ DS18B20 sensor not detected (DEVICE_DISCONNECTED_C)");
    return NAN;
  }

  Serial.print("🌡️ DS18B20 temperature: ");
  Serial.print(t);
  Serial.println(" °C");

  return t;
}

// ===================== Data & Alerts =====================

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
  alertDoc["timestamp"] = nowSec();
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
    debugDoc["timestamp"] = nowSec();
    debugDoc["level"] = "error";
    debugDoc["message"] = "Failed to send alert: " + message;
    String debugPayload;
    serializeJson(debugDoc, debugPayload);
    httpPostJsonAuth(debugPath, debugPayload);
  }
}

void collectAndSendData() {
  if (!wifiConnected) return;

  // Read temperature sensor
  float temp = readExternalTemperature();
  bool sensorError = isnan(temp);
  
  if (sensorError) {
    Serial.println("❌ Temperature sensor error");
    temp = -99.0;
  }

  // Get current timestamp in seconds (Unix timestamp)
  uint64_t timestamp = nowSec();

  // Build liveData JSON matching simulator format
  DynamicJsonDocument liveDoc(1024);
  liveDoc["timestamp"] = timestamp;  // ✅ Seconds, not milliseconds
  liveDoc["status"] = sensorError ? "sensor_error" : "online";
  
  // ✅ temperatureC as object with air and mass (matching simulator)
  JsonObject tempObj = liveDoc.createNestedObject("temperatureC");
  tempObj["air"] = temp;      // Air temperature from DS18B20
  tempObj["mass"] = temp;     // Mass temperature (same as air for single sensor)
  
  liveDoc["door"] = 1;        // ✅ Door closed (1=closed, 0=open)
  liveDoc["vibRms"] = 0.0;    // ✅ Vibration (0.0 if no sensor)
  liveDoc["serviceStatus"] = "OK";  // ✅ Service status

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

  // Timeseries - same data structure but with deviceId
  time_t nowSec = time(nullptr);
  struct tm tmNow;
  localtime_r(&nowSec, &tmNow);

  char dateKey[9];   // YYYYMMDD
  snprintf(dateKey, sizeof(dateKey), "%04d%02d%02d",
           tmNow.tm_year + 1900, tmNow.tm_mon + 1, tmNow.tm_mday);

  char minuteKey[6]; // HHmm
  snprintf(minuteKey, sizeof(minuteKey), "%02d%02d",
           tmNow.tm_hour, tmNow.tm_min);

  // Build timeseries JSON (same as liveData but with deviceId)
  DynamicJsonDocument tsDoc(1024);
  tsDoc["timestamp"] = timestamp;
  tsDoc["status"] = sensorError ? "sensor_error" : "online";
  tsDoc["deviceId"] = DEVICE_ID;  // ✅ deviceId only in timeseries
  
  // ✅ temperatureC as object (matching simulator)
  JsonObject tsTempObj = tsDoc.createNestedObject("temperatureC");
  tsTempObj["air"] = temp;
  tsTempObj["mass"] = temp;
  
  tsDoc["door"] = 1;
  tsDoc["vibRms"] = 0.0;
  tsDoc["serviceStatus"] = "OK";

  String tsPayload;
  serializeJson(tsDoc, tsPayload);

  String tsPath = String("/timeseries/") + DEVICE_ID + "/" + dateKey + "/" + minuteKey + ".json";

  if (httpPutJsonAuth(tsPath, tsPayload)) {
    Serial.println("📈 Timeseries data sent");
  } else {
    Serial.println("❌ Failed to send timeseries");
  }
}

void sendHeartbeat() {
  if (!wifiConnected) {
    Serial.println("❌ Skipping heartbeat: WiFi not connected");
    return;
  }

  uint64_t timestamp = nowSec();

  DynamicJsonDocument doc(512);
  doc["timestamp"] = timestamp;
  doc["status"] = "online";
  doc["door"] = 1;
  doc["vibRms"] = 0.0;
  doc["serviceStatus"] = "OK";
  
  // temperatureC as object
  JsonObject tempObj = doc.createNestedObject("temperatureC");
  tempObj["air"] = -80.0;  // Default values for heartbeat
  tempObj["mass"] = -75.0;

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

void handleWiFiDisconnection() {
  wifiConnected = false;
  reconnectAttempts++;

  if (reconnectAttempts <= maxReconnectAttempts) {
    WiFi.begin(ssid, password);
  }
}

// ===================== Arduino Core =====================

void setup() {
  Serial.begin(115200);
  Serial.println("BINDER UF - ESP32 Starting (Temp-only, Fixed Format)...");

  pinMode(STATUS_LED_PIN, OUTPUT);

  initializeSensors();
  initializeWiFi();
  initializeFirebase();
  sendDeviceProfile();
  sendDeviceConfig();

  Serial.println("Device initialization complete!");
  digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("⚠️ WiFi disconnected - attempting reconnection...");
    handleWiFiDisconnection();
    return;
  }

  if (millis() - lastDataSend >= DATA_INTERVAL) {
    collectAndSendData();
    lastDataSend = millis();
  }

  if (millis() - lastHeartbeat >= HEARTBEAT_INTERVAL) {
    sendHeartbeat();
    lastHeartbeat = millis();
  }

  delay(100);
}

