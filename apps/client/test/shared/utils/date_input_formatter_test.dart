import 'package:billing_baba/shared/utils/date_input_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _v(String text, [int? cursor]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: cursor ?? text.length),
);

/// Simulates typing [chars] one at a time at the end of the field.
String _type(DateInputMaskFormatter f, String chars) {
  var value = _v('');
  for (final c in chars.split('')) {
    value = f.formatEditUpdate(value, _v(value.text + c));
  }
  return value.text;
}

void main() {
  const f = DateInputMaskFormatter.ddMMyyyy;

  test('inserts slashes while typing', () {
    expect(_type(f, '1'), '1');
    expect(_type(f, '12'), '12/');
    expect(_type(f, '121'), '12/1');
    expect(_type(f, '1212'), '12/12/');
    expect(_type(f, '12122026'), '12/12/2026');
  });

  test('caps at a full date', () {
    expect(_type(f, '1213123123131'), '12/13/1231');
  });

  test('ignores non-digits', () {
    expect(_type(f, '1a2/b'), '12/');
  });

  test('pasting digits formats them', () {
    final r = f.formatEditUpdate(_v(''), _v('03122026'));
    expect(r.text, '03/12/2026');
    expect(r.selection.baseOffset, 10);
  });

  test('backspace over a slash removes the digit before it', () {
    // "12/1" with cursor after "/" → user backspaces the "/".
    final r = f.formatEditUpdate(_v('12/1', 3), _v('121', 2));
    expect(r.text, '11');
    expect(r.selection.baseOffset, 1);
  });

  test('backspace at end trims trailing slash', () {
    final r = f.formatEditUpdate(_v('12/1'), _v('12/'));
    expect(r.text, '12');
  });

  test('editing in the middle keeps cursor in place', () {
    // Replace day "12" → delete "2" in "12/12/2026".
    final r = f.formatEditUpdate(
      _v('12/12/2026', 2),
      _v('1/12/2026', 1),
    );
    expect(r.text, '11/22/026');
    expect(r.selection.baseOffset, 1);
  });

  test('yyyy-MM-dd variant', () {
    expect(
      _type(DateInputMaskFormatter.yyyyMMdd, '20261203'),
      '2026-12-03',
    );
    expect(_type(DateInputMaskFormatter.yyyyMMdd, '2026'), '2026-');
  });
}
