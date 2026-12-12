import 'package:billing_baba/features/inventory/utils/item_vyapar_label_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ItemVyaparLabelCodec.fieldEditorText', () {
    test('an enabled field with nothing stored is pre-filled with its example', () {
      expect(
        ItemVyaparLabelCodec.fieldEditorText(
          '',
          'Colour',
          enabled: true,
        ),
        'Colour',
      );
    });

    test('a disabled field stays empty so only the hint shows', () {
      expect(
        ItemVyaparLabelCodec.fieldEditorText('', 'Colour', enabled: false),
        '',
      );
    });

    test('a name the user chose is kept as typed', () {
      expect(
        ItemVyaparLabelCodec.fieldEditorText('Fabric', 'Colour', enabled: true),
        'Fabric',
      );
      expect(
        ItemVyaparLabelCodec.fieldEditorText(
          'Fabric',
          'Colour',
          enabled: false,
        ),
        'Fabric',
      );
    });

    test('the pre-filled example is not saved as a custom name', () {
      final shown = ItemVyaparLabelCodec.fieldEditorText(
        '',
        'Colour',
        enabled: true,
      );
      expect(ItemVyaparLabelCodec.normalizeOnSave(shown, 'Colour'), '');
    });
  });
}
