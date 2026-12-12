import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_provider.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_provider.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/hub_widgets.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_business_data_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart'
    show ImportBackupSource;
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_catalog_excel_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_items_excel_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_items_from_business_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_items_library_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_parties_excel_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_parties_from_business_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Which section of the import hub to show first.
enum ImportFocus { everything, parties, items, services }

/// The one place to bring data in: switch from another app, or add parties
/// or items from Excel, another business, barcodes or the library.
class ImportDataPage extends ConsumerStatefulWidget {
  const ImportDataPage({
    this.focus = ImportFocus.everything,
    this.autoOpen,
    super.key,
  });

  final ImportFocus focus;

  /// Opens this catalog import flow straight away.
  final ImportCatalogKind? autoOpen;

  @override
  ConsumerState<ImportDataPage> createState() => _ImportDataPageState();
}

/// Opens one import flow; it calls back to return to the hub.
typedef _FlowBuilder = Widget Function(VoidCallback back);

class _ImportDataPageState extends ConsumerState<ImportDataPage> {
  _FlowBuilder? _flow;

  static const List<ImportBackupSource> _sources = [
    ImportBackupSource.vyapar,
    ImportBackupSource.tally,
    ImportBackupSource.busy,
  ];

  @override
  void initState() {
    super.initState();
    final kind = widget.autoOpen;
    if (kind != null) _flow = _catalogFlow(kind);
  }

  _FlowBuilder _catalogFlow(ImportCatalogKind kind) {
    if (kind == ImportCatalogKind.services) {
      return (back) =>
          ImportItemsExcelContent(onBack: back, servicesOnly: true);
    }
    return (back) => ImportCatalogExcelContent(kind: kind, onBack: back);
  }

  void _openCatalog(ImportCatalogKind kind) {
    if (kind == ImportCatalogKind.services) {
      ref.read(importItemsExcelProvider.notifier).reset();
    }
    _open(_catalogFlow(kind));
  }

  void _open(_FlowBuilder flow) => setState(() => _flow = flow);
  void _back() => setState(() => _flow = null);

  List<HubOption> get _partyOptions => [
    HubOption(
      icon: Icons.table_chart_outlined,
      color: const Color(0xFF16A34A),
      title: 'From Excel',
      text: 'Upload a sheet of customers and suppliers.',
      onTap: () {
        ref.read(importPartiesExcelProvider.notifier).reset();
        _open((back) => ImportPartiesExcelContent(onBack: back));
      },
    ),
    HubOption(
      icon: Icons.storefront_outlined,
      color: const Color(0xFF7C3AED),
      title: 'From another business',
      text: 'Copy parties from one of your other companies.',
      onTap: () =>
          _open((back) => ImportPartiesFromBusinessContent(onBack: back)),
    ),
  ];

  List<HubOption> get _itemOptions => [
    HubOption(
      icon: Icons.qr_code_scanner_rounded,
      color: const Color(0xFF0EA5E9),
      title: 'Scan barcodes',
      text: 'Fetch item details from 100 Mn+ barcodes.',
      badge: 'Fastest',
      onTap: () => context.push(AppRoutes.utilitiesAddItemsBarcode),
    ),
    HubOption(
      icon: Icons.auto_stories_outlined,
      color: const Color(0xFFD97706),
      title: 'Billing Baba library',
      badge: 'Ready-made',
      featured: true,
      text: 'Pick ready-made items by industry and brand.',
      onTap: () => _open((back) => ImportItemsLibraryContent(onBack: back)),
    ),
    HubOption(
      icon: Icons.table_chart_outlined,
      color: const Color(0xFF16A34A),
      title: 'From Excel',
      text: 'Upload a sheet of items with prices and stock.',
      onTap: () {
        ref.read(importItemsExcelProvider.notifier).reset();
        _open((back) => ImportItemsExcelContent(onBack: back));
      },
    ),
    HubOption(
      icon: Icons.storefront_outlined,
      color: const Color(0xFF7C3AED),
      title: 'From another business',
      text: 'Copy items from one of your other companies.',
      onTap: () =>
          _open((back) => ImportItemsFromBusinessContent(onBack: back)),
    ),
  ];

  List<HubOption> get _catalogOptions => [
    HubOption(
      icon: Icons.handyman_outlined,
      color: const Color(0xFF16A34A),
      title: 'Services',
      text: 'Upload a sheet of services with prices and tax.',
      onTap: () => _openCatalog(ImportCatalogKind.services),
    ),
    HubOption(
      icon: Icons.grid_view_rounded,
      color: const Color(0xFF0EA5E9),
      title: 'Categories',
      text: 'Upload a sheet of category names.',
      onTap: () => _openCatalog(ImportCatalogKind.categories),
    ),
    HubOption(
      icon: Icons.sell_outlined,
      color: const Color(0xFFD97706),
      title: 'Brands',
      text: 'Upload a sheet of brand names.',
      onTap: () => _openCatalog(ImportCatalogKind.brands),
    ),
    HubOption(
      icon: Icons.straighten_rounded,
      color: const Color(0xFF7C3AED),
      title: 'Units',
      text: 'Upload a sheet of units and short names.',
      onTap: () => _openCatalog(ImportCatalogKind.units),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final flow = _flow;
    if (flow != null) return flow(_back);

    final apps = HubSection(
      title: 'Switch from another app',
      subtitle:
          'Parties, items, bills, payments, balances and stock, all in one '
          'go. Takes about 2 minutes.',
      child: HubGrid(
        minTileWidth: 240,
        children: [
          for (final s in _sources)
            _SourceTile(
              source: s,
              onTap: () => _open(
                (back) => ImportBusinessDataContent(source: s, onBack: back),
              ),
            ),
        ],
      ),
    );
    final parties = HubSection(
      title: 'Add parties',
      subtitle: 'Customers and suppliers, with their balances.',
      child: HubGrid(
        minTileWidth: 240,
        children: [for (final o in _partyOptions) HubOptionTile(option: o)],
      ),
    );
    final items = HubSection(
      title: 'Add items',
      subtitle: 'Products and services, with prices, tax and stock.',
      child: HubGrid(
        minTileWidth: 200,
        children: [for (final o in _itemOptions) HubOptionTile(option: o)],
      ),
    );
    final services = HubSection(
      title: 'Add services, categories, brands & units',
      subtitle: 'Set up your catalog from Excel sheets.',
      child: HubGrid(
        minTileWidth: 200,
        children: [for (final o in _catalogOptions) HubOptionTile(option: o)],
      ),
    );
    final sections = switch (widget.focus) {
      ImportFocus.everything => [apps, parties, items, services],
      ImportFocus.parties => [parties, apps, items, services],
      ImportFocus.items => [items, services, apps, parties],
      ImportFocus.services => [services, items, apps, parties],
    };

    return ColoredBox(
      color: AppColors.background,
      child: Align(
        alignment: Alignment.topCenter,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(
            context,
          ).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxxl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Hero(),
                  for (final s in sections) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    s,
                  ],
                  const SizedBox(height: AppSpacing.xxxl),
                  const _Promises(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Import',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: AppColors.textPrimary,
          ),
        ),
        SizedBox(height: AppSpacing.xs),
        Text(
          'Bring your data in. Pick where it comes from and we take it '
          'from there.',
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

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source, required this.onTap});

  final ImportBackupSource source;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HubCard(
      accent: source.accent,
      onTap: onTap,
      builder: (hover) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ImportSourceLogo(source: source, size: 56),
                const Spacer(),
                HubArrow(hover: hover, accent: source.accent),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              source.name,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              source.tagline,
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final b in source.brings) ImportChip(label: b)],
            ),
          ],
        ),
      ),
    );
  }
}

class _Promises extends StatelessWidget {
  const _Promises();

  static const List<(IconData, String, String)> _items = [
    (
      Icons.lock_outline_rounded,
      'Read on this computer',
      'Files are read on this device.',
    ),
    (
      Icons.checklist_rounded,
      'You choose what comes',
      'Nothing is added until you confirm.',
    ),
    (
      Icons.balance_rounded,
      'Balances match today',
      'Moving apps keeps balances and stock right.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxl,
        vertical: AppSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: importCardBorder),
      ),
      child: Wrap(
        spacing: AppSpacing.xxl,
        runSpacing: AppSpacing.lg,
        children: [
          for (final (icon, title, text) in _items)
            SizedBox(
              width: 270,
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 18, color: AppColors.primary),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          text,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
