# 🧪 Biotech Lab Device Testing System

This system allows you to test the Flutter app with realistic device data before setting up the actual ESP32 hardware in the lab.

## 📋 Overview

The testing system simulates two laboratory devices:
- **🧬 Incubator**: BINDER CB 170 (E7) - CO₂ Incubator with O₂ and H₂O Control
- **🧊 Freezer**: BINDER UF V 500 (E3) - Ultra-Low Temperature Freezer

## 🚀 Quick Start

### 1. Install Dependencies
```bash
pip install -r requirements.txt
```

### 2. Start Device Testing Menu
```bash
start_device_testing.bat
```

### 3. Test Flutter App
1. Start device simulators from the menu
2. Run Flutter app: `flutter run -d emulator-5554`
3. Login with owner account
4. Check live device data in the app

## 📁 File Structure

```
Biotech Lab/
├── start_device_testing.bat          # Main testing menu launcher
├── device_testing_menu.py            # Interactive testing menu
├── requirements.txt                  # Python dependencies
├── Incubator/
│   ├── start.bat                     # Incubator simulator launcher
│   ├── device_simulator.py          # Incubator simulation logic
│   ├── incubator_config.h           # Device configuration
│   ├── incubator_sensors.h          # Sensor interface
│   └── Authentication Details.txt   # Device credentials
├── Freezer/
│   ├── start.bat                     # Freezer simulator launcher
│   ├── device_simulator.py          # Freezer simulation logic
│   ├── freezer_config.h             # Device configuration
│   ├── freezer_sensors.h            # Sensor interface
│   └── Authentication Details.txt   # Device credentials
└── Firebase Data/
    └── biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json
```

## 🧬 Incubator Specifications

- **Model**: BINDER CB 170 (E7)
- **Serial**: 20220000001994
- **UUID**: SXL90OgtnvVaySjf0uZAmxDN7503
- **Location**: Lab B
- **Temperature**: 35-38°C (Target: 37°C)
- **Humidity**: 90-98% (Target: 95%)
- **CO₂**: 4.5-5.5% (Target: 5%)
- **O₂**: 19-21% (Target: 20.9%)

## 🧊 Freezer Specifications

- **Model**: BINDER UF V 500 (E3)
- **Serial**: 20220000007549
- **UUID**: 9xlWS3FcbndS8B9SPrrka3dweD12
- **Location**: Lab A
- **Temperature**: -85 to -75°C (Target: -80°C)
- **Service Status**: Service due!

## 🔥 Firebase Data Structure

The simulators send data to Firebase Realtime Database:

```
devices/
├── SXL90OgtnvVaySjf0uZAmxDN7503/     # Incubator
│   ├── liveData/
│   │   ├── temperatureC: 37.0
│   │   ├── humidity: 95.0
│   │   ├── co2: 5.0
│   │   ├── o2: 20.9
│   │   ├── doorStatus: "closed"
│   │   └── status: "online"
│   ├── model: "BINDER CB 170"
│   ├── type: "incubator"
│   ├── serialNo: "20220000001994"
│   └── location: "Lab B"
└── 9xlWS3FcbndS8B9SPrrka3dweD12/     # Freezer
    ├── liveData/
    │   ├── temperatureC: -80.0
    │   ├── doorStatus: "closed"
    │   ├── serviceStatus: "Service due!"
    │   └── status: "online"
    ├── model: "BINDER UF V 500"
    ├── type: "freezer"
    ├── serialNo: "20220000007549"
    └── location: "Lab A"

timeseries/
├── SXL90OgtnvVaySjf0uZAmxDN7503/     # Historical data
└── 9xlWS3FcbndS8B9SPrrka3dweD12/

alerts/                               # System alerts
```

## 🎯 Testing Workflow

### 1. Start Device Simulators
```bash
# Option 1: Use the main menu
start_device_testing.bat

# Option 2: Start individual devices
Incubator/start.bat
Freezer/start.bat
```

### 2. Run Flutter App
```bash
flutter run -d emulator-5554
```

### 3. Test App Features
- **Login**: Use owner account credentials
- **Dashboard**: Check live device data and alerts
- **Devices**: Test device controls and status
- **Logs**: View system logs and alerts
- **Settings**: Test user profile and settings

## 📊 Expected Results

When testing, you should see:

✅ **Bottom Navigation**: 4 tabs (Dashboard, Devices, Logs, Settings)
✅ **Live Data**: Real-time temperature, humidity, CO₂, O₂ readings
✅ **Device Status**: Online/offline indicators
✅ **Alerts**: Occasional system alerts
✅ **Controls**: Temperature/CO₂ adjustment buttons (for Tech+ roles)
✅ **Logs**: System activity logs with timestamps

## 🚨 Troubleshooting

### Python Not Found
```bash
# Install Python 3.7+ from https://python.org
# Make sure to add Python to PATH during installation
```

### Firebase Admin SDK Not Found
```bash
pip install firebase-admin
```

### Firebase Credentials Missing
Ensure the Firebase Admin SDK key is in:
```
Firebase Data/biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json
```

### Flutter App Not Showing Data
1. Check if device simulators are running
2. Verify Firebase connection in simulators
3. Check Flutter app logs for errors
4. Ensure Firebase rules allow read/write access

## 🔧 Customization

### Modify Sensor Ranges
Edit the simulator files to change:
- Temperature ranges
- Humidity ranges
- CO₂/O₂ ranges
- Alert frequency
- Data update intervals

### Add New Devices
1. Create new device folder
2. Copy and modify simulator template
3. Update device configurations
4. Add to testing menu

## 📱 Flutter App Integration

The Flutter app automatically receives data from Firebase:
- **Real-time Updates**: Live data via Firebase streams
- **Historical Data**: Timeseries data for charts
- **Alerts**: Push notifications for critical events
- **Device Management**: Add/remove devices dynamically

## 🎉 Success!

Once everything is working:
1. Device simulators send realistic data to Firebase
2. Flutter app displays live device information
3. Bottom navigation works with all 4 tabs
4. Device controls respond to user input
5. System logs show device activity
6. Alerts appear when thresholds are exceeded

You're now ready to test the complete Biotech Lab Digital Twin system! 🚀
