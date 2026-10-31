import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/cart_line_additional_information.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_item_thumbnail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _itemColumnWidth = 220.0;
const _dialogMaxWidth = 860.0;

final _currency = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

class SaleScreenAdditionalInformationDialog extends ConsumerStatefulWidget {
  const SaleScreenAdditionalInformationDialog({
    required this.cartSessionKey,
    required this.lines,
    super.key,
  });

  final String cartSessionKey;
  final List<CartItem> lines;

  static Future<void> show(
    BuildContext context, {
    required String cartSessionKey,
    required List<CartItem> lines,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => SaleScreenAdditionalInformationDialog(
        cartSessionKey: cartSessionKey,
        lines: lines,
      ),
    );
  }

  @override
  ConsumerState<SaleScreenAdditionalInformationDialog> createState() =>
      _SaleScreenAdditionalInformationDialogState();
}

class _SaleScreenAdditionalInformationDialogState
    extends ConsumerState<SaleScreenAdditionalInformationDialog> {
  late final Map<String, List<TextEditingController>> _controllersByItemId;
  late final Map<String, int> _visibleFieldCountByItemId;

  @override
  void initState() {
    super.initState();
    _controllersByItemId = {};
    _visibleFieldCountByItemId = {};

    for (final line in widget.lines) {
      final fields = line.additionalInformationFields;
      var visible = 1;
      for (var i = fields.length - 1; i >= 1; i--) {
        if (fields[i].trim().isNotEmpty) {
          visible = i + 1;
          break;
        }
      }
      visible = visible.clamp(1, cartLineMaxAdditionalInformationFields);
      _visibleFieldCountByItemId[line.item.id] = visible;
      _controllersByItemId[line.item.id] = List.generate(
        cartLineMaxAdditionalInformationFields,
        (index) => TextEditingController(text: fields[index]),
      );
    }
  }

  @override
  void dispose() {
    for (final controllers in _controllersByItemId.values) {
      for (final controller in controllers) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  void _addField(String itemId) {
    final current = _visibleFieldCountByItemId[itemId] ?? 1;
    if (current >= cartLineMaxAdditionalInformationFields) return;
    setState(() {
      _visibleFieldCountByItemId[itemId] = current + 1;
    });
  }

  void _apply() {
    final values = <String, List<String>>{};
    for (final line in widget.lines) {
      final controllers = _controllersByItemId[line.item.id]!;
      final visible = _visibleFieldCountByItemId[line.item.id] ?? 1;
      values[line.item.id] = [
        for (var i = 0; i < visible; i++) controllers[i].text,
      ];
    }
    ref
        .read(posCartProvider(sessionKey: widget.cartSessionKey).notifier)
        .applyLineAdditionalInformation(values);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final maxDialogHeight = MediaQuery.sizeOf(context).height * 0.88;

    return Dialog(
      alignment: Alignment.center,
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.lg,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _dialogMaxWidth,
          maxHeight: maxDialogHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Additional information',
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${widget.lines.length} item'
                          '${widget.lines.length == 1 ? '' : 's'} · up to '
                          '$cartLineMaxAdditionalInformationFields notes per line',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                    color: AppColors.textSecondary,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: _itemColumnWidth,
                    child: Text(
                      'Item',
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Details for bill',
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                itemCount: widget.lines.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final line = widget.lines[index];
                  final itemId = line.item.id;
                  return _AdditionalInformationLineRow(
                    line: line,
                    visibleFieldCount:
                        _visibleFieldCountByItemId[itemId] ?? 1,
                    controllers: _controllersByItemId[itemId]!,
                    onAddField: () => _addField(itemId),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: _apply,
                    child: const Text('Save'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdditionalInformationLineRow extends StatelessWidget {
  const _AdditionalInformationLineRow({
    required this.line,
    required this.visibleFieldCount,
    required this.controllers,
    required this.onAddField,
  });

  final CartItem line;
  final int visibleFieldCount;
  final List<TextEditingController> controllers;
  final VoidCallback onAddField;

  static const _fieldHints = [
    'e.g. IMEI',
    'e.g. Serial no.',
    'e.g. Warranty ID',
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final canAddMore = visibleFieldCount < cartLineMaxAdditionalInformationFields;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _itemColumnWidth,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PosItemThumbnail(item: line.item, size: 44),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Qty ${line.quantity} · '
                        '${_currency.format(line.unitPrice)}',
                        style: textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < visibleFieldCount; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.xs),
                  TextField(
                    controller: controllers[i],
                    textCapitalization: TextCapitalization.sentences,
                    style: textTheme.bodyMedium,
                    decoration: InputDecoration(
                      hintText: _fieldHints[i],
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.sm,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: AppRadius.smBorder,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: AppRadius.smBorder,
                        borderSide: const BorderSide(color: AppColors.divider),
                      ),
                    ),
                  ),
                ],
                if (canAddMore) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onAddField,
                      icon: const Icon(LucideIcons.plus, size: 16),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                        ),
                      ),
                      label: const Text('Add field'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
