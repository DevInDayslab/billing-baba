import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_provider.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_provider.dart';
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
      return (back) => ImportItemsExcelContent(onBack: back, servicesOnly: true);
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

  List<_Option> get _partyOptions => [
    _Option(
      icon: Icons.table_chart_outlined,
      color: const Color(0xFF16A34A),
      title: 'From Excel',
      text: 'Upload a sheet of customers and suppliers.',
      onTap: () {
        ref.read(importPartiesExcelProvider.notifier).reset();
        _open((back) => ImportPartiesExcelContent(onBack: back));
      },
    ),
    _Option(
      icon: Icons.storefront_outlined,
      color: const Color(0xFF7C3AED),
      title: 'From another business',
      text: 'Copy parties from one of your other companies.',
      onTap: () =>
          _open((back) => ImportPartiesFromBusinessContent(onBack: back)),
    ),
  ];

  List<_Option> get _itemOptions => [
    _Option(
      icon: Icons.qr_code_scanner_rounded,
      color: const Color(0xFF0EA5E9),
      title: 'Scan barcodes',
      text: 'Fetch item details from 100 Mn+ barcodes.',
      badge: 'Fastest',
      onTap: () => context.push(AppRoutes.utilitiesAddItemsBarcode),
    ),
    _Option(
      icon: Icons.auto_stories_outlined,
      color: const Color(0xFFD97706),
      title: 'Billing Baba library',
      badge: 'Ready-made',
      featured: true,
      text: 'Pick ready-made items by industry and brand.',
      onTap: () => _open((back) => ImportItemsLibraryContent(onBack: back)),
    ),
    _Option(
      icon: Icons.table_chart_outlined,
      color: const Color(0xFF16A34A),
      title: 'From Excel',
      text: 'Upload a sheet of items with prices and stock.',
      onTap: () {
        ref.read(importItemsExcelProvider.notifier).reset();
        _open((back) => ImportItemsExcelContent(onBack: back));
      },
    ),
    _Option(
      icon: Icons.storefront_outlined,
      color: const Color(0xFF7C3AED),
      title: 'From another business',
      text: 'Copy items from one of your other companies.',
      onTap: () =>
          _open((back) => ImportItemsFromBusinessContent(onBack: back)),
    ),
  ];

  List<_Option> get _catalogOptions => [
    _Option(
      icon: Icons.handyman_outlined,
      color: const Color(0xFF16A34A),
      title: 'Services',
      text: 'Upload a sheet of services with prices and tax.',
      onTap: () => _openCatalog(ImportCatalogKind.services),
    ),
    _Option(
      icon: Icons.grid_view_rounded,
      color: const Color(0xFF0EA5E9),
      title: 'Categories',
      text: 'Upload a sheet of category names.',
      onTap: () => _openCatalog(ImportCatalogKind.categories),
    ),
    _Option(
      icon: Icons.sell_outlined,
      color: const Color(0xFFD97706),
      title: 'Brands',
      text: 'Upload a sheet of brand names.',
      onTap: () => _openCatalog(ImportCatalogKind.brands),
    ),
    _Option(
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

    final apps = _Section(
      title: 'Switch from another app',
      subtitle:
          'Parties, items, bills, payments, balances and stock, all in one '
          'go. Takes about 2 minutes.',
      child: _Grid(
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
    final parties = _Section(
      title: 'Add parties',
      subtitle: 'Customers and suppliers, with their balances.',
      child: _Grid(
        minTileWidth: 240,
        children: [for (final o in _partyOptions) _OptionTile(option: o)],
      ),
    );
    final items = _Section(
      title: 'Add items',
      subtitle: 'Products and services, with prices, tax and stock.',
      child: _Grid(
        minTileWidth: 200,
        children: [for (final o in _itemOptions) _OptionTile(option: o)],
      ),
    );
    final services = _Section(
      title: 'Add services, categories, brands & units',
      subtitle: 'Set up your catalog from Excel sheets.',
      child: _Grid(
        minTileWidth: 200,
        children: [for (final o in _catalogOptions) _OptionTile(option: o)],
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

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        child,
      ],
    );
  }
}

/// Equal-width tiles, as many per row as fit, rows of equal height.
class _Grid extends StatelessWidget {
  const _Grid({required this.minTileWidth, required this.children});

  final double minTileWidth;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const gap = AppSpacing.lg;
        final perRow = ((box.maxWidth + gap) / (minTileWidth + gap))
            .floor()
            .clamp(1, children.length);
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += perRow) {
          final row = children.sublist(
            i,
            (i + perRow).clamp(0, children.length),
          );
          if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < perRow; j++) ...[
                    if (j > 0) const SizedBox(width: gap),
                    Expanded(
                      child: j < row.length ? row[j] : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}

/// A card that lifts and takes [accent] on hover.
class _HoverCard extends StatefulWidget {
  const _HoverCard({
    required this.accent,
    required this.onTap,
    required this.builder,
    this.featured = false,
  });

  /// Tinted with [accent] even at rest, to stand out a little.
  final bool featured;
  final Color accent;
  final VoidCallback onTap;
  final Widget Function(bool hover) builder;

  @override
  State<_HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<_HoverCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.card);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: widget.featured ? null : AppColors.surface,
          gradient: widget.featured
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(
                      widget.accent.withValues(alpha: 0.10),
                      AppColors.surface,
                    ),
                    AppColors.surface,
                  ],
                )
              : null,
          borderRadius: radius,
          border: Border.all(
            color: _hover
                ? widget.accent.withValues(alpha: 0.45)
                : widget.featured
                ? widget.accent.withValues(alpha: 0.35)
                : importCardBorder,
          ),
          boxShadow: _hover
              ? [
                  BoxShadow(
                    color: widget.accent.withValues(alpha: 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ]
              : importCardShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: widget.onTap,
            child: widget.builder(_hover),
          ),
        ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.hover, required this.accent});

  final bool hover;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hover ? accent : AppColors.chipBackground,
      ),
      child: Icon(
        Icons.arrow_forward_rounded,
        size: 17,
        color: hover ? Colors.white : AppColors.textSecondary,
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source, required this.onTap});

  final ImportBackupSource source;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _HoverCard(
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
                _Arrow(hover: hover, accent: source.accent),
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

class _Option {
  const _Option({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
    required this.onTap,
    this.badge,
    this.featured = false,
  });

  final bool featured;

  final IconData icon;
  final Color color;
  final String title;
  final String text;
  final VoidCallback onTap;
  final String? badge;
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.option});

  final _Option option;

  @override
  Widget build(BuildContext context) {
    final o = option;
    return _HoverCard(
      accent: o.color,
      featured: o.featured,
      onTap: o.onTap,
      builder: (hover) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: o.color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(o.icon, color: o.color, size: 22),
                ),
                const Spacer(),
                if (o.badge != null)
                  ImportChip(
                    label: o.badge!,
                    color: o.featured ? o.color : AppColors.success,
                    background: o.featured
                        ? o.color.withValues(alpha: 0.12)
                        : AppColors.successSoft,
                  )
                else
                  _Arrow(hover: hover, accent: o.color),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              o.title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              o.text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.textSecondary,
              ),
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
