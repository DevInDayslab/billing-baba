class PartyGroupEntry {
  const PartyGroupEntry({
    required this.name,
    this.parentName,
  });

  final String name;
  final String? parentName;

  PartyGroupEntry copyWith({
    String? name,
    String? parentName,
    bool clearParent = false,
  }) {
    return PartyGroupEntry(
      name: name ?? this.name,
      parentName: clearParent ? null : (parentName ?? this.parentName),
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    if (parentName != null && parentName!.isNotEmpty) 'parent': parentName,
  };

  static PartyGroupEntry fromJson(Map<String, dynamic> json) {
    final parent = json['parent'] as String?;
    return PartyGroupEntry(
      name: (json['name'] as String? ?? '').trim(),
      parentName: parent == null || parent.trim().isEmpty
          ? null
          : parent.trim(),
    );
  }
}
