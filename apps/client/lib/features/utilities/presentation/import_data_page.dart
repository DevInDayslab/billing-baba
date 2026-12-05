import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_business_data_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart'
    show ImportBackupSource;
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_ui_kit.dart';
import 'package:flutter/material.dart';

/// One place to move from other billing software: pick the app, pick its
/// file, tick what to bring.
class ImportDataPage extends StatefulWidget {
  const ImportDataPage({super.key});

  @override
  State<ImportDataPage> createState() => _ImportDataPageState();
}

class _ImportDataPageState extends State<ImportDataPage> {
  ImportBackupSource? _source;

  static const List<ImportBackupSource> _sources = [
    ImportBackupSource.vyapar,
    ImportBackupSource.tally,
    ImportBackupSource.busy,
  ];

  @override
  Widget build(BuildContext context) {
    final source = _source;
    if (source != null) {
      return ImportBusinessDataContent(
        source: source,
        onBack: () => setState(() => _source = null),
      );
    }
    return ColoredBox(
      color: AppColors.background,
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xxxl,
            vertical: AppSpacing.xxxl,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Hero(),
                const SizedBox(height: AppSpacing.xxl),
                LayoutBuilder(
                  builder: (context, box) {
                    final columns = box.maxWidth >= 720 ? 3 : 1;
                    final tiles = [
                      for (final s in _sources)
                        _SourceTile(
                          source: s,
                          onTap: () => setState(() => _source = s),
                        ),
                    ];
                    if (columns == 1) {
                      return Column(
                        children: [
                          for (final (i, t) in tiles.indexed) ...[
                            if (i > 0) const SizedBox(height: AppSpacing.lg),
                            t,
                          ],
                        ],
                      );
                    }
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, t) in tiles.indexed) ...[
                            if (i > 0) const SizedBox(width: AppSpacing.lg),
                            Expanded(child: t),
                          ],
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.xxl),
                const _Promises(),
              ],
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ImportChip(
          label: 'Switch in about 2 minutes',
          color: AppColors.primary,
          background: AppColors.primary.withValues(alpha: 0.08),
        ),
        const SizedBox(height: AppSpacing.md),
        const Text(
          'Bring your business across',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Choose the app you use today. Parties, items, bills, payments, '
          'balances and stock all come with you.',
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

class _SourceTile extends StatefulWidget {
  const _SourceTile({required this.source, required this.onTap});

  final ImportBackupSource source;
  final VoidCallback onTap;

  @override
  State<_SourceTile> createState() => _SourceTileState();
}

class _SourceTileState extends State<_SourceTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: _hover
                ? source.accent.withValues(alpha: 0.45)
                : importCardBorder,
          ),
          boxShadow: _hover
              ? [
                  BoxShadow(
                    color: source.accent.withValues(alpha: 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ]
              : importCardShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.card),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ImportSourceLogo(source: source, size: 60),
                      const Spacer(),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _hover
                              ? source.accent
                              : AppColors.chipBackground,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: _hover
                              ? Colors.white
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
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
                    children: [
                      for (final b in source.brings) ImportChip(label: b),
                    ],
                  ),
                ],
              ),
            ),
          ),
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
      'Your file never leaves this device to be read.',
    ),
    (
      Icons.checklist_rounded,
      'You choose what comes',
      'Nothing is added until you press Import.',
    ),
    (
      Icons.balance_rounded,
      'Balances match today',
      'Party balances and stock line up with your old app.',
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
              width: 260,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                        const SizedBox(height: 2),
                        Text(
                          text,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.4,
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
