# Device Snapshot System Documentation

## Overview

The Device Snapshot System enables ESP32-CAM modules (specifically ESP32-WROVER) to capture and store images when certain events occur (e.g., door opening). Images are uploaded to Cloudinary and metadata is stored in Firebase Realtime Database.

---

## Contract Specification

### Cloudinary Response → DeviceSnapshot Mapping

When ESP32 successfully uploads an image to Cloudinary, it receives a JSON response. The ESP32 must extract **only these fields**:

#### ✅ REQUIRED Fields

1. **`secure_url`** → `snapshot.url`
   ```json
   "secure_url": "https://res.cloudinary.com/dq7x1olym/image/upload/v1735233123/abc123.jpg"
   ```
   - Used for displaying images in the app
   - HTTPS-enabled
   - Can be transformed by modifying the URL

2. **`public_id`** → `snapshot.publicId`
   ```json
   "public_id": "device_snapshots/org123/device456/abc123"
   ```
   - Required for transformations (blur faces, crop, resize)
   - Required for deletion
   - Stable identifier (unlike full URL)

3. **Device-generated timestamp** → `snapshot.timestamp`
   ```json
   "timestamp": 1766775481000
   ```
   - **IMPORTANT**: Use device-side timestamp, NOT Cloudinary's `created_at`
   - Must be epoch milliseconds
   - Generated on ESP32 before upload

#### ✅ OPTIONAL Fields (for future use)

4. **`bytes`** (file size)
   ```json
   "bytes": 153842
   ```

5. **`width` / `height`**
   ```json
   "width": 800,
   "height": 600
   ```

#### ❌ DO NOT Extract (not needed)

- `signature`
- `etag`
- `version`
- `resource_type`
- `asset_id`
- `api_key`
- Any transformation metadata

---

## Canonical Snapshot Object

This is the **exact object** stored in Firebase:

```dart
DeviceSnapshot {
  url: string;          // Cloudinary secure_url
  publicId: string;     // Cloudinary public_id
  timestamp: number;    // epoch ms (device-generated)
}
```

### Example

```json
{
  "url": "https://res.cloudinary.com/dq7x1olym/image/upload/v1735233123/abc123.jpg",
  "publicId": "device_snapshots/org123/device456/abc123",
  "timestamp": 1766775481000
}
```

---

## Firebase Realtime Database Structure

### Path Structure

```
/organizations/{orgId}/devices/{deviceId}/snapshots/{timestamp}
```

### Example Path

```
/organizations/-GIU_MIGRATION_202501/devices/ESP32_DEVICE_001/snapshots/1766775481000
```

### Convenience Node

For quick access to the most recent snapshot:

```
/organizations/{orgId}/devices/{deviceId}/latestSnapshot
```

This node is automatically updated when new snapshots are saved.

---

## ESP32 Integration Guide

### Step 1: Capture Image

When trigger condition is met (e.g., door opens):

```cpp
// 1. Capture image from camera
camera_fb_t * fb = esp_camera_fb_get();
if (!fb) {
    Serial.println("Camera capture failed");
    return;
}
```

### Step 2: Upload to Cloudinary

```cpp
// 2. Upload to Cloudinary
// (Use your Cloudinary upload function)
String cloudinaryResponse = uploadToCloudinary(fb->buf, fb->len);
```

### Step 3: Parse Cloudinary Response

```cpp
// 3. Parse JSON response
DynamicJsonDocument doc(2048);
deserializeJson(doc, cloudinaryResponse);

// Extract ONLY required fields
String secureUrl = doc["secure_url"];
String publicId = doc["public_id"];
unsigned long timestamp = millis(); // Or use RTC timestamp
```

### Step 4: Save to Firebase

```cpp
// 4. Construct snapshot object
FirebaseJson snapshot;
snapshot.set("url", secureUrl);
snapshot.set("publicId", publicId);
snapshot.set("timestamp", timestamp);

// 5. Save to Firebase
String path = "/organizations/" + orgId + "/devices/" + deviceId + "/snapshots/" + String(timestamp);
Firebase.RTDB.set(&fbdo, path.c_str(), &snapshot);

// 6. Update latestSnapshot convenience node
String latestPath = "/organizations/" + orgId + "/devices/" + deviceId + "/latestSnapshot";
Firebase.RTDB.set(&fbdo, latestPath.c_str(), &snapshot);
```

### Complete ESP32 Example

```cpp
void captureAndUploadSnapshot() {
  // 1. Capture image
  camera_fb_t * fb = esp_camera_fb_get();
  if (!fb) {
    Serial.println("Camera capture failed");
    return;
  }

  // 2. Upload to Cloudinary
  String response = uploadToCloudinary(fb->buf, fb->len);
  esp_camera_fb_return(fb); // Free memory

  // 3. Parse response
  DynamicJsonDocument doc(2048);
  deserializeJson(doc, response);
  
  String secureUrl = doc["secure_url"].as<String>();
  String publicId = doc["public_id"].as<String>();
  unsigned long timestamp = getDeviceTimestamp(); // Your timestamp function

  // 4. Save to Firebase
  FirebaseJson snapshot;
  snapshot.set("url", secureUrl);
  snapshot.set("publicId", publicId);
  snapshot.set("timestamp", timestamp);

  String orgId = getOrganizationId(); // From device config
  String deviceId = getDeviceId(); // From device config
  
  // Save to snapshots collection
  String path = "/organizations/" + orgId + "/devices/" + deviceId + 
                "/snapshots/" + String(timestamp);
  Firebase.RTDB.set(&fbdo, path.c_str(), &snapshot);

  // Update latest snapshot
  String latestPath = "/organizations/" + orgId + "/devices/" + deviceId + 
                      "/latestSnapshot";
  Firebase.RTDB.set(&fbdo, latestPath.c_str(), &snapshot);
}
```

---

## Flutter App Integration

### DeviceSnapshot Model

The app includes a `DeviceSnapshot` model that matches the contract:

```dart
final snapshot = DeviceSnapshot(
  url: 'https://res.cloudinary.com/.../image.jpg',
  publicId: 'device_snapshots/org123/device456/abc123',
  timestamp: 1766775481000,
);
```

### RTDBSource Methods

#### Get All Snapshots

```dart
final rtdbSource = RTDBSource(organizationId: orgId);
final snapshots = await rtdbSource.getSnapshots(deviceId);
// Returns List<DeviceSnapshot> sorted by timestamp (newest first)
```

#### Get Latest Snapshot

```dart
final latest = await rtdbSource.getLatestSnapshot(deviceId);
// Returns DeviceSnapshot? (null if no snapshots)
```

#### Real-Time Streams

```dart
// Stream of all snapshots (updates in real-time)
final stream = rtdbSource.getSnapshotsStream(deviceId);

stream.listen((snapshots) {
  // Update UI when snapshots change
});

// Stream of latest snapshot only
final latestStream = rtdbSource.getLatestSnapshotStream(deviceId);
```

#### Save Snapshot (for ESP32 or testing)

```dart
final snapshot = DeviceSnapshot(
  url: cloudinaryUrl,
  publicId: cloudinaryPublicId,
  timestamp: DateTime.now().millisecondsSinceEpoch,
);

await rtdbSource.saveSnapshot(deviceId, snapshot);
```

#### Delete Snapshots

```dart
// Delete specific snapshot
await rtdbSource.deleteSnapshot(deviceId, timestamp);

// Delete all snapshots for device
await rtdbSource.deleteAllSnapshots(deviceId);
```

---

## Image Transformations

The `DeviceSnapshot` model includes helper methods for Cloudinary transformations:

### Face Blur (Privacy)

```dart
// Get blurred version (for privacy/face blurring)
String blurredUrl = snapshot.getBlurredUrl(blurStrength: 800);
// Returns: https://.../upload/e_blur_faces:800/.../image.jpg
```

### Resize

```dart
// Get resized version
String resizedUrl = snapshot.getResizedUrl(
  width: 800,
  height: 600,
  crop: 'fill', // 'fill', 'fit', 'scale', 'crop'
);
```

### Thumbnail

```dart
// Get thumbnail (small version for gallery)
String thumbnailUrl = snapshot.getThumbnailUrl(size: 200);
```

### URL Manipulation

All transformations work by modifying the Cloudinary URL:
- Original: `.../upload/v1735233123/abc123.jpg`
- Blurred: `.../upload/e_blur_faces:800/v1735233123/abc123.jpg`
- Resized: `.../upload/w_800,h_600,c_fill/v1735233123/abc123.jpg`

---

## Use Cases

### 1. Door-Triggered Snapshots

When door sensor detects "open":
1. ESP32 captures image
2. Uploads to Cloudinary
3. Saves metadata to Firebase
4. App displays image in device detail screen

### 2. Scheduled Snapshots

Periodic captures (e.g., every hour):
- ESP32 runs on timer
- Captures and uploads on schedule
- All snapshots stored with timestamps

### 3. Motion Detection

Trigger on motion:
- ESP32-CAM motion detection
- Capture when motion detected
- Upload and save automatically

### 4. Before/After Maintenance

Manual capture during maintenance:
- Technician triggers snapshot
- Links to maintenance record
- Visual documentation

---

## Implementation Status

### ✅ Completed

- [x] `DeviceSnapshot` model (matches contract exactly)
- [x] RTDBSource snapshot methods
- [x] Real-time streams for snapshots
- [x] Image transformation helpers (blur, resize, thumbnail)
- [x] Firebase security rules support
- [x] Documentation

### 🔄 In Progress / Future

- [ ] ESP32-CAM firmware integration
- [ ] Cloudinary upload function on ESP32
- [ ] Door-triggered capture logic
- [ ] UI components for displaying snapshots
- [ ] Snapshot gallery in device detail screen
- [ ] Snapshot deletion UI
- [ ] Face blur toggle in settings

---

## Security Considerations

### Firebase Security Rules

Snapshots follow organization-scoped rules:
- Users can only access snapshots for devices in their organizations
- Only authenticated users can read snapshots
- ESP32 devices can write snapshots using device auth
- Owners/Admins can delete snapshots

### Privacy

- Face blur transformation available for privacy
- Snapshots can be deleted by authorized users
- Access controlled by organization membership

---

## Cloudinary Configuration

### Upload Preset

Configure a Cloudinary upload preset for ESP32:
- **Folder**: `device_snapshots/{orgId}/{deviceId}/`
- **Public ID**: Auto-generated or custom
- **Format**: JPEG (optimized for size)
- **Quality**: 80-85% (balance quality/size)
- **Transformations**: Optional resize on upload

### Example Upload Preset Settings

```
Folder: device_snapshots/{orgId}/{deviceId}/
Format: auto
Quality: auto:good
Transformation: w_800,c_limit (max width 800px)
```

---

## Testing

### Manual Test (via Flutter App)

```dart
// Test saving a snapshot
final testSnapshot = DeviceSnapshot(
  url: 'https://res.cloudinary.com/test/image.jpg',
  publicId: 'device_snapshots/test/device123/test123',
  timestamp: DateTime.now().millisecondsSinceEpoch,
);

await rtdbSource.saveSnapshot('test-device-id', testSnapshot);

// Verify it was saved
final latest = await rtdbSource.getLatestSnapshot('test-device-id');
print('Latest snapshot: ${latest?.url}');
```

### ESP32 Testing

1. Flash ESP32 with snapshot capture code
2. Trigger door open event (or manual trigger)
3. Verify image uploads to Cloudinary
4. Check Firebase for snapshot entry
5. Verify app displays snapshot correctly

---

## Troubleshooting

### ESP32 Issues

**Problem**: Image not uploading to Cloudinary
- Check WiFi connection
- Verify Cloudinary credentials
- Check image size (may be too large)
- Verify Cloudinary upload preset exists

**Problem**: Firebase write fails
- Verify device authentication
- Check Firebase security rules
- Verify organization ID and device ID are correct
- Check network connectivity

### App Issues

**Problem**: Snapshots not appearing in app
- Check organization ID is set correctly
- Verify device ID matches ESP32
- Check Firebase connection
- Verify security rules allow reading

**Problem**: Images not loading
- Verify Cloudinary URL is accessible
- Check network connectivity
- Verify URL format is correct
- Check for CORS issues (shouldn't be with Cloudinary)

---

## Next Steps

1. **ESP32 Firmware**: Implement Cloudinary upload and Firebase save
2. **UI Components**: Create snapshot gallery widget
3. **Device Detail Screen**: Add snapshot section
4. **Settings**: Add snapshot configuration options
5. **Testing**: Test with real ESP32-CAM hardware
6. **Documentation**: Update user documentation

---

**Last Updated**: January 2025  
**Contract Version**: 1.0  
**Status**: Ready for ESP32 Integration

