class OrganizationProfile {
  final String id;
  final String name;
  final String slug;
  final String createdBy;
  final DateTime createdAt;
  final Map<String, dynamic>? settings;

  OrganizationProfile({
    required this.id,
    required this.name,
    required this.slug,
    required this.createdBy,
    required this.createdAt,
    this.settings,
  });

  factory OrganizationProfile.fromMap(Map<String, dynamic> map, String id) {
    return OrganizationProfile(
      id: id,
      name: map['name'] ?? '',
      slug: map['slug'] ?? '',
      createdBy: map['createdBy'] ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] ?? 0),
      settings: map['settings'] != null 
          ? Map<String, dynamic>.from(map['settings'])
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'slug': slug,
      'createdBy': createdBy,
      'createdAt': createdAt.millisecondsSinceEpoch,
      if (settings != null) 'settings': settings,
    };
  }

  OrganizationProfile copyWith({
    String? id,
    String? name,
    String? slug,
    String? createdBy,
    DateTime? createdAt,
    Map<String, dynamic>? settings,
  }) {
    return OrganizationProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      slug: slug ?? this.slug,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      settings: settings ?? this.settings,
    );
  }
}

