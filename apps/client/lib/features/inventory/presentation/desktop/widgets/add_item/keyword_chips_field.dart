import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Comma-separated keywords edited as chips.
///
/// [controller] always holds the full comma-joined value (committed chips plus
/// any text still being typed), so callers can keep reading it on save.
/// Typing a comma turns the typed text into a chip; tapping a chip moves it
/// back into the input for editing; Backspace on an empty input edits the
/// last chip. Left/Right arrows move between chips (Enter edits, Delete
/// removes). A keyword that already exists is not added twice: the existing
/// chip is highlighted instead, live while typing and flashed on comma.
class KeywordChipsField extends StatefulWidget {
  const KeywordChipsField({
    required this.controller,
    required this.labelText,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final String labelText;
  final ValueChanged<String>? onChanged;

  /// Maximum number of keyword chips.
  static const maxChips = 15;

  @override
  State<KeywordChipsField> createState() => _KeywordChipsFieldState();
}

class _KeywordChipsFieldState extends State<KeywordChipsField> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  List<String> _chips = [];
  final _chipKeys = <GlobalKey>[];
  int? _selected;
  int? _flash;
  Timer? _flashTimer;
  String _lastComposed = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    widget.controller.addListener(_onExternalChange);
    _loadFrom(widget.controller.text);
  }

  @override
  void didUpdateWidget(covariant KeywordChipsField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onExternalChange);
      widget.controller.addListener(_onExternalChange);
      _loadFrom(widget.controller.text);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onExternalChange);
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    _flashTimer?.cancel();
    super.dispose();
  }

  int _indexOf(String v) {
    final k = v.trim().toLowerCase();
    if (k.isEmpty) return -1;
    return _chips.indexWhere((c) => c.toLowerCase() == k);
  }

  List<String> _parse(String raw) {
    final seen = <String>{};
    return raw
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && seen.add(s.toLowerCase()))
        .toList();
  }

  String _compose() => [
    ..._chips,
    if (_input.text.trim().isNotEmpty) _input.text.trim(),
  ].join(',');

  void _loadFrom(String raw) {
    _chips = _parse(raw);
    _selected = null;
    _input.clear();
    _lastComposed = _compose();
  }

  /// Value was set from outside (edit-item load, Save & New reset).
  void _onExternalChange() {
    if (widget.controller.text == _lastComposed) return;
    setState(() => _loadFrom(widget.controller.text));
  }

  void _publish() {
    _lastComposed = _compose();
    if (widget.controller.text != _lastComposed) {
      widget.controller.text = _lastComposed;
    }
    widget.onChanged?.call(_lastComposed);
  }

  void _addChip(String value) {
    final v = value.trim();
    if (v.isEmpty || _chips.length >= KeywordChipsField.maxChips) return;
    final dup = _indexOf(v);
    if (dup >= 0) {
      _flashDuplicate(dup);
      return;
    }
    _chips.add(v);
  }

  void _flashDuplicate(int index) {
    _flash = index;
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _flash = null);
    });
    _scrollTo(index);
  }

  void _scrollTo(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (index < _chipKeys.length) {
        final ctx = _chipKeys[index].currentContext;
        if (ctx != null) {
          unawaited(
            Scrollable.ensureVisible(
              ctx,
              duration: const Duration(milliseconds: 120),
            ),
          );
        }
      }
    });
  }

  void _onInputChanged(String text) {
    if (text.contains(',')) {
      final parts = text.split(',');
      final rest = parts.removeLast();
      setState(() {
        parts.forEach(_addChip);
        _input.value = TextEditingValue(
          text: rest,
          selection: TextSelection.collapsed(offset: rest.length),
        );
      });
      _scrollToEnd();
    } else {
      setState(() => _selected = null);
    }
    _publish();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _submitPending() {
    if (_input.text.trim().isEmpty) return;
    setState(() {
      _addChip(_input.text);
      _input.clear();
    });
    _publish();
    _scrollToEnd();
    _focus.requestFocus();
  }

  void _editChip(int index) {
    setState(() {
      final pending = _input.text;
      final value = _chips.removeAt(index);
      _selected = null;
      _addChip(pending);
      _input.value = TextEditingValue(
        text: value,
        selection: TextSelection(baseOffset: 0, extentOffset: value.length),
      );
    });
    _publish();
    _focus.requestFocus();
  }

  void _removeChip(int index) {
    setState(() {
      _chips.removeAt(index);
      _selected = null;
    });
    _publish();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final sel = _selected;

    if (sel != null) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        _select(sel > 0 ? sel - 1 : 0);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        _select(sel < _chips.length - 1 ? sel + 1 : null);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        _editChip(sel);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.backspace ||
          key == LogicalKeyboardKey.delete) {
        _removeChip(sel);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        _select(null);
        return KeyEventResult.handled;
      }
      // Any other key: back to typing.
      setState(() => _selected = null);
      return KeyEventResult.ignored;
    }

    final sv = _input.selection;
    final atStart = sv.isCollapsed && sv.baseOffset <= 0;
    if (key == LogicalKeyboardKey.arrowLeft && atStart && _chips.isNotEmpty) {
      _select(_chips.length - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace &&
        _input.text.isEmpty &&
        _chips.isNotEmpty) {
      _editChip(_chips.length - 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _select(int? index) {
    setState(() => _selected = index);
    if (index != null) _scrollTo(index);
  }

  Widget _chip(int index, {required bool isDup}) {
    final selected = _selected == index;
    final fg = isDup ? AppColors.error : AppColors.primary;
    return Padding(
      key: _chipKeys[index],
      padding: const EdgeInsets.only(right: 6),
      child: SizedBox(
        height: saleFloatingLabelInputLineHeight,
        child: Material(
          color: fg.withValues(alpha: isDup ? 0.16 : (selected ? 0.28 : 0.10)),
          shape: StadiumBorder(
            side: BorderSide(
              color: isDup || selected ? fg : Colors.transparent,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: () => _editChip(index),
            child: Padding(
              padding: const EdgeInsets.only(left: 8, right: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _chips[index],
                    style: TextStyle(
                      fontSize: 12,
                      height: 1,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                  InkWell(
                    onTap: () => _removeChip(index),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.close,
                        size: 12,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    while (_chipKeys.length < _chips.length) {
      _chipKeys.add(GlobalKey());
    }
    final typingDup = _indexOf(_input.text);
    final full = _chips.length >= KeywordChipsField.maxChips;
    return InputDecorator(
      isFocused: _focus.hasFocus,
      isEmpty: _chips.isEmpty && _input.text.isEmpty,
      // The shared decoration aligns the label with the child baseline; this
      // child has no text baseline, which pushed the label down. Center it.
      decoration: buildFormControlDecoration(
        labelText: widget.labelText,
      ).copyWith(alignLabelWithHint: false),
      child: SizedBox(
        height: saleFloatingLabelInputLineHeight,
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < _chips.length; i++)
                _chip(i, isDup: i == typingDup || i == _flash),
              SizedBox(
                width: full && _input.text.isEmpty ? 2 : 120,
                child: Focus(
                  onKeyEvent: _onKey,
                  child: TextField(
                    controller: _input,
                    focusNode: _focus,
                    readOnly: full && _input.text.isEmpty,
                    style: saleFieldTextStyle,
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      fillColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: _onInputChanged,
                    onSubmitted: (_) => _submitPending(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
