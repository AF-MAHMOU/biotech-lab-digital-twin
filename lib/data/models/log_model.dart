class LogModel {
  final String id;
  final DateTime timestamp;
  final String message;
  final String type;
  final String userId;
  final String userName;
  final String deviceId;

  LogModel({
    required this.id,
    required this.timestamp,
    required this.message,
    required this.type,
    required this.userId,
    required this.userName,
    required this.deviceId,
  });

  factory LogModel.fromMap(Map<String, dynamic> data) {
    return LogModel(
      id: data['id'] ?? '',
      timestamp: data['timestamp'] is DateTime 
          ? data['timestamp'] 
          : DateTime.fromMillisecondsSinceEpoch(data['timestamp'] ?? 0),
      message: data['message'] ?? data['details'] ?? data['action'] ?? '',
      type: data['type'] ?? 'unknown',
      userId: data['userId'] ?? '',
      userName: data['userName'] ?? data['user'] ?? '',
      deviceId: data['deviceId'] ?? data['device'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'message': message,
      'type': type,
      'userId': userId,
      'userName': userName,
      'deviceId': deviceId,
    };
  }

  LogModel copyWith({
    String? id,
    DateTime? timestamp,
    String? message,
    String? type,
    String? userId,
    String? userName,
    String? deviceId,
  }) {
    return LogModel(
      id: id ?? this.id,
      timestamp: timestamp ?? this.timestamp,
      message: message ?? this.message,
      type: type ?? this.type,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      deviceId: deviceId ?? this.deviceId,
    );
  }
}
