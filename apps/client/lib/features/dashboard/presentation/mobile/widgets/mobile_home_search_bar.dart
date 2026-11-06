import 'dart:async';

import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/dashboard/application/global_search_navigation.dart';
import 'package:billing_baba/features/dashboard/application/global_search_provider.dart';
import 'package:billing_baba/features/dashboard/models/global_search_result.dart';
import 'package:billing_baba/features/search/application/global_search_rotating_hints.dart';
import 'package:billing_baba/shared/utils/debouncer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Home search + scan row. Idle placeholders rotate like the desktop top bar,
/// and typed queries search parties, items, invoices, bills, expenses, and
/// payments through the same global search used on desktop.
class MobileHomeSearchBar extends ConsumerStatefulWidget {
  const MobileHomeSearchBar({super.key});

  @override
  ConsumerState<MobileHomeSearchBar> createState() =>
      _MobileHomeSearchBarState();
}

class _MobileHomeSearchBarState extends ConsumerState<MobileHomeSearchBar> {
  static const _rowHeight = 46.0;

  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _layerLink = LayerLink();
  final GlobalKey _fieldKey = GlobalKey();
  final _debouncer = Debouncer();
  OverlayEntry? _overlayEntry;
  var _focused = false;
  var _hintIndex = 0;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    _controller.addListener(_onTextChange);
    _hintTimer = Timer.periodic(
      GlobalSearchRotatingHints.rotationInterval,
      (_) => _advanceHint(),
    );
  }

  void _onTextChange() {
    if (mounted) setState(() {});
  }

  void _advanceHint() {
    if (!mounted || _focusNode.hasFocus || _controller.text.isNotEmpty) {
      return;
    }
    final count = GlobalSearchRotatingHints.hints.length;
    if (count <= 1) return;
    setState(() {
      _hintIndex = (_hintIndex + 1) % count;
    });
  }

  String? get _idleHintText {
    if (_focused || _controller.text.isNotEmpty) return null;
    return GlobalSearchRotatingHints.hints[_hintIndex];
  }

  void _onFocusChange() {
    final focused = _focusNode.hasFocus;
    if (focused == _focused) return;
    setState(() => _focused = focused);
    if (!focused && _controller.text.trim().length < 2) {
      _removeOverlay();
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    _hintTimer?.cancel();
    _debouncer.dispose();
    _focusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    _controller
      ..removeListener(_onTextChange)
      ..dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debouncer.run(() {
      if (!mounted) return;
      ref.read(globalSearchQueryProvider.notifier).setQuery(value);
      if (value.trim().length >= 2) {
        if (_overlayEntry == null) {
          _showOverlay();
        } else {
          _overlayEntry?.markNeedsBuild();
        }
      } else {
        _removeOverlay();
      }
    });
  }

  void _showOverlay() {
    _removeOverlay();
    final box = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    final fieldWidth = box?.size.width ?? 280;
    _overlayEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () {
                _removeOverlay();
                _focusNode.unfocus();
              },
              behavior: HitTestBehavior.translucent,
            ),
          ),
          CompositedTransformFollower(
            link: _layerLink,
            targetAnchor: Alignment.bottomLeft,
            offset: const Offset(0, AppSpacing.xs),
            child: Material(
              elevation: 8,
              borderRadius: AppRadius.mdBorder,
              clipBehavior: Clip.antiAlias,
              color: AppColors.surface,
              child: SizedBox(
                width: fieldWidth,
                child: _MobileSearchResults(onSelected: _onResultSelected),
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_overlayEntry!);
  }

  void _onResultSelected() {
    _removeOverlay();
    _controller.clear();
    ref.read(globalSearchQueryProvider.notifier).setQuery('');
    _focusNode.unfocus();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    ref.listen(globalSearchResultsProvider, (_, _) {
      _overlayEntry?.markNeedsBuild();
    });
    ref.listen(globalSearchItemResultsProvider, (_, _) {
      _overlayEntry?.markNeedsBuild();
    });

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: CompositedTransformTarget(
        link: _layerLink,
        child: Row(
          key: _fieldKey,
          children: [
            Expanded(
              child: Container(
                height: _rowHeight,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.searchBorder,
                  border: Border.all(
                    color: _focused
                        ? primary.withValues(alpha: 0.45)
                        : AppColors.chipBorder,
                  ),
                  boxShadow: AppShadows.subtle,
                ),
                child: Row(
                  children: [
                    const SizedBox(width: AppSpacing.md),
                    Icon(LucideIcons.search, color: primary, size: 24),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        onChanged: _onQueryChanged,
                        textInputAction: TextInputAction.search,
                        style: AppTypography.inter(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                          height: 1.2,
                        ),
                        decoration: InputDecoration(
                          hintText: _idleHintText,
                          hintStyle: AppTypography.inter(
                            fontSize: 12.5,
                            color: AppColors.textSecondary.withValues(
                              alpha: 0.55,
                            ),
                            height: 1.2,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    if (_controller.text.isNotEmpty)
                      IconButton(
                        onPressed: () {
                          _controller.clear();
                          ref
                              .read(globalSearchQueryProvider.notifier)
                              .setQuery('');
                          _removeOverlay();
                        },
                        icon: const Icon(
                          LucideIcons.x,
                          color: AppColors.textSecondary,
                          size: 16,
                        ),
                        visualDensity: VisualDensity.compact,
                      )
                    else
                      const SizedBox(width: AppSpacing.md),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Material(
              color: primary,
              borderRadius: AppRadius.searchBorder,
              child: InkWell(
                onTap: () => context.push(AppRoutes.utilitiesAddItemsBarcode),
                borderRadius: AppRadius.searchBorder,
                child: const SizedBox(
                  width: _rowHeight,
                  height: _rowHeight,
                  child: Icon(
                    LucideIcons.scanBarcode,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileSearchResults extends ConsumerWidget {
  const _MobileSearchResults({required this.onSelected});

  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resultsAsync = ref.watch(globalSearchResultsProvider);
    final itemResults = ref.watch(globalSearchItemResultsProvider);

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: resultsAsync.when(
        loading: () => const _SearchStatusRow(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (_, _) => const _SearchStatusRow(
          child: Text('Search failed', style: TextStyle(fontSize: 13)),
        ),
        data: (documents) {
          final results = mergeGlobalSearchResults(documents, itemResults);
          if (results.isEmpty) {
            return const _SearchStatusRow(
              child: Text('No results found', style: TextStyle(fontSize: 13)),
            );
          }

          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.45,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              itemCount: results.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final result = results[index];
                return _ResultReveal(
                  index: index,
                  child: ListTile(
                    dense: true,
                    leading: Icon(
                      _iconFor(result.type),
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    title: Text(
                      result.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      result.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11),
                    ),
                    onTap: () {
                      GlobalSearchNavigation.openResult(context, ref, result);
                      onSelected();
                    },
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  IconData _iconFor(GlobalSearchResultType type) => switch (type) {
    GlobalSearchResultType.party => LucideIcons.users,
    GlobalSearchResultType.item => LucideIcons.package,
    GlobalSearchResultType.saleInvoice => LucideIcons.receipt,
    GlobalSearchResultType.purchaseBill => LucideIcons.shoppingCart,
    GlobalSearchResultType.expense => LucideIcons.wallet,
    GlobalSearchResultType.payment => LucideIcons.banknote,
  };
}

class _SearchStatusRow extends StatelessWidget {
  const _SearchStatusRow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Center(child: child),
    );
  }
}

/// Fades each result in from a short drop so the panel grows row by row.
class _ResultReveal extends StatelessWidget {
  const _ResultReveal({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final stagger = index.clamp(0, 8);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 120 + stagger * 28),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 8),
            child: child,
          ),
        );
      },
    );
  }
}
