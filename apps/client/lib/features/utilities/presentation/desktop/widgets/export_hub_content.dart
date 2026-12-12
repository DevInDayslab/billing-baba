import 'dart:convert';

import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/backup/presentation/save_backup_copy.dart';
import 'package:billing_baba/features/export/models/export_request.dart';
import 'package:billing_baba/features/export/models/export_sheet.dart';
import 'package:billing_baba/features/export/presentation/desktop/widgets/export_actions.dart';
import 'package:billing_baba/features/export/presentation/desktop/widgets/export_loading_scope.dart';
import 'package:billing_baba/features/inventory/application/inventory_brands_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/utilities/application/export_hub_sheets.dart';
import 'package:billing_baba/features/utilities/application/export_items_excel_service.dart';
import 'package:billing_baba/features/utilities/data/export_hub_remote_data_source.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/export_hub_cards.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/hub_widgets.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_ui_kit.dart';
import 'package:billing_baba/shared/utils/platform_file_output.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

const _salesTypes = [
  'sales',
  'sale_returns',
  'estimates',
  'sale_orders',
  'delivery_challans',
];
const _purchaseTypes = ['purchases', 'purchase_returns', 'purchase_orders'];
const _paymentTypes = ['payments_in', 'payments_out'];
const _allTypes = [
  ..._salesTypes,
  ..._purchaseTypes,
  ..._paymentTypes,
  'expenses',
  'other_income',
  'bank_cash',
  'loans',
];

/// The one place to take data out: books to Tally, everything else to Excel.
class ExportHubContent extends ConsumerStatefulWidget {
  const ExportHubContent({super.key});

  @override
  ConsumerState<ExportHubContent> createState() => _ExportHubContentState();
}

class _ExportHubContentState extends ConsumerState<ExportHubContent> {
  ExportPeriod _period = ExportPeriod.thisFinancialYear;
  DateTimeRange? _customRange;
  bool _savingBackup = false;

  ExportDateRange get _range {
    final custom = _customRange;
    if (_period == ExportPeriod.custom && custom != null) {
      return (from: custom.start, to: custom.end);
    }
    return exportPeriodRange(_period, DateTime.now());
  }

  Future<void> _selectPeriod(ExportPeriod period) async {
    if (period == ExportPeriod.custom) {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        initialDateRange: _customRange,
      );
      if (picked == null || !mounted) return;
      _customRange = picked;
    }
    setState(() => _period = period);
  }

  String _periodLabel(ExportPeriod period) {
    final custom = _customRange;
    if (period != ExportPeriod.custom || custom == null) return period.label;
    final format = MaterialLocalizations.of(context).formatShortDate;
    return '${format(custom.start)} – ${format(custom.end)}';
  }

  void _say(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// Builds sheets with a loading indicator up, then saves them as one file.
  Future<void> _exportExcel(
    String filenameBase,
    Future<List<ExportSheet>> Function() build,
  ) async {
    await ExportLoadingScope.runGuarded(context, () async {
      try {
        final sheets = [
          for (final sheet in await build())
            if (sheet.rows.isNotEmpty) sheet,
        ];
        if (!mounted) return;
        if (sheets.isEmpty) {
          _say('Nothing to export for this period.');
          return;
        }
        await ExportActions.exportAndNotify(
          context,
          ExportRequest.xlsx(sheets: sheets, filenameBase: filenameBase),
        );
      } on Object catch (error) {
        if (mounted) _say(ExportHubRemoteDataSource.messageFor(error));
      }
    });
  }

  Future<List<ExportSheet>> _serverSheets(List<String> types) async {
    final source = await ref.read(exportHubRemoteDataSourceProvider.future);
    return source.fetchSheets(types, _range);
  }

  Future<List<ExportSheet>> _partySheets() async {
    final parties = await ref.read(allPartiesListProvider.future);
    Map<String, double>? outstanding;
    try {
      outstanding = await ref.read(partyOutstandingIndexProvider.future);
    } on Object {
      // The balance saved on each party is used instead.
    }
    return [
      ExportHubSheets.parties([
        for (final party in parties)
          party.copyWith(
            balance: projectedPartyBalance(party, outstanding),
          ),
      ]),
    ];
  }

  Future<List<InventoryItem>> _allItems() async {
    final service = await ref.read(inventoryServiceProvider.future);
    return service.fetchItems();
  }

  Future<List<ExportSheet>> _itemSheets() async {
    final items = await _allItems();
    // Names are a nicety on the item sheet; export the items without them
    // rather than fail when they cannot be loaded.
    var categoryNames = <String, String>{};
    var brandNames = <String, String>{};
    try {
      categoryNames = {
        for (final c in await ref.read(inventoryCategoriesProvider.future))
          c.id: c.name,
      };
      brandNames = {
        for (final b in await ref.read(inventoryBrandsProvider.future))
          b.id: b.name,
      };
    } on Object {
      // Offline.
    }
    return [
      ExportItemsExcelService.buildSheet(
        items: [
          for (final item in items)
            if (item.type == ItemType.product) item,
        ],
        categoryNamesById: categoryNames,
        brandNamesById: brandNames,
      ),
    ];
  }

  Future<List<ExportSheet>> _serviceSheets() async {
    return [ExportHubSheets.services(await _allItems())];
  }

  Future<List<ExportSheet>> _categorySheets() async {
    final service = await ref.read(inventoryServiceProvider.future);
    return [ExportHubSheets.categories(await service.fetchCategories())];
  }

  Future<List<ExportSheet>> _brandSheets() async {
    final service = await ref.read(inventoryServiceProvider.future);
    return [ExportHubSheets.brands(await service.fetchBrands())];
  }

  Future<List<ExportSheet>> _unitSheets() async {
    final service = await ref.read(inventoryServiceProvider.future);
    return [ExportHubSheets.units(await service.fetchUnits())];
  }

  Future<List<ExportSheet>> _everything() async {
    // The server part first: it is the one that can fail when offline.
    final transactions = await _serverSheets(_allTypes);
    return [
      ...await _partySheets(),
      ...await _itemSheets(),
      ...await _serviceSheets(),
      ...await _categorySheets(),
      ...await _brandSheets(),
      ...await _unitSheets(),
      ...transactions,
    ];
  }

  Future<void> _exportToTally() async {
    TallyExportResult? result;
    await ExportLoadingScope.runGuarded(context, () async {
      try {
        final source = await ref.read(exportHubRemoteDataSourceProvider.future);
        result = await source.fetchTally(_range);
      } on Object catch (error) {
        if (mounted) _say(ExportHubRemoteDataSource.messageFor(error));
      }
    });
    final file = result;
    if (file == null || !mounted) return;

    final save = await showDialog<bool>(
      context: context,
      builder: (context) => _TallyReview(result: file),
    );
    if ((save ?? false) && mounted) await _saveTallyFile(file);
  }

  Future<void> _saveTallyFile(TallyExportResult file) async {
    try {
      final bytes = utf8.encode(file.xml);
      if (PlatformFileOutput.isDesktop) {
        final path = await PlatformFileOutput.saveViaDialog(
          filename: file.fileName,
          bytes: bytes,
          extension: 'xml',
        );
        if (path != null && mounted) _say('Saved to $path');
      } else {
        await PlatformFileOutput.shareFromTemp(
          filename: file.fileName,
          bytes: bytes,
          mimeType: 'application/xml',
          extension: 'xml',
        );
      }
    } on Object {
      if (mounted) _say('Could not save the file.');
    }
  }

  Future<void> _saveBackup() async {
    try {
      final message = await saveBackupCopy(
        context,
        ref,
        onBusy: (busy) {
          if (mounted) setState(() => _savingBackup = busy);
        },
      );
      if (message != null && mounted) _say(message);
    } on Object catch (error) {
      if (mounted) _say('Could not save the backup: $error');
    }
  }

  ExportTile _excel(
    String title,
    String text,
    IconData icon,
    Color color,
    String filenameBase,
    Future<List<ExportSheet>> Function() build,
  ) {
    return ExportTile(
      icon: icon,
      color: color,
      title: title,
      text: text,
      onTap: () => _exportExcel(filenameBase, build),
    );
  }

  ExportTile _report(String title, String text, IconData icon, Color color) {
    return ExportTile(
      icon: icon,
      color: color,
      title: title,
      text: text,
      opensPage: true,
      onTap: () => context.push(AppRoutes.reports),
    );
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF16A34A);
    const blue = Color(0xFF0EA5E9);
    const amber = Color(0xFFD97706);
    const violet = Color(0xFF7C3AED);

    final tally = ExportFileCard(
      extension: '.xml',
      color: violet,
      title: 'TallyPrime',
      text:
          'Ledgers, stock items, sales, purchases, returns, receipts and '
          'payments, for your accountant.',
      action: 'Create Tally file',
      onTap: _exportToTally,
    );
    final everything = ExportFileCard(
      extension: '.xlsx',
      color: green,
      title: 'Everything',
      text: 'One Excel workbook with a sheet for each kind of record.',
      action: 'Download workbook',
      onTap: () => _exportExcel('billing_baba_everything', _everything),
    );

    final masters = [
      _excel(
        'Parties',
        'Customers and suppliers, with balances.',
        Icons.people_alt_outlined,
        green,
        'billing_baba_parties',
        _partySheets,
      ),
      _excel(
        'Items',
        'Products with prices, tax and current stock.',
        Icons.inventory_2_outlined,
        blue,
        'billing_baba_items',
        _itemSheets,
      ),
      _excel(
        'Services',
        'Services with prices and tax.',
        Icons.handyman_outlined,
        amber,
        'billing_baba_services',
        _serviceSheets,
      ),
      _excel(
        'Categories',
        'Your category names.',
        Icons.grid_view_rounded,
        violet,
        'billing_baba_categories',
        _categorySheets,
      ),
      _excel(
        'Brands',
        'Your brand names.',
        Icons.sell_outlined,
        amber,
        'billing_baba_brands',
        _brandSheets,
      ),
      _excel(
        'Units',
        'Units and short names.',
        Icons.straighten_rounded,
        blue,
        'billing_baba_units',
        _unitSheets,
      ),
    ];
    final transactions = [
      _excel(
        'Sales',
        'Invoices, returns, estimates, orders and challans.',
        Icons.trending_up_rounded,
        green,
        'billing_baba_sales',
        () => _serverSheets(_salesTypes),
      ),
      _excel(
        'Purchases',
        'Bills, returns and purchase orders.',
        Icons.shopping_bag_outlined,
        blue,
        'billing_baba_purchases',
        () => _serverSheets(_purchaseTypes),
      ),
      _excel(
        'Payments',
        'Money received and money paid.',
        Icons.payments_outlined,
        violet,
        'billing_baba_payments',
        () => _serverSheets(_paymentTypes),
      ),
      _excel(
        'Expenses',
        'Expenses with their categories.',
        Icons.receipt_long_outlined,
        amber,
        'billing_baba_expenses',
        () => _serverSheets(const ['expenses']),
      ),
      _excel(
        'Other income',
        'Income outside your sales.',
        Icons.savings_outlined,
        green,
        'billing_baba_other_income',
        () => _serverSheets(const ['other_income']),
      ),
    ];
    final money = [
      _excel(
        'Bank & cash',
        'Every entry in your bank and cash accounts.',
        Icons.account_balance_wallet_outlined,
        blue,
        'billing_baba_bank_cash',
        () => _serverSheets(const ['bank_cash']),
      ),
      _excel(
        'Loans',
        'Loan accounts and their entries.',
        Icons.request_quote_outlined,
        violet,
        'billing_baba_loans',
        () => _serverSheets(const ['loans']),
      ),
      _report(
        'Stock summary',
        'Open in Reports and export from there.',
        Icons.warehouse_outlined,
        amber,
      ),
      _report(
        'GST reports',
        'GSTR-1, GSTR-3B and more, from Reports.',
        Icons.percent_rounded,
        green,
      ),
      _report(
        'All reports',
        'Profit and loss, day book and the rest.',
        Icons.bar_chart_rounded,
        blue,
      ),
    ];

    final narrow = MediaQuery.sizeOf(context).width < 600;

    return ColoredBox(
      color: AppColors.background,
      child: Align(
        alignment: Alignment.topCenter,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(
            context,
          ).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(narrow ? AppSpacing.lg : AppSpacing.xxxl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Heading(),
                  const SizedBox(height: AppSpacing.xxl),
                  BackupCard(
                    saving: _savingBackup,
                    onSave: _saveBackup,
                    onManage: () => context.push(AppRoutes.settingsBackup),
                  ),
                  const SizedBox(height: AppSpacing.xxxl),
                  HubSection(
                    title: 'Tally and Excel',
                    subtitle:
                        'Pick the dates. They apply to everything below '
                        'except parties and items.',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            for (final period in ExportPeriod.values)
                              PeriodChip(
                                label: _periodLabel(period),
                                selected: _period == period,
                                onTap: () => _selectPeriod(period),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        HubGrid(
                          minTileWidth: 360,
                          children: [tally, everything],
                        ),
                      ],
                    ),
                  ),
                  for (final (title, subtitle, options) in [
                    (
                      'Parties & items',
                      'Same columns as import, so you can edit a file and '
                          'bring it back. The period does not apply.',
                      masters,
                    ),
                    (
                      'Transactions',
                      'Excel sheets for the period above.',
                      transactions,
                    ),
                    (
                      'Money & reports',
                      'Accounts for the period above, and your reports.',
                      money,
                    ),
                  ]) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    HubSection(
                      title: title,
                      subtitle: subtitle,
                      child: HubGrid(minTileWidth: 280, children: options),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Export',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: AppColors.textPrimary,
          ),
        ),
        SizedBox(height: AppSpacing.xs),
        Text(
          'Take your data out: your books to Tally, everything else to Excel.',
          style: TextStyle(
            fontSize: 15,
            height: 1.45,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// What is in the Tally file, what to check, and how to import it.
class _TallyReview extends StatelessWidget {
  const _TallyReview({required this.result});

  final TallyExportResult result;

  static const _steps = [
    'Open your company in TallyPrime (take a backup first).',
    'Press Alt+O (Import) and choose the file. If Tally asks for masters and '
        'transactions separately, import masters first, then transactions.',
    'If Tally asks about masters that already exist, ignore duplicates so '
        'your opening balances stay as they are.',
  ];

  String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  @override
  Widget build(BuildContext context) {
    const heading = TextStyle(
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    );
    const small = TextStyle(fontSize: 13, color: AppColors.textSecondary);

    return AlertDialog(
      title: const Text('Ready for TallyPrime'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  ImportChip(label: _count(result.ledgers, 'ledger')),
                  ImportChip(label: _count(result.stockItems, 'stock item')),
                  ImportChip(label: _count(result.voucherCount, 'voucher')),
                ],
              ),
              if (result.vouchers.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  [
                    for (final e in result.vouchers.entries)
                      '${e.key} ${e.value}',
                  ].join(' · '),
                  style: small,
                ),
              ],
              if (result.warnings.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                const Text('Check these', style: heading),
                for (final warning in result.warnings)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: Color(0xFFD97706),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(child: Text(warning, style: small)),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: AppSpacing.lg),
              const Text('How to import', style: heading),
              for (var i = 0; i < _steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text('${i + 1}. ${_steps[i]}', style: small),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Save file'),
        ),
      ],
    );
  }
}
