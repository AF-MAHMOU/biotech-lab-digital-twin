import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:firebase_core/firebase_core.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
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

  /// Sanitize organization ID for use in email domains
  /// Removes/replaces invalid characters (underscores, leading/trailing hyphens)
  /// CRITICAL: Converts to lowercase to match Firebase Auth behavior (emails are case-insensitive but Firebase stores in lowercase)
  String _sanitizeOrgIdForEmail(String orgId) {
    // Convert to lowercase first (Firebase Auth stores emails in lowercase)
    String sanitized = orgId.toLowerCase();
    // Replace underscores with hyphens
    sanitized = sanitized.replaceAll('_', '-');
    // Remove leading and trailing hyphens
    sanitized = sanitized.replaceAll(RegExp(r'^-+|-+$'), '');
    // Replace consecutive hyphens with single hyphen
    sanitized = sanitized.replaceAll(RegExp(r'-+'), '-');
    // If empty after sanitization, use a default
    if (sanitized.isEmpty) {
      sanitized = 'lab';
    }
    return sanitized;
  }

  /// Create Firebase Auth user for snapshot agent device
  Future<String?> _createSnapshotAuthUser(String deviceEmail, String orgId, String deviceId) async {
    print('🔄 Creating Firebase Auth user for snapshot agent: $deviceEmail');
    
    FirebaseApp? deviceApp;
    try {
      // Get the default Firebase app options
      final defaultApp = Firebase.app();
      
      // Create a secondary Firebase app just for device account creation
      // This way, the main app's auth session (admin/owner) is never touched
      deviceApp = await Firebase.initializeApp(
        name: 'snapshotCreator_${DateTime.now().millisecondsSinceEpoch}',
        options: defaultApp.options,
      );
      
      // Get FirebaseAuth instance for the secondary app
      final deviceAuth = FirebaseAuth.instanceFor(app: deviceApp);
      
      // Use same password logic as add_device_wizard
      final devicePassword = _devicePasswordController.text.trim().isNotEmpty 
          ? _devicePasswordController.text.trim() 
          : 'Snapshot123!@#';
      
      // Create device auth account (this won't affect main app's auth)
      try {
        final userCredential = await deviceAuth.createUserWithEmailAndPassword(
          email: deviceEmail,
          password: devicePassword,
        );
        final deviceUid = userCredential.user?.uid;
        print('✅ Snapshot agent auth user created: $deviceUid');
        print('📧 Created with email: $deviceEmail');
        
        // Set display name
        await userCredential.user?.updateDisplayName('${widget.device.name ?? widget.device.model ?? 'Unknown'} Snapshot Agent');
        
        // Return the UID so it can be saved to device profile if needed
        return deviceUid;
      } on FirebaseAuthException catch (e) {
        // If user already exists, try to get the existing user's UID
        if (e.code == 'email-already-in-use') {
          print('⚠️ Snapshot agent user already exists: $deviceEmail');
          try {
            // Try to sign in to get the existing user's UID
            final signInResult = await deviceAuth.signInWithEmailAndPassword(
              email: deviceEmail,
              password: devicePassword,
            );
            final existingUid = signInResult.user?.uid;
            if (existingUid != null) {
              print('✅ Retrieved existing snapshot agent user UID: $existingUid');
              return existingUid;
            }
          } catch (signInError) {
            print('❌ Failed to sign in existing snapshot agent user: $signInError');
          }
        }
        // If user already exists, we already handled it above
        // For other errors, log and return null
        if (e.code != 'email-already-in-use') {
          print('❌ Error creating snapshot agent auth user: ${e.code} - ${e.message}');
          print('❌ Full error: $e');
          print('❌ Attempted email: $deviceEmail');
          
          // Show error to user
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Warning: Failed to create snapshot agent auth account: ${e.message ?? e.code}'),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 5),
              ),
            );
          }
        }
        return null; // Return null if user creation failed and couldn't retrieve existing UID
      } finally {
        // Clean up: sign out from secondary app and delete it
        try {
          await deviceAuth.signOut();
          await deviceApp.delete();
          print('🧹 Secondary Firebase app cleaned up');
        } catch (cleanupError) {
          print('⚠️ Error during cleanup: $cleanupError');
        }
      }
    } catch (e, stackTrace) {
      print('❌ Error with secondary Firebase app: $e');
      print('❌ Stack trace: $stackTrace');
      
      // Show error to user
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Warning: Failed to create snapshot agent auth account'),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 5),
          ),
        );
      }
      
      // Clean up if app was created but something else failed
      if (deviceApp != null) {
        try {
          await deviceApp.delete();
        } catch (_) {
          // Ignore cleanup errors
        }
      }
      
      return null; // Return null on unexpected errors
    }
  }

  String _generateSnapshotCode() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final orgId = authProvider.activeOrgId ?? '';
    final deviceId = widget.device.id ?? widget.device.serialNo ?? 'DEVICE_ID';
    // Use orgId in device email domain for global uniqueness
    // Format: {deviceId}_snapshot@{sanitizedOrgId}.com
    final sanitizedOrgId = _sanitizeOrgIdForEmail(orgId);
    final deviceEmail = orgId.isNotEmpty
        ? '${deviceId}_snapshot@$sanitizedOrgId.com'
        : '${deviceId}_snapshot@lab.local'; // Fallback
    // Use same password logic as add_device_wizard - ensure consistency between auth creation and code generation
    final devicePassword = _devicePasswordController.text.trim().isNotEmpty 
        ? _devicePasswordController.text.trim() 
        : 'Snapshot123!@#';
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

// Camera Model Selection - Uncomment ONE that matches your hardware
// For ESP32-WROVER-KIT with OV2640 camera module:
#define CAMERA_MODEL_WROVER_KIT
// Alternatives (uncomment only one if you have different hardware):
// #define CAMERA_MODEL_AI_THINKER  // For ESP32-CAM (AI Thinker)
// #define CAMERA_MODEL_ESP_EYE     // For ESP-EYE
// #define CAMERA_MODEL_M5STACK_PSRAM
// #define CAMERA_MODEL_M5STACK_V2_PSRAM
// #define CAMERA_MODEL_M5STACK_WIDE
// #define CAMERA_MODEL_M5STACK_ESP32CAM
// #define CAMERA_MODEL_TTGO_T_JOURNAL

// Camera Pin Configuration - Based on selected model
#if defined(CAMERA_MODEL_WROVER_KIT)
// ESP32-WROVER-KIT camera pins (OV2640) - Official pins from CameraWebServer example
#define PWDN_GPIO_NUM    -1
#define RESET_GPIO_NUM   -1
#define XCLK_GPIO_NUM    21
#define SIOD_GPIO_NUM    26
#define SIOC_GPIO_NUM    27
#define Y9_GPIO_NUM      35
#define Y8_GPIO_NUM      34
#define Y7_GPIO_NUM      39
#define Y6_GPIO_NUM      36
#define Y5_GPIO_NUM      19
#define Y4_GPIO_NUM      18
#define Y3_GPIO_NUM       5
#define Y2_GPIO_NUM       4
#define VSYNC_GPIO_NUM   25
#define HREF_GPIO_NUM    23
#define PCLK_GPIO_NUM    22
#elif defined(CAMERA_MODEL_AI_THINKER)
// ESP32-CAM (AI Thinker) pins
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
#elif defined(CAMERA_MODEL_ESP_EYE)
// ESP-EYE pins
#define PWDN_GPIO_NUM    -1
#define RESET_GPIO_NUM   -1
#define XCLK_GPIO_NUM     4
#define SIOD_GPIO_NUM    18
#define SIOC_GPIO_NUM    23
#define Y9_GPIO_NUM      36
#define Y8_GPIO_NUM      37
#define Y7_GPIO_NUM      38
#define Y6_GPIO_NUM      39
#define Y5_GPIO_NUM      35
#define Y4_GPIO_NUM      14
#define Y3_GPIO_NUM      13
#define Y2_GPIO_NUM      34
#define VSYNC_GPIO_NUM    5
#define HREF_GPIO_NUM    27
#define PCLK_GPIO_NUM    25
#else
#error "Camera model not selected! Please uncomment one CAMERA_MODEL_* define above"
#endif

// WiFi Configuration
const char* ssid = "$wifiSSID";
const char* password = "$wifiPassword";

// Firebase Configuration
#define FIREBASE_HOST "${AppConstants.firebaseDatabaseUrl.replaceFirst('https://', '').replaceAll(RegExp(r'/+$'), '')}"
#define FIREBASE_PROJECT_ID "${AppConstants.firebaseProjectId}"
#define FIREBASE_API_KEY "${AppConstants.firebaseApiKey}"

// Device Authentication Credentials
// NOTE: Device email includes orgId prefix for global uniqueness in multi-org structure
#define DEVICE_EMAIL "$deviceEmail"
#define DEVICE_PASSWORD "$devicePassword"

// Device Configuration
#define DEVICE_ID "$deviceId"
#define ORGANIZATION_ID "$orgId"

// Polling Configuration
const unsigned long POLL_INTERVAL_MS = 2000;  // Poll Firebase every 2 seconds
const unsigned long DOOR_STATE_CHECK_INTERVAL_MS = 500;  // Check for door state changes every 500ms

// Cloudinary Configuration
// NOTE: Make sure you have created an UNSIGNED upload preset in Cloudinary Console
// Settings → Upload → Upload presets → Add upload preset
// - Name: device_snapshots (or change CLOUDINARY_UPLOAD_PRESET below)
// - Signing mode: Unsigned
// - Folder: device_snapshots (optional, auto-created if not set)
#define CLOUDINARY_CLOUD_NAME "dmnobzmu5"  // Use same cloud name as Flutter app
#define CLOUDINARY_UPLOAD_PRESET "device_images"  // Use existing preset from Flutter app (or create "device_snapshots")
#define CLOUDINARY_UPLOAD_URL "https://api.cloudinary.com/v1_1/" CLOUDINARY_CLOUD_NAME "/image/upload"

// Camera Configuration
#define PIXFORMAT PIXFORMAT_JPEG
#define FRAMESIZE FRAMESIZE_VGA  // 640x480 - safe for PSRAM
#define JPEG_QUALITY 10  // Lower = smaller file, 10-63 range (10 = good quality, small size)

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

// Firebase authentication functions (copied from add_device_wizard)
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
  uint64_t currentMs = (uint64_t)time(nullptr) * 1000ULL; // Use uint64_t to avoid overflow
  if (idToken.isEmpty() || currentMs >= tokenExpMs) {
    if (refreshToken.isEmpty()) {
      // Token expired or about to expire, or no refresh token - do full sign-in
      return firebaseSignIn();
    } else {
      // Try to refresh
      return refreshIdToken();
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
    if (response.length() >= 2 && response[0] == '"' && response[response.length() - 1] == '"') {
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
  Serial.println("   Image size: " + String(imageLen) + " bytes");
  
  // Build Cloudinary upload URL (without query params - they go in multipart body)
  String uploadUrl = String(CLOUDINARY_UPLOAD_URL);
  
  // Folder structure: device_snapshots/{orgId}/{deviceId}/
  String folderPath = "device_snapshots/" + String(ORGANIZATION_ID) + "/" + String(DEVICE_ID) + "/";
  
  // Generate boundary for multipart/form-data
  String boundary = "----WebKitFormBoundary" + String(millis());
  
  // Ensure secure client is configured (setInsecure should already be called in setup, but ensure it)
  secure.setInsecure();
  
  if (!http.begin(secure, uploadUrl)) {
    Serial.println("❌ Failed to begin HTTP connection to Cloudinary");
    Serial.println("   URL: " + uploadUrl);
    return false;
  }
  
  // Set Content-Type header with boundary
  http.addHeader("Content-Type", "multipart/form-data; boundary=" + boundary);
  http.setTimeout(30000);  // 30 second timeout for image upload
  
  // Build multipart/form-data body
  String body = "";
  
  // Add upload_preset field
  body += "--" + boundary + "\r\n";
  body += "Content-Disposition: form-data; name=\"upload_preset\"\r\n";
  body += "\r\n";
  body += String(CLOUDINARY_UPLOAD_PRESET) + "\r\n";
  
  // Add folder field
  body += "--" + boundary + "\r\n";
  body += "Content-Disposition: form-data; name=\"folder\"\r\n";
  body += "\r\n";
  body += folderPath + "\r\n";
  
  // Add file field
  body += "--" + boundary + "\r\n";
  body += "Content-Disposition: form-data; name=\"file\"; filename=\"snapshot.jpg\"\r\n";
  body += "Content-Type: image/jpeg\r\n";
  body += "\r\n";
  
  // Calculate total body size (body string + image data + closing boundary)
  String closingBoundary = "\r\n--" + boundary + "--\r\n";
  size_t bodyStringLen = body.length();
  size_t totalLen = bodyStringLen + imageLen + closingBoundary.length();
  
  // Allocate buffer for full multipart body
  uint8_t* multipartBody = (uint8_t*)malloc(totalLen);
  if (multipartBody == NULL) {
    Serial.println("❌ Failed to allocate memory for multipart body");
    http.end();
    return false;
  }
  
  // Copy body string
  memcpy(multipartBody, body.c_str(), bodyStringLen);
  
  // Copy image data
  memcpy(multipartBody + bodyStringLen, imageData, imageLen);
  
  // Copy closing boundary
  memcpy(multipartBody + bodyStringLen + imageLen, closingBoundary.c_str(), closingBoundary.length());
  
  Serial.println("   Sending multipart request (" + String(totalLen) + " bytes)...");
  
  int code = http.POST(multipartBody, totalLen);
  String response = http.getString();
  
  // Free allocated memory
  free(multipartBody);
  
  Serial.println("📡 Cloudinary response code: " + String(code));
  
  // Get HTTP error string if code is negative (connection error)
  if (code < 0) {
    Serial.println("❌ Cloudinary upload failed with error code: " + String(code));
    Serial.println("   Error: " + http.errorToString(code));
    http.end();
    return false;
  }
  
  http.end();
  
  if (code != 200) {
    Serial.println("❌ Cloudinary upload failed: " + String(code));
    Serial.println("   Response: " + response);
    return false;
  }
  
  // Parse Cloudinary response
  DynamicJsonDocument doc(2048);
  DeserializationError error = deserializeJson(doc, response);
  
  if (error) {
    Serial.println("❌ Failed to parse Cloudinary response: " + String(error.c_str()));
    Serial.println("   Response: " + response);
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
  config.fb_count = 1;
  config.grab_mode = CAMERA_GRAB_WHEN_EMPTY;
  
  // Camera init
  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    Serial.printf("❌ Camera init failed with error 0x%x\\n", err);
    Serial.println("❌ Camera initialization failed: " + String(esp_err_to_name(err)));
    return false;
  }
  
  // Get camera sensor
  sensor_t * s = esp_camera_sensor_get();
  if (s == NULL) {
    Serial.println("❌ Failed to get camera sensor");
    return false;
  }
  
  Serial.println("✅ Camera initialized successfully");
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
  
  // STEP 1: Set time via NTP FIRST (before any HTTPS calls)
  Serial.println("⏰ Configuring NTP...");
  configTime(0, 0, "pool.ntp.org", "time.nist.gov", "time.google.com");
  
  Serial.print("⏰ Waiting for NTP sync");
  time_t now = time(nullptr);
  int retries = 0;
  const int maxRetries = 50;
  
  while (now < 1577836800 && retries < maxRetries) {  // Wait until after 2020-01-01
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
    struct tm timeinfo;
    localtime_r(&now, &timeinfo);
    char timeStr[64];
    strftime(timeStr, sizeof(timeStr), "%Y-%m-%d %H:%M:%S", &timeinfo);
    Serial.println("✅ NTP Time synced: " + String(now) + " (" + String(timeStr) + ")");
  } else {
    Serial.println("❌ NTP sync failed after " + String(maxRetries) + " retries");
    Serial.println("   Current time value: " + String(now));
    Serial.println("   Device will continue but timestamps may be incorrect");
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

  Future<void> _copyCodeToClipboard() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    try {
      // Generate code
      final code = _generateSnapshotCode();

      // Copy to clipboard
      await Clipboard.setData(ClipboardData(text: code));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 12),
                Expanded(
                  child: Text('ESP32 Snapshot Agent code copied to clipboard!'),
                ),
              ],
            ),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      print('❌ Error copying code to clipboard: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error copying code: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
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
          SnackBar(
            content: Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text('Generating ESP32 Snapshot Agent code...'),
                ),
              ],
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }

      await Future.delayed(const Duration(milliseconds: 800));

      // Create Firebase Auth user for snapshot agent
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final orgId = authProvider.activeOrgId ?? '';
      final snapshotDeviceId = widget.device.id ?? widget.device.serialNo ?? 'DEVICE_ID';
      final sanitizedOrgId = _sanitizeOrgIdForEmail(orgId);
      final deviceEmail = orgId.isNotEmpty
          ? '${snapshotDeviceId}_snapshot@$sanitizedOrgId.com'
          : '${snapshotDeviceId}_snapshot@lab.local';
      
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text('Creating Firebase Auth account for snapshot agent...'),
                ),
              ],
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }

      final authUid = await _createSnapshotAuthUser(deviceEmail, orgId, snapshotDeviceId);
      if (authUid != null) {
        print('✅ Snapshot agent auth user created successfully: $authUid');
      } else {
        print('⚠️ Snapshot agent auth user creation failed or skipped');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text('Generating ESP32 Snapshot Agent code...'),
                ),
              ],
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }

      await Future.delayed(const Duration(milliseconds: 500));

      // Generate code
      final code = _generateSnapshotCode();

      // Convert to bytes
      final uint8List = Uint8List.fromList(utf8.encode(code));

      // Save to temp directory
      final tempDir = await getTemporaryDirectory();
      final fileDeviceId = widget.device.id ?? widget.device.serialNo ?? 'device';
      final fileName = '${fileDeviceId}_snapshot_agent.ino';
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
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isGenerating ? null : _copyCodeToClipboard,
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy Code'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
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
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.download),
                                SizedBox(width: 8),
                                Text(
                                  'Download',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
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

