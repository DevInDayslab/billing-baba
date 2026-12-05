import 'dart:math' as math;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/utils/desktop_text_selection_guard.dart';
import 'package:flutter/material.dart';

/// Formats [time] as `h:MM AM/PM` (Vyapar-style, no leading zero on hour).
String formatSaleTime(TimeOfDay? time, {String placeholder = 'Select time'}) {
  if (time == null) return placeholder;

  final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
  final minute = time.minute.toString().padLeft(2, '0');
  final period = time.period == DayPeriod.am ? 'AM' : 'PM';
  return '$hour:$minute $period';
}

/// Parses typed times such as `7:30 PM`, `7pm`, `19:30`, and `7.30 pm`.
TimeOfDay? parseSaleTime(String input) {
  var s = input.trim().toUpperCase();
  if (s.isEmpty) return null;

  s = s.replaceAll('.', ':').replaceAll(RegExp(r'\s+'), '');

  final period = _saleTimePeriodSuffix(s);
  if (period != null) {
    s = s.replaceFirst(RegExp(r'[AP]M?$'), '');
  }

  final match = RegExp(r'^(\d{1,2})(?::(\d{2}))?$').firstMatch(s);
  if (match == null) return null;

  var hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2) ?? '0');
  if (minute > 59) return null;

  if (period != null) {
    if (hour < 1 || hour > 12) return null;
    if (period == DayPeriod.am) {
      if (hour == 12) hour = 0;
    } else if (hour != 12) {
      hour += 12;
    }
  } else if (hour > 23) {
    return null;
  }

  return TimeOfDay(hour: hour, minute: minute);
}

DayPeriod? _saleTimePeriodSuffix(String compactUpper) {
  if (compactUpper.endsWith('AM') || compactUpper.endsWith('A')) {
    return DayPeriod.am;
  }
  if (compactUpper.endsWith('PM') || compactUpper.endsWith('P')) {
    return DayPeriod.pm;
  }
  return null;
}

/// Opens the Material time picker in digital (input) mode for hour/minute entry.
Future<TimeOfDay?> showSaleDigitalTimePicker(
  BuildContext context, {
  required TimeOfDay initialTime,
}) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    initialEntryMode: TimePickerEntryMode.input,
    builder: (context, child) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
        child: child ?? const SizedBox.shrink(),
      );
    },
  );
}

List<TimeOfDay> buildSaleTimeOptions({int intervalMinutes = 1}) {
  assert(intervalMinutes > 0 && 60 % intervalMinutes == 0);

  final options = <TimeOfDay>[];
  for (var hour = 0; hour < 24; hour++) {
    for (var minute = 0; minute < 60; minute += intervalMinutes) {
      options.add(TimeOfDay(hour: hour, minute: minute));
    }
  }
  return options;
}

int saleTimeOptionIndex(TimeOfDay time, {int intervalMinutes = 1}) {
  final snappedMinute = (time.minute ~/ intervalMinutes) * intervalMinutes;
  return time.hour * (60 ~/ intervalMinutes) + snappedMinute ~/ intervalMinutes;
}

TextSelection saleTimeHourSelection(String formatted) {
  final colon = formatted.indexOf(':');
  if (colon <= 0) {
    return TextSelection(baseOffset: 0, extentOffset: formatted.length);
  }
  return TextSelection(baseOffset: 0, extentOffset: colon);
}

TextSelection saleTimeMinuteSelection(String formatted) {
  final colon = formatted.indexOf(':');
  if (colon < 0) {
    return TextSelection(baseOffset: 0, extentOffset: formatted.length);
  }
  final space = formatted.indexOf(' ', colon);
  final end = space < 0 ? formatted.length : space;
  return TextSelection(baseOffset: colon + 1, extentOffset: end);
}

/// Scrollable time dropdown with a clock icon, matching Vyapar-style invoice forms.
class SaleTimeDropdown extends StatefulWidget {
  const SaleTimeDropdown({
    required this.value,
    required this.onSelected,
    this.intervalMinutes = 60,
    this.placeholder = 'Select time',
    this.maxMenuHeight = 250,
    this.hasError = false,
    this.compact = false,
    this.allowTyping = false,
    this.showTrailingClockIcon = true,
    this.useDigitalTimePicker = false,
    this.valueTextStyle,
    super.key,
  });

  final TimeOfDay? value;
  final ValueChanged<TimeOfDay> onSelected;
  final int intervalMinutes;
  final String placeholder;
  final double maxMenuHeight;
  final bool hasError;
  final bool compact;
  final bool allowTyping;

  /// When false, only the surrounding row icon should indicate time (e.g. POS header).
  final bool showTrailingClockIcon;

  /// Opens [showSaleDigitalTimePicker] instead of the scrollable hour list.
  final bool useDigitalTimePicker;

  /// When set (e.g. POS header), paints the value like the adjacent date label.
  final TextStyle? valueTextStyle;

  @override
  State<SaleTimeDropdown> createState() => SaleTimeDropdownState();
}

class SaleTimeDropdownState extends State<SaleTimeDropdown> {
  final MenuController _menuController = MenuController();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late final List<TimeOfDay> _options = buildSaleTimeOptions(
    intervalMinutes: widget.intervalMinutes,
  );

  static const _itemHeight = 40.0;
  static const _defaultMinMenuWidth = 120.0;

  /// While true, selection is kept on the hour segment (beats desktop tap-to-caret).
  bool _enforceHourSegment = false;

  /// First tap after focus edits hours; later taps edit minutes.
  int _tapCountWhileFocused = 0;

  String _textBeforeHourEdit = '';

  @override
  void initState() {
    super.initState();
    _syncTextFromValue();
    _focusNode.addListener(_onFocusChange);
    if (widget.allowTyping) {
      _textController.addListener(_onTextControllerChanged);
    }
  }

  @override
  void didUpdateWidget(covariant SaleTimeDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && !_focusNode.hasFocus) {
      _syncTextFromValue();
    }
  }

  void _syncTextFromValue() {
    _textController.text = widget.value == null
        ? ''
        : formatSaleTime(widget.value);
  }

  void closeMenu() => _closeMenu();

  void _closeMenu() {
    if (_menuController.isOpen) {
      _menuController.close();
    }
  }

  TimeOfDay get _referenceTime {
    final typed = widget.allowTyping
        ? parseSaleTime(_textController.text)
        : null;
    return typed ?? widget.value ?? TimeOfDay.now();
  }

  void _scrollToSelected() {
    if (!_scrollController.hasClients) return;

    final index = saleTimeOptionIndex(
      _referenceTime,
      intervalMinutes: widget.intervalMinutes,
    ).clamp(0, _options.length - 1);

    final maxScroll = _scrollController.position.maxScrollExtent;
    final targetOffset =
        (index * _itemHeight) - (widget.maxMenuHeight / 2) + (_itemHeight / 2);
    _scrollController.jumpTo(targetOffset.clamp(0.0, maxScroll));
  }

  void _openMenu() {
    if (_menuController.isOpen) return;
    _menuController.open();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToSelected();
    });
  }

  void _toggleMenu() {
    if (_menuController.isOpen) {
      _menuController.close();
      return;
    }
    _openMenu();
  }

  void _ensureTimeText() {
    if (!widget.allowTyping || _textController.text.trim().isNotEmpty) {
      return;
    }
    final time = widget.value ?? TimeOfDay.now();
    _textController.text = formatSaleTime(time);
  }

  void _applyTimeSelection(TextSelection selection) {
    final text = _textController.text;
    if (text.isEmpty || !selection.isValid) return;
    _textController.value = TextEditingValue(text: text, selection: selection);
    DesktopTextSelectionGuard.persistSelectionFor(_textController, selection);
  }

  void _selectTimeSegment({required bool hour}) {
    final text = _textController.text;
    _applyTimeSelection(
      hour ? saleTimeHourSelection(text) : saleTimeMinuteSelection(text),
    );
  }

  void _scheduleHourSelection() {
    _enforceHourSegment = true;
    _selectTimeSegment(hour: true);
    DesktopTextSelectionGuard.scheduleReconcileBurst(_textController, frames: 4);
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _enforceHourSegment = false;
    });
  }

  void _onTextControllerChanged() {
    if (!_enforceHourSegment || !_focusNode.hasFocus) return;

    final text = _textController.text;
    final colon = text.indexOf(':');
    if (colon < 0) return;

    final sel = _textController.selection;
    if (sel.baseOffset > colon || sel.extentOffset > colon) {
      _selectTimeSegment(hour: true);
    }
  }

  void _scheduleBlurCommit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focusNode.hasFocus) return;
      if (_menuController.isOpen) {
        _scheduleBlurCommit();
        return;
      }
      _commitTypedTime();
    });
  }

  void _onTimeTextChanged(String value) {
    setState(() {});
    if (!_focusNode.hasFocus) return;
    if (value == _textBeforeHourEdit) return;

    final colon = value.indexOf(':');
    if (colon <= 0) return;

    final selection = _textController.selection;
    if (selection.baseOffset > colon || selection.extentOffset > colon) {
      _textBeforeHourEdit = value;
      return;
    }

    final prev = _textBeforeHourEdit;
    _textBeforeHourEdit = value;
    final prevColon = prev.indexOf(':');
    final prevHourLen = prevColon > 0 ? prevColon : 0;

    final hourText = value.substring(0, colon);
    if (hourText.length == 2 &&
        int.tryParse(hourText) != null &&
        prevHourLen < 2) {
      _enforceHourSegment = false;
      _selectTimeSegment(hour: false);
    }
  }

  void _onTextFieldTap() {
    if (!_focusNode.hasFocus) return;

    _tapCountWhileFocused++;
    if (_tapCountWhileFocused == 1) {
      _scheduleHourSelection();
      return;
    }

    _enforceHourSegment = false;
    _selectTimeSegment(hour: false);
  }

  void _onFocusChange() {
    if (!mounted || !widget.allowTyping) return;

    if (_focusNode.hasFocus) {
      _tapCountWhileFocused = 0;
      _ensureTimeText();
      _textBeforeHourEdit = _textController.text;
      _scheduleHourSelection();
      _openMenu();
      setState(() {});
      return;
    }

    _enforceHourSegment = false;

    // Pointer-down on a menu item unfocuses the field. Wait until the menu
    // closes before committing so the selected option still receives the tap.
    if (_menuController.isOpen) {
      _scheduleBlurCommit();
      return;
    }

    _commitTypedTime();
  }

  void _commitTypedTime({bool closeMenu = true}) {
    final parsed = parseSaleTime(_textController.text);
    if (parsed != null) {
      widget.onSelected(parsed);
      _textController.text = formatSaleTime(parsed);
    } else {
      _syncTextFromValue();
    }
    if (closeMenu) _closeMenu();
  }

  void _onOptionSelected(TimeOfDay option) {
    _textController.text = formatSaleTime(option);
    widget.onSelected(option);
    _closeMenu();
    _focusNode.unfocus();
  }

  @override
  void dispose() {
    if (widget.allowTyping) {
      _textController.removeListener(_onTextControllerChanged);
    }
    _focusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Widget _buildTriggerRow(String displayText, {required bool isPlaceholder}) {
    return Row(
      children: [
        Expanded(
          child: widget.allowTyping
              ? SizedBox(
                  height: (widget.compact ? 13.0 : 14.0) + 4,
                  child: TextField(
                    controller: _textController,
                    focusNode: _focusNode,
                    style: TextStyle(
                      fontSize: widget.compact ? 13 : 14,
                      height: 1,
                      color: AppColors.textPrimary,
                    ),
                    strutStyle: StrutStyle(
                      fontSize: widget.compact ? 13 : 14,
                      height: 1,
                      forceStrutHeight: true,
                      leading: 0,
                    ),
                    cursorHeight: widget.compact ? 13 : 14,
                    cursorColor: AppColors.primary,
                    textInputAction: TextInputAction.done,
                    onTapAlwaysCalled: true,
                    onTap: _onTextFieldTap,
                    onChanged: _onTimeTextChanged,
                    onSubmitted: (_) => _commitTypedTime(),
                    decoration: InputDecoration(
                      isDense: true,
                      isCollapsed: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText: widget.placeholder,
                      hintStyle: TextStyle(
                        fontSize: widget.compact ? 13 : 14,
                        height: 1,
                        color: Colors.grey.shade400,
                      ),
                    ),
                  ),
                )
              : Text(
                  displayText,
                  style: widget.useDigitalTimePicker && widget.compact
                      ? const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          height: 1,
                          color: AppColors.textSecondary,
                        )
                      : TextStyle(
                          fontSize: widget.compact ? 13 : 14,
                          height: 1,
                          color: isPlaceholder
                              ? Colors.grey.shade400
                              : AppColors.textPrimary,
                        ),
                  overflow: TextOverflow.ellipsis,
                ),
        ),
        if (widget.showTrailingClockIcon)
          GestureDetector(
            onTap: _toggleMenu,
            behavior: HitTestBehavior.opaque,
            child: Icon(
              Icons.access_time,
              size: widget.compact ? 15 : 16,
              color: AppColors.textSecondary,
            ),
          ),
      ],
    );
  }

  Future<void> _openDigitalTimePicker() async {
    final picked = await showSaleDigitalTimePicker(
      context,
      initialTime: widget.value ?? TimeOfDay.now(),
    );
    if (picked != null) {
      widget.onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayText = formatSaleTime(
      widget.value,
      placeholder: widget.placeholder,
    );
    final isPlaceholder = widget.value == null;
    final highlightIndex = saleTimeOptionIndex(
      _referenceTime,
      intervalMinutes: widget.intervalMinutes,
    );
    final exactTime =
        (widget.allowTyping ? parseSaleTime(_textController.text) : null) ??
        widget.value;

    if (widget.useDigitalTimePicker && widget.valueTextStyle != null) {
      final style = widget.valueTextStyle!;
      return GestureDetector(
        onTap: _openDigitalTimePicker,
        behavior: HitTestBehavior.opaque,
        child: Text(
          displayText,
          style: isPlaceholder
              ? style.copyWith(color: Colors.grey.shade400)
              : style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    if (widget.useDigitalTimePicker) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SaleFieldTrigger(
            onTap: _openDigitalTimePicker,
            hasError: widget.hasError,
            compact: widget.compact,
            borderless: widget.compact,
            height: widget.compact ? 26 : null,
            child: _buildTriggerRow(
              displayText,
              isPlaceholder: isPlaceholder,
            ),
          );
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final triggerWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : _defaultMinMenuWidth;
        final menuWidth = math.max(triggerWidth, _defaultMinMenuWidth);

        return MenuAnchor(
          controller: _menuController,
          useRootOverlay: true,
          consumeOutsideTap: true,
          alignmentOffset: Offset(0, widget.compact ? 2 : 4),
          style: MenuStyle(
            backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
            elevation: const WidgetStatePropertyAll(4),
            shadowColor: const WidgetStatePropertyAll(Colors.black26),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
            ),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            minimumSize: WidgetStatePropertyAll(Size(menuWidth, 0)),
            maximumSize: WidgetStatePropertyAll(
              Size(menuWidth, widget.maxMenuHeight),
            ),
          ),
          menuChildren: [
            SizedBox(
              width: menuWidth,
              height: widget.maxMenuHeight,
              child: ListView.builder(
                controller: _scrollController,
                padding: EdgeInsets.zero,
                itemExtent: _itemHeight,
                itemCount: _options.length,
                itemBuilder: (context, index) {
                  final option = _options[index];
                  final isSelected = exactTime != null
                      ? exactTime.hour == option.hour &&
                          exactTime.minute == option.minute
                      : index == highlightIndex;

                  return InkWell(
                    onTap: () => _onOptionSelected(option),
                    child: ColoredBox(
                      color: isSelected
                          ? const Color(0xFFF5F5F5)
                          : Colors.transparent,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatSaleTime(option),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          builder: (context, controller, child) {
            if (widget.allowTyping) {
              return SaleFieldChrome(
                hasError: widget.hasError,
                compact: widget.compact,
                child: _buildTriggerRow(
                  displayText,
                  isPlaceholder: isPlaceholder,
                ),
              );
            }

            return SaleFieldTrigger(
              onTap: _toggleMenu,
              hasError: widget.hasError,
              compact: widget.compact,
              child: _buildTriggerRow(
                displayText,
                isPlaceholder: isPlaceholder,
              ),
            );
          },
        );
      },
    );
  }
}
