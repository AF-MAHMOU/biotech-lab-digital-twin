class AlertModel {
  final String id;
  final String deviceId;
  final String deviceName;
  final String severity;
  final String message;
  final DateTime timestamp;
  final String status;
  final String? acknowledgedBy;
  final DateTime? acknowledgedAt;
  final String? resolvedBy;
  final DateTime? resolvedAt;
  final String? source; // 'telemetry', 'logical', or null (for backward compatibility)

  AlertModel({
    required this.id,
    required this.deviceId,
    required this.deviceName,
    required this.severity,
    required this.message,
    required this.timestamp,
    required this.status,
    this.acknowledgedBy,
    this.acknowledgedAt,
    this.resolvedBy,
    this.resolvedAt,
    this.source,
  });

  factory AlertModel.fromMap(String id, Map<String, dynamic> data) {
    // Helper to normalize timestamp (handles both seconds and milliseconds for backward compatibility)
    int _normalizeTimestamp(dynamic raw) {
      if (raw == null) return DateTime.now().millisecondsSinceEpoch;
      final numVal = switch (raw) {
        int v => v,
        double v => v.toInt(),
        String v => int.tryParse(v) ?? 0,
        _ => 0,
      };
      if (numVal == 0) return DateTime.now().millisecondsSinceEpoch;
      
      // If timestamp is too small (< year 2001 in milliseconds), assume it's in seconds
      // Timestamps before year 2001 (946684800000 ms) are likely in seconds
      if (numVal < 946684800000) {
        // Assume seconds, convert to milliseconds
        return numVal * 1000;
      } else {
        // Already in milliseconds
        return numVal;
      }
    }

    return AlertModel(
      id: id,
      deviceId: data['deviceId'] ?? '',
      deviceName: data['deviceName'] ?? '', // This field doesn't exist in Firebase, will be empty
      severity: data['severity'] ?? 'info',
      message: data['message'] ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(_normalizeTimestamp(data['timestamp'])),
      status: data['status'] ?? 'active',
      acknowledgedBy: data['acknowledgedBy'],
      acknowledgedAt: data['acknowledgedAt'] != null 
          ? DateTime.fromMillisecondsSinceEpoch(_normalizeTimestamp(data['acknowledgedAt'])) 
          : null,
      resolvedBy: data['resolvedBy'],
      resolvedAt: data['resolvedAt'] != null 
          ? DateTime.fromMillisecondsSinceEpoch(_normalizeTimestamp(data['resolvedAt'])) 
          : null,
      source: data['source'] as String?, // 'telemetry', 'logical', or null
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'deviceName': deviceName,
      'severity': severity,
      'message': message,
      'timestamp': timestamp.millisecondsSinceEpoch, // Store in milliseconds (consistent format)
      'status': status,
      'acknowledgedBy': acknowledgedBy,
      'acknowledgedAt': acknowledgedAt != null ? acknowledgedAt!.millisecondsSinceEpoch : null,
      'resolvedBy': resolvedBy,
      'resolvedAt': resolvedAt != null ? resolvedAt!.millisecondsSinceEpoch : null,
      'source': source, // Include source field if present
    };
  }

  AlertModel copyWith({
    String? id,
    String? deviceId,
    String? deviceName,
    String? severity,
    String? message,
    DateTime? timestamp,
    String? status,
    String? acknowledgedBy,
    DateTime? acknowledgedAt,
    String? resolvedBy,
    DateTime? resolvedAt,
    String? source,
  }) {
    return AlertModel(
      id: id ?? this.id,
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      severity: severity ?? this.severity,
      message: message ?? this.message,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      acknowledgedBy: acknowledgedBy ?? this.acknowledgedBy,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
      resolvedBy: resolvedBy ?? this.resolvedBy,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      source: source ?? this.source,
    );
  }
}
