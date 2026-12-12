import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_ui_kit.dart';
import 'package:flutter/material.dart';

/// The tiles and sections the import and export hubs are built from.

class HubSection extends StatelessWidget {
  const HubSection({
    required this.title,
    required this.subtitle,
    required this.child,
    super.key,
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
class HubGrid extends StatelessWidget {
  const HubGrid({
    required this.minTileWidth,
    required this.children,
    super.key,
  });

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
class HubCard extends StatefulWidget {
  const HubCard({
    required this.accent,
    required this.onTap,
    required this.builder,
    this.featured = false,
    super.key,
  });

  /// Tinted with [accent] even at rest, to stand out a little.
  final bool featured;
  final Color accent;
  final VoidCallback onTap;
  final Widget Function(bool hover) builder;

  @override
  State<HubCard> createState() => _HubCardState();
}

class _HubCardState extends State<HubCard> {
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

class HubArrow extends StatelessWidget {
  const HubArrow({required this.hover, required this.accent, super.key});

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

class HubOption {
  const HubOption({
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

class HubOptionTile extends StatelessWidget {
  const HubOptionTile({required this.option, super.key});

  final HubOption option;

  @override
  Widget build(BuildContext context) {
    final o = option;
    return HubCard(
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
                if (o.badge != null)
                  // A long badge shrinks instead of overflowing a narrow tile.
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.sm),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ImportChip(
                            label: o.badge!,
                            color: o.featured ? o.color : AppColors.success,
                            background: o.featured
                                ? o.color.withValues(alpha: 0.12)
                                : AppColors.successSoft,
                          ),
                        ),
                      ),
                    ),
                  )
                else ...[
                  const Spacer(),
                  HubArrow(hover: hover, accent: o.color),
                ],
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
