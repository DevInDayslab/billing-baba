import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart';
import 'package:flutter/material.dart';

/// Hairline used around import cards.
const importCardBorder = Color(0xFFE6E8EF);

/// Soft shadow shared by the import cards.
const importCardShadow = [
  BoxShadow(color: Color(0x0F101828), blurRadius: 16, offset: Offset(0, 4)),
  BoxShadow(color: Color(0x08101828), blurRadius: 2, offset: Offset(0, 1)),
];

/// The other app's logo in a rounded square.
class ImportSourceLogo extends StatelessWidget {
  const ImportSourceLogo({required this.source, this.size = 56, super.key});

  final ImportBackupSource source;
  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.24);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        border: Border.all(color: importCardBorder),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Transform.scale(
          scale: source.logoZoom,
          child: Image.asset(
            source.logoAsset,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Center(
              child: Text(
                source.name.characters.first,
                style: TextStyle(
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w800,
                  color: source.accent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Back button, logo and title at the top of one app's import.
class ImportSourceHeader extends StatelessWidget {
  const ImportSourceHeader({
    required this.source,
    required this.onBack,
    super.key,
  });

  final ImportBackupSource source;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton.outlined(
          tooltip: 'Back',
          onPressed: onBack,
          style: IconButton.styleFrom(
            side: const BorderSide(color: importCardBorder),
            backgroundColor: AppColors.surface,
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 20),
        ),
        const SizedBox(width: AppSpacing.lg),
        ImportSourceLogo(source: source, size: 48),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Import from ${source.name}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                source.tagline,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Where the user is: choose files, pick what to bring, done.
class ImportStepper extends StatelessWidget {
  const ImportStepper({required this.current, super.key});

  /// 0 choose, 1 review, 2 done.
  final int current;

  static const _labels = ['Choose file', 'Pick what to bring', 'Done'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < _labels.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                decoration: BoxDecoration(
                  color: i <= current ? AppColors.primary : importCardBorder,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
          _Step(
            index: i,
            label: _labels[i],
            done: i < current || (i == 2 && current == 2),
            active: i == current,
          ),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.index,
    required this.label,
    required this.done,
    required this.active,
  });

  final int index;
  final String label;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final on = done || active;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? AppColors.primary : AppColors.surface,
            border: Border.all(
              color: on ? AppColors.primary : importCardBorder,
              width: 1.5,
            ),
          ),
          alignment: Alignment.center,
          child: done
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : AppColors.textSecondary,
                  ),
                ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: on ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// A small pill, for example a count or what comes across.
class ImportChip extends StatelessWidget {
  const ImportChip({
    required this.label,
    this.color = AppColors.textSecondary,
    this.background = AppColors.chipBackground,
    super.key,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
