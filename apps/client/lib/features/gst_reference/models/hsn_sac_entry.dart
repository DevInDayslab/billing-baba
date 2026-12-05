/// Single HSN (goods) or SAC (services) master row from bundled catalog.
class HsnSacEntry {
  const HsnSacEntry({
    required this.code,
    required this.description,
    required this.isService,
  });

  factory HsnSacEntry.fromJson(Map<String, dynamic> json) {
    final type = (json['type'] as String? ?? 'goods').toLowerCase();
    return HsnSacEntry(
      code: (json['code'] as String? ?? '').trim(),
      description:
          (json['desc'] as String? ?? json['description'] as String? ?? '')
              .trim(),
      isService: type == 'services' || type == 'service' || type == 'sac',
    );
  }

  final String code;
  final String description;
  final bool isService;

  bool get isGoods => !isService;
}

enum HsnSacPickerScope {
  /// HSN codes only (inventory products).
  goods,

  /// SAC codes only (services / service items).
  services,

  /// Full combined list (Vyapar-style picker).
  all,
}
