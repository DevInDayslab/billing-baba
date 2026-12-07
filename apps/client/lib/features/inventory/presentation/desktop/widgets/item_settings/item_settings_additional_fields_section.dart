import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/item_settings_info_catalog.dart';
import 'package:billing_baba/features/inventory/models/item_vyapar_settings.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_vyapar_form_widgets.dart';
import 'package:billing_baba/features/inventory/utils/item_batch_tracking_config.dart';
import 'package:billing_baba/features/inventory/utils/item_vyapar_label_codec.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/settings_info_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_field_label_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:flutter/material.dart';

/// MRP, serial, and batch field toggles (shared by full settings and Add Item flow).
class ItemSettingsAdditionalFieldsSection extends StatelessWidget {
  const ItemSettingsAdditionalFieldsSection({
    required this.settings,
    required this.onPatch,
    super.key,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;

  @override
  Widget build(BuildContext context) {
    final v = settings.vyapar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'MRP/Price',
          style: AppTypography.inter(
            fontSize: AppTypography.bodySmallSize,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _LabeledFieldRow(
          enabled: v.mrpEnabled,
          storedLabel: v.mrpLabel,
          defaultHint: ItemVyaparDefaultLabels.mrp,
          infoKey: ItemSettingsInfoKey.mrp,
          onEnabled: (e) => onPatch(
            (s) => s.copyWithVyapar((vy) => vy.copyWith(mrpEnabled: e)),
          ),
          onLabel: (t) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(
                mrpLabel: ItemVyaparLabelCodec.normalizeOnSave(
                  t,
                  ItemVyaparDefaultLabels.mrp,
                ),
              ),
            ),
          ),
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Calculate Sale Price From MRP & Disc.',
          value: v.calculateSalePriceFromMrpDisc,
          infoKey: ItemSettingsInfoKey.calculateSalePriceFromMrpDisc,
          onChanged: (val) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(calculateSalePriceFromMrpDisc: val ?? false),
            ),
          ),
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Use MRP for Batch Tracking',
          value: v.useMrpForBatchTracking,
          onChanged: (val) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(useMrpForBatchTracking: val ?? false),
            ),
          ),
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Calculate Tax based on MRP',
          value: settings.calculateTaxBasedOnMrp,
          infoKey: ItemSettingsInfoKey.calculateTaxBasedOnMrp,
          onChanged: (val) => onPatch(
            (s) => s.copyWith(calculateTaxBasedOnMrp: val ?? false),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Text(
              'Serial No. Tracking',
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            SettingsInfoHoverIcon(
              heading: 'Serial No. Tracking',
              sections: ItemSettingsInfoCatalog.sectionsFor(
                ItemSettingsInfoKey.serialTracking,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _LabeledFieldRow(
          enabled: v.serialTrackingEnabled,
          storedLabel: v.serialFieldLabel,
          defaultHint: ItemVyaparDefaultLabels.serial,
          onEnabled: (e) => onPatch(
            (s) => s.copyWithVyapar((vy) => vy.withSerialTrackingExclusive(e)),
          ),
          onLabel: (t) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(
                serialFieldLabel: ItemVyaparLabelCodec.normalizeOnSave(
                  t,
                  ItemVyaparDefaultLabels.serial,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Text(
              'Batch Tracking',
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            SettingsInfoHoverIcon(
              heading: 'Batch Tracking',
              sections: ItemSettingsInfoCatalog.sectionsFor(
                ItemSettingsInfoKey.batchTracking,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _BatchFieldRow(
          settings: settings,
          onPatch: onPatch,
          enabled: v.batchNoEnabled,
          storedLabel: v.batchNoLabel,
          defaultHint: ItemVyaparDefaultLabels.batchNo,
          onToggle: (e) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy
                  .copyWith(
                    batchNoEnabled: e,
                    serialTrackingEnabled: e ? false : vy.serialTrackingEnabled,
                  )
                  .withSyncedBatchTrackingEnabled(),
            ),
          ),
          onLabel: (t) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(
                batchNoLabel: ItemVyaparLabelCodec.normalizeOnSave(
                  t,
                  ItemVyaparDefaultLabels.batchNo,
                ),
              ),
            ),
          ),
        ),
        _BatchDateFieldRow(
          settings: settings,
          onPatch: onPatch,
          enabled: v.batchExpDateEnabled,
          defaultHint: ItemVyaparDefaultLabels.expDate,
          storedLabel: v.batchExpDateLabel,
          formatId: v.batchExpDateFormatId,
          onToggle: (e) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy
                  .copyWith(
                    batchExpDateEnabled: e,
                    serialTrackingEnabled: e ? false : vy.serialTrackingEnabled,
                  )
                  .withSyncedBatchTrackingEnabled(),
            ),
          ),
          onLabel: (t) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(
                batchExpDateLabel: ItemVyaparLabelCodec.normalizeOnSave(
                  t,
                  ItemVyaparDefaultLabels.expDate,
                ),
              ),
            ),
          ),
          onFormat: (id) => onPatch(
            (s) =>
                s.copyWithVyapar((vy) => vy.copyWith(batchExpDateFormatId: id)),
          ),
        ),
        _BatchDateFieldRow(
          settings: settings,
          onPatch: onPatch,
          enabled: v.batchMfgDateEnabled,
          defaultHint: ItemVyaparDefaultLabels.mfgDate,
          storedLabel: v.batchMfgDateLabel,
          formatId: v.batchMfgDateFormatId,
          onToggle: (e) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy
                  .copyWith(
                    batchMfgDateEnabled: e,
                    serialTrackingEnabled: e ? false : vy.serialTrackingEnabled,
                  )
                  .withSyncedBatchTrackingEnabled(),
            ),
          ),
          onLabel: (t) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(
                batchMfgDateLabel: ItemVyaparLabelCodec.normalizeOnSave(
                  t,
                  ItemVyaparDefaultLabels.mfgDate,
                ),
              ),
            ),
          ),
          onFormat: (id) => onPatch(
            (s) =>
                s.copyWithVyapar((vy) => vy.copyWith(batchMfgDateFormatId: id)),
          ),
        ),
        _BatchFieldRow(
          settings: settings,
          onPatch: onPatch,
          enabled: v.batchModelNoEnabled,
          storedLabel: v.batchModelNoLabel,
          defaultHint: ItemVyaparDefaultLabels.modelNo,
          onToggle: (e) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy
                  .copyWith(
                    batchModelNoEnabled: e,
                    serialTrackingEnabled: e ? false : vy.serialTrackingEnabled,
                  )
                  .withSyncedBatchTrackingEnabled(),
            ),
          ),
          onLabel: (t) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(
                batchModelNoLabel: ItemVyaparLabelCodec.normalizeOnSave(
                  t,
                  ItemVyaparDefaultLabels.modelNo,
                ),
              ),
            ),
          ),
        ),
        _BatchFieldRow(
          settings: settings,
          onPatch: onPatch,
          enabled: v.batchSizeEnabled,
          storedLabel: v.batchSizeLabel,
          defaultHint: ItemVyaparDefaultLabels.size,
          onToggle: (e) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy
                  .copyWith(
                    batchSizeEnabled: e,
                    serialTrackingEnabled: e ? false : vy.serialTrackingEnabled,
                  )
                  .withSyncedBatchTrackingEnabled(),
            ),
          ),
          onLabel: (t) => onPatch(
            (s) => s.copyWithVyapar(
              (vy) => vy.copyWith(
                batchSizeLabel: ItemVyaparLabelCodec.normalizeOnSave(
                  t,
                  ItemVyaparDefaultLabels.size,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LabeledFieldRow extends StatefulWidget {
  const _LabeledFieldRow({
    required this.enabled,
    required this.storedLabel,
    required this.defaultHint,
    required this.onEnabled,
    required this.onLabel,
    this.infoKey,
  });

  final bool enabled;
  final String storedLabel;
  final String defaultHint;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<String> onLabel;
  final ItemSettingsInfoKey? infoKey;

  @override
  State<_LabeledFieldRow> createState() => _LabeledFieldRowState();
}

class _LabeledFieldRowState extends State<_LabeledFieldRow> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ItemVyaparLabelCodec.editorText(
        widget.storedLabel,
        widget.defaultHint,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _LabeledFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextText = ItemVyaparLabelCodec.editorText(
      widget.storedLabel,
      widget.defaultHint,
    );
    if (oldWidget.storedLabel != widget.storedLabel &&
        _controller.text != nextText) {
      _controller.text = nextText;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ItemSettingsCheckboxLeading(
            value: widget.enabled,
            onChanged: (v) => widget.onEnabled(v ?? false),
          ),
          if (widget.infoKey != null) ...[
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: SettingsInfoHoverIcon(
                heading: widget.defaultHint,
                sections: ItemSettingsInfoCatalog.sectionsFor(widget.infoKey!),
              ),
            ),
          ],
          Expanded(
            child: TextField(
              controller: _controller,
              enabled: widget.enabled,
              decoration: additionalItemFieldLabelDecoration(
                widget.defaultHint,
              ),
              onChanged: widget.onLabel,
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchFieldRow extends StatefulWidget {
  const _BatchFieldRow({
    required this.settings,
    required this.onPatch,
    required this.enabled,
    required this.storedLabel,
    required this.defaultHint,
    required this.onToggle,
    required this.onLabel,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;
  final bool enabled;
  final String storedLabel;
  final String defaultHint;
  final ValueChanged<bool> onToggle;
  final ValueChanged<String> onLabel;

  @override
  State<_BatchFieldRow> createState() => _BatchFieldRowState();
}

class _BatchFieldRowState extends State<_BatchFieldRow> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ItemVyaparLabelCodec.editorText(
        widget.storedLabel,
        widget.defaultHint,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _BatchFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextText = ItemVyaparLabelCodec.editorText(
      widget.storedLabel,
      widget.defaultHint,
    );
    if (oldWidget.storedLabel != widget.storedLabel &&
        _controller.text != nextText) {
      _controller.text = nextText;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ItemSettingsCheckboxLeading(
            value: widget.enabled,
            onChanged: (v) => widget.onToggle(v ?? false),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              enabled: widget.enabled,
              decoration: additionalItemFieldLabelDecoration(
                widget.defaultHint,
              ),
              onChanged: widget.onLabel,
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchDateFieldRow extends StatefulWidget {
  const _BatchDateFieldRow({
    required this.settings,
    required this.onPatch,
    required this.enabled,
    required this.defaultHint,
    required this.storedLabel,
    required this.formatId,
    required this.onToggle,
    required this.onLabel,
    required this.onFormat,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;
  final bool enabled;
  final String defaultHint;
  final String storedLabel;
  final String formatId;
  final ValueChanged<bool> onToggle;
  final ValueChanged<String> onLabel;
  final ValueChanged<String> onFormat;

  @override
  State<_BatchDateFieldRow> createState() => _BatchDateFieldRowState();
}

class _BatchDateFieldRowState extends State<_BatchDateFieldRow> {
  late String _selectedFormatId;
  late final TextEditingController _labelController;

  @override
  void initState() {
    super.initState();
    _selectedFormatId = ItemFieldCatalog.resolveBatchDateFormatId(
      widget.formatId,
    );
    _labelController = TextEditingController(
      text: ItemVyaparLabelCodec.editorText(
        widget.storedLabel,
        widget.defaultHint,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _BatchDateFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final resolved = ItemFieldCatalog.resolveBatchDateFormatId(widget.formatId);
    if (resolved != _selectedFormatId) {
      _selectedFormatId = resolved;
    }
    final nextText = ItemVyaparLabelCodec.editorText(
      widget.storedLabel,
      widget.defaultHint,
    );
    if (oldWidget.storedLabel != widget.storedLabel &&
        _labelController.text != nextText) {
      _labelController.text = nextText;
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ItemSettingsCheckboxLeading(
            value: widget.enabled,
            onChanged: (v) => widget.onToggle(v ?? false),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IgnorePointer(
                  ignoring: !widget.enabled,
                  child: Opacity(
                    opacity: widget.enabled ? 1 : 0.55,
                    child: InputDecorator(
                      decoration: additionalItemFieldLabelDecoration('Format'),
                      child: SaleGenericSelectDropdown(
                        key: ValueKey(
                          'batch-date-format-${widget.defaultHint}-$_selectedFormatId',
                        ),
                        value: ItemFieldCatalog.batchDateFormatOptions
                            .firstWhere((o) => o.id == _selectedFormatId)
                            .label,
                        options: [
                          for (final o
                              in ItemFieldCatalog.batchDateFormatOptions)
                            o.label,
                        ],
                        hintText: 'dd/mm/yyyy',
                        compact: true,
                        borderless: true,
                        onSelected: (label) {
                          final id = ItemFieldCatalog.batchDateFormatOptions
                              .firstWhere((o) => o.label == label)
                              .id;
                          if (id == _selectedFormatId) return;
                          setState(() => _selectedFormatId = id);
                          widget.onFormat(id);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _labelController,
                  enabled: widget.enabled,
                  decoration: additionalItemFieldLabelDecoration(
                    widget.defaultHint,
                  ),
                  onChanged: widget.onLabel,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
