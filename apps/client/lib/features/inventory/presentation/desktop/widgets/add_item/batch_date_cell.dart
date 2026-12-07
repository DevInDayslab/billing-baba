import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/inventory/presentation/shared/expiry_date_input.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';

/// A batch date you can type or pick from the calendar icon. Typing is
/// masked: digits only, `/` inserted after the day, then the month, with a
/// four-digit year (dd/mm/yyyy). A month/year entry is the last day of the month for an
/// expiry and the first day for a manufacture date.
class BatchDateCell extends StatefulWidget {
  const BatchDateCell({
    required this.value,
    required this.formatId,
    required this.isExpiry,
    required this.onChanged,
    required this.onPickTap,
    this.onValidityChanged,
    super.key,
  });

  final DateTime? value;
  final String? formatId;
  final bool isExpiry;
  final ValueChanged<DateTime?> onChanged;
  final VoidCallback onPickTap;

  /// Called with `true` while the typed text is not an acceptable date.
  final ValueChanged<bool>? onValidityChanged;

  @override
  State<BatchDateCell> createState() => _BatchDateCellState();
}

class _BatchDateCellState extends State<BatchDateCell> {
  late final TextEditingController _controller = TextEditingController(
    text: _display(widget.value),
  );
  late final FocusNode _focus = FocusNode()..addListener(_onFocusChange);
  String? _error;

  bool get _invalid => _error != null;

  void _setError(String? message) {
    if (_error == message) return;
    final wasInvalid = _invalid;
    setState(() => _error = message);
    if (wasInvalid != _invalid) widget.onValidityChanged?.call(_invalid);
  }

  String _display(DateTime? date) => displayExpiry(date, widget.formatId);

  void _onFocusChange() {
    if (_focus.hasFocus) return;
    // Leaving the field: show the canonical text. A bad entry stays on
    // screen with its message so it is never silently discarded.
    if (_invalid) return;
    _controller.text = _display(widget.value);
  }

  @override
  void didUpdateWidget(BatchDateCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && !_focus.hasFocus) {
      _controller.text = _display(widget.value);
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
      _setError(null);
      widget.onChanged(null);
      return;
    }
    // Still typing: nothing to report and nothing to flag yet.
    if (text.length < expiryFullLength(widget.formatId)) {
      _setError(null);
      return;
    }
    final parsed = parseTypedExpiry(text, isExpiry: widget.isExpiry);
    if (parsed == null) {
      _setError('Invalid date');
      return;
    }
    if (widget.isExpiry && isPastExpiry(parsed)) {
      _setError('Already expired');
      return;
    }
    _setError(null);
    widget.onChanged(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: _controller,
      focusNode: _focus,
      style: saleFieldTextStyle,
      keyboardType: TextInputType.number,
      inputFormatters: [ExpiryDateMaskFormatter(widget.formatId)],
      decoration: buildFormControlDecoration(
        hint: expiryHint(widget.formatId),
        hasError: _invalid,
        suffixIconConstraints: const BoxConstraints.tightFor(
          width: 36,
          height: 32,
        ),
        suffixIcon: IconButton(
          onPressed: widget.onPickTap,
          icon: const Icon(Icons.calendar_today, size: 16),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          tooltip: 'Pick a date',
        ),
      ),
      onChanged: _handleChanged,
    );
    final error = _error;
    if (error == null) return field;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        field,
        Padding(
          padding: const EdgeInsets.only(top: 4, left: 2),
          child: Text(
            error,
            style: const TextStyle(
              color: Color(0xFFD32F2F),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
