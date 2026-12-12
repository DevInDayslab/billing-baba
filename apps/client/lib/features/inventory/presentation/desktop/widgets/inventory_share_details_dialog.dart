import 'dart:async';
import 'dart:typed_data';

import 'package:billing_baba/features/inventory/application/inventory_share_card_renderer.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_detail_header.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Details of an item that can be included in a share.
enum InventoryShareField {
  name('Name', Icons.title_rounded),
  image('Image', Icons.image_outlined),
  mrp('MRP', Icons.currency_rupee_rounded),
  discount('Discount %', Icons.sell_outlined),
  salePrice('Sale Price', Icons.local_offer_outlined),
  purchasePrice('Purchase Price', Icons.shopping_bag_outlined),
  stockQuantity('Stock Quantity', Icons.inventory_2_outlined),
  category('Category', Icons.category_outlined),
  unit('Unit', Icons.straighten_rounded),
  barcode('Barcode', Icons.qr_code_2_rounded),
  description('Description', Icons.notes_rounded);

  const InventoryShareField(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// How the item is delivered.
enum InventoryShareMode {
  /// One picture: photo + ticked details drawn together.
  singleImage,

  /// Details as a text message, the photo as its own image.
  separate,
}

/// What the user chose to share.
class InventoryShareSelection {
  const InventoryShareSelection(
    this.fields, {
    this.mode = InventoryShareMode.singleImage,
  });
  final Set<InventoryShareField> fields;
  final InventoryShareMode mode;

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
    if (hasImage) InventoryShareField.image,
    InventoryShareField.mrp,
    InventoryShareField.discount,
    InventoryShareField.salePrice,
    InventoryShareField.purchasePrice,
    if (mode == InventoryDetailHeaderMode.product)
      InventoryShareField.stockQuantity
    else
      InventoryShareField.category,
    InventoryShareField.unit,
    InventoryShareField.barcode,
    InventoryShareField.description,
  ];
}

/// Fields ticked when the dialog opens: the customer-facing basics.
/// Purchase price, stock and the rest are opt-in. A photo stays ticked so the
/// one-image card keeps working.
Set<InventoryShareField> inventoryShareDefaultFields(
  Iterable<InventoryShareField> offered,
) {
  const defaults = {
    InventoryShareField.name,
    InventoryShareField.image,
    InventoryShareField.mrp,
    InventoryShareField.discount,
    InventoryShareField.salePrice,
  };
  return {for (final field in offered) if (defaults.contains(field)) field};
}

/// Plain-text message for [name] (when shown) and [rows].
String inventoryShareMessage(String? name, List<ShareCardRow> rows) {
  final lines = <String>[
    if (name != null && name.trim().isNotEmpty) name.trim(),
    if (name != null && name.trim().isNotEmpty && rows.isNotEmpty) '',
    for (final row in rows) '${row.label}: ${row.value}',
  ];
  return lines.join('\n').trim();
}

/// Asks how and what to share, with a live preview. Returns null when
/// cancelled.
Future<InventoryShareSelection?> showInventoryShareDetailsDialog(
  BuildContext context, {
  required InventoryItem item,
  required String channelLabel,
  required List<InventoryShareField> fields,
  required List<ShareCardRow> Function(Set<InventoryShareField>) rowsFor,
  Uint8List? imageBytes,
}) {
  return showDialog<InventoryShareSelection>(
    context: context,
    builder: (_) => _ShareDetailsDialog(
      item: item,
      channelLabel: channelLabel,
      fields: fields,
      rowsFor: rowsFor,
      imageBytes: imageBytes,
    ),
  );
}

/// Key of the "everything in one image" switch.
const inventoryShareModeSwitchKey = Key('inventory-share-mode-switch');

const _purple = Color(0xFF5B34D6);
const _purpleSoft = Color(0xFFEFEAFD);
const _outline = Color(0xFFE3E0EE);

class _ShareDetailsDialog extends StatefulWidget {
  const _ShareDetailsDialog({
    required this.item,
    required this.channelLabel,
    required this.fields,
    required this.rowsFor,
    required this.imageBytes,
  });

  final InventoryItem item;
  final String channelLabel;
  final List<InventoryShareField> fields;
  final List<ShareCardRow> Function(Set<InventoryShareField>) rowsFor;
  final Uint8List? imageBytes;

  @override
  State<_ShareDetailsDialog> createState() => _ShareDetailsDialogState();
}

class _ShareDetailsDialogState extends State<_ShareDetailsDialog> {
  static const _modePrefKey = 'inventory_share_mode';

  late final Set<InventoryShareField> _selected =
      inventoryShareDefaultFields(widget.fields);
  InventoryShareMode _mode = InventoryShareMode.singleImage;
  Uint8List? _card;
  int _renderToken = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    unawaited(_loadModePref());
    _scheduleRender();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadModePref() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_modePrefKey);
    if (!mounted || stored == null) return;
    final mode = InventoryShareMode.values.asNameMap()[stored];
    if (mode != null) setState(() => _mode = mode);
  }

  Future<void> _setMode(InventoryShareMode mode) async {
    setState(() => _mode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modePrefKey, mode.name);
  }

  bool get _cardPossible =>
      widget.imageBytes != null &&
      _selected.contains(InventoryShareField.image);

  void _changed(VoidCallback fn) {
    setState(fn);
    _scheduleRender();
  }

  void _scheduleRender() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () async {
      if (!_cardPossible) {
        if (mounted) setState(() => _card = null);
        return;
      }
      final token = ++_renderToken;
      final rows = widget.rowsFor(_selected);
      final bytes = await InventoryShareCardRenderer.render(
        title: _selected.contains(InventoryShareField.name)
            ? widget.item.name.trim()
            : null,
        rows: rows,
        imageBytes: widget.imageBytes,
      );
      if (!mounted || token != _renderToken) return;
      setState(() => _card = bytes);
    });
  }

  /// On: photo and details drawn into one picture. Off: details as a text
  /// message and the photo as its own image.
  Widget _modeSwitch() {
    final oneImage = _mode == InventoryShareMode.singleImage;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: oneImage ? _purpleSoft : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: oneImage ? _purple : _outline),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        child: Row(
          children: [
            const Icon(
              Icons.photo_size_select_actual_outlined,
              size: 20,
              color: _purple,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Send everything as one image',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    oneImage
                        ? 'Photo and details together in a single picture'
                        : 'Details as a message, photo as a separate image',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            Switch(
              key: inventoryShareModeSwitchKey,
              value: oneImage,
              activeThumbColor: Colors.white,
              activeTrackColor: _purple,
              onChanged: (on) => unawaited(
                _setMode(
                  on ? InventoryShareMode.singleImage : InventoryShareMode.separate,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _toggle(InventoryShareField field, {required bool on}) =>
      _changed(() => on ? _selected.add(field) : _selected.remove(field));

  Widget _optionTile(InventoryShareField field, {bool selectAll = false}) {
    final selected = selectAll
        ? _selected.length == widget.fields.length
        : _selected.contains(field);
    void onTap() {
      if (selectAll) {
        _changed(() {
          if (selected) {
            _selected.clear();
          } else {
            _selected.addAll(widget.fields);
          }
        });
      } else {
        _toggle(field, on: !selected);
      }
    }

    return Material(
      color: selectAll && selected ? _purpleSoft : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? _purple : _outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                activeColor: _purple,
                visualDensity: VisualDensity.compact,
                onChanged: (_) => onTap(),
              ),
              if (!selectAll) ...[
                CircleAvatar(
                  radius: 15,
                  backgroundColor: _purpleSoft,
                  child: Icon(field.icon, size: 16, color: _purple),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  selectAll ? 'Select All' : field.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selectAll ? FontWeight.w700 : FontWeight.w600,
                    color: selectAll ? _purple : const Color(0xFF1F2933),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _options() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final w = (constraints.maxWidth - gap) / 2;
        return SingleChildScrollView(
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              SizedBox(
                width: constraints.maxWidth,
                child: _optionTile(widget.fields.first, selectAll: true),
              ),
              for (final field in widget.fields)
                SizedBox(width: w, child: _optionTile(field)),
            ],
          ),
        );
      },
    );
  }

  Widget _bubble(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _outline),
    ),
    child: child,
  );

  Widget _preview() {
    final rows = widget.rowsFor(_selected);
    final name = _selected.contains(InventoryShareField.name)
        ? widget.item.name
        : null;
    final message = inventoryShareMessage(name, rows);
    final withImage = _cardPossible;

    final children = <Widget>[];
    if (_mode == InventoryShareMode.singleImage && withImage) {
      children.add(
        _card == null
            ? const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            : _bubble(Image.memory(_card!, fit: BoxFit.contain)),
      );
    } else {
      if (message.isNotEmpty) {
        children.add(
          _bubble(
            SelectableText(message, style: const TextStyle(height: 1.4)),
          ),
        );
      }
      if (withImage) {
        if (children.isNotEmpty) children.add(const SizedBox(height: 10));
        children.add(_bubble(Image.memory(widget.imageBytes!)));
      }
    }
    if (children.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: Text('Nothing selected')),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF6F4FC),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _mode == InventoryShareMode.singleImage || !withImage
                ? 'Preview'
                : 'Preview: sent as 2 messages',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _purple,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(child: Column(children: children)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Share via ${widget.channelLabel}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _modeSwitch(),
              const SizedBox(height: 16),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: _options()),
                    const SizedBox(width: 20),
                    Expanded(flex: 4, child: _preview()),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _purple),
                    onPressed: _selected.isEmpty
                        ? null
                        : () => Navigator.of(context).pop(
                            InventoryShareSelection({
                              ..._selected,
                            }, mode: _mode),
                          ),
                    child: Text('Share via ${widget.channelLabel}'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
