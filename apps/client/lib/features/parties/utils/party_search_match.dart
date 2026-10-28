/// Shared keyword matching for party search (order-independent words).
abstract final class PartySearchMatch {
  static List<String> queryWords(String? query) {
    final normalized = query?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) return const [];
    return normalized
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
  }

  static bool matchesFields({
    required List<String> queryWords,
    required Iterable<String?> fields,
  }) {
    if (queryWords.isEmpty) return true;

    final values = fields
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty)
        .toList();

    final searchableText = values.join(' ').toLowerCase();
    final searchableDigits = values
        .map((value) => value.replaceAll(RegExp(r'\D'), ''))
        .where((digits) => digits.isNotEmpty)
        .join();

    return queryWords.every(
      (word) => _wordMatches(word, searchableText, searchableDigits),
    );
  }

  static bool _wordMatches(
    String word,
    String searchableText,
    String searchableDigits,
  ) {
    final normalizedWord = word.toLowerCase();
    if (searchableText.contains(normalizedWord)) return true;

    final wordDigits = word.replaceAll(RegExp(r'\D'), '');
    if (wordDigits.isEmpty) return false;
    return searchableDigits.contains(wordDigits);
  }
}
