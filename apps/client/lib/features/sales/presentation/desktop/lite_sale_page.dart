import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/add_party_dialog.dart';
import 'package:billing_baba/features/print/presentation/desktop/widgets/sale_invoice_print_actions.dart';
import 'package:billing_baba/features/sales/application/add_sale_form_provider.dart';
import 'package:billing_baba/features/sales/application/lite_sale_rules.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/lite_sale_preview_data.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_item_name_autocomplete_field.dart';
import 'package:billing_baba/features/sales/utils/sale_low_stock_confirm_flow.dart';
import 'package:billing_baba/features/settings/application/invoice_template_provider.dart';
import 'package:billing_baba/features/settings/application/print_settings_provider.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/invoice_preview_widget.dart';
import 'package:billing_baba/features/settings/services/sale_invoice_whatsapp_actions.dart';
import 'package:billing_baba/shared/forms/transaction_party_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _border = Color(0xFFE0E0E0);
const _narrowWidth = 960.0;
const _previewDebounce = Duration(milliseconds: 350);

/// Compact "Lite Sale" screen: customer, items, received amount and a live
/// bill preview with one-tap Save & New / WhatsApp / Print / Download.
class DesktopLiteSalePage extends ConsumerStatefulWidget {
  const DesktopLiteSalePage({
    required this.sessionKey,
    required this.onClose,
    required this.onReset,
    super.key,
  });

  final String sessionKey;

  /// Closes the screen (the parent confirms and leaves).
  final Future<void> Function() onClose;

  /// Clears the form for the next customer.
  final VoidCallback onReset;

  @override
  ConsumerState<DesktopLiteSalePage> createState() =>
      _DesktopLiteSalePageState();
}

class _DesktopLiteSalePageState extends ConsumerState<DesktopLiteSalePage> {
  Timer? _previewTimer;
  InvoicePreviewData? _previewData;
  bool _busy = false;

  /// True while "Fully Received" is ticked, so the amount follows the total.
  bool _fullyReceived = false;

  AddSaleForm get _notifier =>
      ref.read(addSaleFormProvider(sessionKey: widget.sessionKey).notifier);

  AddSaleFormState get _form =>
      ref.read(addSaleFormProvider(sessionKey: widget.sessionKey));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Lite sales start unpaid; "Fully Received" or an amount marks payment.
      if (_form.saleType == SaleType.cash) {
        _notifier.toggleSaleType(SaleType.credit);
      }
      _refreshPreview();
    });
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    super.dispose();
  }

  void _schedulePreview() {
    _previewTimer?.cancel();
    _previewTimer = Timer(_previewDebounce, () {
      if (mounted) _refreshPreview();
    });
  }

  void _refreshPreview() {
    setState(() {
      _previewData = liteSalePreviewData(
        _form,
        ref.read(currentBusinessProvider),
      );
    });
  }

  void _onFormChanged(AddSaleFormState? previous, AddSaleFormState next) {
    if (_fullyReceived &&
        next.receivedEnabled &&
        (next.receivedAmount - next.invoiceTotal).abs() > 0.004) {
      _notifier.updateReceivedAmount(next.invoiceTotal);
    }
    _schedulePreview();
  }

  Future<void> _switchToFullMode() async {
    await ref
        .read(saleInvoiceSettingsProvider.notifier)
        .updateSettings(
          (s) => s.copyWith(billingFormMode: SaleBillingFormMode.fullSale),
        );
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Saves the sale; returns its document id, or null when it was not saved.
  Future<String?> _save() async {
    final error = liteSaleValidationError(_form);
    if (error != null) {
      _toast(error);
      return null;
    }

    // A customer typed by name only becomes a real party so the sale can be
    // linked, reused next time, and carry a balance.
    final form = _form;
    final existing = resolveTransactionParty(
      parties: ref.read(partiesListProvider),
      partyId: form.partyId,
      partyName: form.billingName,
    );
    if (existing == null) {
      try {
        final created = await ref
            .read(partyListProvider.notifier)
            .createParty(
              AddPartyResult(
                partyName: form.billingName.trim(),
                phone: form.phone.trim(),
              ),
              selectCreated: false,
            );
        _notifier.updateParty(partyId: created.id, partyName: created.name);
      } on Object catch (e) {
        _toast('Could not add the customer: $e');
        return null;
      }
    }
    if (!mounted) return null;

    if (!await confirmSaleLowStockBeforeFinalize(
      context,
      ref,
      _form.items,
    )) {
      return null;
    }

    final result = await _notifier.saveInvoice(requirePhone: false);
    if (!result.isSuccess) {
      _toast(result.error ?? 'Could not save the sale');
      return null;
    }
    return _form.documentId;
  }

  String _filename() {
    final number = _form.invoiceNumber.trim();
    return SaleInvoicePrintActions.filenameFor(
      number.isEmpty || number == 'Auto'
          ? (_form.documentId ?? 'invoice')
          : number,
    );
  }

  /// Runs [action] on the saved sale, then clears the form for the next one.
  Future<void> _saveThen(
    Future<void> Function(String docId) action, {
    bool needsPhone = false,
  }) async {
    if (_busy) return;
    if (needsPhone && _form.phone.trim().isEmpty) {
      _toast("Enter the customer's phone number to send on WhatsApp");
      return;
    }
    setState(() => _busy = true);
    try {
      final docId = await _save();
      if (docId == null || !mounted) return;
      await action(docId);
      if (!mounted) return;
      _fullyReceived = false;
      widget.onReset();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _notifier.toggleSaleType(SaleType.credit);
      });
      _toast('Sale saved');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveAndNew() => _saveThen((_) async {});

  Future<void> _print() => _saveThen(
    (docId) => SaleInvoicePrintActions.preview(
      context,
      ref,
      docId,
      filename: _filename(),
    ),
  );

  Future<void> _download() => _saveThen(
    (docId) => SaleInvoicePrintActions.save(
      context,
      ref,
      docId,
      filename: _filename(),
    ),
  );

  Future<void> _whatsApp() => _saveThen((docId) async {
    final partyPhone = SaleInvoiceWhatsAppActions.resolvePartyPhone(
      formPhone: _form.phone,
    );
    final outcome = await SaleInvoiceWhatsAppActions.sendInvoiceNow(
      context,
      ref,
      documentId: docId,
      isDraft: false,
      partyPhone: partyPhone,
    );
    if (outcome == null || !mounted) return;
    await SaleInvoiceWhatsAppActions.handleOutcome(
      context,
      ref,
      documentId: docId,
      isDraft: false,
      partyPhone: partyPhone,
      outcome: outcome,
    );
  }, needsPhone: true);

  void _setFullyReceived({required bool on}) {
    _fullyReceived = on;
    if (on) {
      _notifier
        ..toggleReceived(enabled: true)
        ..updateReceivedAmount(_form.invoiceTotal);
    } else {
      _notifier.toggleReceived(enabled: false);
    }
    setState(() {});
  }

  void _setReceivedAmount(double value) {
    _fullyReceived = false;
    if (value > 0) {
      _notifier
        ..toggleReceived(enabled: true)
        ..updateReceivedAmount(value);
    } else {
      _notifier.toggleReceived(enabled: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AddSaleFormState>(
      addSaleFormProvider(sessionKey: widget.sessionKey),
      _onFormChanged,
    );

    return ColoredBox(
      color: AppColors.background,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.lgBorder,
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LiteHeader(
                onClose: () => unawaited(widget.onClose()),
                onSwitchToFull: () => unawaited(_switchToFullMode()),
              ),
              const Divider(height: 1, color: _border),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final form = _LiteForm(
                      sessionKey: widget.sessionKey,
                      onFullyReceived: _setFullyReceived,
                      onReceivedAmount: _setReceivedAmount,
                      fullyReceived: _fullyReceived,
                    );
                    final actions = _ActionBar(
                      busy: _busy,
                      onSaveAndNew: () => unawaited(_saveAndNew()),
                      onWhatsApp: () => unawaited(_whatsApp()),
                      onPrint: () => unawaited(_print()),
                      onDownload: () => unawaited(_download()),
                    );
                    if (constraints.maxWidth < _narrowWidth) {
                      return Column(
                        children: [
                          Expanded(child: form),
                          const Divider(height: 1, color: _border),
                          Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: actions,
                          ),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 11, child: form),
                        const VerticalDivider(width: 1, color: _border),
                        Expanded(
                          flex: 9,
                          child: _PreviewPane(
                            data: _previewData,
                            actions: actions,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiteHeader extends StatelessWidget {
  const _LiteHeader({required this.onClose, required this.onSwitchToFull});

  final VoidCallback onClose;
  final VoidCallback onSwitchToFull;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          const Text(
            'Sale',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          const SizedBox(height: 22, child: VerticalDivider(color: _border)),
          const SizedBox(width: AppSpacing.sm),
          const Text(
            'Switch to Full Mode',
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
          const SizedBox(width: AppSpacing.xs),
          Switch(
            key: const Key('lite-sale-switch-to-full'),
            value: false,
            onChanged: (_) => onSwitchToFull(),
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.primary,
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Close',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

class _PreviewPane extends ConsumerWidget {
  const _PreviewPane({required this.data, required this.actions});

  final InvoicePreviewData? data;
  final Widget actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(printSettingsProvider).asData?.value ??
        const PrintSettings.defaults();
    final template =
        ref.watch(invoiceTemplateProvider).asData?.value ??
        const InvoiceTemplateChoice();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: InvoicePreviewWidget(
              settings: settings,
              template: template,
              data: data,
            ),
          ),
        ),
        const Divider(height: 1, color: _border),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: actions,
        ),
      ],
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.busy,
    required this.onSaveAndNew,
    required this.onWhatsApp,
    required this.onPrint,
    required this.onDownload,
  });

  final bool busy;
  final VoidCallback onSaveAndNew;
  final VoidCallback onWhatsApp;
  final VoidCallback onPrint;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    Widget round(IconData icon, String tooltip, VoidCallback onTap, Key key) {
      return IconButton.outlined(
        key: key,
        tooltip: tooltip,
        onPressed: busy ? null : onTap,
        icon: Icon(icon, size: 20),
        style: IconButton.styleFrom(
          fixedSize: const Size(44, 44),
          side: const BorderSide(color: _border),
          foregroundColor: AppColors.primary,
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FilledButton(
          key: const Key('lite-sale-save-new'),
          onPressed: busy ? null : onSaveAndNew,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(180, 46),
            shape: const StadiumBorder(),
          ),
          child: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Save & New'),
        ),
        const SizedBox(width: AppSpacing.md),
        round(
          LucideIcons.messageCircle,
          'Save & send on WhatsApp',
          onWhatsApp,
          const Key('lite-sale-whatsapp'),
        ),
        const SizedBox(width: AppSpacing.sm),
        round(
          LucideIcons.printer,
          'Save & print',
          onPrint,
          const Key('lite-sale-print'),
        ),
        const SizedBox(width: AppSpacing.sm),
        round(
          LucideIcons.download,
          'Save & download PDF',
          onDownload,
          const Key('lite-sale-download'),
        ),
      ],
    );
  }
}

class _LiteForm extends ConsumerWidget {
  const _LiteForm({
    required this.sessionKey,
    required this.fullyReceived,
    required this.onFullyReceived,
    required this.onReceivedAmount,
  });

  final String sessionKey;
  final bool fullyReceived;
  final void Function({required bool on}) onFullyReceived;
  final ValueChanged<double> onReceivedAmount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(addSaleFormProvider(sessionKey: sessionKey));
    final notifier = ref.read(
      addSaleFormProvider(sessionKey: sessionKey).notifier,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _CustomerNameField(
                  name: form.billingName,
                  onChanged: notifier.updateBillingName,
                  onPartySelected: (party) => notifier.updateParty(
                    partyId: party.id,
                    partyName: party.name,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: _SyncedField(
                  key: const Key('lite-sale-phone'),
                  value: form.phone,
                  label: 'Customer Phone Number',
                  hint: 'Enter Number',
                  prefix: const Text('+91  '),
                  keyboardType: TextInputType.phone,
                  formatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  onChanged: notifier.updatePhone,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(height: 1, color: _border),
          const SizedBox(height: AppSpacing.md),
          _ItemsTable(sessionKey: sessionKey),
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1, color: _border),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              TextButton.icon(
                key: const Key('lite-sale-add-row'),
                onPressed: notifier.addLineItem,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Row'),
              ),
              const Spacer(),
              const Text(
                'Sub Total  ',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              Text(
                _money(form.subtotal),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const Divider(height: AppSpacing.xl, color: _border),
          _ReceivedRow(
            form: form,
            fullyReceived: fullyReceived,
            onFullyReceived: onFullyReceived,
            onAmount: onReceivedAmount,
          ),
          const SizedBox(height: AppSpacing.lg),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: AppRadius.mdBorder,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  const Text(
                    'Total Amount (₹)',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _money(form.invoiceTotal),
                    key: const Key('lite-sale-total'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _money(double value) => value.toStringAsFixed(2);

String _plain(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

InputDecoration _decoration({
  String? label,
  String? hint,
  Widget? prefix,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefix: prefix,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: _border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: _border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
    ),
  );
}

/// Text field that follows [value] changed from outside (party picked, form
/// reset) but never fights the user while they are typing in it.
class _SyncedField extends StatefulWidget {
  const _SyncedField({
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.prefix,
    this.keyboardType,
    this.formatters,
    this.textAlign = TextAlign.start,
    super.key,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? label;
  final String? hint;
  final Widget? prefix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final TextAlign textAlign;

  @override
  State<_SyncedField> createState() => _SyncedFieldState();
}

class _SyncedFieldState extends State<_SyncedField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  final FocusNode _focus = FocusNode();

  @override
  void didUpdateWidget(covariant _SyncedField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focus,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.formatters,
      textAlign: widget.textAlign,
      decoration: _decoration(
        label: widget.label,
        hint: widget.hint,
        prefix: widget.prefix,
      ),
      onChanged: widget.onChanged,
    );
  }
}

/// A number box that shows nothing for zero and follows outside changes.
class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SyncedField(
      value: value == 0 ? '' : _plain(value),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      formatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.]'))],
      textAlign: TextAlign.right,
      onChanged: (text) => onChanged(double.tryParse(text) ?? 0),
    );
  }
}

class _CustomerNameField extends ConsumerStatefulWidget {
  const _CustomerNameField({
    required this.name,
    required this.onChanged,
    required this.onPartySelected,
  });

  final String name;
  final ValueChanged<String> onChanged;
  final ValueChanged<PartyModel> onPartySelected;

  @override
  ConsumerState<_CustomerNameField> createState() => _CustomerNameFieldState();
}

class _CustomerNameFieldState extends ConsumerState<_CustomerNameField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.name,
  );
  final FocusNode _focus = FocusNode();

  @override
  void didUpdateWidget(covariant _CustomerNameField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _controller.text != widget.name) {
      _controller.text = widget.name;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  static const _addNewOption = PartyModel(id: '', name: '', phone: '');

  Future<void> _addNewCustomer() async {
    final result = await showAddPartyDialog(context);
    if (result == null || !mounted) return;
    ref.invalidate(partyListProvider);
    try {
      await ref.read(partyListProvider.future);
    } on Object {
      // Fall back to whatever is cached.
    }
    if (!mounted) return;
    final match = ref
        .read(partiesListProvider)
        .where((party) => party.name == result.partyName)
        .firstOrNull;
    if (match != null) {
      _controller.text = match.name;
      widget.onPartySelected(match);
    } else {
      _controller.text = result.partyName;
      widget.onChanged(result.partyName);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<PartyModel>(
      textEditingController: _controller,
      focusNode: _focus,
      displayStringForOption: (party) =>
          identical(party, _addNewOption) ? _controller.text : party.name,
      optionsBuilder: (value) {
        final query = value.text.trim().toLowerCase();
        final matches = ref.read(partiesListProvider).where((party) {
          if (query.isEmpty) return true;
          return party.name.toLowerCase().contains(query) ||
              party.phone.contains(query);
        });
        return [...matches.take(50), _addNewOption];
      },
      onSelected: (party) {
        if (identical(party, _addNewOption)) {
          unawaited(_addNewCustomer());
        } else {
          widget.onPartySelected(party);
        }
      },
      fieldViewBuilder: (context, controller, focusNode, onSubmit) {
        return TextField(
          key: const Key('lite-sale-customer-name'),
          controller: controller,
          focusNode: focusNode,
          decoration: _decoration(label: 'Customer Name*', hint: 'Enter Name'),
          onChanged: widget.onChanged,
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260, maxWidth: 420),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final party in options)
                    if (identical(party, _addNewOption))
                      ListTile(
                        key: const Key('lite-sale-add-customer'),
                        dense: true,
                        leading: const Icon(
                          Icons.add_circle_outline,
                          color: AppColors.primary,
                        ),
                        title: const Text(
                          'Add new customer',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => onSelected(party),
                      )
                    else
                      ListTile(
                        dense: true,
                        title: Text(party.name),
                        subtitle: party.phone.isEmpty
                            ? null
                            : Text(party.phone),
                        onTap: () => onSelected(party),
                      ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ItemsTable extends ConsumerWidget {
  const _ItemsTable({required this.sessionKey});

  final String sessionKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(
      addSaleFormProvider(sessionKey: sessionKey).select((f) => f.items),
    );
    final notifier = ref.read(
      addSaleFormProvider(sessionKey: sessionKey).notifier,
    );

    const headerStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary,
      letterSpacing: 0.3,
    );

    Widget header(String text, {TextAlign align = TextAlign.start}) =>
        Text(text, style: headerStyle, textAlign: align);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(width: 28, child: header('#')),
            Expanded(flex: 6, child: header('ITEM')),
            const SizedBox(width: AppSpacing.sm),
            Expanded(flex: 2, child: header('QTY', align: TextAlign.right)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(flex: 3, child: header('PRICE', align: TextAlign.right)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 3,
              child: header('DISCOUNT(%)', align: TextAlign.right),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(flex: 3, child: header('TOTAL', align: TextAlign.right)),
            const SizedBox(width: 36),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final (index, item) in items.indexed)
          Padding(
            key: ValueKey(item.id),
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                Expanded(
                  flex: 6,
                  child: SaleItemNameAutocompleteField(
                    value: item.itemName,
                    onChanged: (value) => notifier.updateLineItem(
                      index,
                      item.copyWith(itemName: value),
                    ),
                    onItemSelected: (catalog) =>
                        notifier.selectCatalogItem(index, catalog),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: _NumberField(
                    key: Key('lite-sale-qty-$index'),
                    value: item.qty,
                    onChanged: (v) => notifier.updateLineItem(
                      index,
                      item.copyWith(qty: v),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 3,
                  child: _NumberField(
                    key: Key('lite-sale-price-$index'),
                    value: item.pricePerUnit,
                    onChanged: (v) => notifier.updateLineItem(
                      index,
                      item.copyWith(
                        pricePerUnit: v,
                        priceManuallyOverridden: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 3,
                  child: _NumberField(
                    key: Key('lite-sale-discount-$index'),
                    value: item.discountPercent,
                    onChanged: (v) => notifier.updateLineItem(
                      index,
                      item.copyWith(discountPercent: v.clamp(0, 100)),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 3,
                  child: Text(
                    _money(item.amount),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                SizedBox(
                  width: 36,
                  child: items.length > 1
                      ? IconButton(
                          tooltip: 'Remove row',
                          iconSize: 18,
                          onPressed: () => notifier.removeLineItem(index),
                          icon: const Icon(LucideIcons.trash2),
                        )
                      : null,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ReceivedRow extends StatelessWidget {
  const _ReceivedRow({
    required this.form,
    required this.fullyReceived,
    required this.onFullyReceived,
    required this.onAmount,
  });

  final AddSaleFormState form;
  final bool fullyReceived;
  final void Function({required bool on}) onFullyReceived;
  final ValueChanged<double> onAmount;

  @override
  Widget build(BuildContext context) {
    final received = form.receivedEnabled ? form.receivedAmount : 0.0;
    final balance = (form.invoiceTotal - received).clamp(0, double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text(
              'Received',
              style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
            ),
            const Spacer(),
            Checkbox(
              key: const Key('lite-sale-fully-received'),
              value: fullyReceived,
              activeColor: AppColors.primary,
              onChanged: (v) => onFullyReceived(on: v ?? false),
            ),
            const Text('Fully Received'),
            const SizedBox(width: AppSpacing.md),
            SizedBox(
              width: 200,
              child: _NumberField(
                key: const Key('lite-sale-received'),
                value: received,
                onChanged: onAmount,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Balance: ${_money(balance.toDouble())}',
          key: const Key('lite-sale-balance'),
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
