# ESP32-WROVER-DEV Snapshot Agent

## Overview

This firmware implements a **snapshot-only auxiliary device** that monitors device state from Firebase cloud and captures visual evidence upon state transitions (e.g., door opening).

**Key Concept**: The snapshot subsystem is implemented as a decoupled auxiliary device that reacts to cloud state changes instead of local hardware signals.

## Hardware

- **Board**: ESP32-WROVER-DEV (ESP32-WROVER-E module)
- **Camera**: OV2640 (connected via native FFC connector)
- **PSRAM**: Available (enables VGA JPEG capture)

## Features

- ✅ WiFi connectivity with auto-reconnection
- ✅ Firebase Authentication (device email/password)
- ✅ Cloud-based door status polling
- ✅ State transition detection (closed → open)
- ✅ JPEG snapshot capture (OV2640)
- ✅ Cloudinary image upload
- ✅ Firebase metadata storage
- ❌ **No sensors** (reads state from cloud only)
- ❌ **No alerts** (alerting handled by main ESP32)
- ❌ **No business logic** (minimal PoC design)

## Configuration

Before uploading, configure these constants in the code:

```cpp
// WiFi
const char* ssid = "Your_WiFi_SSID";
const char* password = "Your_WiFi_Password";

// Device Authentication (must match Firebase Auth account)
#define DEVICE_EMAIL "snapshot_agent@lab.local"
#define DEVICE_PASSWORD "Device123!@#"

// Device to Monitor
#define DEVICE_ID "20220000007549"  // The device to monitor
#define ORGANIZATION_ID "-GIU_MIGRATION_202501"  // Organization ID

// Cloudinary
#define CLOUDINARY_CLOUD_NAME "your-cloud-name"
#define CLOUDINARY_UPLOAD_PRESET "device_snapshots"  // Unsigned preset name
```

## How It Works

### 1. **Initialization**
- Initialize camera (OV2640)
- Connect to WiFi
- Sync NTP time
- Authenticate with Firebase

### 2. **Polling Loop**
- Polls Firebase every 2 seconds: `/organizations/{orgId}/devices/{deviceId}/liveData/doorStatus`
- Detects state transition: `closed` → `open`

### 3. **Snapshot Capture**
When door opens:
1. Capture one JPEG frame (VGA, 640x480)
2. Upload image to Cloudinary (unsigned preset)
3. Extract `secure_url` and `public_id` from response
4. Write metadata to Firebase: `/organizations/{orgId}/devices/{deviceId}/snapshots/{timestamp}`

### 4. **Metadata Structure**

Firebase metadata (matches DeviceSnapshot contract):
```json
{
  "url": "https://res.cloudinary.com/.../image.jpg",
  "publicId": "device_snapshots/org123/device456/abc123",
  "timestamp": 1766775481000,
  "deviceId": "20220000007549",
  "organizationId": "-GIU_MIGRATION_202501",
  "trigger": "door_open",
  "source": "esp32_snapshot_agent"
}
```

## Firebase Paths

All paths are organization-scoped:
- **Door Status Poll**: `/organizations/{orgId}/devices/{deviceId}/liveData/doorStatus.json`
- **Snapshot Metadata**: `/organizations/{orgId}/devices/{deviceId}/snapshots/{timestamp}.json`
- **Latest Snapshot**: `/organizations/{orgId}/devices/{deviceId}/latestSnapshot.json`

## Cloudinary Configuration

### Required Upload Preset

Create an **unsigned upload preset** in Cloudinary:
- **Name**: `device_snapshots` (or update `CLOUDINARY_UPLOAD_PRESET`)
- **Folder**: `device_snapshots/{orgId}/{deviceId}/` (auto-created)
- **Format**: `auto`
- **Quality**: `auto:good`
- **Transformation**: Optional (e.g., `w_800,c_limit` for max width)

### Response Handling

The firmware extracts **only**:
- `secure_url` → stored as `url`
- `public_id` → stored as `publicId`

All other Cloudinary response fields are ignored.

## Architecture Benefits

### Separation of Concerns
- **Main ESP32**: Handles sensors, alerts, telemetry
- **Snapshot ESP32**: Handles visual evidence only

### Cloud-Driven
- No local hardware wiring needed
- State changes detected from cloud
- Multiple snapshot agents can monitor same device

### Minimal Footprint
- Single responsibility (snapshot capture)
- No retry logic or recovery mechanisms
- Bachelor thesis PoC simplicity

## Setup Instructions

1. **Create Firebase Auth Account**
   - Email: `snapshot_agent@lab.local` (or your choice)
   - Password: Set in firmware
   - This account will authenticate to Firebase RTDB

2. **Configure Cloudinary**
   - Create unsigned upload preset
   - Note preset name and cloud name
   - Update constants in firmware

3. **Update Configuration**
   - WiFi credentials
   - Device ID to monitor
   - Organization ID
   - Firebase auth credentials
   - Cloudinary settings

4. **Flash Firmware**
   - Select board: ESP32-WROVER-DEV
   - Upload code
   - Monitor Serial output (115200 baud)

5. **Verify**
   - Check Serial monitor for initialization
   - Trigger door open on monitored device
   - Verify snapshot appears in Firebase

## Serial Output

The device provides detailed Serial output:
```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📸 ESP32-WROVER-DEV Snapshot Agent
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Device ID: 20220000007549
Organization ID: -GIU_MIGRATION_202501
Polling interval: 2000 ms
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

📷 Initializing camera...
✅ Camera ready

📡 Connecting to WiFi...
✅ WiFi connected!
   IP: 192.168.1.100

⏰ Configuring NTP...
✅ NTP Time synced: 2025-01-27 10:30:00

🔐 Authenticating with Firebase...
✅ Firebase authentication successful

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✅ Snapshot agent ready!
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Monitoring door status for: 20220000007549
Waiting for door open transition...
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

🚪 Door status transition detected: CLOSED → OPEN
📸 Triggering snapshot capture...
📸 Capturing snapshot...
✅ Snapshot captured: 45678 bytes, 640x480
☁️ Uploading to Cloudinary...
✅ Image uploaded successfully
✅ Snapshot metadata saved to Firebase
✅ Snapshot workflow completed successfully!
```

## Troubleshooting

### Camera Initialization Fails
- Check OV2640 connection
- Verify PSRAM is enabled in Arduino IDE
- Check camera pin definitions

### WiFi Connection Fails
- Verify SSID and password
- Check signal strength
- Ensure 2.4GHz WiFi (ESP32 doesn't support 5GHz)

### Firebase Authentication Fails
- Verify device email exists in Firebase Auth
- Check password matches
- Verify Firebase API key is correct

### Door Status Not Detected
- Verify device ID is correct
- Check organization ID matches
- Ensure main ESP32 is writing door status
- Check Firebase security rules allow reading

### Cloudinary Upload Fails
- Verify upload preset exists and is unsigned
- Check cloud name is correct
- Verify network connectivity
- Check image size (may be too large)

## Future Enhancements (Optional)

- Face blur transformation on upload
- Scheduled snapshots (periodic captures)
- Motion detection triggers
- Multiple trigger types (not just door open)
- Alert-snapshot correlation
- Image compression optimization

## Notes for Thesis

**Architecture Justification**:
> "The snapshot subsystem is implemented as a decoupled auxiliary device that reacts to cloud state changes instead of local hardware signals. This design provides clear separation of concerns, allowing independent deployment and scaling of visual monitoring capabilities."

**Future Work**:
> "Due to time constraints, advanced image processing (face anonymization), signed uploads, and alert-snapshot correlation were defined as future work. The implemented snapshot subsystem already supports seamless extension without firmware modification."

---

**Version**: 1.0  
**Status**: Proof of Concept  
**Compatible with**: DeviceSnapshot contract v1.0

