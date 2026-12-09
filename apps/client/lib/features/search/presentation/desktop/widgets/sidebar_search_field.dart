import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/search/application/search_bar_rotating_hints.dart';
import 'package:billing_baba/features/search/application/search_dialog_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Sidebar “search” affordance — cycles placeholders; tap opens command search.
class SidebarSearchField extends ConsumerStatefulWidget {
  const SidebarSearchField({
    required this.fieldColor,
    required this.iconColor,
    required this.labelColor,
    required this.shortcutBadgeLabel,
    required this.shortcutBadgeTextColor,
    super.key,
  });

  final Color fieldColor;
  final Color iconColor;
  final Color labelColor;
  final Color shortcutBadgeTextColor;
  final String shortcutBadgeLabel;

  @override
  ConsumerState<SidebarSearchField> createState() => _SidebarSearchFieldState();
}

class _SidebarSearchFieldState extends ConsumerState<SidebarSearchField> {
  var _hintIndex = 0;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    _hintTimer = Timer.periodic(
      SearchBarRotatingHints.rotationInterval,
      (_) => _advanceHint(),
    );
  }

  void _advanceHint() {
    if (!mounted) return;
    final count = SearchBarRotatingHints.hints.length;
    if (count <= 1) return;
    setState(() {
      _hintIndex = (_hintIndex + 1) % count;
    });
  }

  String get _activeHintLabel => SearchBarRotatingHints.hints[_hintIndex];

  @override
  void dispose() {
    _hintTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hintLabel = _activeHintLabel;

    return Material(
      color: widget.fieldColor,
      borderRadius: AppRadius.searchBorder,
      child: InkWell(
        onTap: () => ref.read(searchDialogProvider.notifier).open(context),
        borderRadius: AppRadius.searchBorder,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.search,
                color: widget.iconColor,
                size: AppIconSize.sm,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      // Incoming text rises from below; outgoing text exits upward.
                      final isIncoming = child.key == ValueKey(hintLabel);
                      final offset = Tween<Offset>(
                        begin: isIncoming
                            ? const Offset(0, 1)
                            : const Offset(0, -1),
                        end: Offset.zero,
                      ).animate(animation);
                      return SlideTransition(
                        position: offset,
                        child: FadeTransition(opacity: animation, child: child),
                      );
                    },
                    child: Align(
                      key: ValueKey(hintLabel),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        hintLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.labelColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  widget.shortcutBadgeLabel,
                  style: TextStyle(
                    color: widget.shortcutBadgeTextColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
