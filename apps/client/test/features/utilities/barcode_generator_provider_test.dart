import 'package:billing_baba/features/utilities/application/barcode_generator_provider.dart';
import 'package:billing_baba/features/utilities/models/barcode_label_entry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'barcode_label_layout';

BarcodeLabelLayout _byId(String id) =>
    BarcodeLabelLayout.presets.firstWhere((layout) => layout.id == id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer open() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(barcodeGeneratorProvider, (_, _) {});
    return container;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('restores the last chosen size', () async {
    SharedPreferences.setMockInitialValues({_key: 'receipt_80'});
    final container = open();
    await settle();

    expect(container.read(barcodeGeneratorProvider).layout.id, 'receipt_80');
  });

  test('saves a newly chosen size', () async {
    SharedPreferences.setMockInitialValues({});
    final container = open();
    container.read(barcodeGeneratorProvider.notifier).setLayout(_byId('a4_65'));
    await settle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_key), 'a4_65');
  });

  test('a choice made before loading finishes is kept', () async {
    SharedPreferences.setMockInitialValues({_key: 'receipt_80'});
    final container = open();
    container.read(barcodeGeneratorProvider.notifier).setLayout(_byId('a4_24'));
    await settle();

    expect(container.read(barcodeGeneratorProvider).layout.id, 'a4_24');
  });
}
