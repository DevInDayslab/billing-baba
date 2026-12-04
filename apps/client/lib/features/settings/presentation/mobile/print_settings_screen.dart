import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/application/invoice_template_provider.dart';
import 'package:billing_baba/features/settings/application/print_settings_leave_guard.dart';
import 'package:billing_baba/features/settings/application/print_settings_provider.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/presentation/common/invoice_template_picker.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_card.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_settings_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobilePrintSettingsScreen extends ConsumerStatefulWidget {
  const MobilePrintSettingsScreen({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<MobilePrintSettingsScreen> createState() =>
      _MobilePrintSettingsScreenState();
}

class _MobilePrintSettingsScreenState
    extends ConsumerState<MobilePrintSettingsScreen> {
  PrintSettings? _draft;
  InvoiceTemplateChoice? _template;
  bool _saving = false;

  void _change({PrintSettings? draft, InvoiceTemplateChoice? template}) {
    setState(() {
      if (draft != null) _draft = draft;
      if (template != null) _template = template;
    });
    _syncUnsaved();
  }

  /// Tells the route guard whether leaving now would lose changes.
  void _syncUnsaved() =>
      syncPrintSettingsUnsaved(ref, draft: _draft, template: _template);

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || _saving) return;

    setState(() => _saving = true);
    try {
      final template = _template;
      if (template != null) {
        await ref.read(invoiceTemplateProvider.notifier).save(template);
      }
      await ref.read(printSettingsProvider.notifier).save(draft);
      _syncUnsaved();
      if (!mounted) return;
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save settings: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(printSettingsProvider);
    _template ??= ref.watch(invoiceTemplateProvider).value;
    ref.listen(printSettingsDiscardTickProvider, (_, _) {
      setState(() {
        _draft = null;
        _template = null;
      });
    });

    return settingsAsync.when(
      loading: () => MobileSettingsDetailPage(
        title: 'Print Settings',
        subtitle: widget.embedded
            ? null
            : 'Printer type, layout, and invoice content',
        embedded: widget.embedded,
        isLoading: true,
        body: const SizedBox.shrink(),
      ),
      error: (error, _) => MobileSettingsDetailPage(
        title: 'Print Settings',
        subtitle: widget.embedded
            ? null
            : 'Printer type, layout, and invoice content',
        embedded: widget.embedded,
        errorMessage: 'Failed to load print settings',
        onRetry: () => ref.invalidate(printSettingsProvider),
        body: const SizedBox.shrink(),
      ),
      data: (settings) {
        _draft ??= settings;
        final draft = _draft!;

        return MobileSettingsDetailPage(
          title: 'Print Settings',
          subtitle: widget.embedded
              ? null
              : 'Printer type, layout, and invoice content',
          embedded: widget.embedded,
          saveLabel: 'Save',
          onSave: _save,
          isSaving: _saving,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MobileCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    RadioListTile<PrinterType>(
                      title: const Text('Thermal printer'),
                      subtitle: const Text('58mm / 80mm receipt printers'),
                      value: PrinterType.thermal,
                      groupValue: draft.printerType,
                      onChanged: (value) {
                        if (value == null) return;
                        _change(draft: draft.copyWith(printerType: value));
                      },
                    ),
                    const Divider(height: 1),
                    RadioListTile<PrinterType>(
                      title: const Text('Regular printer'),
                      subtitle: const Text('A4 / letter invoice printing'),
                      value: PrinterType.regular,
                      groupValue: draft.printerType,
                      onChanged: (value) {
                        if (value == null) return;
                        _change(draft: draft.copyWith(printerType: value));
                      },
                    ),
                  ],
                ),
              ),
              if (draft.printerType == PrinterType.regular) ...[
                const SizedBox(height: AppSpacing.md),
                MobileCard(
                  child: InvoiceTemplatePicker(
                    value: _template ?? const InvoiceTemplateChoice(),
                    onChanged: (choice) => _change(template: choice),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              MobileCard(
                padding: EdgeInsets.zero,
                child: SwitchListTile(
                  title: const Text('Print company logo'),
                  value: draft.printCompanyLogo,
                  onChanged: (value) =>
                      _change(draft: draft.copyWith(printCompanyLogo: value)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
