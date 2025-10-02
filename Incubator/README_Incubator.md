# Incubator ESP32 Setup Guide
## BINDER CB 170 (E7) - CO₂ Incubator with O₂ and H₂O Control

### Device Information
- **Model**: BINDER CB 170 (E7)
- **Serial No.**: 20220000001994
- **Built**: 2022
- **Nominal temp**: up to 180°C
- **Power**: 200–230 V / 50–60 Hz
- **Features**: CO₂, O₂, H₂O control
- **MAC Address**: 00-0C-D8-0C-8A-E4
- **Firebase UUID**: SXL90OgtnvVaySjf0uZAmxDN7503
- **Password**: Incubator!!33

### Hardware Requirements
- ESP32 development board
- Temperature sensor (DS18B20 or PT100)
- Humidity sensor (DHT22 or SHT30)
- CO₂ sensor (MH-Z19 or similar)
- O₂ sensor (analog or digital)
- Door sensor (magnetic switch)
- Status LED
- Service button
- Alarm LED
- Battery monitor (optional)

### Pin Configuration
```
ESP32 Pin    | Component
-------------|----------
GPIO 4       | Temperature sensor (DS18B20)
GPIO 5       | Humidity sensor (DHT22)
GPIO 16      | CO₂ sensor RX
GPIO 17      | CO₂ sensor TX
A0           | O₂ sensor (analog)
GPIO 18      | Door sensor (INPUT_PULLUP)
GPIO 2       | Status LED
GPIO 19      | Service button (INPUT_PULLUP)
GPIO 21      | Alarm LED
A1           | Battery voltage monitor
```

### Setup Instructions

1. **Hardware Assembly**
   - Connect temperature sensor to GPIO 4
   - Connect humidity sensor to GPIO 5
   - Connect CO₂ sensor RX/TX to GPIO 16/17
   - Connect O₂ sensor to A0
   - Connect door sensor to GPIO 18 (with pull-up resistor)
   - Connect status LED to GPIO 2
   - Connect service button to GPIO 19 (with pull-up resistor)
   - Connect alarm LED to GPIO 21
   - Connect battery monitor to A1 (with voltage divider)

2. **Software Configuration**
   - Open `esp32_incubator_code.ino` in Arduino IDE
   - Install required libraries:
     - FirebaseESP32
     - ArduinoJson
     - OneWire
     - DallasTemperature
     - DHT sensor library
     - Adafruit SHT31
     - SoftwareSerial
   - Update WiFi credentials in the code
   - Update Firebase configuration
   - Upload code to ESP32

3. **Firebase Setup**
   - Ensure device UUID `SXL90OgtnvVaySjf0uZAmxDN7503` is configured in Firebase
   - Device will automatically create profile and configuration on startup

4. **Testing**
   - Power on ESP32
   - Check serial monitor for initialization messages
   - Verify WiFi connection
   - Confirm Firebase data transmission
   - Test all sensors individually
   - Test door sensor and service button

### Sensor Monitoring

#### Temperature
- **Range**: 35°C to 40°C
- **Nominal**: 37°C
- **Alert thresholds**: 
  - Critical: Below 35°C or above 40°C
  - Warning: Outside optimal range

#### Humidity
- **Range**: 80% to 95%
- **Nominal**: 90%
- **Alert thresholds**: 
  - Warning: Below 80% or above 95%

#### CO₂ Concentration
- **Range**: 5% to 10%
- **Nominal**: 7.5%
- **Alert thresholds**: 
  - Warning: Below 5% or above 10%

#### O₂ Concentration
- **Range**: 18% to 21%
- **Nominal**: 19.5%
- **Alert thresholds**: 
  - Warning: Below 18% or above 21%

### Door Monitoring
- **Alert delay**: 1 minute after door opens
- **Status**: Open/Closed
- **Duration tracking**: Continuous monitoring

### Service Management
- **Manual toggle**: Hold service button for 2 seconds
- **Status**: "Service due!" when active
- **Visual feedback**: LED blinking pattern

### Power Management
- **Battery monitoring**: Optional voltage divider
- **Low battery alert**: Below 3.0V
- **Deep sleep**: 5 minutes after max reconnection attempts

### Sensor Calibration

#### Temperature Calibration
```cpp
// Call this method with a known reference temperature
incubatorSensors.calibrateTemperature(37.0);
```

#### Humidity Calibration
```cpp
// Call this method with a known reference humidity
incubatorSensors.calibrateHumidity(90.0);
```

#### CO₂ Calibration
```cpp
// Call this method with a known reference CO₂ concentration
incubatorSensors.calibrateCO2(7.5);
```

#### O₂ Calibration
```cpp
// Call this method with a known reference O₂ concentration
incubatorSensors.calibrateO2(19.5);
```

### Troubleshooting

**WiFi Issues**
- Check SSID and password
- Verify network accessibility
- Monitor reconnection attempts

**Temperature Sensor Issues**
- Check wiring to GPIO 4
- Verify sensor power (3.3V)
- Check sensor calibration

**Humidity Sensor Issues**
- Check wiring to GPIO 5
- Verify DHT22 power (3.3V)
- Check SHT31 I2C connection
- Verify sensor calibration

**CO₂ Sensor Issues**
- Check RX/TX wiring to GPIO 16/17
- Verify sensor power (5V)
- Check serial communication
- Monitor sensor response

**O₂ Sensor Issues**
- Check analog wiring to A0
- Verify sensor power
- Check voltage conversion
- Calibrate sensor readings

**Firebase Issues**
- Verify Firebase host URL
- Check authentication token
- Monitor Firebase rules

**Door Sensor Issues**
- Check wiring to GPIO 18
- Verify pull-up resistor
- Test magnetic switch

### Maintenance
- Regular sensor calibration
- CO₂ sensor zero calibration
- O₂ sensor calibration
- Battery replacement (if applicable)
- Firmware updates
- Physical cleaning of sensors

### Safety Notes
- Ensure proper electrical isolation
- Use appropriate voltage levels
- Follow lab safety protocols
- Regular equipment inspection
- CO₂ sensor requires periodic calibration
- O₂ sensor may require replacement over time

### Network Configuration
- **Ethernet**: Available (MAC: 00-0C-D8-0C-8A-E4)
- **WiFi**: ESP32 built-in
- **IP Configuration**: DHCP or static
- **Firebase**: HTTPS communication
