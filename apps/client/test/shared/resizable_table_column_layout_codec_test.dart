import 'package:billing_baba/shared/utils/resizable_table_column_layout_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encode and decode round-trip', () {
    const widths = {'partyName': 180.0, 'date': 148.5, 'loyalty': 96.0};
    final encoded = ResizableTableColumnLayoutCodec.encode(widths);
    expect(
      ResizableTableColumnLayoutCodec.decode(encoded),
      widths,
    );
  });

  test('decode ignores invalid segments', () {
    expect(
      ResizableTableColumnLayoutCodec.decode('date=100;bad;amount=50'),
      {'date': 100, 'amount': 50},
    );
  });
}
