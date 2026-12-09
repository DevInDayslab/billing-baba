import 'package:billing_baba/features/settings/application/invoice_template_provider.dart';
import 'package:billing_baba/features/settings/application/print_settings_provider.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/repositories/print_settings_repository.dart';
import 'package:billing_baba/shared/widgets/close_form_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True while the Print settings screen has changes that are not applied.
final printSettingsUnsavedProvider =
    NotifierProvider<PrintSettingsUnsaved, bool>(PrintSettingsUnsaved.new);

class PrintSettingsUnsaved extends Notifier<bool> {
  @override
  bool build() => false;

  void set({required bool dirty}) {
    if (state != dirty) state = dirty;
  }
}

/// Bumped when the owner discards changes; the screen then resets its draft
/// (desktop settings sections stay alive after leaving them).
final printSettingsDiscardTickProvider =
    NotifierProvider<PrintSettingsDiscardTick, int>(
      PrintSettingsDiscardTick.new,
    );

class PrintSettingsDiscardTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// Used by the Print settings route's `onExit`: asks before leaving with
/// changes that were not applied. Returns true when leaving is allowed.
Future<bool> confirmLeavePrintSettings(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (!container.read(printSettingsUnsavedProvider)) return true;
  final discard = await showCloseFormDialog(
    context,
    title: 'Your changes will be discarded',
  );
  if (!discard) return false;
  container.read(printSettingsUnsavedProvider.notifier).set(dirty: false);
  container.read(printSettingsDiscardTickProvider.notifier).bump();
  return true;
}

/// Called by the Print settings screens after each change and after saving:
/// marks the screen unsaved when the draft differs from what is saved.
void syncPrintSettingsUnsaved(
  WidgetRef ref, {
  required PrintSettings? draft,
  required InvoiceTemplateChoice? template,
}) {
  final savedSettings = ref.read(printSettingsProvider).value;
  final savedTemplate = ref.read(invoiceTemplateProvider).value;
  final settingsChanged =
      draft != null &&
      savedSettings != null &&
      !mapEquals(
        PrintSettingsRepository.cloudJsonOf(draft),
        PrintSettingsRepository.cloudJsonOf(savedSettings),
      );
  final templateChanged =
      template != null && savedTemplate != null && template != savedTemplate;
  ref
      .read(printSettingsUnsavedProvider.notifier)
      .set(dirty: settingsChanged || templateChanged);
}
