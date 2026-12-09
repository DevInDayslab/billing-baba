import 'dart:convert';
import 'dart:typed_data';

/// A minimal, read-only reader for Microsoft Access (Jet 4 / .mdb) files,
/// the format BUSY keeps its company data in.
///
/// It reads table definitions and the rows of each table: enough to pull
/// masters and vouchers out of a backup. Indexes, queries, forms and
/// writing are out of scope. Data pages are found by scanning, not through
/// usage maps, which is simpler and just as complete for reading.
class JetDatabase {
  JetDatabase._(this._bytes, this._pageSize) {
    _data = ByteData.sublistView(_bytes);
    _indexDataPages();
  }

  /// Throws [FormatException] when [bytes] are not a Jet 4 database.
  factory JetDatabase(Uint8List bytes) {
    if (bytes.length < 4096 ||
        latin1.decode(bytes.sublist(4, 19), allowInvalid: true) !=
            'Standard Jet DB') {
      throw const FormatException('Not an Access database');
    }
    final version = bytes[0x14];
    if (version == 0) {
      throw const FormatException(
        'Access 97 (Jet 3) databases are not supported',
      );
    }
    return JetDatabase._(bytes, 4096);
  }

  final Uint8List _bytes;
  final int _pageSize;
  late final ByteData _data;
  final Map<int, List<int>> _dataPagesByTable = {};
  Map<String, int>? _tables;

  int get _pageCount => _bytes.length ~/ _pageSize;

  void _indexDataPages() {
    for (var page = 1; page < _pageCount; page++) {
      final offset = page * _pageSize;
      if (_bytes[offset] != 0x01) continue;
      final tdef = _data.getUint32(offset + 4, Endian.little);
      _dataPagesByTable.putIfAbsent(tdef, () => []).add(page);
    }
  }

  /// User table names (system tables left out), as stored.
  List<String> get tableNames => [
    for (final name in _catalog().keys)
      if (!name.startsWith('MSys')) name,
  ];

  /// Whether a table exists, case ignored.
  bool hasTable(String name) => _tdefPageOf(name) != null;

  /// Every live row of a table, as column name to value. Values are
  /// [String], [int], [double], [bool], [DateTime] or null.
  List<Map<String, Object?>> rows(String table) {
    final page = _tdefPageOf(table);
    if (page == null) return const [];
    return _readTable(page);
  }

  int? _tdefPageOf(String name) {
    final lower = name.toLowerCase();
    for (final e in _catalog().entries) {
      if (e.key.toLowerCase() == lower) return e.value;
    }
    return null;
  }

  Map<String, int> _catalog() {
    final cached = _tables;
    if (cached != null) return cached;
    final result = <String, int>{};
    // MSysObjects always starts at page 2.
    for (final row in _readTable(2)) {
      final type = row['Type'];
      final id = row['Id'];
      final name = row['Name'];
      if (type is int && (type & 0x7fff) == 1 && id is int && name is String) {
        result[name] = id & 0x00ffffff;
      }
    }
    return _tables = result;
  }

  // -------------------------------------------------------------------
  // Table definitions
  // -------------------------------------------------------------------

  _TableDef _readTableDef(int page) {
    // A definition can run over several pages, chained through offset 4.
    final builder = BytesBuilder(copy: false);
    var current = page;
    var first = true;
    final seen = <int>{};
    while (current != 0 && current < _pageCount && seen.add(current)) {
      final offset = current * _pageSize;
      if (_bytes[offset] != 0x02) break;
      builder.add(
        first
            ? _bytes.sublist(offset, offset + _pageSize)
            : _bytes.sublist(offset + 8, offset + _pageSize),
      );
      first = false;
      current = _data.getUint32(offset + 4, Endian.little);
    }
    final def = builder.toBytes();
    final d = ByteData.sublistView(def);
    if (def.isEmpty) throw FormatException('No table at page $page');

    final numCols = d.getUint16(45, Endian.little);
    final numRealIdx = d.getUint32(51, Endian.little);
    var pos = 63 + numRealIdx * 12;

    final columns = <_Column>[];
    for (var i = 0; i < numCols; i++) {
      columns.add(
        _Column(
          type: def[pos],
          number: d.getUint16(pos + 5, Endian.little),
          varIndex: d.getUint16(pos + 7, Endian.little),
          isFixed: def[pos + 15] & 0x01 != 0,
          fixedOffset: d.getUint16(pos + 21, Endian.little),
          length: d.getUint16(pos + 23, Endian.little),
          scale: def[pos + 12],
        ),
      );
      pos += 25;
    }
    for (final column in columns) {
      final length = d.getUint16(pos, Endian.little);
      pos += 2;
      column.name = _ucs2(def, pos, length);
      pos += length;
    }
    columns.sort((a, b) => a.number.compareTo(b.number));
    return _TableDef(columns);
  }

  // -------------------------------------------------------------------
  // Rows
  // -------------------------------------------------------------------

  List<Map<String, Object?>> _readTable(int tdefPage) {
    final def = _readTableDef(tdefPage);
    final rows = <Map<String, Object?>>[];
    for (final page in _dataPagesByTable[tdefPage] ?? const <int>[]) {
      final offset = page * _pageSize;
      final count = _data.getUint16(offset + 12, Endian.little);
      for (var i = 0; i < count; i++) {
        final raw = _data.getUint16(offset + 14 + i * 2, Endian.little);
        // 0x8000: deleted. 0x4000: the row lives elsewhere (overflow).
        if (raw & 0x8000 != 0) continue;
        final bounds = _rowBounds(page, i);
        if (bounds == null) continue;
        var (start, end) = bounds;
        if (raw & 0x4000 != 0) {
          final pointer = _data.getUint32(start, Endian.little);
          final target = _rowBounds(pointer >> 8, pointer & 0xff);
          if (target == null) continue;
          (start, end) = target;
        }
        try {
          rows.add(_readRow(def, start, end));
        } on Object {
          // A damaged row is skipped rather than failing the whole table.
        }
      }
    }
    return rows;
  }

  /// Start and end (exclusive) of row [row] on [page].
  (int, int)? _rowBounds(int page, int row) {
    if (page <= 0 || page >= _pageCount) return null;
    final offset = page * _pageSize;
    final count = _data.getUint16(offset + 12, Endian.little);
    if (row >= count) return null;
    final start =
        _data.getUint16(offset + 14 + row * 2, Endian.little) & 0x1fff;
    final end = row == 0
        ? _pageSize
        : _data.getUint16(offset + 14 + (row - 1) * 2, Endian.little) & 0x1fff;
    if (start >= end) return null;
    return (offset + start, offset + end);
  }

  Map<String, Object?> _readRow(_TableDef def, int start, int end) {
    final numCols = _data.getUint16(start, Endian.little);
    final maskLength = (numCols + 7) ~/ 8;
    final maskStart = end - maskLength;
    bool present(int columnNumber) {
      if (columnNumber >= numCols) return false;
      final byte = _bytes[maskStart + columnNumber ~/ 8];
      return byte & (1 << (columnNumber % 8)) != 0;
    }

    final hasVar = def.columns.any((c) => !c.isFixed);
    var varCount = 0;
    final varOffsets = <int>[];
    if (hasVar) {
      varCount = _data.getUint16(maskStart - 2, Endian.little);
      for (var i = 0; i <= varCount; i++) {
        varOffsets.add(
          _data.getUint16(maskStart - 4 - i * 2, Endian.little),
        );
      }
    }

    final row = <String, Object?>{};
    for (final c in def.columns) {
      if (c.type == _boolean) {
        row[c.name] = present(c.number);
        continue;
      }
      if (!present(c.number)) {
        row[c.name] = null;
        continue;
      }
      if (c.isFixed) {
        final at = start + 2 + c.fixedOffset;
        if (at + c.length > maskStart) {
          row[c.name] = null;
          continue;
        }
        row[c.name] = _fixedValue(c, at);
      } else {
        if (c.varIndex >= varCount) {
          row[c.name] = null;
          continue;
        }
        final from = start + varOffsets[c.varIndex];
        final to = start + varOffsets[c.varIndex + 1];
        row[c.name] = to <= from ? _emptyOf(c) : _varValue(c, from, to);
      }
    }
    return row;
  }

  static const _boolean = 0x01;

  Object? _emptyOf(_Column c) => c.type == 0x0a || c.type == 0x0c ? '' : null;

  Object? _fixedValue(_Column c, int at) => switch (c.type) {
    0x02 => _bytes[at],
    0x03 => _data.getInt16(at, Endian.little),
    0x04 => _data.getInt32(at, Endian.little),
    0x05 => _data.getInt64(at, Endian.little) / 10000,
    0x06 => _data.getFloat32(at, Endian.little),
    0x07 => _data.getFloat64(at, Endian.little),
    0x08 => _date(_data.getFloat64(at, Endian.little)),
    0x10 => _numeric(at, c.scale),
    0x0a => _text(at, at + c.length),
    _ => null,
  };

  Object? _varValue(_Column c, int from, int to) => switch (c.type) {
    0x0a => _text(from, to),
    0x0c => _memo(from, to),
    0x09 || 0x0b => null,
    _ => _fixedValue(c, from),
  };

  /// Days since 30 Dec 1899, with the time as the fraction.
  static DateTime? _date(double days) {
    if (days.isNaN || days.abs() > 3e6) return null;
    final ms = (days * Duration.millisecondsPerDay).round();
    return DateTime(1899, 12, 30).add(Duration(milliseconds: ms));
  }

  /// Access "Decimal": a sign byte, then a 16-byte magnitude stored as
  /// four little-endian words, most significant first.
  double _numeric(int at, int scale) {
    final negative = _bytes[at] & 0x80 != 0;
    var value = BigInt.zero;
    for (var w = 0; w < 4; w++) {
      value =
          (value << 32) |
          BigInt.from(_data.getUint32(at + 1 + w * 4, Endian.little));
    }
    final result = value.toDouble() / _pow10(scale);
    return negative ? -result : result;
  }

  static double _pow10(int n) {
    var r = 1.0;
    for (var i = 0; i < n; i++) {
      r *= 10;
    }
    return r;
  }

  /// Jet 4 text: UCS-2, or "compressed" when it starts with FF FE (one
  /// byte per character, with 00 switching between one and two bytes).
  String _text(int from, int to) {
    if (to - from >= 2 && _bytes[from] == 0xff && _bytes[from + 1] == 0xfe) {
      final codes = <int>[];
      var compressed = true;
      var i = from + 2;
      while (i < to) {
        final b = _bytes[i];
        if (b == 0x00) {
          compressed = !compressed;
          i++;
          continue;
        }
        if (compressed) {
          codes.add(b);
          i++;
        } else {
          if (i + 1 >= to) break;
          codes.add(b | (_bytes[i + 1] << 8));
          i += 2;
        }
      }
      return String.fromCharCodes(codes).trim();
    }
    return _ucs2(_bytes, from, to - from).trim();
  }

  static String _ucs2(Uint8List bytes, int from, int length) {
    final codes = <int>[];
    for (var i = from; i + 1 < from + length; i += 2) {
      codes.add(bytes[i] | (bytes[i + 1] << 8));
    }
    return String.fromCharCodes(codes).replaceAll('\u0000', '');
  }

  /// Memo: inline, or in long-value pages linked from the 12-byte header.
  String? _memo(int from, int to) {
    if (to - from < 12) return null;
    final header = _data.getUint32(from, Endian.little);
    final length = header & 0x3fffffff;
    final flags = header & 0xc0000000;
    if (flags == 0x80000000) {
      return _textBytes(_bytes.sublist(from + 12, to));
    }
    final pointer = _data.getUint32(from + 4, Endian.little);
    final out = BytesBuilder(copy: false);
    if (flags == 0x40000000) {
      final b = _rowBounds(pointer >> 8, pointer & 0xff);
      if (b == null) return null;
      out.add(_bytes.sublist(b.$1, b.$2));
    } else {
      var next = pointer;
      final seen = <int>{};
      while (next != 0 && seen.add(next) && out.length < length) {
        final b = _rowBounds(next >> 8, next & 0xff);
        if (b == null) break;
        next = _data.getUint32(b.$1, Endian.little);
        out.add(_bytes.sublist(b.$1 + 4, b.$2));
      }
    }
    final data = out.toBytes();
    return _textBytes(data.length > length ? data.sublist(0, length) : data);
  }

  String _textBytes(Uint8List data) {
    if (data.length >= 2 && data[0] == 0xff && data[1] == 0xfe) {
      final copy = JetDatabase._wrap(data);
      return copy._text(0, data.length);
    }
    return _ucs2(data, 0, data.length).trim();
  }

  /// A throwaway reader over [data], to reuse the text decoder.
  static JetDatabase _wrap(Uint8List data) => JetDatabase._raw(data);

  JetDatabase._raw(this._bytes) : _pageSize = 4096 {
    _data = ByteData.sublistView(_bytes);
  }
}

class _TableDef {
  _TableDef(this.columns);

  final List<_Column> columns;
}

class _Column {
  _Column({
    required this.type,
    required this.number,
    required this.varIndex,
    required this.isFixed,
    required this.fixedOffset,
    required this.length,
    required this.scale,
  });

  final int type;
  final int number;
  final int varIndex;
  final bool isFixed;
  final int fixedOffset;
  final int length;
  final int scale;
  String name = '';
}
