/*
 * Biotech Lab Digital Twin - ESP32-WROVER-DEV Snapshot Agent
 * 
 * This firmware runs on ESP32-WROVER-DEV with OV2640 camera module.
 * It acts as an independent snapshot agent that monitors device state
 * from Firebase cloud and captures visual evidence upon state transitions.
 * 
 * Board: ESP32-WROVER-DEV (ESP32-WROVER-E)
 * Camera: OV2640
 * 
 * Responsibilities:
 * - Poll Firebase for door status changes
 * - Capture JPEG snapshot on door open transition
 * - Upload image to Cloudinary
 * - Write metadata to Firebase
 * 
 * Architecture:
 * This is a decoupled auxiliary device that reacts to cloud state changes
 * instead of local hardware signals. No sensors, no alerts, no business logic.
 * 
 * Author: Biotech Lab Digital Twin Project
 * Version: 1.0 (Proof of Concept)
 */

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <time.h>
#include "esp_camera.h"

// ===================== Configuration =====================

// WiFi Configuration
const char* ssid = ".";  // ⚠️ CHANGE THIS
const char* password = "Racker!!33";  // ⚠️ CHANGE THIS

// Firebase Configuration
#define FIREBASE_HOST "biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app"
#define FIREBASE_PROJECT_ID "biotech-lab-digital-twin"
#define FIREBASE_API_KEY "REMOVED_FIREBASE_API_KEY"

// Device Authentication Credentials
#define DEVICE_EMAIL "snapshot_agent@lab.local"  // ⚠️ CHANGE THIS - must match Firebase Auth account
#define DEVICE_PASSWORD "Device123!@#"  // ⚠️ CHANGE THIS - hardcoded password (reflash if forgotten)

// Device Configuration
#define DEVICE_ID "20220000007549"  // ⚠️ CHANGE THIS - the device to monitor
#define ORGANIZATION_ID "-GIU_MIGRATION_202501"  // ⚠️ CHANGE THIS - organization ID

// Polling Configuration
const unsigned long POLL_INTERVAL_MS = 2000;  // Poll Firebase every 2 seconds
const unsigned long DOOR_STATE_CHECK_INTERVAL_MS = 500;  // Check for door state changes every 500ms

// Cloudinary Configuration
#define CLOUDINARY_CLOUD_NAME "dq7x1olym"  // ⚠️ CHANGE THIS - your Cloudinary cloud name
#define CLOUDINARY_UPLOAD_PRESET "device_snapshots"  // ⚠️ CHANGE THIS - unsigned upload preset name
#define CLOUDINARY_UPLOAD_URL "https://api.cloudinary.com/v1_1/" CLOUDINARY_CLOUD_NAME "/image/upload"

// Camera Configuration
#define PIXFORMAT PIXFORMAT_JPEG
#define FRAMESIZE FRAMESIZE_VGA  // 640x480 - safe for PSRAM
#define JPEG_QUALITY 10  // Lower = smaller file, 10-63 range (10 = good quality, small size)

// ===================== Camera Pin Configuration (ESP32-WROVER-DEV) =====================

// ESP32-WROVER-DEV camera pins (OV2640)
#define PWDN_GPIO_NUM     32
#define RESET_GPIO_NUM    -1
#define XCLK_GPIO_NUM      0
#define SIOD_GPIO_NUM     26
#define SIOC_GPIO_NUM     27
#define Y9_GPIO_NUM       35
#define Y8_GPIO_NUM       34
#define Y7_GPIO_NUM       39
#define Y6_GPIO_NUM       36
#define Y5_GPIO_NUM       21
#define Y4_GPIO_NUM       19
#define Y3_GPIO_NUM       18
#define Y2_GPIO_NUM        5
#define VSYNC_GPIO_NUM    25
#define HREF_GPIO_NUM     23
#define PCLK_GPIO_NUM     22

// ===================== Root CA Certificate =====================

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

// ===================== Global Variables =====================

WiFiClientSecure secure;
HTTPClient http;

// Auth tokens
String idToken, refreshToken;
uint64_t tokenExpMs = 0;

// Door state tracking
String lastDoorStatus = "";  // Track previous door status
bool lastDoorWasOpen = false;
unsigned long lastPollTime = 0;
unsigned long lastCheckTime = 0;

bool wifiConnected = false;
bool cameraInitialized = false;

// ===================== Helper Functions =====================

// Get epoch milliseconds
static uint64_t nowMs() {
  time_t t;
  time(&t);
  
  // Validate time is reasonable
  if (t < 1577836800 || t > 4102444800) {
    Serial.println("⚠️ WARNING: System time appears invalid: " + String(t));
    configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
    delay(2000);
    t = time(nullptr);
    if (t < 1577836800 || t > 4102444800) {
      Serial.println("❌ CRITICAL: NTP sync failed, using fallback time");
      static unsigned long startMillis = millis();
      static time_t fallbackTime = 1700000000;
      t = fallbackTime + ((millis() - startMillis) / 1000);
    }
  }
  
  return (uint64_t)t * 1000ULL;
}

// ===================== Firebase Authentication =====================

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
    return false;
  }

  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000);

  int code = http.POST(payload);
  String response = http.getString();
  http.end();

  Serial.println("📡 Auth response code: " + String(code));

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
    return firebaseSignIn();
  }

  http.addHeader("Content-Type", "application/x-www-form-urlencoded");
  http.setTimeout(15000);

  String payload = "grant_type=refresh_token&refresh_token=" + refreshToken;

  int code = http.POST(payload);
  String response = http.getString();
  http.end();

  if (code != 200) {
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

bool httpGetJsonAuth(const String& path, String& response) {
  if (!ensureToken()) {
    Serial.println("❌ No auth token available");
    return false;
  }

  String url = "https://" + String(FIREBASE_HOST) + path + "?auth=" + idToken;

  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    return false;
  }

  http.setTimeout(10000);
  int code = http.GET();
  response = http.getString();
  http.end();

  if (code == 200) {
    return true;
  } else {
    Serial.println("❌ HTTP GET failed: " + String(code) + " - " + response);
    return false;
  }
}

bool httpPutJsonAuth(const String& path, const String& payload) {
  if (!ensureToken()) {
    Serial.println("❌ No auth token available");
    return false;
  }

  String url = "https://" + String(FIREBASE_HOST) + path + "?auth=" + idToken;

  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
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

// ===================== Camera Functions =====================

bool initCamera() {
  camera_config_t config;
  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer = LEDC_TIMER_0;
  config.pin_d0 = Y2_GPIO_NUM;
  config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM;
  config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM;
  config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM;
  config.pin_d7 = Y9_GPIO_NUM;
  config.pin_xclk = XCLK_GPIO_NUM;
  config.pin_pclk = PCLK_GPIO_NUM;
  config.pin_vsync = VSYNC_GPIO_NUM;
  config.pin_href = HREF_GPIO_NUM;
  config.pin_sscb_sda = SIOD_GPIO_NUM;
  config.pin_sscb_scl = SIOC_GPIO_NUM;
  config.pin_pwdn = PWDN_GPIO_NUM;
  config.pin_reset = RESET_GPIO_NUM;
  config.xclk_freq_hz = 20000000;
  config.pixel_format = PIXFORMAT;
  config.frame_size = FRAMESIZE;
  config.jpeg_quality = JPEG_QUALITY;
  config.fb_count = 1;  // Single frame buffer

  // Camera init
  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    Serial.printf("❌ Camera init failed with error 0x%x\n", err);
    return false;
  }

  // Get camera sensor
  sensor_t * s = esp_camera_sensor_get();
  if (s == NULL) {
    Serial.println("❌ Failed to get camera sensor");
    return false;
  }

  // Set additional parameters if needed
  s->set_brightness(s, 0);     // -2 to 2
  s->set_contrast(s, 0);       // -2 to 2
  s->set_saturation(s, 0);     // -2 to 2
  s->set_special_effect(s, 0); // 0 to 6 (0-None, 1-Negative, 2-Grayscale, 3-Red Tint, 4-Green Tint, 5-Blue Tint, 6-Sepia)
  s->set_whitebal(s, 1);       // 0 = disable, 1 = enable
  s->set_awb_gain(s, 1);       // 0 = disable, 1 = enable
  s->set_wb_mode(s, 0);        // 0 to 4 - if awb_gain enabled (0 - Auto, 1 - Sunny, 2 - Cloudy, 3 - Office, 4 - Home)
  s->set_exposure_ctrl(s, 1);  // 0 = disable, 1 = enable
  s->set_aec2(s, 0);           // 0 = disable, 1 = enable
  s->set_ae_level(s, 0);       // -2 to 2
  s->set_aec_value(s, 300);    // 0 to 1200
  s->set_gain_ctrl(s, 1);      // 0 = disable, 1 = enable
  s->set_agc_gain(s, 0);       // 0 to 30
  s->set_gainceiling(s, (gainceiling_t)0);  // 0 to 6
  s->set_bpc(s, 0);            // 0 = disable, 1 = enable
  s->set_wpc(s, 1);            // 0 = disable, 1 = enable
  s->set_raw_gma(s, 1);        // 0 = disable, 1 = enable
  s->set_lenc(s, 1);           // 0 = disable, 1 = enable
  s->set_hmirror(s, 0);        // 0 = disable, 1 = enable
  s->set_vflip(s, 0);          // 0 = disable, 1 = enable
  s->set_dcw(s, 1);            // 0 = disable, 1 = enable
  s->set_colorbar(s, 0);       // 0 = disable, 1 = enable

  Serial.println("✅ Camera initialized successfully");
  return true;
}

camera_fb_t* captureSnapshot() {
  if (!cameraInitialized) {
    Serial.println("❌ Camera not initialized");
    return NULL;
  }

  Serial.println("📸 Capturing snapshot...");
  camera_fb_t * fb = esp_camera_fb_get();
  
  if (!fb) {
    Serial.println("❌ Camera capture failed");
    return NULL;
  }

  Serial.printf("✅ Snapshot captured: %d bytes, %dx%d\n", fb->len, fb->width, fb->height);
  return fb;
}

void releaseSnapshot(camera_fb_t* fb) {
  if (fb) {
    esp_camera_fb_return(fb);
  }
}

// ===================== Cloudinary Upload =====================

bool uploadToCloudinary(uint8_t* imageData, size_t imageLen, String& secureUrl, String& publicId) {
  Serial.println("☁️ Uploading to Cloudinary...");

  // Build Cloudinary upload URL with unsigned preset
  String uploadUrl = String(CLOUDINARY_UPLOAD_URL) + "?upload_preset=" + String(CLOUDINARY_UPLOAD_PRESET);
  
  // Add folder structure: device_snapshots/{orgId}/{deviceId}/
  String folderPath = "device_snapshots/" + String(ORGANIZATION_ID) + "/" + String(DEVICE_ID) + "/";
  uploadUrl += "&folder=" + folderPath;

  if (!http.begin(secure, uploadUrl)) {
    Serial.println("❌ Failed to begin HTTP connection to Cloudinary");
    return false;
  }

  http.addHeader("Content-Type", "application/octet-stream");
  http.setTimeout(30000);  // 30 second timeout for image upload

  int code = http.POST(imageData, imageLen);
  String response = http.getString();
  http.end();

  Serial.println("📡 Cloudinary response code: " + String(code));

  if (code != 200) {
    Serial.println("❌ Cloudinary upload failed: " + String(code) + " - " + response);
    return false;
  }

  // Parse Cloudinary response
  DynamicJsonDocument doc(2048);
  DeserializationError error = deserializeJson(doc, response);

  if (error) {
    Serial.println("❌ Failed to parse Cloudinary response: " + String(error.c_str()));
    return false;
  }

  // Extract required fields (contract: secure_url and public_id)
  if (doc.containsKey("secure_url") && doc.containsKey("public_id")) {
    secureUrl = doc["secure_url"].as<String>();
    publicId = doc["public_id"].as<String>();
    
    Serial.println("✅ Image uploaded successfully");
    Serial.println("   URL: " + secureUrl);
    Serial.println("   Public ID: " + publicId);
    
    return true;
  } else {
    Serial.println("❌ Cloudinary response missing required fields");
    Serial.println("   Response: " + response);
    return false;
  }
}

// ===================== Firebase Operations =====================

String pollDoorStatus() {
  String path = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/liveData/doorStatus.json";
  String response;
  
  if (httpGetJsonAuth(path, response)) {
    // Parse JSON response (remove quotes if string)
    response.trim();
    if (response.startsWith("\"") && response.endsWith("\"")) {
      response = response.substring(1, response.length() - 1);
    }
    return response;
  }
  
  return "";
}

bool saveSnapshotMetadata(const String& secureUrl, const String& publicId, uint64_t timestamp) {
  // Save to: /organizations/{orgId}/devices/{deviceId}/snapshots/{timestamp}.json
  String path = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/snapshots/" + String(timestamp) + ".json";
  
  // Metadata matches DeviceSnapshot contract + additional fields
  DynamicJsonDocument doc(512);
  doc["url"] = secureUrl;                    // DeviceSnapshot contract: Cloudinary secure_url
  doc["publicId"] = publicId;                // DeviceSnapshot contract: Cloudinary public_id
  doc["timestamp"] = timestamp;              // DeviceSnapshot contract: Device-generated epoch ms
  doc["deviceId"] = String(DEVICE_ID);       // Additional metadata
  doc["organizationId"] = String(ORGANIZATION_ID);  // Additional metadata
  doc["trigger"] = "door_open";              // Additional metadata
  doc["source"] = "esp32_snapshot_agent";    // Additional metadata

  String payload;
  serializeJson(doc, payload);

  if (httpPutJsonAuth(path, payload)) {
    Serial.println("✅ Snapshot metadata saved to Firebase");
    
    // Also update latestSnapshot convenience node
    String latestPath = String("/organizations/") + ORGANIZATION_ID + "/devices/" + DEVICE_ID + "/latestSnapshot.json";
    httpPutJsonAuth(latestPath, payload);
    
    return true;
  } else {
    Serial.println("❌ Failed to save snapshot metadata");
    return false;
  }
}

// ===================== Setup =====================

void setup() {
  Serial.begin(115200);
  delay(1000);
  
  Serial.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
  Serial.println("📸 ESP32-WROVER-DEV Snapshot Agent");
  Serial.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
  Serial.println("Device ID: " + String(DEVICE_ID));
  Serial.println("Organization ID: " + String(ORGANIZATION_ID));
  Serial.println("Polling interval: " + String(POLL_INTERVAL_MS) + " ms");
  Serial.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");

  // STEP 1: Initialize Camera
  Serial.println("\n📷 Initializing camera...");
  if (initCamera()) {
    cameraInitialized = true;
    Serial.println("✅ Camera ready");
  } else {
    Serial.println("❌ Camera initialization failed - device will continue but snapshots will fail");
  }

  // STEP 2: Connect to WiFi
  Serial.println("\n📡 Connecting to WiFi...");
  WiFi.begin(ssid, password);
  
  int attempts = 0;
  while (WiFi.status() != WL_CONNECTED && attempts < 20) {
    delay(1000);
    Serial.print(".");
    attempts++;
  }
  
  if (WiFi.status() == WL_CONNECTED) {
    wifiConnected = true;
    Serial.println("\n✅ WiFi connected!");
    Serial.println("   IP: " + WiFi.localIP().toString());
  } else {
    Serial.println("\n❌ WiFi connection failed");
    return;
  }

  // STEP 3: Configure NTP (required for timestamps)
  Serial.println("\n⏰ Configuring NTP...");
  configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
  
  time_t now = time(nullptr);
  int retries = 0;
  while (now < 1577836800 && retries < 50) {
    delay(1000);
    Serial.print(".");
    now = time(nullptr);
    retries++;
  }
  
  if (now >= 1577836800) {
    struct tm timeinfo;
    localtime_r(&now, &timeinfo);
    char timeStr[64];
    strftime(timeStr, sizeof(timeStr), "%Y-%m-%d %H:%M:%S", &timeinfo);
    Serial.println("\n✅ NTP Time synced: " + String(timeStr));
  } else {
    Serial.println("\n⚠️ NTP sync failed - timestamps may be incorrect");
  }

  // STEP 4: Configure SSL
  secure.setCACert(root_ca);
  
  // STEP 5: Authenticate with Firebase
  Serial.println("\n🔐 Authenticating with Firebase...");
  if (ensureToken()) {
    Serial.println("✅ Firebase authentication successful");
  } else {
    Serial.println("❌ Firebase authentication failed");
    return;
  }

  Serial.println("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
  Serial.println("✅ Snapshot agent ready!");
  Serial.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
  Serial.println("Monitoring door status for: " + String(DEVICE_ID));
  Serial.println("Waiting for door open transition...");
  Serial.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n");
}

// ===================== Main Loop =====================

void loop() {
  // Check WiFi connection
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("⚠️ WiFi disconnected - attempting reconnection...");
    wifiConnected = false;
    WiFi.begin(ssid, password);
    delay(5000);
    if (WiFi.status() == WL_CONNECTED) {
      wifiConnected = true;
      Serial.println("✅ WiFi reconnected");
    }
    return;
  }

  if (!wifiConnected) {
    wifiConnected = true;
  }

  unsigned long currentTime = millis();

  // Poll Firebase for door status (every POLL_INTERVAL_MS)
  if (currentTime - lastPollTime >= POLL_INTERVAL_MS) {
    lastPollTime = currentTime;

    String currentDoorStatus = pollDoorStatus();
    
    if (currentDoorStatus.length() > 0) {
      bool currentDoorIsOpen = (currentDoorStatus == "open");
      
      // Detect transition: closed → open
      if (!lastDoorWasOpen && currentDoorIsOpen) {
        Serial.println("\n🚪 Door status transition detected: CLOSED → OPEN");
        Serial.println("📸 Triggering snapshot capture...");
        
        // Capture snapshot
        camera_fb_t* fb = captureSnapshot();
        
        if (fb && fb->len > 0) {
          // Upload to Cloudinary
          String secureUrl, publicId;
          if (uploadToCloudinary(fb->buf, fb->len, secureUrl, publicId)) {
            // Save metadata to Firebase
            uint64_t timestamp = nowMs();
            if (saveSnapshotMetadata(secureUrl, publicId, timestamp)) {
              Serial.println("✅ Snapshot workflow completed successfully!");
              Serial.println("   Timestamp: " + String(timestamp));
            } else {
              Serial.println("⚠️ Image uploaded but metadata save failed");
            }
          } else {
            Serial.println("❌ Cloudinary upload failed - snapshot not saved");
          }
          
          // Release frame buffer
          releaseSnapshot(fb);
        } else {
          Serial.println("❌ Snapshot capture failed");
        }
        
        Serial.println("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
      }
      
      // Update state tracking
      lastDoorStatus = currentDoorStatus;
      lastDoorWasOpen = currentDoorIsOpen;
    } else {
      Serial.println("⚠️ Failed to poll door status");
    }
  }

  // Small delay to prevent tight loop
  delay(DOOR_STATE_CHECK_INTERVAL_MS);
}

