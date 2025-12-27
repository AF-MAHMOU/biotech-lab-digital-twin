/// Device Snapshot Model
/// 
/// Represents a snapshot/image captured from an ESP32-CAM module.
/// Follows the Cloudinary response contract:
/// - url: Cloudinary secure_url (HTTPS)
/// - publicId: Cloudinary public_id (for transformations/deletion)
/// - timestamp: Device-generated epoch milliseconds
class DeviceSnapshot {
  /// Cloudinary secure URL (HTTPS)
  /// Example: "https://res.cloudinary.com/dq7x1olym/image/upload/v1735233123/abc123.jpg"
  final String url;

  /// Cloudinary public ID
  /// Example: "device_snapshots/org123/device456/abc123"
  /// Required for transformations and deletion
  final String publicId;

  /// Device-generated timestamp in epoch milliseconds
  /// Example: 1766775481000
  final int timestamp;

  DeviceSnapshot({
    required this.url,
    required this.publicId,
    required this.timestamp,
  });

  /// Create from Firebase Realtime Database map
  factory DeviceSnapshot.fromMap(Map<String, dynamic> map) {
    return DeviceSnapshot(
      url: map['url'] as String? ?? '',
      publicId: map['publicId'] as String? ?? '',
      timestamp: map['timestamp'] as int? ?? 0,
    );
  }

  /// Convert to Firebase Realtime Database map
  Map<String, dynamic> toMap() {
    return {
      'url': url,
      'publicId': publicId,
      'timestamp': timestamp,
    };
  }

  /// Get DateTime from timestamp
  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(timestamp);

  /// Get a blurred version of the URL (for privacy/face blurring)
  /// 
  /// Example transformation:
  /// Original: https://res.cloudinary.com/dq7x1olym/image/upload/v1735233123/abc123.jpg
  /// Blurred: https://res.cloudinary.com/dq7x1olym/image/upload/e_blur_faces:800/v1735233123/abc123.jpg
  /// 
  /// [blurStrength] - Blur intensity (default: 800, range: 1-2000)
  String getBlurredUrl({int blurStrength = 800}) {
    if (url.contains('/upload/')) {
      return url.replaceFirst('/upload/', '/upload/e_blur_faces:$blurStrength/');
    }
    return url;
  }

  /// Get a resized version of the URL
  /// 
  /// [width] - Target width in pixels (optional)
  /// [height] - Target height in pixels (optional)
  /// [crop] - Crop mode: 'fill', 'fit', 'scale', 'crop' (default: 'fill')
  String getResizedUrl({int? width, int? height, String crop = 'fill'}) {
    if (!url.contains('/upload/')) {
      return url;
    }

    final transformations = <String>[];
    
    if (width != null || height != null) {
      final size = width != null && height != null
          ? 'w_$width,h_$height,c_$crop'
          : width != null
              ? 'w_$width,c_$crop'
              : 'h_$height,c_$crop';
      transformations.add(size);
    }

    if (transformations.isEmpty) {
      return url;
    }

    final transformString = transformations.join(',');
    return url.replaceFirst('/upload/', '/upload/$transformString/');
  }

  /// Get a thumbnail URL (small version for gallery views)
  /// 
  /// [size] - Thumbnail size in pixels (default: 200)
  String getThumbnailUrl({int size = 200}) {
    return getResizedUrl(width: size, height: size, crop: 'fill');
  }

  @override
  String toString() {
    return 'DeviceSnapshot(url: $url, publicId: $publicId, timestamp: $timestamp)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeviceSnapshot &&
        other.url == url &&
        other.publicId == publicId &&
        other.timestamp == timestamp;
  }

  @override
  int get hashCode => url.hashCode ^ publicId.hashCode ^ timestamp.hashCode;
}

