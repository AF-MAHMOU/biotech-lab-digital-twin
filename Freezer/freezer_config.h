/*
 * Freezer Configuration Header
 * BINDER UF V 500 (E3) - Ultra-Low Temperature Freezer
 * 
 * Device Specifications:
 * - Model: BINDER UF V 500 (E3)
 * - Serial No.: 20220000007549
 * - Built: 2022
 * - Nominal temp: –90 °C
 * - Power: 230 V / 50 Hz (1.60 kW / 7.0 A)
 * - Refrigeration: R 290 (0.150 kg) + R 170 (0.150 kg)
 * - Max operating pressure: 28 bar
 * - IP Protection: IP20
 * - Safety device class: DIN 12880
 * - Firmware version: 380.02.04
 * 
 * Firebase Account:
 * - UUID: 9xlWS3FcbndS8B9SPrrka3dweD12
 * - Password: Freezer!!33
 */

#ifndef FREEZER_CONFIG_H
#define FREEZER_CONFIG_H

// Device Identification
#define FREEZER_DEVICE_ID "9xlWS3FcbndS8B9SPrrka3dweD12"
#define FREEZER_DEVICE_TYPE "freezer"
#define FREEZER_MODEL "BINDER UF V 500"
#define FREEZER_SERIAL "20220000007549"
#define FREEZER_BUILD_YEAR "2022"

// Temperature Configuration
#define FREEZER_TEMP_MIN -90.0
#define FREEZER_TEMP_MAX -70.0
#define FREEZER_TEMP_NOMINAL -90.0
#define FREEZER_TEMP_TOLERANCE 2.0

// Alert Thresholds
#define FREEZER_TEMP_HIGH_ALERT -70.0
#define FREEZER_TEMP_LOW_ALERT -90.0
#define FREEZER_DOOR_ALERT_DELAY 60000  // 1 minute in milliseconds
#define FREEZER_RECOVERY_TIMEOUT 300    // 5 minutes in seconds

// Data Collection
#define FREEZER_DATA_INTERVAL 30000      // 30 seconds
#define FREEZER_HEARTBEAT_INTERVAL 300000 // 5 minutes
#define FREEZER_MAX_RECONNECT_ATTEMPTS 5

// Hardware Pins
#define FREEZER_TEMP_SENSOR_PIN 4
#define FREEZER_DOOR_SENSOR_PIN 18
#define FREEZER_STATUS_LED_PIN 2
#define FREEZER_SERVICE_BUTTON_PIN 19
#define FREEZER_ALARM_LED_PIN 21
#define FREEZER_BATTERY_MONITOR_PIN A0

// Service Status
#define FREEZER_SERVICE_DUE_MESSAGE "Service due!"
#define FREEZER_SERVICE_OK_MESSAGE ""

// WiFi Configuration (Update these values)
#define FREEZER_WIFI_SSID "YOUR_WIFI_SSID"
#define FREEZER_WIFI_PASSWORD "YOUR_WIFI_PASSWORD"

// Firebase Configuration (Update these values)
#define FREEZER_FIREBASE_HOST "your-project-id-default-rtdb.firebaseio.com"
#define FREEZER_FIREBASE_AUTH "YOUR_FIREBASE_AUTH_TOKEN"

// Power Management
#define FREEZER_BATTERY_LOW_THRESHOLD 3.0
#define FREEZER_DEEP_SLEEP_DURATION 300000000  // 5 minutes in microseconds

// Sensor Configuration
#define FREEZER_TEMP_SENSOR_RESOLUTION 12
#define FREEZER_TEMP_SENSOR_CONVERSION_TIME 750

// Communication
#define FREEZER_SERIAL_BAUD_RATE 115200
#define FREEZER_FIREBASE_TIMEOUT 60000
#define FREEZER_FIREBASE_WRITE_SIZE_LIMIT "tiny"

#endif // FREEZER_CONFIG_H
