import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_brands_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/utilities/application/import_excel_template.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_items_excel_content.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:justkawal_excel_updated/justkawal_excel_updated.dart'
    hide Border;

/// What a [ImportCatalogExcelContent] sheet imports.
enum ImportCatalogKind {
  services,
  categories,
  brands,
  units;

  String get plural => switch (this) {
    services => 'services',
    categories => 'categories',
    brands => 'brands',
    units => 'units',
  };

  String get singular => switch (this) {
    services => 'service',
    categories => 'category',
    brands => 'brand',
    units => 'unit',
  };

  String get title => switch (this) {
    services => 'Services',
    categories => 'Categories',
    brands => 'Brands',
    units => 'Units',
  };

  /// Menu / tile label, e.g. "Import Categories".
  String get importLabel => 'Import $title';

  List<String> get headers => switch (this) {
    units => const ['Unit Name*', 'Short Name*'],
    categories => const ['Category Name*'],
    brands => const ['Brand Name*'],
    services => const [],
  };

  List<List<String>> get sampleRows => switch (this) {
    units => const [
      ['Kilograms', 'KG'],
      ['Boxes', 'BOX'],
    ],
    categories => const [
      ['Grocery'],
      ['Electronics'],
    ],
    brands => const [
      ['Acme'],
      ['Globex'],
    ],
    services => const [],
  };
}

enum _RowStatus { ready, duplicate, error, done, failed }

class _CatalogRow {
  _CatalogRow({
    required this.number,
    required this.name,
    this.shortName = '',
    required this.status,
    this.message,
  });

  final int number;
  final String name;
  final String shortName;
  _RowStatus status;
  String? message;
}

/// Imports categories, brands or units from a simple Excel sheet.
class ImportCatalogExcelContent extends ConsumerStatefulWidget {
  const ImportCatalogExcelContent({
    required this.kind,
    this.onBack,
    super.key,
  }) : assert(kind != ImportCatalogKind.services);

  final ImportCatalogKind kind;
  final VoidCallback? onBack;

  @override
  ConsumerState<ImportCatalogExcelContent> createState() =>
      _ImportCatalogExcelContentState();
}

class _ImportCatalogExcelContentState
    extends ConsumerState<ImportCatalogExcelContent> {
  static const _headingBlue = Color(0xFF1A237E);

  List<_CatalogRow> _rows = const [];
  String? _fileName;
  bool _busy = false;
  int _progress = 0;

  ImportCatalogKind get _kind => widget.kind;
  bool get _isUnits => _kind == ImportCatalogKind.units;

  Future<void> _downloadSample() async {
    final bytes = buildImportSampleTemplateBytes(
      sheetName: _kind.title,
      headers: _kind.headers,
      sampleRows: _kind.sampleRows,
      numericColumnStartIndex: 99,
    );
    if (bytes == null) return;
    final path = await PlatformFileOutput.saveViaDialog(
      filename: 'billing_baba_${_kind.plural}_sample.xlsx',
      bytes: Uint8List.fromList(bytes),
    );
    if (!mounted || path == null) return;
    _toast('Sample template saved successfully');
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _cell(Sheet sheet, int column, int row) {
    final value = sheet
        .cell(CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row))
        .value;
    return value == null ? '' : value.toString().trim();
  }

  Future<Set<String>> _existingNames() async {
    switch (_kind) {
      case ImportCatalogKind.categories:
        final list = await ref.read(inventoryCategoriesProvider.future);
        return {for (final c in list) c.name.trim().toLowerCase()};
      case ImportCatalogKind.brands:
        final list = await ref.read(inventoryBrandsProvider.future);
        return {for (final b in list) b.name.trim().toLowerCase()};
      case ImportCatalogKind.units:
        final list = await ref.read(inventoryUnitsProvider.future);
        return {
          for (final u in list) ...[
            u.fullName.trim().toLowerCase(),
            u.shortName.trim().toLowerCase(),
          ],
        };
      case ImportCatalogKind.services:
        return {};
    }
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls'],
    );
    if (!mounted || result.isEmpty) return;

    final file = result.first;
    setState(() {
      _busy = true;
      _fileName = file.name;
      _rows = const [];
    });

    try {
      final bytes = await file.readAsBytes();
      final excel = Excel.decodeBytes(bytes);
      if (excel.tables.isEmpty) {
        throw const FormatException('The file has no sheets');
      }
      final sheet = excel.tables.values.first;
      final existing = await _existingNames();
      final seen = <String>{};
      final rows = <_CatalogRow>[];

      for (var r = 0; r < sheet.maxRows; r++) {
        final name = _cell(sheet, 0, r);
        final shortName = _isUnits ? _cell(sheet, 1, r) : '';
        if (name.isEmpty && shortName.isEmpty) continue;
        if (name.toLowerCase().replaceAll('*', '').trim().endsWith(' name')) {
          continue;
        }

        final key = name.toLowerCase();
        if (name.isEmpty) {
          rows.add(
            _CatalogRow(
              number: r + 1,
              name: name,
              shortName: shortName,
              status: _RowStatus.error,
              message: 'Name is required',
            ),
          );
        } else if (_isUnits && shortName.isEmpty) {
          rows.add(
            _CatalogRow(
              number: r + 1,
              name: name,
              status: _RowStatus.error,
              message: 'Short name is required',
            ),
          );
        } else if (existing.contains(key) ||
            (_isUnits && existing.contains(shortName.toLowerCase()))) {
          rows.add(
            _CatalogRow(
              number: r + 1,
              name: name,
              shortName: shortName,
              status: _RowStatus.duplicate,
              message: 'Already exists',
            ),
          );
        } else if (!seen.add(key)) {
          rows.add(
            _CatalogRow(
              number: r + 1,
              name: name,
              shortName: shortName,
              status: _RowStatus.duplicate,
              message: 'Duplicate in file',
            ),
          );
        } else {
          rows.add(
            _CatalogRow(
              number: r + 1,
              name: name,
              shortName: shortName,
              status: _RowStatus.ready,
            ),
          );
        }
      }

      if (!mounted) return;
      setState(() => _rows = rows);
      if (rows.isEmpty) _toast('No ${_kind.plural} found in the uploaded file.');
    } on Object catch (error) {
      if (!mounted) return;
      _toast('Failed to read file: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final ready = _rows.where((r) => r.status == _RowStatus.ready).toList();
    if (ready.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
    });

    var ok = 0;
    for (final row in ready) {
      String? error;
      switch (_kind) {
        case ImportCatalogKind.categories:
          error = (await ref
                  .read(inventoryCategoriesProvider.notifier)
                  .addCategory(row.name))
              .error;
        case ImportCatalogKind.brands:
          error = (await ref
                  .read(inventoryBrandsProvider.notifier)
                  .addBrand(row.name))
              .error;
        case ImportCatalogKind.units:
          error = (await ref
                  .read(inventoryUnitsProvider.notifier)
                  .addUnit(fullName: row.name, shortName: row.shortName))
              .error;
        case ImportCatalogKind.services:
          break;
      }
      if (error == null) {
        ok++;
        row.status = _RowStatus.done;
      } else {
        row.status = _RowStatus.failed;
        row.message = error;
      }
      if (!mounted) return;
      setState(() => _progress++);
    }

    if (!mounted) return;
    final failed = ready.length - ok;
    setState(() => _busy = false);
    _toast(
      failed == 0
          ? '$ok ${ok == 1 ? _kind.singular : _kind.plural} imported successfully.'
          : '$ok imported, $failed failed. Check the list below.',
    );
    if (failed == 0 && ok > 0) widget.onBack?.call();
  }

  String get _nameHeader => _kind.headers.first.replaceAll('*', '');

  Widget _stepsPanel() {
    final columns = _kind.headers.join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Steps to Import',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: _headingBlue,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ImportStepBlock(
          stepLabel: 'STEP 1',
          description:
              'Download the sample template and fill in your '
              '${_kind.singular} details.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ImportDownloadTemplateButton(onPressed: _downloadSample),
              const SizedBox(height: AppSpacing.md),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F5),
                  borderRadius: AppRadius.mdBorder,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Template columns:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        columns,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        _isUnits
                            ? '* Unit Name and Short Name are required and '
                                  'must be unique'
                            : '* $_nameHeader is required and must be unique',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFE53935),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const ImportStepBlock(
          stepLabel: 'STEP 2',
          description:
              'Upload the filled .xlsx or .xls file using the panel on the '
              'right.',
        ),
        const SizedBox(height: AppSpacing.lg),
        ImportStepBlock(
          stepLabel: 'STEP 3',
          description:
              'Review ${_kind.plural} — duplicates and errors are '
              'highlighted automatically. Confirm to import valid '
              '${_kind.plural}.',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final readyCount = _rows.where((r) => r.status == _RowStatus.ready).length;
    final duplicateCount = _rows
        .where((r) => r.status == _RowStatus.duplicate)
        .length;
    final errorCount = _rows.where((r) => r.status == _RowStatus.error).length;

    return ColoredBox(
      color: AppColors.background,
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (widget.onBack != null)
                          IconButton(
                            onPressed: widget.onBack,
                            icon: const Icon(
                              Icons.arrow_back,
                              color: _headingBlue,
                            ),
                            tooltip: 'Back',
                          ),
                        Expanded(
                          child: Text(
                            'Import ${_kind.title} From Excel File',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: _headingBlue,
                            ),
                          ),
                        ),
                        if (widget.onBack != null) const SizedBox(width: 48),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: AppRadius.lgBorder,
                        border: Border.all(color: const Color(0xFFE0E0E0)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0F000000),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final useColumn = constraints.maxWidth < 720;
                            final upload = ImportUploadPanel(
                              fileName: _busy ? null : _fileName,
                              onBrowse: _busy ? null : _pickFile,
                              minHeight: useColumn ? 280 : null,
                            );
                            if (useColumn) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _stepsPanel(),
                                  const SizedBox(height: AppSpacing.xl),
                                  upload,
                                ],
                              );
                            }
                            return IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: _stepsPanel()),
                                  const SizedBox(width: AppSpacing.xl),
                                  Expanded(child: upload),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    if (_rows.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xl),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: AppRadius.lgBorder,
                          border: Border.all(color: const Color(0xFFE0E0E0)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Review ${_kind.title}',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: _headingBlue,
                                      ),
                                    ),
                                  ),
                                  FilledButton(
                                    onPressed: readyCount > 0 && !_busy
                                        ? _import
                                        : null,
                                    child: Text(
                                      'Import $readyCount '
                                      '${readyCount == 1 ? _kind.singular : _kind.plural}',
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Wrap(
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  ImportSummaryChip(
                                    label: '${_rows.length} found',
                                    color: AppColors.primary,
                                  ),
                                  ImportSummaryChip(
                                    label: '$readyCount ready',
                                    color: AppColors.success,
                                  ),
                                  if (duplicateCount > 0)
                                    ImportSummaryChip(
                                      label: '$duplicateCount duplicate',
                                      color: Colors.orange,
                                    ),
                                  if (errorCount > 0)
                                    ImportSummaryChip(
                                      label: '$errorCount error',
                                      color: Colors.red,
                                    ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.md),
                              const Divider(height: 1),
                              for (final row in _rows)
                                ListTile(
                                  dense: true,
                                  leading: Text('${row.number}'),
                                  title: Text(
                                    _isUnits
                                        ? '${row.name} (${row.shortName})'
                                        : row.name,
                                  ),
                                  subtitle: row.message == null
                                      ? null
                                      : Text(row.message!),
                                  trailing: _statusChip(row.status),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (_busy)
            ColoredBox(
              color: Colors.black26,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          _rows.isEmpty
                              ? 'Reading file…'
                              : 'Importing $_progress of '
                                    '${_rows.where((r) => r.status != _RowStatus.duplicate && r.status != _RowStatus.error).length}…',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statusChip(_RowStatus status) {
    final (label, color) = switch (status) {
      _RowStatus.ready => ('Ready', AppColors.success),
      _RowStatus.duplicate => ('Duplicate', Colors.orange),
      _RowStatus.error => ('Error', Colors.red),
      _RowStatus.done => ('Imported', AppColors.success),
      _RowStatus.failed => ('Failed', Colors.red),
    };
    return Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w600),
    );
  }
}
