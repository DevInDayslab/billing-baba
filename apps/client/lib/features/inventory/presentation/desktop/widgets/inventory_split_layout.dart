import 'dart:math' as math;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';

/// Reference split for Products/Services list vs detail (Figma artboard widths).
const inventoryListPanelFlex = 573;
const inventoryDetailPanelFlex = 1986;

/// Design-time list pane width share (573 / (573 + 1986)).
double get inventoryListPanelWidthFraction =>
    inventoryListPanelFlex /
    (inventoryListPanelFlex + inventoryDetailPanelFlex);

/// Minimum list pane width so party/product lists stay readable on smaller desktops.
const inventoryListPanelMinWidth = 320.0;

/// Upper bound when applying [inventoryListPanelMinWidth] (matches master/detail split).
const inventoryListPanelMaxWidthFraction = 0.42;

/// Resolves list pane width: design ratio on wide workspaces, floored on narrow ones.
double inventoryListPanelWidthFor(
  double totalWidth, {
  int listFlex = inventoryListPanelFlex,
  int detailFlex = inventoryDetailPanelFlex,
}) {
  if (totalWidth <= 0) return 0;

  final ratio = listFlex / (listFlex + detailFlex);
  final proportional = totalWidth * ratio;
  final boosted = math.max(proportional, inventoryListPanelMinWidth);
  final cap = totalWidth * inventoryListPanelMaxWidthFraction;
  return math.min(boosted, cap).clamp(0, totalWidth);
}

/// Parties list pane (same flex ratio as inventory list/detail split).
const partyListPanelFlex = inventoryListPanelFlex;
const partyDetailPanelFlex = inventoryDetailPanelFlex;

class InventorySplitLayout extends StatelessWidget {
  const InventorySplitLayout({
    required this.listPanel,
    required this.detailPanel,
    this.listFlex = inventoryListPanelFlex,
    this.detailFlex = inventoryDetailPanelFlex,
    super.key,
  });

  final Widget listPanel;
  final Widget detailPanel;
  final int listFlex;
  final int detailFlex;

  @override
  Widget build(BuildContext context) {
    final border = inventoryWorkspacePanelBorderWidth;
    final innerRadius = inventoryWorkspacePanelInnerRadius();

    return SizedBox.expand(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.workspacePanelBorder,
          borderRadius: inventoryWorkspacePanelOuterRadius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        padding: EdgeInsets.all(border),
        child: ClipRRect(
          borderRadius: innerRadius,
          child: ColoredBox(
            color: AppColors.surface,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final listWidth = inventoryListPanelWidthFor(
                  constraints.maxWidth,
                  listFlex: listFlex,
                  detailFlex: detailFlex,
                );

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: listWidth,
                      child: _SplitPaneChrome(
                        borderOnRight: true,
                        child: listPanel,
                      ),
                    ),
                    Expanded(child: detailPanel),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints a split edge in the gutter color without shrinking the pane’s flex size.
class _SplitPaneChrome extends StatelessWidget {
  const _SplitPaneChrome({
    required this.child,
    this.borderOnRight = false,
    this.borderOnTop = false,
  });

  final Widget child;
  final bool borderOnRight;
  final bool borderOnTop;

  @override
  Widget build(BuildContext context) {
    final border = inventoryWorkspacePanelBorderWidth;
    final edge = AppColors.workspacePanelBorder;

    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.only(
            right: borderOnRight ? border : 0,
            top: borderOnTop ? border : 0,
          ),
          child: child,
        ),
        if (borderOnRight)
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: border,
            child: ColoredBox(color: edge),
          ),
        if (borderOnTop)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: border,
            child: ColoredBox(color: edge),
          ),
      ],
    );
  }
}

/// Horizontal split between detail summary and transactions (inset, no overlap).
class InventoryWorkspaceDetailSplit extends StatelessWidget {
  const InventoryWorkspaceDetailSplit({
    required this.header,
    required this.body,
    super.key,
  });

  final Widget header;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: _SplitPaneChrome(borderOnTop: true, child: body),
        ),
      ],
    );
  }
}

class InventoryDetailPlaceholder extends StatelessWidget {
  const InventoryDetailPlaceholder({
    required this.message,
    this.icon = Icons.inventory_2_outlined,
    super.key,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 48,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(message, style: InventoryStyles.emptyStateStyle),
          ],
        ),
      ),
    );
  }
}
