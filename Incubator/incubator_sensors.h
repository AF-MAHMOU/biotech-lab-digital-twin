/*
 * Incubator Sensor Library
 * BINDER CB 170 (E7) - Sensor Interface
 * 
 * This library provides sensor interfaces specifically for the incubator:
 * - Temperature monitoring (DS18B20 or PT100)
 * - Humidity monitoring (DHT22 or SHT30)
 * - CO₂ concentration monitoring (MH-Z19)
 * - O₂ concentration monitoring
 * - Door status monitoring
 * - Battery voltage monitoring
 * - Service status management
 */

#ifndef INCUBATOR_SENSORS_H
#define INCUBATOR_SENSORS_H

#include <OneWire.h>
#include <DallasTemperature.h>
#include <DHT.h>
#include <Wire.h>
#include <Adafruit_SHT31.h>
#include <SoftwareSerial.h>
#include "incubator_config.h"

class IncubatorSensors {
private:
    OneWire oneWire;
    DallasTemperature tempSensor;
    DHT humiditySensor;
    Adafruit_SHT31 sht31;
    SoftwareSerial co2Serial;
    
    // Sensor calibration data
    float tempOffset = INCUBATOR_TEMP_OFFSET;
    float tempScale = INCUBATOR_TEMP_SCALE;
    float humidityOffset = INCUBATOR_HUMIDITY_OFFSET;
    float humidityScale = INCUBATOR_HUMIDITY_SCALE;
    float co2Offset = INCUBATOR_CO2_OFFSET;
    float co2Scale = INCUBATOR_CO2_SCALE;
    float o2Offset = INCUBATOR_O2_OFFSET;
    float o2Scale = INCUBATOR_O2_SCALE;
    
    // Door sensor debouncing
    unsigned long lastDoorChange = 0;
    bool lastDoorState = false;
    const unsigned long DOOR_DEBOUNCE_TIME = 50; // 50ms debounce
    
    // Battery monitoring
    float batteryVoltage = 0.0;
    unsigned long lastBatteryRead = 0;
    const unsigned long BATTERY_READ_INTERVAL = 10000; // 10 seconds
    
    // CO₂ sensor communication
    byte co2Cmd[9] = {0xFF, 0x01, 0x86, 0x00, 0x00, 0x00, 0x00, 0x00, 0x79};
    byte co2Response[9];

public:
    IncubatorSensors() : 
        oneWire(INCUBATOR_TEMP_SENSOR_PIN), 
        tempSensor(&oneWire),
        humiditySensor(INCUBATOR_HUMIDITY_SENSOR_PIN, INCUBATOR_HUMIDITY_SENSOR_TYPE),
        co2Serial(INCUBATOR_CO2_SENSOR_RX, INCUBATOR_CO2_SENSOR_TX) {}
    
    void begin() {
        // Initialize temperature sensor
        tempSensor.begin();
        tempSensor.setResolution(INCUBATOR_TEMP_SENSOR_RESOLUTION);
        
        // Initialize humidity sensor
        humiditySensor.begin();
        
        // Initialize SHT31 (more accurate humidity)
        if (sht31.begin(INCUBATOR_SHT31_ADDRESS)) {
            Serial.println("SHT31 sensor initialized");
        } else {
            Serial.println("SHT31 sensor not found");
        }
        
        // Initialize CO2 sensor
        co2Serial.begin(INCUBATOR_CO2_SENSOR_BAUD_RATE);
        
        // Initialize pins
        pinMode(INCUBATOR_DOOR_SENSOR_PIN, INPUT_PULLUP);
        pinMode(INCUBATOR_O2_SENSOR_PIN, INPUT);
        pinMode(INCUBATOR_BATTERY_MONITOR_PIN, INPUT);
        
        Serial.println("Incubator sensors initialized");
    }
    
    float readTemperature() {
        tempSensor.requestTemperatures();
        float temp = tempSensor.getTempCByIndex(0);
        
        // Apply calibration
        temp = (temp * tempScale) + tempOffset;
        
        // Validate temperature range
        if (temp < 0.0 || temp > INCUBATOR_MAX_TEMP) {
            Serial.println("Warning: Temperature reading out of range: " + String(temp));
            return -999.0; // Error value
        }
        
        return temp;
    }
    
    float readHumidity() {
        float humidity = humiditySensor.readHumidity();
        
        // Try SHT31 if DHT22 fails or for better accuracy
        if (sht31.begin(INCUBATOR_SHT31_ADDRESS)) {
            float shtHumidity = sht31.readHumidity();
            if (!isnan(shtHumidity)) {
                humidity = shtHumidity;
            }
        }
        
        // Apply calibration
        humidity = (humidity * humidityScale) + humidityOffset;
        
        // Validate humidity range
        if (humidity < 0.0 || humidity > 100.0) {
            Serial.println("Warning: Humidity reading out of range: " + String(humidity));
            return -999.0; // Error value
        }
        
        return humidity;
    }
    
    float readCO2() {
        co2Serial.write(co2Cmd, 9);
        delay(100);
        
        if (co2Serial.available() == 9) {
            co2Serial.readBytes(co2Response, 9);
            
            if (co2Response[0] == 0xFF && co2Response[1] == 0x86) {
                int co2Value = (co2Response[2] << 8) | co2Response[3];
                float co2 = (float)co2Value;
                
                // Apply calibration
                co2 = (co2 * co2Scale) + co2Offset;
                
                // Validate CO2 range
                if (co2 < 0.0 || co2 > 10000.0) {
                    Serial.println("Warning: CO2 reading out of range: " + String(co2));
                    return -999.0; // Error value
                }
                
                return co2;
            }
        }
        
        return -999.0; // Error reading
    }
    
    float readO2() {
        int rawValue = analogRead(INCUBATOR_O2_SENSOR_PIN);
        float voltage = rawValue * (3.3 / 4095.0);
        
        // Convert voltage to O2 percentage (calibrate based on your sensor)
        float o2Percentage = (voltage - 0.1) * 25.0; // Example conversion
        
        // Apply calibration
        o2Percentage = (o2Percentage * o2Scale) + o2Offset;
        
        // Validate O2 range
        if (o2Percentage < 0.0 || o2Percentage > 25.0) {
            Serial.println("Warning: O2 reading out of range: " + String(o2Percentage));
            return -999.0; // Error value
        }
        
        return o2Percentage;
    }
    
    bool readDoorStatus() {
        bool currentState = !digitalRead(INCUBATOR_DOOR_SENSOR_PIN);
        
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
            int rawValue = analogRead(INCUBATOR_BATTERY_MONITOR_PIN);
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
    
    void calibrateHumidity(float referenceHumidity) {
        float measuredHumidity = readHumidity();
        if (measuredHumidity != -999.0) {
            humidityOffset = referenceHumidity - measuredHumidity;
            Serial.println("Humidity calibrated. Offset: " + String(humidityOffset));
        }
    }
    
    void calibrateCO2(float referenceCO2) {
        float measuredCO2 = readCO2();
        if (measuredCO2 != -999.0) {
            co2Offset = referenceCO2 - measuredCO2;
            Serial.println("CO2 calibrated. Offset: " + String(co2Offset));
        }
    }
    
    void calibrateO2(float referenceO2) {
        float measuredO2 = readO2();
        if (measuredO2 != -999.0) {
            o2Offset = referenceO2 - measuredO2;
            Serial.println("O2 calibrated. Offset: " + String(o2Offset));
        }
    }
    
    void setTemperatureScale(float scale) {
        tempScale = scale;
        Serial.println("Temperature scale set to: " + String(tempScale));
    }
    
    void setHumidityScale(float scale) {
        humidityScale = scale;
        Serial.println("Humidity scale set to: " + String(humidityScale));
    }
    
    void setCO2Scale(float scale) {
        co2Scale = scale;
        Serial.println("CO2 scale set to: " + String(co2Scale));
    }
    
    void setO2Scale(float scale) {
        o2Scale = scale;
        Serial.println("O2 scale set to: " + String(o2Scale));
    }
    
    bool isTemperatureValid(float temp) {
        return (temp >= INCUBATOR_TEMP_MIN - 5.0 && temp <= INCUBATOR_TEMP_MAX + 5.0);
    }
    
    bool isHumidityValid(float humidity) {
        return (humidity >= 0.0 && humidity <= 100.0);
    }
    
    bool isCO2Valid(float co2) {
        return (co2 >= 0.0 && co2 <= 10000.0);
    }
    
    bool isO2Valid(float o2) {
        return (o2 >= 0.0 && o2 <= 25.0);
    }
    
    bool isBatteryLow() {
        return readBatteryVoltage() < INCUBATOR_BATTERY_LOW_THRESHOLD;
    }
    
    String getSensorStatus() {
        String status = "Sensors: ";
        
        float temp = readTemperature();
        if (isTemperatureValid(temp)) {
            status += "TEMP_OK ";
        } else {
            status += "TEMP_ERROR ";
        }
        
        float humidity = readHumidity();
        if (isHumidityValid(humidity)) {
            status += "HUMIDITY_OK ";
        } else {
            status += "HUMIDITY_ERROR ";
        }
        
        float co2 = readCO2();
        if (isCO2Valid(co2)) {
            status += "CO2_OK ";
        } else {
            status += "CO2_ERROR ";
        }
        
        float o2 = readO2();
        if (isO2Valid(o2)) {
            status += "O2_OK ";
        } else {
            status += "O2_ERROR ";
        }
        
        if (!isBatteryLow()) {
            status += "BATTERY_OK ";
        } else {
            status += "BATTERY_LOW ";
        }
        
        status += "WiFi:" + String(readWiFiRSSI()) + "dBm";
        
        return status;
    }
    
    void printAllReadings() {
        Serial.println("=== INCUBATOR SENSOR READINGS ===");
        Serial.println("Temperature: " + String(readTemperature()) + "°C");
        Serial.println("Humidity: " + String(readHumidity()) + "%");
        Serial.println("CO2: " + String(readCO2()) + " ppm");
        Serial.println("O2: " + String(readO2()) + "%");
        Serial.println("Door: " + String(readDoorStatus() ? "OPEN" : "CLOSED"));
        Serial.println("Battery: " + String(readBatteryVoltage()) + "V");
        Serial.println("WiFi RSSI: " + String(readWiFiRSSI()) + " dBm");
        Serial.println("==================================");
    }
};

#endif // INCUBATOR_SENSORS_H
