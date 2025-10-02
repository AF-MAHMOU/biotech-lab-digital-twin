/*
 * Biotech Lab Digital Twin - Freezer ESP32 Code
 * 
 * This code runs on ESP32 connected to the BINDER UF V 500 Freezer
 * to collect telemetry data and send it to Firebase Realtime Database.
 * 
 * Device: BINDER UF V 500 (E3)
 * Serial No.: 20220000007549
 * UUID: 9xlWS3FcbndS8B9SPrrka3dweD12
 * Password: Freezer!!33
 * 
 * Features:
 * - Ultra-low temperature monitoring (-90°C to -70°C)
 * - Door status monitoring
 * - Service status flags
 * - WiFi connectivity with auto-reconnection
 * - Firebase Realtime Database integration
 * - Deep sleep mode for power saving
 * 
 * Hardware Requirements:
 * - ESP32 development board
 * - Temperature sensor (DS18B20 or PT1000)
 * - Door sensor (magnetic switch)
 * - Status LED
 * - Service button
 * 
 * Author: Biotech Lab Digital Twin Project
 * Version: 1.0
 */

#include <WiFi.h>
#include <FirebaseESP32.h>
#include <ArduinoJson.h>
#include <OneWire.h>
#include <DallasTemperature.h>

// WiFi Configuration
const char* ssid = "YOUR_WIFI_SSID";
const char* password = "YOUR_WIFI_PASSWORD";

// Firebase Configuration
#define FIREBASE_HOST "your-project-id-default-rtdb.firebaseio.com"
#define FIREBASE_AUTH "YOUR_FIREBASE_AUTH_TOKEN"

// Device Configuration - FREEZER SPECIFIC
#define DEVICE_ID "9xlWS3FcbndS8B9SPrrka3dweD12"
#define DEVICE_TYPE "freezer"
#define DEVICE_MODEL "BINDER UF V 500"
#define DEVICE_SERIAL "20220000007549"
#define DEVICE_BUILD_YEAR "2022"

// Freezer-specific temperature range
#define TEMP_MIN -90.0
#define TEMP_MAX -70.0
#define TEMP_NOMINAL -90.0

// Pin Definitions
#define TEMP_SENSOR_PIN 4
#define DOOR_SENSOR_PIN 18
#define STATUS_LED_PIN 2
#define SERVICE_BUTTON_PIN 19
#define ALARM_LED_PIN 21

// Sensor Objects
OneWire oneWire(TEMP_SENSOR_PIN);
DallasTemperature tempSensor(&oneWire);

// Firebase Objects
FirebaseData firebaseData;
FirebaseJson json;

// Global Variables
unsigned long lastDataSend = 0;
unsigned long lastHeartbeat = 0;
unsigned long serviceButtonPressTime = 0;
unsigned long doorOpenStartTime = 0;
bool serviceStatus = false;
bool doorOpen = false;
bool doorAlertSent = false;
bool wifiConnected = false;
int reconnectAttempts = 0;
const int maxReconnectAttempts = 5;

// Data Collection Interval (milliseconds)
const unsigned long DATA_INTERVAL = 30000;  // 30 seconds
const unsigned long HEARTBEAT_INTERVAL = 300000;  // 5 minutes
const unsigned long DOOR_ALERT_DELAY = 60000;  // 1 minute

// Sensor Data Structure
struct FreezerData {
  float temperature;
  bool doorStatus;
  String serviceStatus;
  unsigned long timestamp;
  unsigned long doorOpenDuration;
  float batteryVoltage;
  int wifiRSSI;
};

void setup() {
  Serial.begin(115200);
  Serial.println("BINDER UF V 500 Freezer - ESP32 Starting...");
  
  // Initialize pins
  pinMode(STATUS_LED_PIN, OUTPUT);
  pinMode(ALARM_LED_PIN, OUTPUT);
  pinMode(DOOR_SENSOR_PIN, INPUT_PULLUP);
  pinMode(SERVICE_BUTTON_PIN, INPUT_PULLUP);
  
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
  
  Serial.println("Freezer initialization complete!");
  digitalWrite(STATUS_LED_PIN, HIGH);
  
  // Blink LED to indicate successful startup
  for (int i = 0; i < 3; i++) {
    digitalWrite(STATUS_LED_PIN, HIGH);
    delay(200);
    digitalWrite(STATUS_LED_PIN, LOW);
    delay(200);
  }
}

void loop() {
  // Check WiFi connection
  if (WiFi.status() != WL_CONNECTED) {
    handleWiFiDisconnection();
    return;
  }
  
  // Check service button
  checkServiceButton();
  
  // Check door status
  checkDoorStatus();
  
  // Collect and send data
  if (millis() - lastDataSend >= DATA_INTERVAL) {
    collectAndSendData();
    lastDataSend = millis();
  }
  
  // Send heartbeat
  if (millis() - lastHeartbeat >= HEARTBEAT_INTERVAL) {
    sendHeartbeat();
    lastHeartbeat = millis();
  }
  
  // Small delay to prevent watchdog reset
  delay(100);
}

void initializeSensors() {
  Serial.println("Initializing freezer sensors...");
  
  // Initialize temperature sensor
  tempSensor.begin();
  Serial.println("Temperature sensor initialized");
  
  Serial.println("All freezer sensors initialized");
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
    Serial.println();
    Serial.println("WiFi connected!");
    Serial.print("IP address: ");
    Serial.println(WiFi.localIP());
  } else {
    Serial.println();
    Serial.println("WiFi connection failed!");
    wifiConnected = false;
  }
}

void initializeFirebase() {
  if (!wifiConnected) {
    Serial.println("Cannot initialize Firebase without WiFi");
    return;
  }
  
  Serial.println("Initializing Firebase...");
  Firebase.begin(FIREBASE_HOST, FIREBASE_AUTH);
  Firebase.reconnectWiFi(true);
  
  // Set timeout
  Firebase.setReadTimeout(firebaseData, 1000 * 60);
  Firebase.setwriteSizeLimit(firebaseData, "tiny");
  
  Serial.println("Firebase initialized");
}

void sendDeviceProfile() {
  if (!wifiConnected) return;
  
  Serial.println("Sending freezer device profile...");
  
  json.clear();
  json.set("model", DEVICE_MODEL);
  json.set("type", DEVICE_TYPE);
  json.set("serialNo", DEVICE_SERIAL);
  json.set("buildYear", DEVICE_BUILD_YEAR);
  json.set("lastSeen", millis());
  json.set("firmwareVersion", "1.0");
  json.set("ipAddress", WiFi.localIP().toString());
  json.set("nominalTemp", TEMP_NOMINAL);
  json.set("tempRange", String(TEMP_MIN) + " to " + String(TEMP_MAX) + "°C");
  
  String path = "/devices/" + String(DEVICE_ID) + "/profile";
  
  if (Firebase.setJSON(firebaseData, path, json)) {
    Serial.println("Freezer device profile sent successfully");
  } else {
    Serial.println("Failed to send freezer device profile: " + firebaseData.errorReason());
  }
}

void sendDeviceConfig() {
  if (!wifiConnected) return;
  
  Serial.println("Sending freezer configuration...");
  
  json.clear();
  json.set("t_min", TEMP_MIN);
  json.set("t_max", TEMP_MAX);
  json.set("recoveryTimeout", 300);  // 5 minutes
  json.set("doorAlertDelay", DOOR_ALERT_DELAY / 1000);  // seconds
  json.set("dataInterval", DATA_INTERVAL / 1000);  // seconds
  json.set("updatedAt", millis());
  
  String path = "/configs/" + String(DEVICE_ID);
  
  if (Firebase.setJSON(firebaseData, path, json)) {
    Serial.println("Freezer configuration sent successfully");
  } else {
    Serial.println("Failed to send freezer configuration: " + firebaseData.errorReason());
  }
}

void collectAndSendData() {
  if (!wifiConnected) return;
  
  Serial.println("Collecting freezer sensor data...");
  
  FreezerData data = readFreezerSensors();
  
  // Send live data
  json.clear();
  json.set("timestamp", data.timestamp);
  json.set("temperatureC", data.temperature);
  json.set("doorStatus", data.doorStatus ? "open" : "closed");
  
  if (data.serviceStatus.length() > 0) {
    json.set("serviceStatus", data.serviceStatus);
  }
  
  json.set("doorOpenDuration", data.doorOpenDuration);
  json.set("batteryVoltage", data.batteryVoltage);
  json.set("wifiRSSI", data.wifiRSSI);
  
  String liveDataPath = "/devices/" + String(DEVICE_ID) + "/liveData";
  
  if (Firebase.setJSON(firebaseData, liveDataPath, json)) {
    Serial.println("Freezer live data sent successfully");
  } else {
    Serial.println("Failed to send freezer live data: " + firebaseData.errorReason());
  }
  
  // Send to timeseries (store historical data)
  String timeseriesPath = "/timeseries/" + String(DEVICE_ID) + "/" + String(data.timestamp);
  
  if (Firebase.setJSON(firebaseData, timeseriesPath, json)) {
    Serial.println("Freezer timeseries data sent successfully");
  } else {
    Serial.println("Failed to send freezer timeseries data: " + firebaseData.errorReason());
  }
  
  // Check for alerts
  checkFreezerAlerts(data);
  
  // Print data to serial for debugging
  printFreezerData(data);
}

FreezerData readFreezerSensors() {
  FreezerData data;
  data.timestamp = millis();
  
  // Read temperature
  tempSensor.requestTemperatures();
  data.temperature = tempSensor.getTempCByIndex(0);
  
  // Read door status
  data.doorStatus = !digitalRead(DOOR_SENSOR_PIN);
  
  // Calculate door open duration
  if (data.doorStatus) {
    if (doorOpenStartTime == 0) {
      doorOpenStartTime = millis();
    }
    data.doorOpenDuration = millis() - doorOpenStartTime;
  } else {
    doorOpenStartTime = 0;
    data.doorOpenDuration = 0;
  }
  
  // Set service status
  data.serviceStatus = serviceStatus ? "Service due!" : "";
  
  // Read battery voltage (if connected)
  data.batteryVoltage = analogRead(A0) * (3.3 / 4095.0) * 2;  // Voltage divider
  
  // Read WiFi signal strength
  data.wifiRSSI = WiFi.RSSI();
  
  return data;
}

void checkFreezerAlerts(FreezerData data) {
  bool alertTriggered = false;
  String alertMessage = "";
  String severity = "warning";
  
  // Temperature alerts
  if (data.temperature > TEMP_MAX) {
    alertTriggered = true;
    alertMessage = "Freezer temperature too high: " + String(data.temperature) + "°C (Max: " + String(TEMP_MAX) + "°C)";
    severity = "critical";
    digitalWrite(ALARM_LED_PIN, HIGH);
  } else if (data.temperature < TEMP_MIN) {
    alertTriggered = true;
    alertMessage = "Freezer temperature too low: " + String(data.temperature) + "°C (Min: " + String(TEMP_MIN) + "°C)";
    severity = "critical";
    digitalWrite(ALARM_LED_PIN, HIGH);
  } else {
    digitalWrite(ALARM_LED_PIN, LOW);
  }
  
  // Door open alert
  if (data.doorStatus && data.doorOpenDuration > DOOR_ALERT_DELAY && !doorAlertSent) {
    alertTriggered = true;
    alertMessage = "Freezer door has been open for " + String(data.doorOpenDuration / 1000) + " seconds";
    severity = "warning";
    doorAlertSent = true;
  } else if (!data.doorStatus) {
    doorAlertSent = false;
  }
  
  // Service alert
  if (serviceStatus) {
    alertTriggered = true;
    alertMessage = "Freezer service required";
    severity = "warning";
  }
  
  // Battery low alert
  if (data.batteryVoltage < 3.0 && data.batteryVoltage > 0) {
    alertTriggered = true;
    alertMessage = "Freezer battery low: " + String(data.batteryVoltage) + "V";
    severity = "warning";
  }
  
  if (alertTriggered) {
    sendAlert(alertMessage, severity);
  }
}

void sendAlert(String message, String severity) {
  if (!wifiConnected) return;
  
  json.clear();
  json.set("deviceId", DEVICE_ID);
  json.set("deviceName", DEVICE_MODEL);
  json.set("severity", severity);
  json.set("message", message);
  json.set("ts", millis());
  
  String alertPath = "/alerts/" + String(millis());
  
  if (Firebase.pushJSON(firebaseData, "/alerts", json)) {
    Serial.println("Freezer alert sent: " + message);
  } else {
    Serial.println("Failed to send freezer alert: " + firebaseData.errorReason());
  }
}

void checkServiceButton() {
  if (digitalRead(SERVICE_BUTTON_PIN) == LOW) {
    if (serviceButtonPressTime == 0) {
      serviceButtonPressTime = millis();
    } else if (millis() - serviceButtonPressTime > 2000) {
      // Button held for 2 seconds - toggle service status
      serviceStatus = !serviceStatus;
      serviceButtonPressTime = 0;
      Serial.println("Freezer service status toggled: " + String(serviceStatus ? "ON" : "OFF"));
      
      // Visual feedback
      for (int i = 0; i < 3; i++) {
        digitalWrite(STATUS_LED_PIN, HIGH);
        delay(200);
        digitalWrite(STATUS_LED_PIN, LOW);
        delay(200);
      }
    }
  } else {
    serviceButtonPressTime = 0;
  }
}

void checkDoorStatus() {
  bool currentDoorStatus = !digitalRead(DOOR_SENSOR_PIN);
  
  if (currentDoorStatus != doorOpen) {
    doorOpen = currentDoorStatus;
    Serial.println("Freezer door status changed: " + String(doorOpen ? "OPEN" : "CLOSED"));
    
    if (doorOpen) {
      doorOpenStartTime = millis();
    } else {
      doorOpenStartTime = 0;
      doorAlertSent = false;
    }
  }
}

void sendHeartbeat() {
  if (!wifiConnected) return;
  
  json.clear();
  json.set("timestamp", millis());
  json.set("uptime", millis());
  json.set("freeHeap", ESP.getFreeHeap());
  json.set("wifiRSSI", WiFi.RSSI());
  json.set("temperature", tempSensor.getTempCByIndex(0));
  json.set("doorStatus", !digitalRead(DOOR_SENSOR_PIN));
  json.set("serviceStatus", serviceStatus);
  
  String heartbeatPath = "/devices/" + String(DEVICE_ID) + "/heartbeat";
  
  if (Firebase.setJSON(firebaseData, heartbeatPath, json)) {
    Serial.println("Freezer heartbeat sent");
  } else {
    Serial.println("Failed to send freezer heartbeat: " + firebaseData.errorReason());
  }
}

void handleWiFiDisconnection() {
  wifiConnected = false;
  reconnectAttempts++;
  
  Serial.println("WiFi disconnected. Attempting reconnection...");
  
  if (reconnectAttempts <= maxReconnectAttempts) {
    WiFi.begin(ssid, password);
    
    int attempts = 0;
    while (WiFi.status() != WL_CONNECTED && attempts < 10) {
      delay(1000);
      Serial.print(".");
      attempts++;
    }
    
    if (WiFi.status() == WL_CONNECTED) {
      wifiConnected = true;
      reconnectAttempts = 0;
      Serial.println();
      Serial.println("WiFi reconnected!");
    }
  } else {
    Serial.println("Max reconnection attempts reached. Entering deep sleep...");
    ESP.deepSleep(300000000); // Sleep for 5 minutes
  }
}

void printFreezerData(FreezerData data) {
  Serial.println("=== FREEZER DATA ===");
  Serial.println("Temperature: " + String(data.temperature) + "°C");
  Serial.println("Door: " + String(data.doorStatus ? "OPEN" : "CLOSED"));
  Serial.println("Door Open Duration: " + String(data.doorOpenDuration / 1000) + "s");
  Serial.println("Service: " + data.serviceStatus);
  Serial.println("Battery: " + String(data.batteryVoltage) + "V");
  Serial.println("WiFi RSSI: " + String(data.wifiRSSI) + " dBm");
  Serial.println("Timestamp: " + String(data.timestamp));
  Serial.println("===================");
}
