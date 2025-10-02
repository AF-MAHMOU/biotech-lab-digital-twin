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
  });

  factory AlertModel.fromMap(String id, Map<String, dynamic> data) {
    return AlertModel(
      id: id,
      deviceId: data['deviceId'] ?? '',
      deviceName: data['deviceName'] ?? '', // This field doesn't exist in Firebase, will be empty
      severity: data['severity'] ?? 'info',
      message: data['message'] ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(data['timestamp'] ?? 0), // Firebase uses 'timestamp' not 'ts'
      status: data['status'] ?? 'active',
      acknowledgedBy: data['acknowledgedBy'],
      acknowledgedAt: data['acknowledgedAt'] != null 
          ? DateTime.fromMillisecondsSinceEpoch(data['acknowledgedAt']) 
          : null,
      resolvedBy: data['resolvedBy'],
      resolvedAt: data['resolvedAt'] != null 
          ? DateTime.fromMillisecondsSinceEpoch(data['resolvedAt']) 
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'deviceName': deviceName,
      'severity': severity,
      'message': message,
      'timestamp': timestamp.millisecondsSinceEpoch, // Firebase uses 'timestamp' not 'ts'
      'status': status,
      'acknowledgedBy': acknowledgedBy,
      'acknowledgedAt': acknowledgedAt?.millisecondsSinceEpoch,
      'resolvedBy': resolvedBy,
      'resolvedAt': resolvedAt?.millisecondsSinceEpoch,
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
    );
  }
}
