/*
 * Freezer Sensor Library
 * BINDER UF V 500 (E3) - Sensor Interface
 * 
 * This library provides sensor interfaces specifically for the freezer:
 * - Temperature monitoring (DS18B20 or PT1000)
 * - Door status monitoring
 * - Battery voltage monitoring
 * - Service status management
 */

#ifndef FREEZER_SENSORS_H
#define FREEZER_SENSORS_H

#include <OneWire.h>
#include <DallasTemperature.h>
#include "freezer_config.h"

class FreezerSensors {
private:
    OneWire oneWire;
    DallasTemperature tempSensor;
    
    // Sensor calibration data
    float tempOffset = 0.0;
    float tempScale = 1.0;
    
    // Door sensor debouncing
    unsigned long lastDoorChange = 0;
    bool lastDoorState = false;
    const unsigned long DOOR_DEBOUNCE_TIME = 50; // 50ms debounce
    
    // Battery monitoring
    float batteryVoltage = 0.0;
    unsigned long lastBatteryRead = 0;
    const unsigned long BATTERY_READ_INTERVAL = 10000; // 10 seconds

public:
    FreezerSensors() : oneWire(FREEZER_TEMP_SENSOR_PIN), tempSensor(&oneWire) {}
    
    void begin() {
        // Initialize temperature sensor
        tempSensor.begin();
        tempSensor.setResolution(FREEZER_TEMP_SENSOR_RESOLUTION);
        
        // Initialize pins
        pinMode(FREEZER_DOOR_SENSOR_PIN, INPUT_PULLUP);
        pinMode(FREEZER_BATTERY_MONITOR_PIN, INPUT);
        
        Serial.println("Freezer sensors initialized");
    }
    
    float readTemperature() {
        tempSensor.requestTemperatures();
        float temp = tempSensor.getTempCByIndex(0);
        
        // Apply calibration
        temp = (temp * tempScale) + tempOffset;
        
        // Validate temperature range
        if (temp < -100.0 || temp > 50.0) {
            Serial.println("Warning: Temperature reading out of range: " + String(temp));
            return -999.0; // Error value
        }
        
        return temp;
    }
    
    bool readDoorStatus() {
        bool currentState = !digitalRead(FREEZER_DOOR_SENSOR_PIN);
        
        // Debounce door sensor
        if (currentState != lastDoorState) {
            if (millis() - lastDoorChange > DOOR_DEBOUNCE_TIME) {
                lastDoorState = currentState;
                lastDoorChange = millis();
                return currentState;
            }
        }
        
        return lastDoorState;
    }
    
    float readBatteryVoltage() {
        if (millis() - lastBatteryRead > BATTERY_READ_INTERVAL) {
            // Read battery voltage with voltage divider
            int rawValue = analogRead(FREEZER_BATTERY_MONITOR_PIN);
            batteryVoltage = rawValue * (3.3 / 4095.0) * 2.0; // Assuming 2:1 voltage divider
            lastBatteryRead = millis();
        }
        
        return batteryVoltage;
    }
    
    int readWiFiRSSI() {
        return WiFi.RSSI();
    }
    
    void calibrateTemperature(float referenceTemp) {
        float measuredTemp = readTemperature();
        if (measuredTemp != -999.0) {
            tempOffset = referenceTemp - measuredTemp;
            Serial.println("Temperature calibrated. Offset: " + String(tempOffset));
        }
    }
    
    void setTemperatureScale(float scale) {
        tempScale = scale;
        Serial.println("Temperature scale set to: " + String(tempScale));
    }
    
    bool isTemperatureValid(float temp) {
        return (temp >= FREEZER_TEMP_MIN - 10.0 && temp <= FREEZER_TEMP_MAX + 10.0);
    }
    
    bool isBatteryLow() {
        return readBatteryVoltage() < FREEZER_BATTERY_LOW_THRESHOLD;
    }
    
    String getSensorStatus() {
        String status = "Sensors: ";
        
        float temp = readTemperature();
        if (isTemperatureValid(temp)) {
            status += "TEMP_OK ";
        } else {
            status += "TEMP_ERROR ";
        }
        
        if (!isBatteryLow()) {
            status += "BATTERY_OK ";
        } else {
            status += "BATTERY_LOW ";
        }
        
        status += "WiFi:" + String(readWiFiRSSI()) + "dBm";
        
        return status;
    }
};

#endif // FREEZER_SENSORS_H
