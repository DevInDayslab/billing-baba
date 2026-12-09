import 'dart:convert';

import 'package:archive/archive.dart';

/// Reads the cell text of every sheet in an .xlsx file, without styles.
///
/// Exports from other software (Tally in particular) use number formats
/// that general Excel libraries reject, while all an import needs is the
/// text of each cell. Numbers come back as written in the file (dates as
/// Excel day numbers), shared and inline strings as their text.
abstract final class XlsxRows {
  /// Sheet name to rows; a row is its cells by column (empty where blank).
  /// Throws [FormatException] when the bytes are not an .xlsx workbook.
  static Map<String, List<List<String>>> read(List<int> bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object {
      throw const FormatException('Not an .xlsx file');
    }
    String? file(String path) {
      final entry = archive.findFile(path);
      if (entry == null) return null;
      return utf8.decode(entry.content, allowMalformed: true);
    }

    final workbook = file('xl/workbook.xml');
    if (workbook == null) throw const FormatException('Not an .xlsx file');

    final shared = <String>[];
    final sharedXml = file('xl/sharedStrings.xml');
    if (sharedXml != null) {
      for (final si in RegExp(
        r'<si>(.*?)</si>',
        dotAll: true,
      ).allMatches(sharedXml)) {
        shared.add(_runsText(si.group(1)!));
      }
    }

    // Sheet name -> target file, through the workbook relationships.
    final rels = <String, String>{};
    final relsXml = file('xl/_rels/workbook.xml.rels') ?? '';
    for (final m in RegExp(r'<Relationship\b[^>]*>').allMatches(relsXml)) {
      final tag = m.group(0)!;
      final id = _attr(tag, 'Id');
      final target = _attr(tag, 'Target');
      if (id != null && target != null) rels[id] = target;
    }

    final result = <String, List<List<String>>>{};
    var index = 0;
    for (final m in RegExp(r'<sheet\b[^>]*>').allMatches(workbook)) {
      index++;
      final tag = m.group(0)!;
      final name = _unescape(_attr(tag, 'name') ?? 'Sheet$index');
      final relId = _attr(tag, 'r:id');
      var target = relId == null ? null : rels[relId];
      target ??= 'worksheets/sheet$index.xml';
      final path = target.startsWith('/')
          ? target.substring(1)
          : 'xl/${target.replaceFirst(RegExp(r'^\./'), '')}';
      final xml = file(path);
      if (xml == null) continue;
      result[name] = _rows(xml, shared);
    }
    return result;
  }

  static List<List<String>> _rows(String xml, List<String> shared) {
    final rows = <List<String>>[];
    for (final rowMatch in RegExp(
      r'<row\b([^>]*?)(?:/>|>(.*?)</row>)',
      dotAll: true,
    ).allMatches(xml)) {
      final rowNumber = int.tryParse(
        _attr('<row ${rowMatch.group(1)}>', 'r') ?? '',
      );
      // Keep blank rows where the file skips them, so row numbers hold.
      if (rowNumber != null) {
        while (rows.length < rowNumber - 1) {
          rows.add(const []);
        }
      }
      final cells = <String>[];
      final body = rowMatch.group(2) ?? '';
      for (final c in RegExp(
        r'<c\b([^>]*?)(?:/>|>(.*?)</c>)',
        dotAll: true,
      ).allMatches(body)) {
        final attrs = '<c ${c.group(1)}>';
        final ref = _attr(attrs, 'r');
        final column = ref == null ? cells.length : _column(ref);
        while (cells.length < column) {
          cells.add('');
        }
        cells.add(_cellText(attrs, c.group(2) ?? '', shared));
      }
      rows.add(cells);
    }
    return rows;
  }

  static String _cellText(String attrs, String body, List<String> shared) {
    final type = _attr(attrs, 't');
    if (type == 'inlineStr') return _runsText(body).trim();
    final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body);
    if (v == null) return '';
    final value = _unescape(v.group(1)!);
    if (type == 's') {
      final i = int.tryParse(value);
      return i == null || i >= shared.length ? '' : shared[i].trim();
    }
    if (type == 'b') return value == '1' ? 'TRUE' : 'FALSE';
    if (type == null || type == 'n') {
      final n = double.tryParse(value);
      if (n != null && n == n.roundToDouble() && n.abs() < 1e15) {
        return n.toInt().toString();
      }
    }
    return value.trim();
  }

  /// Text of a string item, joining its formatting runs.
  static String _runsText(String xml) => _unescape(
    RegExp(
      r'<t\b[^>]*>(.*?)</t>',
      dotAll: true,
    ).allMatches(xml).map((m) => m.group(1)!).join(),
  ).replaceAll(' ', ' ');

  /// Zero-based column of a cell reference such as `AB12`.
  static int _column(String ref) {
    var n = 0;
    for (final code in ref.codeUnits) {
      if (code < 65 || code > 90) break;
      n = n * 26 + (code - 64);
    }
    return n - 1;
  }

  static String? _attr(String tag, String name) {
    final m = RegExp(
      '\\s${RegExp.escape(name)}="([^"]*)"',
    ).firstMatch(tag);
    return m?.group(1);
  }

  static String _unescape(String s) => s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAllMapped(
        RegExp(r'&#(x?)([0-9a-fA-F]+);'),
        (m) => String.fromCharCode(
          int.parse(m.group(2)!, radix: m.group(1)!.isEmpty ? 10 : 16),
        ),
      )
      .replaceAll('&amp;', '&');
}
