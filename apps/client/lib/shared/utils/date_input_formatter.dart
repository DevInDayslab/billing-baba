import 'package:flutter/services.dart';

/// Auto-inserts separators while a date is typed, e.g. `12` → `12/`,
/// `12122026` → `12/12/2026`.
///
/// Only digits are accepted; separators are generated, never typed. Input is
/// capped at the pattern's digit count, so a field can never hold more than a
/// full date. Backspacing over a separator removes the digit before it.
final class DateInputMaskFormatter extends TextInputFormatter {
  const DateInputMaskFormatter({
    this.groups = const [2, 2, 4],
    this.separator = '/',
  });

  /// `dd/MM/yyyy`.
  static const ddMMyyyy = DateInputMaskFormatter();

  /// `yyyy-MM-dd`.
  static const yyyyMMdd = DateInputMaskFormatter(
    groups: [4, 2, 2],
    separator: '-',
  );

  /// Digit count of each date part, in display order.
  final List<int> groups;
  final String separator;

  int get _maxDigits => groups.fold(0, (sum, g) => sum + g);

  static final _nonDigit = RegExp(r'\D');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var newText = newValue.text;
    var cursor = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, newText.length)
        : newText.length;

    // Backspace that only deleted a separator: delete the digit before it.
    final deletedOneChar =
        oldValue.text.length - newText.length == 1 &&
        newValue.selection.isCollapsed &&
        cursor < oldValue.text.length &&
        oldValue.text[cursor] == separator &&
        oldValue.text.replaceAll(_nonDigit, '') ==
            newText.replaceAll(_nonDigit, '');
    if (deletedOneChar && cursor > 0) {
      newText = newText.substring(0, cursor - 1) + newText.substring(cursor);
      cursor -= 1;
    }

    final digits = newText.replaceAll(_nonDigit, '');
    if (digits.length > _maxDigits) return oldValue;

    // Typed a non-digit (e.g. a manual "/"): separators are automatic.
    final oldDigits = oldValue.text.replaceAll(_nonDigit, '');
    if (newText.length > oldValue.text.length && digits == oldDigits) {
      return oldValue;
    }

    final digitsBeforeCursor = newText
        .substring(0, cursor)
        .replaceAll(_nonDigit, '')
        .length;

    final buffer = StringBuffer();
    var offset = 0;
    var groupIndex = 0;
    var groupEnd = groups.first;
    for (var i = 0; i < digits.length; i++) {
      if (i == groupEnd) {
        buffer.write(separator);
        groupIndex++;
        groupEnd += groups[groupIndex];
      }
      buffer.write(digits[i]);
      if (i + 1 == digitsBeforeCursor) offset = buffer.length;
    }

    final insertedAtEnd =
        digits.length > oldDigits.length && digitsBeforeCursor == digits.length;
    // Typing the last digit of a part adds the separator that follows it.
    if (insertedAtEnd &&
        digits.length == groupEnd &&
        digits.length < _maxDigits) {
      buffer.write(separator);
    }
    final text = buffer.toString();
    if (insertedAtEnd) offset = text.length;

    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset.clamp(0, text.length)),
    );
  }
}
