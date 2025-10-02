# Freezer ESP32 Setup Guide
## BINDER UF V 500 (E3) - Ultra-Low Temperature Freezer

### Device Information
- **Model**: BINDER UF V 500 (E3)
- **Serial No.**: 20220000007549
- **Built**: 2022
- **Nominal temp**: –90 °C
- **Power**: 230 V / 50 Hz (1.60 kW / 7.0 A)
- **Firebase UUID**: 9xlWS3FcbndS8B9SPrrka3dweD12
- **Password**: Freezer!!33

### Hardware Requirements
- ESP32 development board
- Temperature sensor (DS18B20 or PT1000)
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
GPIO 18      | Door sensor (INPUT_PULLUP)
GPIO 2       | Status LED
GPIO 19      | Service button (INPUT_PULLUP)
GPIO 21      | Alarm LED
A0           | Battery voltage monitor
```

### Setup Instructions

1. **Hardware Assembly**
   - Connect temperature sensor to GPIO 4
   - Connect door sensor to GPIO 18 (with pull-up resistor)
   - Connect status LED to GPIO 2
   - Connect service button to GPIO 19 (with pull-up resistor)
   - Connect alarm LED to GPIO 21
   - Connect battery monitor to A0 (with voltage divider)

2. **Software Configuration**
   - Open `esp32_freezer_code.ino` in Arduino IDE
   - Install required libraries:
     - FirebaseESP32
     - ArduinoJson
     - OneWire
     - DallasTemperature
   - Update WiFi credentials in the code
   - Update Firebase configuration
   - Upload code to ESP32

3. **Firebase Setup**
   - Ensure device UUID `9xlWS3FcbndS8B9SPrrka3dweD12` is configured in Firebase
   - Device will automatically create profile and configuration on startup

4. **Testing**
   - Power on ESP32
   - Check serial monitor for initialization messages
   - Verify WiFi connection
   - Confirm Firebase data transmission
   - Test door sensor and service button

### Temperature Monitoring
- **Range**: -90°C to -70°C
- **Alert thresholds**: 
  - Critical: Above -70°C or below -90°C
  - Warning: Outside optimal range
- **Recovery timeout**: 5 minutes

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

### Troubleshooting

**WiFi Issues**
- Check SSID and password
- Verify network accessibility
- Monitor reconnection attempts

**Temperature Sensor Issues**
- Check wiring to GPIO 4
- Verify sensor power (3.3V)
- Check sensor calibration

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
- Battery replacement (if applicable)
- Firmware updates
- Physical cleaning of sensors

### Safety Notes
- Ensure proper electrical isolation
- Use appropriate voltage levels
- Follow lab safety protocols
- Regular equipment inspection
