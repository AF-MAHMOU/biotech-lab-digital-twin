class Invitation {
  final String token;
  final String organizationId;
  final String email;
  final String role; // viewer, tech, admin (not owner)
  final String status; // pending, accepted, revoked
  final DateTime createdAt;
  final DateTime expiresAt;
  final String createdBy;
  final String? claimedBy; // Set when invite is accepted

  Invitation({
    required this.token,
    required this.organizationId,
    required this.email,
    required this.role,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    required this.createdBy,
    this.claimedBy,
  });

  factory Invitation.fromMap(
    Map<String, dynamic> map,
    String token,
    String organizationId,
  ) {
    return Invitation(
      token: token,
      organizationId: organizationId,
      email: map['email'] ?? '',
      role: map['role'] ?? 'viewer',
      status: map['status'] ?? 'pending',
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] ?? 0),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(map['expiresAt'] ?? 0),
      createdBy: map['createdBy'] ?? '',
      claimedBy: map['claimedBy'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'role': role,
      'status': status,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'expiresAt': expiresAt.millisecondsSinceEpoch,
      'createdBy': createdBy,
      if (claimedBy != null) 'claimedBy': claimedBy,
    };
  }

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isRevoked => status == 'revoked';
  bool get isExpired => DateTime.now().isAfter(expiresAt);
  bool get isValid => isPending && !isExpired;

  String get roleDisplayName {
    switch (role) {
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

