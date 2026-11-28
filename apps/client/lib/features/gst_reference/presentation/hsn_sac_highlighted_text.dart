import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Highlights every case-insensitive substring match for each search token.
class HsnSacHighlightedText extends StatelessWidget {
  const HsnSacHighlightedText({
    required this.text,
    required this.query,
    this.style,
    this.highlightStyle,
    this.maxLines,
    super.key,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final TextStyle? highlightStyle;
  final int? maxLines;

  static const _defaultHighlightColor = Color(0xFFFFF59D);

  @override
  Widget build(BuildContext context) {
    final baseStyle =
        style ??
        const TextStyle(
          fontSize: 13,
          height: 1.25,
          color: AppColors.textPrimary,
        );

    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) {
      return Text(
        text,
        style: baseStyle,
        maxLines: maxLines,
        softWrap: true,
      );
    }

    final ranges = hsnSacHighlightRanges(text, trimmedQuery);
    if (ranges.isEmpty) {
      return Text(
        text,
        style: baseStyle,
        maxLines: maxLines,
        softWrap: true,
      );
    }

    final effectiveHighlight =
        highlightStyle ??
        baseStyle.copyWith(
          fontWeight: FontWeight.w700,
          backgroundColor: _defaultHighlightColor,
        );

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final range in ranges) {
      if (range.start > cursor) {
        spans.add(
          TextSpan(text: text.substring(cursor, range.start), style: baseStyle),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(range.start, range.end),
          style: effectiveHighlight,
        ),
      );
      cursor = range.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }

    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      softWrap: true,
    );
  }
}

@visibleForTesting
class HsnSacHighlightRange {
  const HsnSacHighlightRange(this.start, this.end);

  final int start;
  final int end;
}

@visibleForTesting
List<HsnSacHighlightRange> hsnSacHighlightRanges(String text, String query) {
  final lowerText = text.toLowerCase();
  final tokens = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .toList(growable: false);
  if (tokens.isEmpty) {
    return const [];
  }

  final ranges = <HsnSacHighlightRange>[];
  for (final token in tokens) {
    var searchFrom = 0;
    while (searchFrom < lowerText.length) {
      final index = lowerText.indexOf(token, searchFrom);
      if (index < 0) break;
      ranges.add(HsnSacHighlightRange(index, index + token.length));
      searchFrom = index + 1;
    }
  }

  if (ranges.isEmpty) return const [];
  ranges.sort((a, b) => a.start.compareTo(b.start));

  final merged = <HsnSacHighlightRange>[ranges.first];
  for (var i = 1; i < ranges.length; i++) {
    final current = ranges[i];
    final last = merged.last;
    if (current.start <= last.end) {
      merged[merged.length - 1] = HsnSacHighlightRange(
        last.start,
        current.end > last.end ? current.end : last.end,
      );
    } else {
      merged.add(current);
    }
  }
  return merged;
}
