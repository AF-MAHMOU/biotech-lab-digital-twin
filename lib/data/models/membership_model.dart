class Membership {
  final String userId;
  final String organizationId;
  final String role; // owner, admin, tech, viewer
  final DateTime joinedAt;

  Membership({
    required this.userId,
    required this.organizationId,
    required this.role,
    required this.joinedAt,
  });

  factory Membership.fromMap(
    Map<String, dynamic> map,
    String userId,
    String organizationId,
  ) {
    return Membership(
      userId: userId,
      organizationId: organizationId,
      role: map['role'] ?? 'viewer',
      joinedAt: DateTime.fromMillisecondsSinceEpoch(map['joinedAt'] ?? 0),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'role': role,
      'joinedAt': joinedAt.millisecondsSinceEpoch,
    };
  }

  Membership copyWith({
    String? userId,
    String? organizationId,
    String? role,
    DateTime? joinedAt,
  }) {
    return Membership(
      userId: userId ?? this.userId,
      organizationId: organizationId ?? this.organizationId,
      role: role ?? this.role,
      joinedAt: joinedAt ?? this.joinedAt,
    );
  }

  // Role-based access control helpers
  bool get isOwner => role == 'owner';
  bool get isAdmin => role == 'admin' || isOwner;
  bool get isTech => role == 'tech' || isAdmin;
  bool get isViewer => role == 'viewer' || isTech;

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

