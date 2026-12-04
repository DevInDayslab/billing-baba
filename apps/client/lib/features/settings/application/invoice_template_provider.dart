import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/settings/application/business_client_preferences_sync_provider.dart';
import 'package:billing_baba/features/settings/application/settings_save_feedback.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/repositories/invoice_template_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final invoiceTemplateRepositoryProvider =
    FutureProvider<InvoiceTemplateRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
      final cloudSync = await ref.watch(
        businessClientPreferencesSyncProvider.future,
      );
      return InvoiceTemplateRepository(
        storage,
        businessId,
        cloudSync: cloudSync,
      );
    });

/// The template chosen on the Print settings screen (or from WhatsApp).
final invoiceTemplateProvider =
    AsyncNotifierProvider<InvoiceTemplateNotifier, InvoiceTemplateChoice>(
      InvoiceTemplateNotifier.new,
    );

class InvoiceTemplateNotifier extends AsyncNotifier<InvoiceTemplateChoice> {
  @override
  Future<InvoiceTemplateChoice> build() async {
    final repository = await ref.watch(
      invoiceTemplateRepositoryProvider.future,
    );
    return repository.load();
  }

  Future<void> save(InvoiceTemplateChoice choice) async {
    final repository = await ref.read(invoiceTemplateRepositoryProvider.future);
    state = AsyncData(choice);
    await repository.save(choice);
    notifySettingsSaved(message: 'Invoice template saved');
  }
}
