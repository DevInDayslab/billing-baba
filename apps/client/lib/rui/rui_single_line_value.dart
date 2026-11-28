import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/rui/rui_metrics.dart';
import 'package:billing_baba/rui/rui_outlined_surface.dart';
import 'package:flutter/material.dart';

/// Read-only label inside a fixed-height outlined box, vertically centered.
class RuiSingleLineValue extends StatelessWidget {
  const RuiSingleLineValue({
    required this.text,
    this.style,
    this.height = RuiMetrics.compactControlHeight,
    super.key,
  });

  final String text;
  final TextStyle? style;
  final double height;

  static const _textHeightBehavior = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
  );

  /// Plain [Text] in a compact box reads high vs dropdown triggers; nudge down
  /// slightly so auto invoice numbers match Order Type vertical alignment.
  static const _compactValueCenterNudgeDown =
      RuiMetrics.compactControlHeight * 0.10;

  @override
  Widget build(BuildContext context) {
    final resolvedStyle =
        style ??
        const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          height: 1,
          color: AppColors.textPrimary,
        );

    return RuiOutlinedSurface(
      height: height,
      alignment: Alignment.centerLeft,
      child: DefaultTextHeightBehavior(
        textHeightBehavior: _textHeightBehavior,
        child: Transform.translate(
          offset: const Offset(0, _compactValueCenterNudgeDown),
          child: Text(
            text,
            style: resolvedStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
