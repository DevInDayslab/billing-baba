import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class NazdikwalaCatalogImportCandidate {
  NazdikwalaCatalogImportCandidate({
    required this.billingBabaItemId,
    required this.name,
    required this.suggestedPriceMinor,
    required this.suggestedMrpMinor,
  });

  final String billingBabaItemId;
  final String name;
  int suggestedPriceMinor;
  int suggestedMrpMinor;

  factory NazdikwalaCatalogImportCandidate.fromJson(Map<String, dynamic> json) {
    return NazdikwalaCatalogImportCandidate(
      billingBabaItemId: json['billing_baba_item_id'] as String,
      name: json['name'] as String? ?? 'Item',
      suggestedPriceMinor:
          (json['suggested_price_minor'] as num?)?.toInt() ?? 0,
      suggestedMrpMinor: (json['suggested_mrp_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

Future<void> showNazdikwalaCatalogImportFlow(
  BuildContext context,
  WidgetRef ref,
  NazdikwalaIntegrationRepository repository,
) async {
  Map<String, dynamic> payload;
  try {
    payload = await repository.listCatalogImportCandidates(limit: 100);
  } on Object catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not load Billing Baba items: $e')),
    );
    return;
  }

  final unmapped = (payload['unmapped_count'] as num?)?.toInt() ?? 0;
  final raw = payload['data'];
  final candidates = raw is List
      ? raw
            .whereType<Map>()
            .map(
              (row) => NazdikwalaCatalogImportCandidate.fromJson(
                Map<String, dynamic>.from(row),
              ),
            )
            .toList()
      : <NazdikwalaCatalogImportCandidate>[];

  if (candidates.isEmpty) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Catalog is up to date — no new Billing Baba items to import.',
        ),
      ),
    );
    return;
  }

  final allowed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Import items to Nazdikwala?'),
      content: Text(
        'Billing Baba has $unmapped item(s) not yet on your Nazdikwala shop. '
        'Choose which ones to list and adjust marketplace prices if needed.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  if (allowed != true || !context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => _NazdikwalaCatalogImportDialog(
      candidates: candidates,
      repository: repository,
    ),
  );
}

class _NazdikwalaCatalogImportDialog extends StatefulWidget {
  const _NazdikwalaCatalogImportDialog({
    required this.candidates,
    required this.repository,
  });

  final List<NazdikwalaCatalogImportCandidate> candidates;
  final NazdikwalaIntegrationRepository repository;

  @override
  State<_NazdikwalaCatalogImportDialog> createState() =>
      _NazdikwalaCatalogImportDialogState();
}

class _NazdikwalaCatalogImportDialogState
    extends State<_NazdikwalaCatalogImportDialog> {
  final _selected = <String>{};
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _selected.addAll(
      widget.candidates.map((row) => row.billingBabaItemId),
    );
  }

  String _formatMinor(int minor) => NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  ).format(minor / 100);

  Future<void> _import() async {
    if (_selected.isEmpty) return;
    setState(() => _busy = true);
    try {
      final items = widget.candidates
          .where((row) => _selected.contains(row.billingBabaItemId))
          .map(
            (row) => {
              'billing_baba_item_id': row.billingBabaItemId,
              'price_minor': row.suggestedPriceMinor,
              'mrp_minor': row.suggestedMrpMinor,
              'is_available': true,
            },
          )
          .toList();
      final result = await widget.repository.importCatalogProducts(
        items: items,
      );
      if (!mounted) return;
      final count = (result['imported_count'] as num?)?.toInt() ?? items.length;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported $count item(s) to Nazdikwala.')),
      );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _selected.length == widget.candidates.length;
    return AlertDialog(
      title: const Text('Select items to import'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: Column(
          children: [
            Row(
              children: [
                Checkbox(
                  value: allSelected,
                  tristate: _selected.isNotEmpty && !allSelected,
                  onChanged: _busy
                      ? null
                      : (value) {
                          setState(() {
                            if (value == true) {
                              _selected
                                ..clear()
                                ..addAll(
                                  widget.candidates.map(
                                    (c) => c.billingBabaItemId,
                                  ),
                                );
                            } else {
                              _selected.clear();
                            }
                          });
                        },
                ),
                const Text('Select all'),
              ],
            ),
            Expanded(
              child: ListView.builder(
                itemCount: widget.candidates.length,
                itemBuilder: (context, index) {
                  final row = widget.candidates[index];
                  final checked = _selected.contains(row.billingBabaItemId);
                  return CheckboxListTile(
                    value: checked,
                    onChanged: _busy
                        ? null
                        : (value) {
                            setState(() {
                              if (value == true) {
                                _selected.add(row.billingBabaItemId);
                              } else {
                                _selected.remove(row.billingBabaItemId);
                              }
                            });
                          },
                    title: Text(row.name),
                    subtitle: Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: TextFormField(
                            enabled: checked && !_busy,
                            initialValue: (row.suggestedPriceMinor / 100)
                                .toStringAsFixed(2),
                            decoration: const InputDecoration(
                              labelText: 'Price',
                              isDense: true,
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (value) {
                              final parsed = double.tryParse(value);
                              if (parsed != null) {
                                row.suggestedPriceMinor = (parsed * 100)
                                    .round();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text('MRP ${_formatMinor(row.suggestedMrpMinor)}'),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy || _selected.isEmpty ? null : _import,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text('Import ${_selected.length}'),
        ),
      ],
    );
  }
}
