class ChatMessage {
  final String id;
  final String organizationId;
  final String userId;
  final String userName;
  final String message;
  final DateTime timestamp;
  final String? userEmail;
  final bool isSystem;

  ChatMessage({
    required this.id,
    required this.organizationId,
    required this.userId,
    required this.userName,
    required this.message,
    required this.timestamp,
    this.userEmail,
    this.isSystem = false,
  });

  factory ChatMessage.fromMap(Map<String, dynamic> map, String id) {
    return ChatMessage(
      id: id,
      organizationId: map['organizationId'] ?? '',
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? '',
      message: map['message'] ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] ?? 0),
      userEmail: map['userEmail'],
      isSystem: map['isSystem'] ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'organizationId': organizationId,
      'userId': userId,
      'userName': userName,
      'message': message,
      'timestamp': timestamp.millisecondsSinceEpoch,
      if (userEmail != null) 'userEmail': userEmail,
      'isSystem': isSystem,
    };
  }

  ChatMessage copyWith({
    String? id,
    String? organizationId,
    String? userId,
    String? userName,
    String? message,
    DateTime? timestamp,
    String? userEmail,
    bool? isSystem,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      organizationId: organizationId ?? this.organizationId,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      message: message ?? this.message,
      timestamp: timestamp ?? this.timestamp,
      userEmail: userEmail ?? this.userEmail,
      isSystem: isSystem ?? this.isSystem,
    );
  }
}

