import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/utilities/models/barcode_label_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _customValue = 'custom';

/// Menu of label sizes, grouped by what they are printed on.
class BarcodeSizeSelector extends StatelessWidget {
  const BarcodeSizeSelector({
    required this.layout,
    required this.onChanged,
    super.key,
  });

  final BarcodeLabelLayout layout;
  final ValueChanged<BarcodeLabelLayout> onChanged;

  static const _groups = {
    BarcodeMedia.labelRoll: 'Label rolls',
    BarcodeMedia.a4Sheet: 'A4 sheets',
    BarcodeMedia.receiptRoll: 'Receipt rolls',
  };

  Future<void> _select(BuildContext context, String value) async {
    if (value != _customValue) {
      onChanged(
        BarcodeLabelLayout.presets.firstWhere((preset) => preset.id == value),
      );
      return;
    }
    final custom = await showDialog<BarcodeLabelLayout>(
      context: context,
      builder: (_) => _CustomSizeDialog(current: layout),
    );
    if (custom != null) onChanged(custom);
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Choose label size',
      position: PopupMenuPosition.under,
      initialValue: layout.id,
      onSelected: (value) => _select(context, value),
      itemBuilder: (_) => [
        for (final group in _groups.entries) ...[
          PopupMenuItem<String>(
            enabled: false,
            height: 32,
            child: Text(
              group.value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          for (final preset in BarcodeLabelLayout.presets)
            if (preset.media == group.key)
              PopupMenuItem<String>(
                value: preset.id,
                height: 40,
                child: Text(preset.name, style: const TextStyle(fontSize: 13)),
              ),
        ],
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: _customValue,
          height: 40,
          child: Text('Custom size…', style: TextStyle(fontSize: 13)),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE0E0E0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              layout.label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down, size: 18),
          ],
        ),
      ),
    );
  }
}

class _CustomSizeDialog extends StatefulWidget {
  const _CustomSizeDialog({required this.current});

  final BarcodeLabelLayout current;

  @override
  State<_CustomSizeDialog> createState() => _CustomSizeDialogState();
}

class _CustomSizeDialogState extends State<_CustomSizeDialog> {
  late final _width = TextEditingController(
    text: _format(widget.current.widthMm),
  );
  late final _height = TextEditingController(
    text: _format(widget.current.heightMm),
  );
  late final _across = TextEditingController(
    text: widget.current.isCustom ? '${widget.current.across}' : '1',
  );
  late final _gap = TextEditingController(
    text: widget.current.isCustom ? _format(widget.current.gapXMm) : '2',
  );
  String? _error;

  static String _format(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    _across.dispose();
    _gap.dispose();
    super.dispose();
  }

  void _submit() {
    final width = double.tryParse(_width.text);
    final height = double.tryParse(_height.text);
    final across = int.tryParse(_across.text);
    final gap = double.tryParse(_gap.text);
    final layout =
        width == null || height == null || across == null || gap == null
        ? null
        : BarcodeLabelLayout.custom(
            widthMm: width,
            heightMm: height,
            across: across,
            gapMm: gap,
          );
    if (layout == null) {
      setState(
        () => _error =
            'Use a width of 15–210 mm, a height of 10–297 mm, 1–4 across and '
            'a gap of up to 10 mm, no wider than 210 mm in total.',
      );
      return;
    }
    Navigator.of(context).pop(layout);
  }

  Widget _field(TextEditingController controller, String label) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.]'))],
      decoration: InputDecoration(labelText: label),
      onSubmitted: (_) => _submit(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Custom label size'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(_width, 'Label width (mm)'),
            _field(_height, 'Label height (mm)'),
            _field(_across, 'Labels across'),
            _field(_gap, 'Gap between labels (mm)'),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Use size')),
      ],
    );
  }
}
