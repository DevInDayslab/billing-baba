import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/documents/application/document_number_preview.dart';
import 'package:billing_baba/features/inventory/application/inventory_godowns_provider.dart';
import 'package:billing_baba/features/print/models/print_request.dart';
import 'package:billing_baba/features/print/presentation/desktop/widgets/document_print_actions.dart';
import 'package:billing_baba/features/sales/application/sale_document_form_provider.dart';
import 'package:billing_baba/features/sales/models/sale_document_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/billing_name_party_search_field.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/godown_label_selector.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_document_footer.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_document_line_items_table.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_indian_state_select_dropdown.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/desktop_sale_form_page_layout.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_single_date_picker.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_time_dropdown.dart';
import 'package:billing_baba/shared/navigation/transaction_detail_navigation.dart';
import 'package:billing_baba/shared/widgets/close_form_dialog.dart';
import 'package:billing_baba/shared/widgets/share_menu_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const SaleDocumentType _documentType = SaleDocumentType.proforma;
const _cardBorder = Color(0xFFE0E0E0);
const _sectionGap = 16.0;

class DesktopAddProformaPage extends ConsumerStatefulWidget {
  const DesktopAddProformaPage({
    this.proformaId,
    this.duplicateFromId,
    super.key,
  });

  final String? proformaId;
  final String? duplicateFromId;

  @override
  ConsumerState<DesktopAddProformaPage> createState() =>
      _AddProformaPageState();
}

class _AddProformaPageState extends ConsumerState<DesktopAddProformaPage> {
  var _initialized = false;

  bool get _isEditing => widget.proformaId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initializeForm());
  }

  Future<void> _initializeForm() async {
    final notifier = ref.read(saleDocumentFormProvider(_documentType).notifier);
    if (widget.duplicateFromId != null) {
      await notifier.duplicateDocument(widget.duplicateFromId!);
    } else if (widget.proformaId != null) {
      await notifier.loadDocument(widget.proformaId!);
    } else {
      notifier.openForm();
    }
    if (mounted) {
      setState(() => _initialized = true);
    }
  }

  Future<void> _handleClose() async {
    final confirmed = await showCloseFormDialog(
      context,
      title: 'Close Proforma Invoice',
    );
    if (!confirmed || !mounted) return;
    ref.read(saleDocumentFormProvider(_documentType).notifier).resetForm();
    returnToTransactionList(context, AppRoutes.saleProformaInvoice);
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(
      saleDocumentFormProvider(_documentType).select((form) => form.isLoading),
    );

    if (!_initialized || isLoading) {
      return const ColoredBox(
        color: AppColors.background,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _handleClose();
      },
      child: DesktopSaleFormPageLayout(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                _sectionGap,
                _sectionGap,
                _sectionGap,
                0,
              ),
              child: _ProformaPageHeader(
                isEditing: _isEditing,
                onClose: _handleClose,
              ),
            ),
            const SizedBox(height: _sectionGap),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: _sectionGap),
              child: _ProformaFormFields(),
            ),
            const SizedBox(height: _sectionGap),
            const SaleDocumentLineItemsTable(
              documentType: _documentType,
              embedded: true,
            ),
            const Divider(height: 1, color: desktopSaleFormCardBorder),
            const Padding(
              padding: EdgeInsets.all(_sectionGap),
              child: SaleDocumentFooter(documentType: _documentType),
            ),
          ],
        ),
        pinnedFooter: _ProformaBottomActionBar(
          isEditing: _isEditing,
          onSaved: () => returnToTransactionList(
            context,
            AppRoutes.saleProformaInvoice,
          ),
        ),
      ),
    );
  }
}

class _ProformaPageHeader extends ConsumerWidget {
  const _ProformaPageHeader({
    required this.isEditing,
    required this.onClose,
  });

  final bool isEditing;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(saleDocumentFormProvider(_documentType));
    final notifier = ref.read(
      saleDocumentFormProvider(_documentType).notifier,
    );

    return Row(
      children: [
        Text(
          isEditing ? 'Edit Proforma Invoice' : 'Proforma Invoice',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const Spacer(),
        _GodownSelector(
          value: form.godown,
          onSelected: notifier.updateGodown,
        ),
        const SizedBox(width: AppSpacing.xs),
        IconButton(
          onPressed: onClose,
          icon: const Icon(Icons.close, size: 20),
          color: AppColors.textSecondary,
          tooltip: 'Close',
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}

class _GodownSelector extends ConsumerWidget {
  const _GodownSelector({
    required this.value,
    required this.onSelected,
  });

  final String value;
  final void Function(String name, {String? godownId}) onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final godownsAsync = ref.watch(inventoryGodownsProvider);
    final options = godownsAsync.maybeWhen(
      data: (godowns) => godowns.map((godown) => godown.name).toList(),
      orElse: () => SaleDropdownOptions.godowns,
    );

    return GodownLabelSelector(
      value: value,
      options: options,
      onSelected: (name) {
        final godowns = ref.read(inventoryGodownsProvider).value ?? [];
        final match = godowns
            .where((godown) => godown.name == name)
            .firstOrNull;
        onSelected(name, godownId: match?.id);
      },
    );
  }
}

class _ProformaFormFields extends ConsumerStatefulWidget {
  const _ProformaFormFields();

  @override
  ConsumerState<_ProformaFormFields> createState() =>
      _ProformaFormFieldsState();
}

class _ProformaFormFieldsState extends ConsumerState<_ProformaFormFields> {
  final _invoiceDatePickerKey = GlobalKey<SaleSingleDatePickerAnchorState>();

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(saleDocumentFormProvider(_documentType));
    final notifier = ref.read(
      saleDocumentFormProvider(_documentType).notifier,
    );
    final preview = watchDocumentNumberPreview(
      ref,
      _documentType.documentSeries,
    );
    final displayNumber = resolveDocumentNumberDisplay(
      documentId: form.documentId,
      currentNumber: form.refNo,
      preview: preview,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: _RequiredLabeledField(
            label: 'Party',
            child: BillingNamePartySearchField(
              value: form.party,
              selectedPartyId: form.partyId,
              hasError: form.partyHasError,
              emptyPlaceholder: 'Search Party Name',
              errorMessage: 'Party is required',
              onSelected: notifier.updateParty,
              onPartySelectedWithId: (partyId, name) =>
                  notifier.updatePartyWithId(partyId: partyId, partyName: name),
            ),
          ),
        ),
        const SizedBox(width: _sectionGap),
        SizedBox(
          width: 200,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LabeledField(
                label: 'Ref No.',
                child: _SaleTextField(
                  initialValue: displayNumber,
                  hintText: 'Ref No.',
                  readOnly: true,
                  filled: true,
                  onChanged: (_) {},
                ),
              ),
              const SizedBox(height: _sectionGap),
              _LabeledField(
                label: 'Invoice Date',
                child: SaleSingleDatePickerAnchor(
                  key: _invoiceDatePickerKey,
                  selectedDate: form.invoiceDate,
                  onDateSelected: notifier.updateInvoiceDate,
                  child: _PickerField(
                    value: formatSaleSingleDate(form.invoiceDate),
                    icon: Icons.calendar_today_outlined,
                    onTap: () => _invoiceDatePickerKey.currentState?.toggle(),
                  ),
                ),
              ),
              const SizedBox(height: _sectionGap),
              _LabeledField(
                label: 'Time',
                child: SaleTimeDropdown(
                  value: form.invoiceTime,
                  onSelected: notifier.updateInvoiceTime,
                ),
              ),
              const SizedBox(height: _sectionGap),
              _LabeledField(
                label: 'State of supply',
                child: SaleIndianStateSelectDropdown(
                  value: form.stateOfSupply,
                  onSelected: notifier.updateStateOfSupply,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProformaBottomActionBar extends ConsumerWidget {
  const _ProformaBottomActionBar({
    required this.isEditing,
    required this.onSaved,
  });

  final bool isEditing;
  final VoidCallback onSaved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(saleDocumentFormProvider(_documentType));
    final notifier = ref.read(
      saleDocumentFormProvider(_documentType).notifier,
    );
    final isSaving = form.isSaving;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _sectionGap,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          if (form.documentId != null)
            OutlinedButton.icon(
              onPressed: isSaving
                  ? null
                  : () => _handlePrintPreview(context, ref, form),
              icon: const Icon(Icons.print_outlined, size: 16),
              label: const Text(
                'Print / Preview',
                style: TextStyle(fontSize: 13),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                side: const BorderSide(color: _cardBorder),
              ),
            ),
          const Spacer(),
          ShareMenuButton(
            onChannelSelected: isSaving
                ? null
                : (_) => _handleSaveAndShare(context, ref, notifier),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton(
            onPressed: isSaving
                ? null
                : () => _handleSave(context, ref, notifier),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 8,
              ),
            ),
            child: isSaving
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text('Saving...', style: TextStyle(fontSize: 13)),
                    ],
                  )
                : const Text('Save', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  String _filename(SaleDocumentFormState form) {
    final number = form.refNo.trim();
    if (number.isNotEmpty) {
      return DocumentPrintActions.filenameFor(number);
    }
    final id = form.documentId;
    return id == null ? 'proforma' : DocumentPrintActions.filenameFor(id);
  }

  Future<void> _handlePrintPreview(
    BuildContext context,
    WidgetRef ref,
    SaleDocumentFormState form,
  ) async {
    final docId = form.documentId;
    if (docId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Save the proforma invoice before printing'),
        ),
      );
      return;
    }
    await DocumentPrintActions.preview(
      context,
      ref,
      PrintRequest.proformaInvoice(docId),
      filename: _filename(form),
    );
  }

  Future<void> _handleSaveAndShare(
    BuildContext context,
    WidgetRef ref,
    SaleDocumentFormNotifier notifier,
  ) async {
    final form = ref.read(saleDocumentFormProvider(_documentType));
    if (form.isSaving) return;

    final error = await notifier.saveDraft();
    if (!context.mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return;
    }

    _showSaveSuccessSnackBar(context);
    final saved = ref.read(saleDocumentFormProvider(_documentType));
    final docId = saved.documentId;
    if (docId == null) {
      onSaved();
      return;
    }
    await DocumentPrintActions.share(
      context,
      ref,
      PrintRequest.proformaInvoice(docId),
      filename: _filename(saved),
    );
    if (context.mounted) onSaved();
  }

  void _showSaveSuccessSnackBar(BuildContext context) {
    final message = isEditing
        ? 'Proforma invoice updated successfully.'
        : 'Proforma invoice created successfully.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _handleSave(
    BuildContext context,
    WidgetRef ref,
    SaleDocumentFormNotifier notifier,
  ) async {
    final form = ref.read(saleDocumentFormProvider(_documentType));
    if (form.isSaving) return;

    final error = await notifier.saveDraft();
    if (!context.mounted) return;

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return;
    }

    _showSaveSuccessSnackBar(context);
    ref.read(saleDocumentFormProvider(_documentType).notifier).resetForm();
    onSaved();
  }
}

class _RequiredLabeledField extends StatelessWidget {
  const _RequiredLabeledField({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RichText(
          text: TextSpan(
            style: saleFieldLabelStyle,
            children: [
              TextSpan(text: label),
              const TextSpan(
                text: ' *',
                style: TextStyle(color: saleFieldErrorColor),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: saleFieldLabelStyle),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

class _SaleTextField extends StatefulWidget {
  const _SaleTextField({
    required this.initialValue,
    required this.onChanged,
    this.hintText,
    this.readOnly = false,
    this.filled = false,
  });

  final String initialValue;
  final ValueChanged<String> onChanged;
  final String? hintText;
  final bool readOnly;
  final bool filled;

  @override
  State<_SaleTextField> createState() => _SaleTextFieldState();
}

class _SaleTextFieldState extends State<_SaleTextField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(_SaleTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue &&
        widget.initialValue != _controller.text) {
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      style: saleFieldTextStyle,
      readOnly: widget.readOnly,
      decoration: buildSaleFieldDecoration(
        hint: widget.hintText,
        filled: widget.filled,
      ),
      onChanged: widget.onChanged,
    );
  }
}

class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SaleFieldTrigger(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Text(
              value,
              style: saleFieldTextStyle,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Icon(icon, size: 15, color: AppColors.textSecondary),
        ],
      ),
    );
  }
}
