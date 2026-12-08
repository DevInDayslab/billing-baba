import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/inventory/presentation/shared/expiry_date_input.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Compact expiry input for document lines. Typing is masked as dd/mm/yyyy
/// (or mm/yyyy when [formatId] is the month/year format). Past dates and
/// impossible dates are rejected: nothing is reported, the field is flagged,
/// and it reverts to the last good value when it loses focus.
class ExpiryDateTextField extends StatefulWidget {
  const ExpiryDateTextField({
    required this.value,
    required this.onChanged,
    this.formatId,
    super.key,
  });

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final String? formatId;

  @override
  State<ExpiryDateTextField> createState() => _ExpiryDateTextFieldState();
}

class _ExpiryDateTextFieldState extends State<ExpiryDateTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: displayExpiry(widget.value, widget.formatId),
  );
  late final FocusNode _focus = FocusNode()..addListener(_onFocusChange);
  var _invalid = false;

  void _onFocusChange() {
    if (_focus.hasFocus) return;
    _controller.text = displayExpiry(widget.value, widget.formatId);
    if (_invalid) setState(() => _invalid = false);
  }

  @override
  void didUpdateWidget(ExpiryDateTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // External change (e.g. loaded document) while the user is not typing.
    if (!_focus.hasFocus && widget.value != oldWidget.value) {
      _controller.text = displayExpiry(widget.value, widget.formatId);
    }
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocusChange)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleChanged(String text) {
    if (text.trim().isEmpty) {
      if (_invalid) setState(() => _invalid = false);
      widget.onChanged(null);
      return;
    }
    // Still typing: nothing to report and nothing to flag yet.
    if (text.length < expiryFullLength(widget.formatId)) {
      if (_invalid) setState(() => _invalid = false);
      return;
    }
    final parsed = parseTypedExpiry(text, isExpiry: true);
    if (parsed == null || isPastExpiry(parsed)) {
      if (!_invalid) setState(() => _invalid = true);
      return;
    }
    if (_invalid) setState(() => _invalid = false);
    widget.onChanged(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return SaleTextField(
      controller: _controller,
      focusNode: _focus,
      hint: expiryHint(widget.formatId),
      compact: true,
      hasError: _invalid,
      keyboardType: TextInputType.number,
      inputFormatters: [ExpiryDateMaskFormatter(widget.formatId)],
      onChanged: _handleChanged,
    );
  }
}
