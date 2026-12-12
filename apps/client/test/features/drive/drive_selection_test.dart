import 'package:billing_baba/features/drive/domain/drive_selection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const visible = ['a', 'b', 'c', 'd'];
  const none = DriveSelection();

  test('a plain click replaces the selection', () {
    expect(none.tap('a', visible).tap('b', visible).ids, {'b'});
  });

  test('Ctrl adds and removes', () {
    final two = none.tap('a', visible).tap('c', visible, ctrl: true);
    expect(two.ids, {'a', 'c'});
    expect(two.tap('a', visible, ctrl: true).ids, {'c'});
  });

  test('Shift selects the range from the last click, either way', () {
    final from = none.tap('c', visible);
    expect(from.tap('a', visible, shift: true).ids, {'a', 'b', 'c'});
    expect(from.tap('d', visible, shift: true).ids, {'c', 'd'});
  });

  test('Shift with nothing to start from selects one', () {
    expect(none.tap('b', visible, shift: true).ids, {'b'});
  });

  test('select all', () {
    expect(none.all(visible).ids, visible.toSet());
  });
}
