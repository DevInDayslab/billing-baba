import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/utils/desktop_text_selection_guard.dart';
import 'package:billing_baba/shared/widgets/forms/form_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const saleFieldBorderColor = Color(0xFFE0E0E0);
const saleCompactFieldBorderColor = Color(0xFFBDBDBD);

/// Compact table-cell / header control height (qty, price, invoice header).
const saleCompactFieldHeight = 30.0;

/// Standard form control height — matches [FormSpacing.inputHeight] so TextField
/// and select/dropdown triggers stay aligned in party / sale / purchase dialogs.
const double saleFieldHeight = FormSpacing.inputHeight;

/// Value row inside outlined controls with a floating label (matches
/// [SaleTextField] line box and plain [TextField] + [buildSaleFieldDecoration]).
const double saleFloatingLabelInputLineHeight = 18.0;

const _compactBorderRadius = 4.0;
const _standardBorderRadius = 6.0;
const saleFieldFocusColor = Color(0xFF42A5F5);
const saleFieldErrorColor = Color(0xFFD32F2F);

/// Single-line field text — [height] 1.0 keeps values and hints vertically
/// centered inside fixed-height controls (1.2 visually sits too high).
const saleFieldTextStyle = TextStyle(
  fontSize: 14,
  height: 1,
  color: AppColors.textPrimary,
);
const saleFieldLabelStyle = TextStyle(
  fontSize: 13,
  fontWeight: FontWeight.w500,
  color: AppColors.textSecondary,
);

/// Desktop Material inputs leave extra descent; shift single-line values up slightly.
const double saleFieldTextCenterNudge = 2.0;

EdgeInsets saleSingleLineFieldPadding({
  required double fieldHeight,
  required double fontSize,
  double nudgeUp = saleFieldTextCenterNudge,
}) {
  final gap = (fieldHeight - fontSize).clamp(0.0, fieldHeight);
  final top = (gap / 2 - nudgeUp).clamp(0.0, gap);
  final bottom = (gap - top).clamp(0.0, gap);
  return EdgeInsets.only(top: top, bottom: bottom);
}

Widget saleFieldNudgeCentered({
  required Widget child,
  double nudgeUp = saleFieldTextCenterNudge,
}) {
  if (nudgeUp == 0) return child;
  return Transform.translate(
    offset: Offset(0, -nudgeUp),
    child: child,
  );
}

double saleFieldControlHeight({required bool compact}) =>
    compact ? saleCompactFieldHeight : saleFieldHeight;

double saleFieldBorderRadius({required bool compact}) =>
    compact ? _compactBorderRadius : _standardBorderRadius;

Color saleFieldBorderSideColor({
  required bool hasError,
  required bool compact,
}) {
  if (hasError) return saleFieldErrorColor;
  return compact ? saleCompactFieldBorderColor : saleFieldBorderColor;
}

/// Shared outer shell so text inputs and selects paint the same box height.
class SaleFieldChrome extends StatelessWidget {
  const SaleFieldChrome({
    required this.child,
    this.hasError = false,
    this.compact = false,
    this.filled = false,
    this.onTap,
    this.height,
    this.borderRadius,
    this.borderColor,
    super.key,
  });

  final Widget child;
  final bool hasError;
  final bool compact;
  final bool filled;
  final VoidCallback? onTap;
  final double? height;
  final double? borderRadius;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final height = this.height ?? saleFieldControlHeight(compact: compact);
    final radius = borderRadius ?? saleFieldBorderRadius(compact: compact);
    final resolvedBorderColor =
        borderColor ??
        saleFieldBorderSideColor(
          hasError: hasError,
          compact: compact,
        );

    // No [alignment] — Align would loosen height and top-bias TextField text.
    // Child receives a tight height so inputs/selects can center content.
    final box = Container(
      width: double.infinity,
      height: height,
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: compact || filled
            ? (filled && !compact ? const Color(0xFFF9F9F9) : Colors.white)
            : Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: resolvedBorderColor),
      ),
      child: child,
    );

    if (onTap == null) return box;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: box,
    );
  }
}

/// Single-line text field that matches [SaleFieldTrigger] height exactly.
class SaleTextField extends StatefulWidget {
  const SaleTextField({
    required this.controller,
    this.hint,
    this.hasError = false,
    this.compact = false,
    this.filled = false,
    this.readOnly = false,
    this.enabled = true,
    this.autofocus = false,
    this.focusNode,
    this.keyboardType,
    this.inputFormatters,
    this.maxLength,
    this.prefix,
    this.suffixIcon,
    this.onChanged,
    this.onTap,
    this.onSubmitted,
    this.textAlign = TextAlign.start,
    this.textAlignVertical,
    this.textCapitalization = TextCapitalization.none,
    this.style,
    this.borderless = false,
    this.controlHeight,
    this.restoreSelectionOnFocusGain = true,
    super.key,
  });

  final TextEditingController controller;
  final String? hint;
  final bool hasError;
  final bool compact;
  final bool filled;
  final bool readOnly;
  final bool enabled;
  final bool autofocus;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final Widget? prefix;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final ValueChanged<String>? onSubmitted;
  final TextAlign textAlign;
  final TextAlignVertical? textAlignVertical;
  final TextCapitalization textCapitalization;
  final TextStyle? style;
  final bool borderless;
  final double? controlHeight;
  final bool restoreSelectionOnFocusGain;

  @override
  State<SaleTextField> createState() => _SaleTextFieldState();
}

class _SaleTextFieldState extends State<SaleTextField> {
  FocusNode? _ownedFocusNode;
  DesktopTextSelectionGuard? _selectionGuard;

  FocusNode get _effectiveFocusNode => widget.focusNode ?? _ownedFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) {
      _ownedFocusNode = FocusNode();
    }
    _selectionGuard = DesktopTextSelectionGuard(
      controller: widget.controller,
      focusNode: _effectiveFocusNode,
      restoreOnFocusGain: widget.restoreSelectionOnFocusGain,
    )..attach();
  }

  @override
  void dispose() {
    _selectionGuard?.dispose();
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fieldHeight =
        widget.controlHeight ?? saleFieldControlHeight(compact: widget.compact);
    final fontSize = widget.style?.fontSize ?? (widget.compact ? 12.0 : 14.0);
    final fieldTextStyle = (widget.style ?? saleFieldTextStyle).copyWith(
      fontSize: fontSize,
      height: 1,
    );
    final hintStyle = TextStyle(
      color: Colors.grey.shade400,
      fontSize: fontSize,
      height: 1,
    );
    final cursorHeight = fontSize;
    const textHeightBehavior = TextHeightBehavior(
      applyHeightToFirstAscent: false,
      applyHeightToLastDescent: false,
    );
    final contentPadding = saleSingleLineFieldPadding(
      fieldHeight: fieldHeight,
      fontSize: fontSize,
    );

    final inputTheme = Theme.of(context).inputDecorationTheme.copyWith(
      filled: false,
      fillColor: Colors.transparent,
      contentPadding: EdgeInsets.zero,
      isDense: true,
    );

    final textField = Theme(
      data: Theme.of(context).copyWith(
        inputDecorationTheme: inputTheme,
        visualDensity: VisualDensity.compact,
      ),
      child: DefaultTextHeightBehavior(
        textHeightBehavior: textHeightBehavior,
        child: TextField(
          controller: widget.controller,
          focusNode: _effectiveFocusNode,
          autofocus: widget.autofocus,
          readOnly: widget.readOnly,
          enabled: widget.enabled,
          maxLines: 1,
          textAlign: widget.textAlign,
          textAlignVertical: TextAlignVertical.center,
          textCapitalization: widget.textCapitalization,
          style: fieldTextStyle,
          keyboardType: widget.keyboardType,
          inputFormatters: widget.inputFormatters,
          maxLength: widget.maxLength,
          buildCounter: widget.maxLength == null
              ? null
              : (
                  context, {
                  required currentLength,
                  required isFocused,
                  maxLength,
                }) => null,
          cursorHeight: cursorHeight,
          scrollPadding: EdgeInsets.zero,
          decoration: InputDecoration(
            filled: false,
            fillColor: Colors.transparent,
            isDense: true,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            contentPadding: contentPadding,
            hintText: widget.hint,
            hintStyle: hintStyle,
          ),
          onChanged: widget.onChanged,
          onTap: widget.onTap,
          onSubmitted: widget.onSubmitted,
        ),
      ),
    );

    final content = SizedBox(
      height: fieldHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.prefix != null) ...[
            SizedBox(
              height: fieldHeight,
              child: Center(child: widget.prefix!),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(child: textField),
          if (widget.suffixIcon != null)
            SizedBox(
              height: fieldHeight,
              child: Center(child: widget.suffixIcon!),
            ),
        ],
      ),
    );

    if (widget.borderless) {
      return SizedBox(
        height: fieldHeight,
        width: double.infinity,
        child: content,
      );
    }

    return SaleFieldChrome(
      hasError: widget.hasError,
      compact: widget.compact,
      filled: widget.filled,
      height: widget.controlHeight,
      child: content,
    );
  }
}

double _verticalPaddingForHeight(
  double fieldHeight, {
  required double fontSize,
}) {
  return saleSingleLineFieldPadding(
    fieldHeight: fieldHeight,
    fontSize: fontSize,
  ).top;
}

/// Vyapar-style field decoration shared across sale/purchase/party forms.
///
/// Prefer [SaleTextField] for single-line inputs so height matches selects.
/// Set [fixedHeight] to false for multiline fields (e.g. billing address).
InputDecoration buildSaleFieldDecoration({
  String? hint,
  String? labelText,
  Widget? suffixIcon,
  Widget? suffix,
  BoxConstraints? suffixIconConstraints,
  bool hasError = false,
  bool filled = false,
  bool compact = false,
  bool borderless = false,
  bool fixedHeight = true,
  EdgeInsetsGeometry? contentPadding,
}) {
  final fieldHeight = saleFieldControlHeight(compact: compact);
  final fontSize = compact ? 12.0 : 14.0;
  final verticalPadding = !fixedHeight
      ? (compact ? 8.0 : 10.0)
      : compact
      ? (saleCompactFieldHeight - 12 - 2) / 2
      : _verticalPaddingForHeight(fieldHeight, fontSize: fontSize);

  final singleLinePadding = fixedHeight && labelText == null
      ? saleSingleLineFieldPadding(fieldHeight: fieldHeight, fontSize: fontSize)
      : null;

  final resolvedSuffixIconConstraints =
      suffixIconConstraints ??
      BoxConstraints(
        minWidth: fieldHeight - 8,
        minHeight: fieldHeight - 2,
        maxHeight: fieldHeight - 2,
      );

  if (borderless) {
    return InputDecoration(
      filled: false,
      fillColor: Colors.transparent,
      hintText: hint,
      hintStyle: TextStyle(
        color: Colors.grey.shade400,
        fontSize: fontSize,
        height: 1,
      ),
      contentPadding: singleLinePadding != null
          ? EdgeInsets.fromLTRB(
              compact ? 4 : 12,
              singleLinePadding.top,
              compact ? 4 : 12,
              singleLinePadding.bottom,
            )
          : EdgeInsets.symmetric(
              horizontal: compact ? 4 : 12,
              vertical: compact ? 8 : verticalPadding,
            ),
      isDense: true,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      suffixIcon: suffixIcon,
      suffix: suffix,
      suffixIconConstraints: resolvedSuffixIconConstraints,
    );
  }

  final borderColor = saleFieldBorderSideColor(
    hasError: hasError,
    compact: compact,
  );
  final focusedBorderColor = hasError
      ? saleFieldErrorColor
      : saleFieldFocusColor;
  final borderRadius = saleFieldBorderRadius(compact: compact);

  final useFloatingLabel = labelText != null && labelText.isNotEmpty;

  return InputDecoration(
    labelText: useFloatingLabel ? labelText : null,
    floatingLabelBehavior: FloatingLabelBehavior.auto,
    alignLabelWithHint: true,
    labelStyle: TextStyle(
      color: Colors.grey.shade500,
      fontSize: fontSize,
      height: 1,
    ),
    // Keep fontSize equal to [labelStyle] — Material already scales the
    // floated label to 0.75. A smaller fontSize here double-shrinks it.
    floatingLabelStyle: TextStyle(
      color: hasError ? saleFieldErrorColor : Colors.grey.shade600,
      fontSize: fontSize,
      height: 1,
      fontWeight: FontWeight.w500,
    ),
    hintText: useFloatingLabel ? null : hint,
    hintStyle: TextStyle(
      color: Colors.grey.shade400,
      fontSize: fontSize,
      height: 1,
    ),
    contentPadding:
        contentPadding ??
        (singleLinePadding != null && !useFloatingLabel
            ? EdgeInsets.fromLTRB(
                compact ? 6 : 12,
                singleLinePadding.top,
                compact ? 6 : 12,
                singleLinePadding.bottom,
              )
            : EdgeInsets.symmetric(
                horizontal: compact ? 6 : 12,
                vertical: useFloatingLabel
                    ? (compact ? 10 : 12)
                    : verticalPadding,
              )),
    isDense: !useFloatingLabel,
    // Tight height + outlined floating label squeezes the label into the
    // border. Let the decorator size itself when a floating label is used.
    constraints: fixedHeight && !useFloatingLabel
        ? BoxConstraints.tightFor(height: fieldHeight)
        : null,
    suffixIconConstraints: resolvedSuffixIconConstraints,
    filled: true,
    fillColor: compact
        ? Colors.white
        : (filled ? const Color(0xFFF9F9F9) : AppColors.surface),
    suffixIcon: suffixIcon,
    suffix: suffix,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: BorderSide(color: borderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: BorderSide(color: borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: BorderSide(color: focusedBorderColor, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: const BorderSide(color: saleFieldErrorColor),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: const BorderSide(color: saleFieldErrorColor, width: 1.5),
    ),
  );
}

/// Fixed-height shell so compact text fields, dropdowns, and date triggers align.
class SaleCompactFieldBox extends StatelessWidget {
  const SaleCompactFieldBox({
    required this.child,
    this.width,
    this.height,
    this.bordered = false,
    super.key,
  });

  final Widget child;
  final double? width;
  final double? height;

  /// When true, paints the white bordered shell used in line-item grids.
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final boxHeight = height ?? saleCompactFieldHeight;
    final Widget field;
    if (bordered) {
      field = SaleFieldChrome(
        compact: true,
        height: boxHeight,
        child: child,
      );
    } else {
      field = SizedBox(
        height: boxHeight,
        child: child,
      );
    }

    if (width != null) {
      return SizedBox(width: width, child: field);
    }
    return field;
  }
}

/// Fixed-height shell for standard (non-compact) text fields.
class SaleFieldBox extends StatelessWidget {
  const SaleFieldBox({
    required this.child,
    this.width,
    this.compact = false,
    super.key,
  });

  final Widget child;
  final double? width;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final field = SizedBox(
      height: saleFieldControlHeight(compact: compact),
      width: double.infinity,
      child: child,
    );

    if (width != null) {
      return SizedBox(width: width, child: field);
    }
    return field;
  }
}

/// Trigger shell for picker/dropdown fields that mirrors [SaleTextField].
class SaleFieldTrigger extends StatelessWidget {
  const SaleFieldTrigger({
    required this.child,
    required this.onTap,
    this.hasError = false,
    this.compact = false,
    this.borderless = false,
    this.height,
    this.borderRadius,
    this.borderColor,
    this.contentAlignment = Alignment.centerLeft,
    super.key,
  });

  final Widget child;
  final VoidCallback onTap;
  final bool hasError;
  final bool compact;
  final bool borderless;
  final double? height;
  final double? borderRadius;
  final Color? borderColor;
  final Alignment contentAlignment;

  @override
  Widget build(BuildContext context) {
    final fieldHeight = height ?? saleFieldControlHeight(compact: compact);

    if (borderless) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: SizedBox(
            width: double.infinity,
            height: fieldHeight,
            child: Align(
              alignment: contentAlignment,
              child: saleFieldNudgeCentered(child: child),
            ),
          ),
        ),
      );
    }

    return SaleFieldChrome(
      onTap: onTap,
      hasError: hasError,
      compact: compact,
      height: height,
      borderRadius: borderRadius,
      borderColor: borderColor,
      child: Align(
        alignment: contentAlignment,
        widthFactor: 1,
        heightFactor: 1,
        child: saleFieldNudgeCentered(child: child),
      ),
    );
  }
}
