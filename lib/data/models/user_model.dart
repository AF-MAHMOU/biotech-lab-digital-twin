class UserModel {
  final String uid;
  final String email;
  final String displayName;
  final String role;
  final DateTime createdAt;
  final DateTime lastLogin;

  UserModel({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    required this.createdAt,
    required this.lastLogin,
  });

  factory UserModel.fromMap(Map<String, dynamic> map, String uid) {
    return UserModel(
      uid: uid,
      email: map['email'] ?? '',
      displayName: map['displayName'] ?? '',
      role: map['role'] ?? 'viewer',
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] ?? 0),
      lastLogin: DateTime.fromMillisecondsSinceEpoch(map['lastLogin'] ?? 0),
    );
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      uid: json['uid'] ?? '',
      email: json['email'] ?? '',
      displayName: json['displayName'] ?? '',
      role: json['role'] ?? 'viewer',
      createdAt: json['createdAt'] is String 
          ? DateTime.parse(json['createdAt'])
          : DateTime.fromMillisecondsSinceEpoch(json['createdAt'] ?? 0),
      lastLogin: json['lastSignIn'] is String 
          ? DateTime.parse(json['lastSignIn'])
          : DateTime.fromMillisecondsSinceEpoch(json['lastSignIn'] ?? 0),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'displayName': displayName,
      'role': role,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'lastLogin': lastLogin.millisecondsSinceEpoch,
    };
  }

  UserModel copyWith({
    String? uid,
    String? email,
    String? displayName,
    String? role,
    DateTime? createdAt,
    DateTime? lastLogin,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      createdAt: createdAt ?? this.createdAt,
      lastLogin: lastLogin ?? this.lastLogin,
    );
  }

  // Role-based access control
  bool get isOwner => uid == 'MI9BTPUws8W6opDLnbo2SA0PcO73' || role == 'owner';
  bool get isAdmin => role == 'admin' || isOwner;
  bool get isTech => role == 'tech' || isAdmin;
  bool get isViewer => role == 'viewer' || isTech;

  // Role display name
  String get roleDisplayName {
    switch (role) {
      case 'owner':
        return 'Owner';
      case 'admin':
        return 'Admin';
      case 'tech':
        return 'Tech';
      case 'viewer':
        return 'Viewer';
      default:
        return 'Unknown';
    }
  }
}
