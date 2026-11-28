import 'package:billing_baba/features/inventory/utils/gst_tax_rate_catalog.dart';

/// Order-independent GST rate search with relevance ranking.
abstract final class GstTaxRateSearch {
  static final _punctuation = RegExp(r'[@%(),./\\-]+');
  static final _whitespace = RegExp(r'\s+');
  static final _numeric = RegExp(r'\d+(?:\.\d+)?');
  static final _alpha = RegExp(r'[a-z]+');

  /// `null` when [rawQuery] does not match [option]; higher is better.
  static int? score(GstTaxRateOption option, String rawQuery) {
    final normalizedQuery = _normalize(rawQuery);
    if (normalizedQuery.isEmpty) return 0;

    final haystack = _haystack(option);
    final compactHaystack = _compact(haystack);
    final compactQuery = _compact(normalizedQuery);

    var score = 0;

    final title = option.title.toLowerCase();
    if (title == normalizedQuery) {
      score += 100_000;
    } else if (title.startsWith(normalizedQuery)) {
      score += 50_000;
    } else if (title.contains(normalizedQuery)) {
      score += 25_000;
    } else if (haystack.contains(normalizedQuery)) {
      score += 15_000;
    }

    if (compactQuery.isNotEmpty &&
        compactHaystack.contains(compactQuery) &&
        compactQuery.length >= 2) {
      score += 8_000;
    }

    final queryTokens = _queryTokens(normalizedQuery);
    if (queryTokens.isEmpty) {
      if (compactQuery.isEmpty) return 0;
      return _subsequenceScore(compactQuery, compactHaystack);
    }

    var tokenScore = 0;
    for (final token in queryTokens) {
      final tokenMatch = _tokenScore(token, haystack, compactHaystack, option);
      if (tokenMatch == null) {
        return null;
      }
      tokenScore += tokenMatch;
    }
    score += tokenScore;

    if (_percentMatchesQuery(option, normalizedQuery, queryTokens)) {
      score += 5_000;
    }

    return score;
  }

  static List<GstTaxRateOption> filterAndRank(
    Iterable<GstTaxRateOption> options,
    String rawQuery,
  ) {
    final normalizedQuery = _normalize(rawQuery);
    if (normalizedQuery.isEmpty) {
      return options.toList(growable: false);
    }

    final ranked = <({GstTaxRateOption option, int score, int index})>[];
    var index = 0;
    for (final option in options) {
      final matchScore = score(option, rawQuery);
      if (matchScore != null) {
        ranked.add((option: option, score: matchScore, index: index));
      }
      index++;
    }

    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.index.compareTo(b.index);
    });

    return ranked.map((entry) => entry.option).toList(growable: false);
  }

  static String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(_punctuation, ' ')
        .replaceAll(_whitespace, ' ')
        .trim();
  }

  static String _compact(String input) =>
      input.replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String _haystack(GstTaxRateOption option) {
    final parts = <String>[option.title, option.value];
    final percent = option.percent;
    if (percent != null) {
      parts.add(percent.toString());
      if (percent == percent.roundToDouble()) {
        parts.add(percent.toInt().toString());
      }
      parts.add('${percent}%');
      if (percent == percent.roundToDouble()) {
        parts.add('${percent.toInt()}%');
      }
    }
    if (option.value == 'None' || option.title == 'None') {
      parts.add('no tax');
    }
    if (option.value == 'Exempt' || option.title == 'Exempt') {
      parts.add('nil exempt zero');
    }
    return _normalize(parts.join(' '));
  }

  static List<String> _queryTokens(String normalizedQuery) {
    final tokens = <String>{};
    for (final word in normalizedQuery.split(' ')) {
      if (word.isEmpty) continue;
      tokens.add(word);
      for (final match in _numeric.allMatches(word)) {
        final value = match.group(0);
        if (value != null && value.isNotEmpty) tokens.add(value);
      }
      for (final match in _alpha.allMatches(word)) {
        final value = match.group(0);
        if (value != null && value.isNotEmpty) tokens.add(value);
      }
    }
    return tokens.toList(growable: false);
  }

  static int? _tokenScore(
    String token,
    String haystack,
    String compactHaystack,
    GstTaxRateOption option,
  ) {
    if (token.isEmpty) return 0;

    final title = option.title.toLowerCase();
    if (_isTaxKindToken(token)) {
      if (!_taxKindMatches(token, title, option)) return null;
      return 2_000 + _taxKindBonus(token, title);
    }

    if (_tokenMatchesHaystack(token, haystack, title)) {
      return 2_000 + (title.contains(token) ? 500 : 0);
    }

    if (token.length >= 2 && _isSubsequence(token, compactHaystack)) {
      return 400;
    }

    return null;
  }

  static bool _isTaxKindToken(String token) {
    return token == 'igst' ||
        token == 'gst' ||
        token == 'cst' ||
        token == 'nil' ||
        token == 'exempt';
  }

  static bool _taxKindMatches(
    String token,
    String title,
    GstTaxRateOption option,
  ) {
    switch (token) {
      case 'igst':
        return title.contains('igst');
      case 'gst':
        return title.contains('gst @');
      case 'cst':
        return title.contains('cst');
      case 'nil':
        return title.contains('nil') || option.percent == 0;
      case 'exempt':
        return title.contains('exempt') ||
            option.value == 'Exempt' ||
            option.percent == 0;
      default:
        return false;
    }
  }

  static bool _tokenMatchesHaystack(
    String token,
    String haystack,
    String title,
  ) {
    if (haystack
        .split(' ')
        .any((word) => word == token || word.startsWith(token))) {
      return true;
    }
    return title.contains(token) || haystack.contains(token);
  }

  static int _taxKindBonus(String token, String title) {
    switch (token) {
      case 'igst':
        return title.contains('igst') ? 800 : 0;
      case 'gst':
        return title.contains('gst @') ? 800 : 0;
      case 'cst':
        return title.contains('cst') ? 800 : 0;
      case 'nil':
      case 'exempt':
        return title.contains('nil') || title.contains('exempt') ? 800 : 0;
      default:
        return 0;
    }
  }

  static int? _subsequenceScore(String compactQuery, String compactHaystack) {
    if (compactQuery.isEmpty) return 0;
    if (_isSubsequence(compactQuery, compactHaystack)) {
      return 300;
    }
    return null;
  }

  static bool _isSubsequence(String needle, String haystack) {
    if (needle.isEmpty) return true;
    var index = 0;
    for (var i = 0; i < haystack.length; i++) {
      if (haystack[i] == needle[index]) {
        index++;
        if (index == needle.length) return true;
      }
    }
    return false;
  }

  static bool _percentMatchesQuery(
    GstTaxRateOption option,
    String normalizedQuery,
    List<String> queryTokens,
  ) {
    final percent = option.percent;
    if (percent == null) return false;

    final percentTokens = <String>{
      percent.toString(),
      if (percent == percent.roundToDouble()) percent.toInt().toString(),
    };

    for (final token in queryTokens) {
      if (percentTokens.contains(token)) return true;
    }
    return percentTokens.contains(normalizedQuery);
  }
}
