import 'dart:math' as math;

import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_styles.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:flutter/material.dart';

/// Shared layout tokens for POS / sale header RUI widgets.
abstract final class RuiMetrics {
  /// Single-line invoice / order type control (reference mock).
  static const compactControlHeight = 32.0;

  static final controlHeight = math.max(
    compactControlHeight,
    saleCompactFieldHeight,
  );

  static const labelHeight = 15.0;
  static const labelGap = 4.0;
  static const fieldRadius = 6.0;
  static const borderColor = posCardBorder;

  static const dateTimePanelWidth = 130.0;
  static const dateTimePanelPadding = EdgeInsets.fromLTRB(6, 2, 6, 2);
  static const dateTimeRowIconSize = 14.0;
  static const dateTimeRowFontSize = 13.0;
  static const dateTimeRowMinHeight = 22.0;
  static const dateTimeRowPadding = EdgeInsets.symmetric(
    horizontal: 2,
    vertical: 2,
  );

  /// Legacy default; prefer omitting [RuiDateTimePanel.height] to hug content.
  static const dateTimePanelHeight = 42.0;
  static const dateTimePanelEditHeight = 58.0;

  static const invoiceFieldWidth = 92.0;
  static const headerFieldGap = 8.0;

  /// Space reserved for quick-action icons beside the customer field.
  static const headerQuickActionsReservedWidth = 280.0;

  /// Applied to the computed customer field width in the invoice header row.
  static const headerCustomerWidthScale = 1.2;

  static const iconActionSize = 32.0;
  static const iconActionIconSize = 20.0;
  static const iconActionGap = 4.0;

  static const headerInset = EdgeInsets.fromLTRB(12, 6, 12, 12);
}
