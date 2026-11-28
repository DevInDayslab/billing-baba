import 'package:billing_baba/rui/rui_metrics.dart';
import 'package:flutter/material.dart';

/// Pins a compact control to the top of a taller [RuiLabeledField] slot.
class RuiSlotTopAlign extends StatelessWidget {
  const RuiSlotTopAlign({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(alignment: Alignment.topLeft, child: child);
  }
}

/// Fixed-height compact control shell for POS header row.
class RuiCompactControl extends StatelessWidget {
  const RuiCompactControl({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RuiSlotTopAlign(
      child: SizedBox(
        height: RuiMetrics.controlHeight,
        width: double.infinity,
        child: child,
      ),
    );
  }
}
