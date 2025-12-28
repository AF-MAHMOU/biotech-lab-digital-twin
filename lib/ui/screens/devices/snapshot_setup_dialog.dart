import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import '../../../core/constants/app_colors.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../data/models/device_model.dart';

class SnapshotSetupDialog extends StatefulWidget {
  final DeviceModel device;

  const SnapshotSetupDialog({
    super.key,
    required this.device,
  });

  @override
  State<SnapshotSetupDialog> createState() => _SnapshotSetupDialogState();
}

class _SnapshotSetupDialogState extends State<SnapshotSetupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _devicePasswordController = TextEditingController();
  final _wifiSSIDController = TextEditingController();
  final _wifiPasswordController = TextEditingController();
  
  bool _isGenerating = false;
  bool _obscureDevicePassword = true;
  bool _obscureWifiPassword = true;

  @override
  void dispose() {
    _devicePasswordController.dispose();
    _wifiSSIDController.dispose();
    _wifiPasswordController.dispose();
    super.dispose();
  }

  String _generateSnapshotCode() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId ?? '';
    final deviceId = widget.device.id ?? widget.device.serialNo ?? 'DEVICE_ID';
    final deviceName = widget.device.name ?? widget.device.model ?? 'Unknown';
    final deviceEmail = '${deviceId}_snapshot@lab.local';
    final devicePassword = _devicePasswordController.text.trim();
    final wifiSSID = _wifiSSIDController.text.trim();
    final wifiPassword = _wifiPasswordController.text.trim();

    return '''/*
 * Biotech Lab Digital Twin - ESP32-WROVER-DEV Snapshot Agent
 * 
 * This firmware runs on ESP32-WROVER-DEV with OV2640 camera module.
 * It acts as an independent snapshot agent that monitors device state
 * from Firebase cloud and captures visual evidence upon state transitions.
 * 
 * Board: ESP32-WROVER-DEV (ESP32-WROVER-E)
 * Camera: OV2640
 * Device: ${widget.device.name ?? widget.device.model ?? 'Unknown'}
 * Device ID: $deviceId
 * Organization ID: $orgId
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
 * Generated: ${DateTime.now().toIso8601String()}
 */

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <time.h>
#include "esp_camera.h"

// ===================== Configuration =====================

// WiFi Configuration
const char* ssid = "$wifiSSID";
const char* password = "$wifiPassword";

// Firebase Configuration
#define FIREBASE_HOST "biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app"
#define FIREBASE_PROJECT_ID "biotech-lab-digital-twin"
#define FIREBASE_API_KEY "REMOVED_FIREBASE_API_KEY"

// Device Authentication Credentials
#define DEVICE_EMAIL "$deviceEmail"
#define DEVICE_PASSWORD "$devicePassword"

// Device Configuration
#define DEVICE_ID "$deviceId"
#define ORGANIZATION_ID "$orgId"

// Polling Configuration
const unsigned long POLL_INTERVAL_MS = 2000;  // Poll Firebase every 2 seconds
const unsigned long DOOR_STATE_CHECK_INTERVAL_MS = 500;  // Check for door state changes every 500ms

// Cloudinary Configuration
#define CLOUDINARY_CLOUD_NAME "dq7x1olym"
#define CLOUDINARY_UPLOAD_PRESET "device_snapshots"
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
String lastDoorStatus = "";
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
  
  return (uint64_t)t * 1000;
}

// Firebase Authentication
bool authenticateDevice() {
  Serial.println("Authenticating device with Firebase...");
  
  String url = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=" + String(FIREBASE_API_KEY);
  
  DynamicJsonDocument doc(1024);
  doc["email"] = DEVICE_EMAIL;
  doc["password"] = DEVICE_PASSWORD;
  doc["returnSecureToken"] = true;
  
  String payload;
  serializeJson(doc, payload);
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000);
  int code = http.POST(payload);
  String response = http.getString();
  http.end();
  
  if (code == 200) {
    DynamicJsonDocument respDoc(2048);
    deserializeJson(respDoc, response);
    
    idToken = respDoc["idToken"].as<String>();
    refreshToken = respDoc["refreshToken"].as<String>();
    
    // Calculate expiration (1 hour from now)
    tokenExpMs = nowMs() + 3600000;
    
    Serial.println("✅ Device authenticated successfully");
    return true;
  } else {
    Serial.println("❌ Authentication failed: " + String(code) + " - " + response);
    return false;
  }
}

// Refresh auth token
bool refreshAuthToken() {
  if (refreshToken.isEmpty()) {
    return authenticateDevice();
  }
  
  Serial.println("Refreshing auth token...");
  
  String url = "https://securetoken.googleapis.com/v1/token?key=" + String(FIREBASE_API_KEY);
  
  DynamicJsonDocument doc(512);
  doc["grant_type"] = "refresh_token";
  doc["refresh_token"] = refreshToken;
  
  String payload;
  serializeJson(doc, payload);
  
  if (!http.begin(secure, url)) {
    return false;
  }
  
  http.addHeader("Content-Type", "application/x-www-form-urlencoded");
  http.setTimeout(15000);
  int code = http.POST(payload);
  String response = http.getString();
  http.end();
  
  if (code == 200) {
    DynamicJsonDocument respDoc(2048);
    deserializeJson(respDoc, response);
    
    idToken = respDoc["id_token"].as<String>();
    refreshToken = respDoc["refresh_token"].as<String>();
    tokenExpMs = nowMs() + 3600000;
    
    Serial.println("✅ Token refreshed");
    return true;
  } else {
    Serial.println("❌ Token refresh failed, re-authenticating...");
    return authenticateDevice();
  }
}

// Ensure valid auth token
bool ensureToken() {
  if (idToken.isEmpty || nowMs() >= tokenExpMs) {
    if (refreshToken.isEmpty) {
      return authenticateDevice();
    } else {
      return refreshAuthToken();
    }
  }
  return true;
}

// Get door status from Firebase
String getDoorStatus() {
  if (!ensureToken()) {
    Serial.println("❌ No valid token");
    return "";
  }
  
  String path = "/organizations/" + String(ORGANIZATION_ID) + "/devices/" + String(DEVICE_ID) + "/liveData/doorStatus.json?auth=" + idToken;
  String url = "https://" + String(FIREBASE_HOST) + path;
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    return "";
  }
  
  http.setTimeout(5000);
  int code = http.GET();
  String response = http.getString();
  http.end();
  
  if (code == 200) {
    // Remove quotes from JSON string value
    response.trim();
    if (response.startsWith("\\"")) {
      response = response.substring(1, response.length() - 1);
    }
    if (response.startsWith(""")) {
      response = response.substring(1, response.length() - 1);
    }
    return response;
  } else {
    Serial.println("❌ Failed to get door status: " + String(code));
    return "";
  }
}

// Upload image to Cloudinary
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

// Write snapshot metadata to Firebase
bool writeSnapshotMetadataToFirebase(String secureUrl, String publicId, uint64_t timestamp) {
  if (!ensureToken()) {
    return false;
  }
  
  DynamicJsonDocument doc(512);
  doc["url"] = secureUrl;
  doc["publicId"] = publicId;
  doc["timestamp"] = timestamp;
  
  String payload;
  serializeJson(doc, payload);
  
  String path = "/organizations/" + String(ORGANIZATION_ID) + "/devices/" + String(DEVICE_ID) + "/snapshots/" + String(timestamp) + ".json?auth=" + idToken;
  String url = "https://" + String(FIREBASE_HOST) + path;
  
  if (!http.begin(secure, url)) {
    Serial.println("❌ Failed to begin HTTP connection");
    return false;
  }
  
  http.addHeader("Content-Type", "application/json");
  http.setTimeout(15000);
  int code = http.PUT(payload);
  String response = http.getString();
  http.end();
  
  if (code == 200 || code == 201) {
    Serial.println("✅ Snapshot metadata saved to Firebase");
    
    // Also update latestSnapshot
    String latestPath = "/organizations/" + String(ORGANIZATION_ID) + "/devices/" + String(DEVICE_ID) + "/latestSnapshot.json?auth=" + idToken;
    String latestUrl = "https://" + String(FIREBASE_HOST) + latestPath;
    
    if (http.begin(secure, latestUrl)) {
      http.addHeader("Content-Type", "application/json");
      http.PUT(payload);
      http.end();
    }
    
    return true;
  } else {
    Serial.println("❌ Failed to save snapshot metadata: " + String(code) + " - " + response);
    return false;
  }
}

// Initialize camera
bool initCamera() {
  camera_config_t config;
  config.pin_pwdn = PWDN_GPIO_NUM;
  config.pin_reset = RESET_GPIO_NUM;
  config.pin_xclk = XCLK_GPIO_NUM;
  config.pin_sscb_sda = SIOD_GPIO_NUM;
  config.pin_sscb_scl = SIOC_GPIO_NUM;
  
  config.pin_d7 = Y9_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM;
  config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM;
  config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM;
  config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d0 = Y2_GPIO_NUM;
  config.pin_vsync = VSYNC_GPIO_NUM;
  config.pin_href = HREF_GPIO_NUM;
  config.pin_pclk = PCLK_GPIO_NUM;
  
  config.xclk_freq_hz = 20000000;
  config.pixel_format = PIXFORMAT;
  config.frame_size = FRAMESIZE;
  config.jpeg_quality = JPEG_QUALITY;
  config.fb_count = 1;
  config.grab_mode = CAMERA_GRAB_WHEN_EMPTY;
  
  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    Serial.println("❌ Camera initialization failed: " + String(esp_err_to_name(err)));
    return false;
  }
  
  Serial.println("✅ Camera initialized");
  return true;
}

// Capture and process snapshot
void captureSnapshot() {
  Serial.println("📸 Capturing snapshot...");
  
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    Serial.println("❌ Camera capture failed");
    return;
  }
  
  Serial.println("📸 Image captured: " + String(fb->len) + " bytes");
  
  // Upload to Cloudinary
  String secureUrl, publicId;
  if (uploadToCloudinary(fb->buf, fb->len, secureUrl, publicId)) {
    // Get timestamp
    uint64_t timestamp = nowMs();
    
    // Write metadata to Firebase
    writeSnapshotMetadataToFirebase(secureUrl, publicId, timestamp);
  }
  
  esp_camera_fb_return(fb);
}

// ===================== Setup =====================

void setup() {
  Serial.begin(115200);
  Serial.println("ESP32-WROVER Snapshot Agent Starting...");
  Serial.println("Device: " + String(DEVICE_ID));
  Serial.println("Organization: " + String(ORGANIZATION_ID));
  
  // Initialize WiFi
  Serial.println("Connecting to WiFi: " + String(ssid));
  WiFi.begin(ssid, password);
  
  int attempts = 0;
  while (WiFi.status() != WL_CONNECTED && attempts < 20) {
    delay(1000);
    Serial.print(".");
    attempts++;
  }
  
  if (WiFi.status() == WL_CONNECTED) {
    wifiConnected = true;
    Serial.println("\\n✅ WiFi connected!");
    Serial.println("IP: " + WiFi.localIP().toString());
  } else {
    Serial.println("\\n❌ WiFi connection failed");
    return;
  }
  
  // Configure time
  configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
  delay(2000);
  
  // Initialize secure client
  secure.setCACert(root_ca);
  
  // Authenticate with Firebase
  if (!authenticateDevice()) {
    Serial.println("❌ Failed to authenticate with Firebase");
    return;
  }
  
  // Initialize camera
  if (!initCamera()) {
    Serial.println("❌ Failed to initialize camera");
    return;
  }
  
  cameraInitialized = true;
  
  Serial.println("✅ Snapshot Agent initialized successfully!");
  Serial.println("Monitoring door status for: closed -> open transitions");
}

// ===================== Main Loop =====================

void loop() {
  if (!wifiConnected || !cameraInitialized) {
    delay(1000);
    return;
  }
  
  // Check WiFi connection
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("⚠️ WiFi disconnected, reconnecting...");
    WiFi.begin(ssid, password);
    int attempts = 0;
    while (WiFi.status() != WL_CONNECTED && attempts < 10) {
      delay(1000);
      attempts++;
    }
    if (WiFi.status() == WL_CONNECTED) {
      wifiConnected = true;
      Serial.println("✅ WiFi reconnected");
    } else {
      wifiConnected = false;
      return;
    }
  }
  
  unsigned long currentTime = millis();
  
  // Poll Firebase for door status
  if (currentTime - lastPollTime >= POLL_INTERVAL_MS) {
    lastPollTime = currentTime;
    
    String currentDoorStatus = getDoorStatus();
    
    if (currentDoorStatus.length() > 0) {
      bool isOpen = (currentDoorStatus == "open");
      
      // Detect transition: closed -> open
      if (!lastDoorWasOpen && isOpen) {
        Serial.println("🚪 Door opened! Capturing snapshot...");
        captureSnapshot();
      }
      
      lastDoorWasOpen = isOpen;
      lastDoorStatus = currentDoorStatus;
    }
  }
  
  delay(DOOR_STATE_CHECK_INTERVAL_MS);
}
''';
  }

  Future<void> _generateAndSaveCode() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isGenerating = true);

    try {
      // Show loading indicator
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 16),
                Text('Generating ESP32 Snapshot Agent code...'),
              ],
            ),
            duration: Duration(seconds: 5),
          ),
        );
      }

      await Future.delayed(const Duration(milliseconds: 800));

      // Generate code
      final code = _generateSnapshotCode();

      // Convert to bytes
      final uint8List = Uint8List.fromList(utf8.encode(code));

      // Save to temp directory
      final tempDir = await getTemporaryDirectory();
      final deviceId = widget.device.id ?? widget.device.serialNo ?? 'device';
      final fileName = '${deviceId}_snapshot_agent.ino';
      final tempFile = File('${tempDir.path}/$fileName');

      await tempFile.writeAsBytes(uint8List);

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();

        // Try to share/save the file
        try {
          await Share.shareXFiles(
            [XFile(tempFile.path)],
            text: 'ESP32 Snapshot Agent Code for ${widget.device.name ?? widget.device.model}',
            subject: 'ESP32 Snapshot Agent Code',
          );
        } catch (e) {
          // Fallback: show success message
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Code generated! File saved to: ${tempFile.path}'),
                action: SnackBarAction(
                  label: 'OK',
                  onPressed: () {},
                ),
              ),
            );
          }
        }

        // Close dialog
        if (mounted) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      print('❌ Error generating snapshot code: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating code: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 700),
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.camera_alt_rounded, color: AppColors.primary, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Setup Snapshot Agent',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Generate ESP32-WROVER-DEV snapshot agent code for ${widget.device.name ?? widget.device.model ?? 'this device'}.',
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _devicePasswordController,
                decoration: InputDecoration(
                  labelText: 'Device Password',
                  hintText: 'Password for device authentication',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureDevicePassword ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _obscureDevicePassword = !_obscureDevicePassword),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                obscureText: _obscureDevicePassword,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Device password is required';
                  }
                  if (value.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _wifiSSIDController,
                decoration: InputDecoration(
                  labelText: 'WiFi SSID',
                  hintText: 'Your WiFi network name',
                  prefixIcon: const Icon(Icons.wifi),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'WiFi SSID is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _wifiPasswordController,
                decoration: InputDecoration(
                  labelText: 'WiFi Password',
                  hintText: 'Your WiFi network password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureWifiPassword ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _obscureWifiPassword = !_obscureWifiPassword),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                obscureText: _obscureWifiPassword,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'WiFi password is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isGenerating ? null : _generateAndSaveCode,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isGenerating
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text(
                          'Generate & Download Code',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Note: Flash this code to an ESP32-WROVER-DEV with OV2640 camera. The device will monitor door status and capture snapshots automatically.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

