import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:flutter/material.dart';

const _headerCardBorder = Color(0xFFE0E0E0);
const _headerCardGap = 16.0;
const _headerNarrowBreakpoint = 720.0;

/// Rounded card that holds the document meta fields (number, dates, state of
/// supply, ...) in one wrapping row, with optional [actions] (godown, etc.)
/// pinned to the right. Shared by the classic sale-style add pages.
class SaleFormHeaderCard extends StatelessWidget {
  const SaleFormHeaderCard({
    required this.fields,
    this.actions,
    super.key,
  });

  /// Usually [SaleFormHeaderField]s; laid out left to right, wrapping.
  final List<Widget> fields;

  /// Controls shown at the right edge of the card.
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final wrap = Wrap(
      spacing: _headerCardGap,
      runSpacing: _headerCardGap,
      crossAxisAlignment: WrapCrossAlignment.start,
      children: fields,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _headerCardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < _headerNarrowBreakpoint;
            if (isNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (actions != null) ...[
                    Align(alignment: Alignment.centerLeft, child: actions),
                    const SizedBox(height: _headerCardGap),
                  ],
                  wrap,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: wrap),
                if (actions != null) ...[
                  const SizedBox(width: _headerCardGap),
                  actions!,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A labelled, fixed-width field for [SaleFormHeaderCard].
class SaleFormHeaderField extends StatelessWidget {
  const SaleFormHeaderField({
    required this.label,
    required this.child,
    this.width = 180,
    super.key,
  });

  final String label;
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: saleFieldLabelStyle),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}
