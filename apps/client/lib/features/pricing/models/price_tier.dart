/// Frontend price tier definitions for tier-based pricing (dummy/local data).
abstract final class PriceTier {
  static const retail = 'retail';
  static const wholesale = 'wholesale';
  static const dealer = 'dealer';
  static const distributor = 'distributor';

  static const String defaultTier = retail;

  static const List<String> all = [retail, wholesale, dealer, distributor];

  static const Map<String, String> labels = {
    retail: 'Retail',
    wholesale: 'Wholesale',
    dealer: 'Dealer',
    distributor: 'Distributor',
  };

  /// Tiers offered when assigning prices or a party's default tier.
  /// [dealer] and [distributor] stay in [all] only so older saved data
  /// still resolves; they are no longer offered for selection.
  static const List<String> selectable = [retail, wholesale];

  /// Who each selectable tier is meant for, shown in brackets after the name.
  static const Map<String, String> hints = {
    retail: 'One-time customer',
    wholesale: 'Shopkeeper',
  };

  static const dropdownOptions = ['Retail (One-time customer)', 'Wholesale (Shopkeeper)'];

  /// Display name, e.g. `Wholesale (Shopkeeper)`.
  ///
  /// Tier names are fixed, so [apiTierLabels] (per-business custom names) is
  /// ignored. The parameter stays so existing call sites keep compiling.
  static String labelFor(
    String tierKey, {
    Map<String, String>? apiTierLabels,
  }) {
    final name = labels[tierKey] ?? labels[retail]!;
    final hint = hints[tierKey];
    return hint == null ? name : '$name ($hint)';
  }

  static List<String> dropdownOptionsFor({
    Map<String, String>? apiTierLabels,
  }) => selectable.map(labelFor).toList();

  static String keyFromLabel(
    String label, {
    Map<String, String>? apiTierLabels,
  }) {
    final trimmed = label.trim();
    for (final tier in all) {
      if (labelFor(tier) == trimmed || labels[tier] == trimmed) return tier;
    }
    return retail;
  }

  /// Maps legacy API tier keys to frontend tier keys.
  static String fromApiTier(String? apiTier) => switch (apiTier) {
    'tier_2' => wholesale,
    'tier_3' => dealer,
    'tier_4' => distributor,
    _ => retail,
  };

  /// Accepts API tier keys (`tier_1`) or labels (`wholesale`).
  static String normalizeTierKey(String? value) {
    if (value == null || value.isEmpty) return retail;
    final normalized = value.trim().toLowerCase();
    if (all.contains(normalized)) return normalized;
    return fromApiTier(normalized);
  }

  static Map<String, double> mapFromApiTierPrices(
    Iterable<({String pricingTier, double price})> tiers,
  ) {
    final map = <String, double>{};
    for (final tier in tiers) {
      if (tier.price <= 0) continue;
      map[fromApiTier(tier.pricingTier)] = tier.price;
    }
    return map;
  }

  static Map<String, double> mergeTierPriceMaps(
    Map<String, double> apiTiers,
    Map<String, double> localTiers,
  ) => {...apiTiers, ...localTiers};

  /// Maps frontend tier keys to legacy API tier keys for request payloads.
  static String toApiTier(String tierKey) => switch (tierKey) {
    wholesale => 'tier_2',
    dealer => 'tier_3',
    distributor => 'tier_4',
    _ => 'tier_1',
  };

  static List<String> availableTiersExcept(Set<String> used) =>
      selectable.where((tier) => !used.contains(tier)).toList();
}

/// Resolves the unit price for a party tier, falling back to the sale price.
double resolveTierPrice({
  required double salePrice,
  required Map<String, double> tierPrices,
  String? partyTier,
}) {
  if (partyTier != null && partyTier.isNotEmpty) {
    final tierPrice = tierPrices[partyTier];
    if (tierPrice != null && tierPrice > 0) return tierPrice;
  }
  return salePrice;
}
