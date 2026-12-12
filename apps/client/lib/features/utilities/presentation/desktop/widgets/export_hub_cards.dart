import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/hub_widgets.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// A page with a folded corner carrying the extension of the file a card
/// makes, so people can tell the outputs apart before they click.
class FileBadge extends StatelessWidget {
  const FileBadge({required this.extension, required this.color, super.key});

  final String extension;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: 64,
      child: CustomPaint(
        painter: _PagePainter(color),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            height: 22,
            margin: const EdgeInsets.fromLTRB(5, 0, 5, 7),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(5),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Text(
                  extension,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PagePainter extends CustomPainter {
  const _PagePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = Radius.circular(8);
    const fold = 15.0;
    final w = size.width;
    final h = size.height;

    final page = Path()
      ..moveTo(8, 0)
      ..lineTo(w - fold, 0)
      ..lineTo(w, fold)
      ..lineTo(w, h - 8)
      ..arcToPoint(Offset(w - 8, h), radius: radius)
      ..lineTo(8, h)
      ..arcToPoint(Offset(0, h - 8), radius: radius)
      ..lineTo(0, 8)
      ..arcToPoint(const Offset(8, 0), radius: radius)
      ..close();
    final corner = Path()
      ..moveTo(w - fold, 0)
      ..lineTo(w - fold, fold)
      ..lineTo(w, fold)
      ..close();

    canvas
      ..drawPath(page, Paint()..color = color.withValues(alpha: 0.10))
      ..drawPath(corner, Paint()..color = color.withValues(alpha: 0.28));
  }

  @override
  bool shouldRepaint(_PagePainter old) => old.color != color;
}

/// The full backup: what it holds, when it was last saved, and the two things
/// to do about it.
class BackupCard extends ConsumerWidget {
  const BackupCard({
    required this.saving,
    required this.onSave,
    required this.onManage,
    super.key,
  });

  final bool saving;
  final VoidCallback onSave;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = ref.watch(lastLocalBackupAtProvider);
    final lastSaved = last.value;

    const badge = FileBadge(extension: '.biba', color: AppColors.primary);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Full backup',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Your company data in one Billing Baba file you can restore later.',
          style: TextStyle(height: 1.4, color: AppColors.textSecondary),
        ),
        if (!last.isLoading) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            lastSaved == null
                ? 'Not backed up yet'
                : 'Last backup '
                      '${DateFormat('d MMM yyyy, h:mm a').format(
                        lastSaved.toLocal(),
                      )}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: lastSaved == null ? AppColors.warning : AppColors.success,
            ),
          ),
        ],
      ],
    );
    final actions = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: saving ? null : onSave,
          icon: saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_alt_rounded, size: 18),
          label: Text(saving ? 'Saving' : 'Save backup'),
        ),
        TextButton(
          onPressed: onManage,
          child: const Text('Restore or schedule'),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
        boxShadow: importCardShadow,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final row = Row(
            children: [
              badge,
              const SizedBox(width: AppSpacing.lg),
              Expanded(child: details),
              if (box.maxWidth >= 640) ...[
                const SizedBox(width: AppSpacing.lg),
                actions,
              ],
            ],
          );
          if (box.maxWidth >= 640) return row;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row,
              const SizedBox(height: AppSpacing.lg),
              actions,
            ],
          );
        },
      ),
    );
  }
}

/// One of the two main exports, led by the file it produces.
class ExportFileCard extends StatelessWidget {
  const ExportFileCard({
    required this.extension,
    required this.color,
    required this.title,
    required this.text,
    required this.action,
    required this.onTap,
    super.key,
  });

  final String extension;
  final Color color;
  final String title;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HubCard(
      accent: color,
      onTap: onTap,
      builder: (hover) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FileBadge(extension: extension, color: color),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    action,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: color,
                      decoration: hover
                          ? TextDecoration.underline
                          : TextDecoration.none,
                      decorationColor: color,
                    ),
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

/// One Excel sheet or report: a single compact row.
class ExportTile extends StatelessWidget {
  const ExportTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
    required this.onTap,
    this.opensPage = false,
    super.key,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String text;
  final VoidCallback onTap;

  /// Opens another screen instead of downloading a file.
  final bool opensPage;

  @override
  Widget build(BuildContext context) {
    return HubCard(
      accent: color,
      onTap: onTap,
      builder: (hover) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(
              opensPage
                  ? Icons.chevron_right_rounded
                  : Icons.file_download_outlined,
              size: 20,
              color: hover ? color : AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class PeriodChip extends StatelessWidget {
  const PeriodChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.primary,
      // The app's chip style sets no colour, which leaves unselected labels
      // white on white.
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : AppColors.textPrimary,
      ),
    );
  }
}
