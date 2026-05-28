# 🧬 Biotech Lab Digital Twin App

A comprehensive Flutter application for real-time monitoring and management of laboratory equipment, featuring IoT device integration, predictive maintenance, and role-based access control.

## 📱 Features

### 🔐 Authentication & Security
- **Multi-role Authentication**: Owner, Admin, Tech, and Viewer roles
- **Auto-login**: Remember Me functionality with secure credential storage
- **Password Recovery**: Firebase-powered email reset
- **Role-based Access Control**: Different permissions for different user types

### 📊 Real-time Monitoring
- **Live Device Status**: Real-time temperature, humidity, pressure, and gas levels
- **Interactive Charts**: 24-hour, 7-day, and 30-day performance metrics
- **Device-specific Metrics**: 
  - **Incubator**: Temperature (°C/°F), Humidity (%), CO₂ (%), O₂ (%), Battery (%)
  - **Freezer**: Temperature (°C/°F), Pressure (bar), Battery (%), Refrigerant Level
- **Status Tracking**: Online/offline detection with last seen timestamps

### 🚨 Smart Alert System
- **Critical Alerts**: Push notifications with custom sound and vibration
- **Background Monitoring**: Continuous monitoring even when app is closed
- **Alert Management**: View, acknowledge, and track alert history
- **Customizable Notifications**: Enable/disable alerts per user preference

### 🎛️ Device Control
- **Remote Control**: Adjust temperature and other parameters (role-dependent)
- **Live Data Display**: Real-time sensor readings
- **Device Configuration**: Settings and maintenance schedules
- **Health Metrics**: Battery level, door status, service requirements

### 📈 Analytics & Reporting
- **Performance Tracking**: Historical data analysis
- **Export Functionality**: Data export capabilities
- **System Logs**: Comprehensive activity logging
- **Maintenance Scheduling**: Predictive maintenance alerts

## 🏗️ Architecture

### Clean Architecture Implementation
```
lib/
├── core/           # Core utilities, constants, and configurations
├── data/           # Data layer (models, sources, repositories)
├── domain/         # Business logic and entities
├── state/          # State management (Provider pattern)
├── services/       # External services and utilities
└── ui/             # User interface components
    ├── screens/    # Application screens
    └── widgets/    # Reusable UI components
```

### Technology Stack
- **Frontend**: Flutter (Dart)
- **Backend**: Firebase (Authentication, Realtime Database, Cloud Messaging)
- **State Management**: Provider
- **Charts**: fl_chart
- **Notifications**: flutter_local_notifications
- **Storage**: shared_preferences

## 🚀 Getting Started

Before publishing publicly, follow `docs/PUBLIC_RELEASE_CHECKLIST.md`.

### Prerequisites
- Flutter SDK (3.0+)
- Dart SDK (3.0+)
- Android Studio / VS Code
- Firebase project setup

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/AF-MAHMOU/biotech-lab-app.git
   cd biotech-lab-app
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Environment Configuration**
   - Copy `.env.example` and fill your project-specific values.
   - Set Firebase values through `--dart-define` when running/building the app.
   - Keep Firebase service account JSON and mobile Firebase config files local only.

4. **Run the application**
   ```bash
   flutter run \
     --dart-define=FIREBASE_API_KEY=... \
     --dart-define=FIREBASE_AUTH_DOMAIN=... \
     --dart-define=FIREBASE_DATABASE_URL=... \
     --dart-define=FIREBASE_PROJECT_ID=... \
     --dart-define=FIREBASE_STORAGE_BUCKET=... \
     --dart-define=FIREBASE_MESSAGING_SENDER_ID=... \
     --dart-define=FIREBASE_APP_ID=... \
     --dart-define=FIREBASE_MEASUREMENT_ID=... \
     --dart-define=CLOUD_FUNCTIONS_BASE_URL=... \
     --dart-define=ADMIN_SERVICE_ACCOUNT_EMAIL=...
   ```

### Building for Production

**Android APK**
```bash
flutter build apk --release
```

**Android App Bundle (AAB)**
```bash
flutter build appbundle --release
```

## 🔧 Configuration

### Firebase Setup
1. Create a new Firebase project.
2. Enable Authentication (Email/Password), Realtime Database, and Cloud Messaging.
3. Configure your security rules.
4. Pass all Firebase values through `--dart-define` (no hardcoded credentials in source).
5. For CI jobs/functions, use repository secrets and environment variables only.

### IoT Device Integration
The app connects to IoT devices through Firebase Realtime Database, supporting real-time data streaming from laboratory equipment. Devices send telemetry data including temperature, humidity, pressure, gas levels, and battery status.

### Notification Setup
- Custom notification sound: `android/app/src/main/res/raw/alert_sound.mp3`
- Background monitoring service for continuous alert checking
- Customizable notification preferences

## 👥 User Roles

### 🔑 Owner
- Full system access
- User management
- Device configuration
- All monitoring and control features

### 👨‍💼 Admin
- Device monitoring and control
- User management (limited)
- System configuration
- Alert management

### 🔧 Tech
- Device monitoring and control
- Maintenance operations
- Limited user management
- Alert acknowledgment

### 👀 Viewer
- Read-only access
- Device monitoring only
- Alert viewing
- No control capabilities


### Dashboard
- Real-time device status
- System alerts overview
- Performance metrics
- Quick access to all features

### Device Detail
- Live sensor readings
- Interactive performance charts
- Device controls (role-dependent)
- Maintenance information

### Alerts & Logs
- Comprehensive alert history
- System activity logs
- Filtering and search capabilities
- Alert acknowledgment

## 🔒 Security

### Data Protection
- Secrets and environment-specific values are injected at runtime/build-time
- Sensitive files are excluded from version control
- Firebase security rules implemented
- Role-based access control
- Secure credential storage

### Privacy
- No personal data collection beyond authentication
- Local storage for user preferences
- Encrypted communication with Firebase

## 🐛 Troubleshooting

### Common Issues

**Build Errors**
- Ensure Flutter SDK is up to date
- Run `flutter clean` and `flutter pub get`
- Check Firebase configuration

**Authentication Issues**
- Verify Firebase project settings
- Check internet connectivity
- Ensure proper API keys

**Notification Issues**
- Check notification permissions
- Verify Firebase Cloud Messaging setup
- Test with device simulators

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request


## 🔧 IoT Device Requirements

### Supported Device Types
- **Incubators**: Temperature, humidity, CO₂, O₂, battery monitoring
- **Freezers**: Temperature, pressure, refrigerant level, battery monitoring
- **General Lab Equipment**: Custom sensor integration support

### Data Format
Devices should send JSON data to Firebase Realtime Database in the following structure:
```json
{
  "timestamp": 1640995200000,
  "temperatureC": 25.5,
  "temperatureF": 77.9,
  "humidity": 65.2,
  "pressure": 1.2,
  "co2": 0.04,
  "o2": 20.9,
  "batteryLevel": 85.0,
  "doorStatus": "closed",
  "serviceStatus": "OK"
}
```

### Firebase Database Structure
```
your-project-id/
├── devices/
│   ├── {deviceId}/
│   │   ├── name: "Incubator"
│   │   ├── model: "Model XYZ"
│   │   ├── location: "Lab Room A"
│   │   └── liveData: {current sensor readings}
└── timeseries/
    └── {deviceId}/
        └── {pushId}/
            └── {sensor data with timestamp}
```

### Real-time Features
- **Live Data Streaming**: Continuous updates from IoT devices
- **Alert Generation**: Automatic alerts for critical conditions
- **Historical Data**: 24-hour, 7-day, and 30-day data retention
- **Device Status**: Online/offline detection with last seen timestamps
- **Background Monitoring**: Continuous monitoring even when app is closed

## 🗺️ Roadmap

### Upcoming Features
- [ ] Advanced analytics dashboard
- [ ] Machine learning predictions
- [ ] Multi-language support
- [ ] Offline mode capabilities
- [ ] Enhanced reporting features
- [ ] Integration with external lab systems

---

**Built with ❤️ for the Biotech Lab Digital Twin Project**
