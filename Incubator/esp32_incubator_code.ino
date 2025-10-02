/*
 * Biotech Lab Digital Twin - Incubator ESP32 Code
 * 
 * This code runs on ESP32 connected to the BINDER CB 170 Incubator
 * to collect telemetry data and send it to Firebase Realtime Database.
 * 
 * Device: BINDER CB 170 (E7)
 * Serial No.: 20220000001994
 * UUID: SXL90OgtnvVaySjf0uZAmxDN7503
 * Password: Incubator!!33
 * 
 * Features:
 * - Temperature monitoring (up to 180°C)
 * - Humidity monitoring
 * - CO₂ concentration monitoring
 * - O₂ concentration monitoring
 * - Door status monitoring
 * - Service status flags
 * - WiFi connectivity with auto-reconnection
 * - Firebase Realtime Database integration
 * 
 * Hardware Requirements:
 * - ESP32 development board
 * - Temperature sensor (DS18B20 or PT100)
 * - Humidity sensor (DHT22 or SHT30)
 * - CO₂ sensor (MH-Z19 or similar)
 * - O₂ sensor (optional)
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
#include <DHT.h>
#include <Wire.h>
#include <Adafruit_SHT31.h>
#include <SoftwareSerial.h>

// WiFi Configuration
const char* ssid = "YOUR_WIFI_SSID";
const char* password = "YOUR_WIFI_PASSWORD";

// Firebase Configuration
#define FIREBASE_HOST "your-project-id-default-rtdb.firebaseio.com"
#define FIREBASE_AUTH "YOUR_FIREBASE_AUTH_TOKEN"

// Device Configuration - INCUBATOR SPECIFIC
#define DEVICE_ID "SXL90OgtnvVaySjf0uZAmxDN7503"
#define DEVICE_TYPE "incubator"
#define DEVICE_MODEL "BINDER CB 170"
#define DEVICE_SERIAL "20220000001994"
#define DEVICE_BUILD_YEAR "2022"

// Incubator-specific ranges
#define TEMP_MIN 35.0
#define TEMP_MAX 40.0
#define HUMIDITY_MIN 80.0
#define HUMIDITY_MAX 95.0
#define CO2_MIN 5.0
#define CO2_MAX 10.0
#define O2_MIN 18.0
#define O2_MAX 21.0

// Pin Definitions
#define TEMP_SENSOR_PIN 4
#define HUMIDITY_SENSOR_PIN 5
#define CO2_SENSOR_RX 16
#define CO2_SENSOR_TX 17
#define O2_SENSOR_PIN A0
#define DOOR_SENSOR_PIN 18
#define STATUS_LED_PIN 2
#define SERVICE_BUTTON_PIN 19
#define ALARM_LED_PIN 21

// Sensor Objects
OneWire oneWire(TEMP_SENSOR_PIN);
DallasTemperature tempSensor(&oneWire);
DHT humiditySensor(HUMIDITY_SENSOR_PIN, DHT22);
Adafruit_SHT31 sht31 = Adafruit_SHT31();
SoftwareSerial co2Serial(CO2_SENSOR_RX, CO2_SENSOR_TX);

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
struct IncubatorData {
  float temperature;
  float humidity;
  float co2;
  float o2;
  bool doorStatus;
  String serviceStatus;
  unsigned long timestamp;
  unsigned long doorOpenDuration;
  float batteryVoltage;
  int wifiRSSI;
};

void setup() {
  Serial.begin(115200);
  Serial.println("BINDER CB 170 Incubator - ESP32 Starting...");
  
  // Initialize pins
  pinMode(STATUS_LED_PIN, OUTPUT);
  pinMode(ALARM_LED_PIN, OUTPUT);
  pinMode(DOOR_SENSOR_PIN, INPUT_PULLUP);
  pinMode(SERVICE_BUTTON_PIN, INPUT_PULLUP);
  pinMode(O2_SENSOR_PIN, INPUT);
  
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
  
  Serial.println("Incubator initialization complete!");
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
  Serial.println("Initializing incubator sensors...");
  
  // Initialize temperature sensor
  tempSensor.begin();
  Serial.println("Temperature sensor initialized");
  
  // Initialize humidity sensor
  humiditySensor.begin();
  Serial.println("Humidity sensor initialized");
  
  // Initialize SHT31 (more accurate humidity)
  if (sht31.begin(0x44)) {
    Serial.println("SHT31 sensor initialized");
  } else {
    Serial.println("SHT31 sensor not found");
  }
  
  // Initialize CO2 sensor
  co2Serial.begin(9600);
  Serial.println("CO2 sensor initialized");
  
  Serial.println("All incubator sensors initialized");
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
  
  Serial.println("Sending incubator device profile...");
  
  json.clear();
  json.set("model", DEVICE_MODEL);
  json.set("type", DEVICE_TYPE);
  json.set("serialNo", DEVICE_SERIAL);
  json.set("buildYear", DEVICE_BUILD_YEAR);
  json.set("lastSeen", millis());
  json.set("firmwareVersion", "1.0");
  json.set("ipAddress", WiFi.localIP().toString());
  json.set("maxTemp", 180.0);
  json.set("features", "CO2, O2, H2O control");
  json.set("macAddress", "00-0C-D8-0C-8A-E4");
  
  String path = "/devices/" + String(DEVICE_ID) + "/profile";
  
  if (Firebase.setJSON(firebaseData, path, json)) {
    Serial.println("Incubator device profile sent successfully");
  } else {
    Serial.println("Failed to send incubator device profile: " + firebaseData.errorReason());
  }
}

void sendDeviceConfig() {
  if (!wifiConnected) return;
  
  Serial.println("Sending incubator configuration...");
  
  json.clear();
  json.set("t_min", TEMP_MIN);
  json.set("t_max", TEMP_MAX);
  json.set("h_min", HUMIDITY_MIN);
  json.set("h_max", HUMIDITY_MAX);
  json.set("co2_min", CO2_MIN);
  json.set("co2_max", CO2_MAX);
  json.set("o2_min", O2_MIN);
  json.set("o2_max", O2_MAX);
  json.set("recoveryTimeout", 300);  // 5 minutes
  json.set("doorAlertDelay", DOOR_ALERT_DELAY / 1000);  // seconds
  json.set("dataInterval", DATA_INTERVAL / 1000);  // seconds
  json.set("updatedAt", millis());
  
  String path = "/configs/" + String(DEVICE_ID);
  
  if (Firebase.setJSON(firebaseData, path, json)) {
    Serial.println("Incubator configuration sent successfully");
  } else {
    Serial.println("Failed to send incubator configuration: " + firebaseData.errorReason());
  }
}

void collectAndSendData() {
  if (!wifiConnected) return;
  
  Serial.println("Collecting incubator sensor data...");
  
  IncubatorData data = readIncubatorSensors();
  
  // Send live data
  json.clear();
  json.set("timestamp", data.timestamp);
  json.set("temperatureC", data.temperature);
  json.set("humidity", data.humidity);
  json.set("co2", data.co2);
  json.set("o2", data.o2);
  json.set("doorStatus", data.doorStatus ? "open" : "closed");
  
  if (data.serviceStatus.length() > 0) {
    json.set("serviceStatus", data.serviceStatus);
  }
  
  json.set("doorOpenDuration", data.doorOpenDuration);
  json.set("batteryVoltage", data.batteryVoltage);
  json.set("wifiRSSI", data.wifiRSSI);
  
  String liveDataPath = "/devices/" + String(DEVICE_ID) + "/liveData";
  
  if (Firebase.setJSON(firebaseData, liveDataPath, json)) {
    Serial.println("Incubator live data sent successfully");
  } else {
    Serial.println("Failed to send incubator live data: " + firebaseData.errorReason());
  }
  
  // Send to timeseries (store historical data)
  String timeseriesPath = "/timeseries/" + String(DEVICE_ID) + "/" + String(data.timestamp);
  
  if (Firebase.setJSON(firebaseData, timeseriesPath, json)) {
    Serial.println("Incubator timeseries data sent successfully");
  } else {
    Serial.println("Failed to send incubator timeseries data: " + firebaseData.errorReason());
  }
  
  // Check for alerts
  checkIncubatorAlerts(data);
  
  // Print data to serial for debugging
  printIncubatorData(data);
}

IncubatorData readIncubatorSensors() {
  IncubatorData data;
  data.timestamp = millis();
  
  // Read temperature
  tempSensor.requestTemperatures();
  data.temperature = tempSensor.getTempCByIndex(0);
  
  // Read humidity (DHT22)
  data.humidity = humiditySensor.readHumidity();
  
  // Read humidity from SHT31 (more accurate)
  if (sht31.begin(0x44)) {
    float shtHumidity = sht31.readHumidity();
    if (!isnan(shtHumidity)) {
      data.humidity = shtHumidity;
    }
  }
  
  // Read CO2
  data.co2 = readCO2();
  
  // Read O2
  data.o2 = readO2();
  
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

float readCO2() {
  // MH-Z19 CO2 sensor reading
  byte cmd[9] = {0xFF, 0x01, 0x86, 0x00, 0x00, 0x00, 0x00, 0x00, 0x79};
  byte response[9];
  
  co2Serial.write(cmd, 9);
  delay(100);
  
  if (co2Serial.available() == 9) {
    co2Serial.readBytes(response, 9);
    
    if (response[0] == 0xFF && response[1] == 0x86) {
      int co2Value = (response[2] << 8) | response[3];
      return co2Value;
    }
  }
  
  return -1; // Error reading
}

float readO2() {
  // Read O2 sensor (analog input)
  int rawValue = analogRead(O2_SENSOR_PIN);
  float voltage = rawValue * (3.3 / 4095.0);
  
  // Convert voltage to O2 percentage (calibrate based on your sensor)
  float o2Percentage = (voltage - 0.1) * 25.0; // Example conversion
  
  if (o2Percentage < 0 || o2Percentage > 25) {
    return -1; // Error reading
  }
  
  return o2Percentage;
}

void checkIncubatorAlerts(IncubatorData data) {
  bool alertTriggered = false;
  String alertMessage = "";
  String severity = "warning";
  
  // Temperature alerts
  if (data.temperature < TEMP_MIN) {
    alertTriggered = true;
    alertMessage = "Incubator temperature too low: " + String(data.temperature) + "°C (Min: " + String(TEMP_MIN) + "°C)";
    severity = "critical";
    digitalWrite(ALARM_LED_PIN, HIGH);
  } else if (data.temperature > TEMP_MAX) {
    alertTriggered = true;
    alertMessage = "Incubator temperature too high: " + String(data.temperature) + "°C (Max: " + String(TEMP_MAX) + "°C)";
    severity = "critical";
    digitalWrite(ALARM_LED_PIN, HIGH);
  } else {
    digitalWrite(ALARM_LED_PIN, LOW);
  }
  
  // Humidity alerts
  if (data.humidity >= 0 && (data.humidity < HUMIDITY_MIN || data.humidity > HUMIDITY_MAX)) {
    alertTriggered = true;
    alertMessage = "Incubator humidity out of range: " + String(data.humidity) + "% (Range: " + String(HUMIDITY_MIN) + "-" + String(HUMIDITY_MAX) + "%)";
    severity = "warning";
  }
  
  // CO2 alerts
  if (data.co2 >= 0 && (data.co2 < CO2_MIN || data.co2 > CO2_MAX)) {
    alertTriggered = true;
    alertMessage = "Incubator CO2 out of range: " + String(data.co2) + "% (Range: " + String(CO2_MIN) + "-" + String(CO2_MAX) + "%)";
    severity = "warning";
  }
  
  // O2 alerts
  if (data.o2 >= 0 && (data.o2 < O2_MIN || data.o2 > O2_MAX)) {
    alertTriggered = true;
    alertMessage = "Incubator O2 out of range: " + String(data.o2) + "% (Range: " + String(O2_MIN) + "-" + String(O2_MAX) + "%)";
    severity = "warning";
  }
  
  // Door open alert
  if (data.doorStatus && data.doorOpenDuration > DOOR_ALERT_DELAY && !doorAlertSent) {
    alertTriggered = true;
    alertMessage = "Incubator door has been open for " + String(data.doorOpenDuration / 1000) + " seconds";
    severity = "warning";
    doorAlertSent = true;
  } else if (!data.doorStatus) {
    doorAlertSent = false;
  }
  
  // Service alert
  if (serviceStatus) {
    alertTriggered = true;
    alertMessage = "Incubator service required";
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
    Serial.println("Incubator alert sent: " + message);
  } else {
    Serial.println("Failed to send incubator alert: " + firebaseData.errorReason());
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
      Serial.println("Incubator service status toggled: " + String(serviceStatus ? "ON" : "OFF"));
      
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
    Serial.println("Incubator door status changed: " + String(doorOpen ? "OPEN" : "CLOSED"));
    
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
  json.set("humidity", humiditySensor.readHumidity());
  json.set("co2", readCO2());
  json.set("o2", readO2());
  json.set("doorStatus", !digitalRead(DOOR_SENSOR_PIN));
  json.set("serviceStatus", serviceStatus);
  
  String heartbeatPath = "/devices/" + String(DEVICE_ID) + "/heartbeat";
  
  if (Firebase.setJSON(firebaseData, heartbeatPath, json)) {
    Serial.println("Incubator heartbeat sent");
  } else {
    Serial.println("Failed to send incubator heartbeat: " + firebaseData.errorReason());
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

void printIncubatorData(IncubatorData data) {
  Serial.println("=== INCUBATOR DATA ===");
  Serial.println("Temperature: " + String(data.temperature) + "°C");
  Serial.println("Humidity: " + String(data.humidity) + "%");
  Serial.println("CO2: " + String(data.co2) + " ppm");
  Serial.println("O2: " + String(data.o2) + "%");
  Serial.println("Door: " + String(data.doorStatus ? "OPEN" : "CLOSED"));
  Serial.println("Door Open Duration: " + String(data.doorOpenDuration / 1000) + "s");
  Serial.println("Service: " + data.serviceStatus);
  Serial.println("Battery: " + String(data.batteryVoltage) + "V");
  Serial.println("WiFi RSSI: " + String(data.wifiRSSI) + " dBm");
  Serial.println("Timestamp: " + String(data.timestamp));
  Serial.println("=====================");
}
