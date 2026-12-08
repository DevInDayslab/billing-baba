import 'dart:async';

import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_detail_header.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_item_list_thumbnail.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Details of an item that can be included in a share message.
enum InventoryShareField {
  name('Name'),
  salePrice('Sale Price'),
  purchasePrice('Purchase Price'),
  stockQuantity('Stock Quantity'),
  category('Category'),
  unit('Unit'),
  barcode('Barcode'),
  description('Description'),
  image('Image');

  const InventoryShareField(this.label);
  final String label;
}

/// What the user chose to share.
class InventoryShareSelection {
  const InventoryShareSelection(
    this.fields, {
    this.printDetailsOnImage = false,
  });
  final Set<InventoryShareField> fields;

  /// When true, the ticked details are drawn on the shared picture; when
  /// false the picture only carries the photo and name.
  final bool printDetailsOnImage;

  bool get includesImage => fields.contains(InventoryShareField.image);
  bool get includesDetails =>
      fields.any((field) => field != InventoryShareField.image);
}

/// Fields offered for the given detail mode.
List<InventoryShareField> inventoryShareFieldsFor(
  InventoryDetailHeaderMode mode, {
  required bool hasImage,
}) {
  return [
    InventoryShareField.name,
    InventoryShareField.salePrice,
    InventoryShareField.purchasePrice,
    if (mode == InventoryDetailHeaderMode.product)
      InventoryShareField.stockQuantity
    else
      InventoryShareField.category,
    InventoryShareField.unit,
    InventoryShareField.barcode,
    InventoryShareField.description,
    if (hasImage) InventoryShareField.image,
  ];
}

/// Asks which details to share. Returns null when cancelled.
Future<InventoryShareSelection?> showInventoryShareDetailsDialog(
  BuildContext context, {
  required InventoryItem item,
  required String channelLabel,
  required List<InventoryShareField> fields,
}) {
  return showDialog<InventoryShareSelection>(
    context: context,
    builder: (_) => _ShareDetailsDialog(
      item: item,
      channelLabel: channelLabel,
      fields: fields,
    ),
  );
}

class _ShareDetailsDialog extends StatefulWidget {
  const _ShareDetailsDialog({
    required this.item,
    required this.channelLabel,
    required this.fields,
  });

  final InventoryItem item;
  final String channelLabel;
  final List<InventoryShareField> fields;

  @override
  State<_ShareDetailsDialog> createState() => _ShareDetailsDialogState();
}

class _ShareDetailsDialogState extends State<_ShareDetailsDialog> {
  static const _printPrefKey = 'inventory_share_print_details_on_image';

  late final Set<InventoryShareField> _selected = {...widget.fields};
  bool _printOnImage = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPrintPref());
  }

  Future<void> _loadPrintPref() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _printOnImage = prefs.getBool(_printPrefKey) ?? false);
  }

  Future<void> _setPrintPref({required bool value}) async {
    setState(() => _printOnImage = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_printPrefKey, value);
  }

  Widget _imageTile(BuildContext context) {
    final selected = _selected.contains(InventoryShareField.image);
    final accent = Theme.of(context).colorScheme.primary;
    void toggle() => setState(() {
      if (selected) {
        _selected.remove(InventoryShareField.image);
      } else {
        _selected.add(InventoryShareField.image);
      }
    });
    return Material(
      color: selected ? accent.withValues(alpha: 0.06) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? accent : const Color(0xFFE0E0E0),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: toggle,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              InventoryItemListThumbnail(
                item: widget.item,
                size: 56,
                borderRadius: 10,
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'Image',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              Checkbox(value: selected, onChanged: (_) => toggle()),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _selected.length == widget.fields.length;
    return AlertDialog(
      title: Text('Share via ${widget.channelLabel}'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Select the details you want to share.'),
            const SizedBox(height: 8),
            CheckboxListTile(
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Select all',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              value: allSelected,
              onChanged: (value) => setState(() {
                if (value ?? false) {
                  _selected.addAll(widget.fields);
                } else {
                  _selected.clear();
                }
              }),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final field in widget.fields.where(
                      (f) => f != InventoryShareField.image,
                    ))
                      CheckboxListTile(
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        title: Text(field.label),
                        value: _selected.contains(field),
                        onChanged: (value) => setState(() {
                          if (value ?? false) {
                            _selected.add(field);
                          } else {
                            _selected.remove(field);
                          }
                        }),
                      ),
                  ],
                ),
              ),
            ),
            if (widget.fields.contains(InventoryShareField.image)) ...[
              const SizedBox(height: 12),
              _imageTile(context),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Print details on the image'),
                subtitle: Text(
                  _printOnImage
                      ? 'Selected details are drawn on the picture.'
                      : 'The picture shows only the photo and name. '
                            'Other details are sent as text.',
                ),
                value: _printOnImage,
                onChanged: (value) => _setPrintPref(value: value),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () =>
                    Navigator.of(
                      context,
                    ).pop(
                      InventoryShareSelection(
                        {..._selected},
                        printDetailsOnImage: _printOnImage,
                      ),
                    ),
          child: const Text('Share'),
        ),
      ],
    );
  }
}
