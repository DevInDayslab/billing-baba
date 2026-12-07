import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Search keywords managed through a dropdown.
///
/// [controller] always holds the full comma-joined value (committed keywords
/// plus any text still being typed), so callers can keep reading it on save.
///
/// The field itself is a single-line input: typing a space or comma (or
/// pasting several words) adds each word as a keyword. A count badge and
/// chevron open a dropdown listing every keyword with a search box; from there
/// a keyword can be searched, edited (tap the row) or removed. A keyword that
/// already exists is not added twice: its row is highlighted instead.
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

  /// Maximum number of keywords.
  static const maxChips = 15;

  @override
  State<KeywordChipsField> createState() => _KeywordChipsFieldState();
}

class _KeywordChipsFieldState extends State<KeywordChipsField> {
  static final _separator = RegExp(r'[,\s]+');

  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _overlay = OverlayPortalController();
  final _groupId = Object();
  List<String> _chips = [];
  int? _flash;
  Timer? _flashTimer;
  String _lastComposed = '';

  bool get _open => _overlay.isShowing;

  @override
  void initState() {
    super.initState();
    _inputFocus.addListener(() => setState(() {}));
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
    _inputFocus.dispose();
    _search.dispose();
    _searchFocus.dispose();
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
    _input.clear();
    _search.clear();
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
    _search.clear();
    if (!_open) _overlay.show();
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  void _onInputChanged(String text) {
    if (_separator.hasMatch(text)) {
      final parts = text.split(_separator);
      final rest = parts.removeLast();
      setState(() {
        parts.forEach(_addChip);
        _input.value = TextEditingValue(
          text: rest,
          selection: TextSelection.collapsed(offset: rest.length),
        );
      });
    } else {
      setState(() {});
    }
    _publish();
  }

  void _submitPending() {
    if (_input.text.trim().isEmpty) return;
    setState(() {
      _addChip(_input.text);
      _input.clear();
    });
    _publish();
    _inputFocus.requestFocus();
  }

  void _editChip(int index) {
    setState(() {
      final pending = _input.text;
      final value = _chips.removeAt(index);
      _addChip(pending);
      _input.value = TextEditingValue(
        text: value,
        selection: TextSelection(baseOffset: 0, extentOffset: value.length),
      );
    });
    _publish();
    _closePanel();
    _inputFocus.requestFocus();
  }

  void _removeChip(int index) {
    setState(() => _chips.removeAt(index));
    _publish();
  }

  void _clearAll() {
    setState(() {
      _chips.clear();
      _search.clear();
    });
    _publish();
  }

  void _togglePanel() {
    if (_open) {
      _closePanel();
      _inputFocus.requestFocus();
    } else {
      setState(() {
        _search.clear();
        _overlay.show();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _open) _searchFocus.requestFocus();
      });
    }
  }

  void _closePanel() {
    if (!_open) return;
    setState(_overlay.hide);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace &&
        _input.text.isEmpty &&
        _chips.isNotEmpty) {
      _editChip(_chips.length - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown && !_open) {
      _togglePanel();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _open) {
      _closePanel();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _badge() {
    return InkWell(
      onTap: _togglePanel,
      borderRadius: BorderRadius.circular(11),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_chips.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  '${_chips.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            Icon(
              _open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _panel(BuildContext overlayContext, OverlayChildLayoutInfo info) {
    final width = info.childSize.width;
    // Anchor to the field's bottom-left corner in the overlay's coordinates.
    // A CompositedTransformFollower is deliberately not used here: it makes
    // Flutter assert as soon as a Tooltip (the row's Remove button) opens
    // inside the panel.
    final anchor = MatrixUtils.transformPoint(
      info.childPaintTransform,
      Offset(0, info.childSize.height + 4),
    );
    final query = _search.text.trim().toLowerCase();
    final visible = <int>[
      for (var i = 0; i < _chips.length; i++)
        if (query.isEmpty || _chips[i].toLowerCase().contains(query)) i,
    ];

    return Positioned(
      left: anchor.dx,
      top: anchor.dy,
      width: width,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: TapRegion(
            groupId: _groupId,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(8),
              color: Theme.of(overlayContext).colorScheme.surface,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                    child: TextField(
                      controller: _search,
                      focusNode: _searchFocus,
                      style: saleFieldTextStyle,
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'Search keywords',
                        prefixIcon: Icon(Icons.search, size: 18),
                        prefixIconConstraints: BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _inputFocus.requestFocus(),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: visible.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              _chips.isEmpty
                                  ? 'No keywords yet. Type one in the field '
                                        'and press Space.'
                                  : 'No keyword matches "${_search.text}".',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            children: [for (final i in visible) _row(i)],
                          ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${_chips.length} of ${KeywordChipsField.maxChips}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: _chips.isEmpty ? null : _clearAll,
                          child: const Text('Clear all'),
                        ),
                      ],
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

  Widget _row(int index) {
    final isDup = _flash == index;
    return Container(
      color: isDup ? AppColors.error.withValues(alpha: 0.12) : null,
      child: InkWell(
        onTap: () => _editChip(index),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
          child: SizedBox(
            height: 34,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _chips[index],
                    overflow: TextOverflow.ellipsis,
                    style: saleFieldTextStyle.copyWith(
                      color: isDup ? AppColors.error : null,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _removeChip(index),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Shown while the input is idle: the last keyword plus how many more.
  String? _summary() {
    if (_chips.isEmpty || _inputFocus.hasFocus || _open) return null;
    final more = _chips.length - 1;
    return more > 0 ? '${_chips.last}  +$more more' : _chips.last;
  }

  @override
  Widget build(BuildContext context) {
    final typingDup = _indexOf(_input.text) >= 0;
    final full = _chips.length >= KeywordChipsField.maxChips;
    return TapRegion(
      groupId: _groupId,
      onTapOutside: (_) => _closePanel(),
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _overlay,
        overlayChildBuilder: _panel,
        child: InputDecorator(
          isFocused: _inputFocus.hasFocus || _open,
          isEmpty: _chips.isEmpty && _input.text.isEmpty,
          // The shared decoration aligns the label with the child baseline;
          // keep the label centered like the other fields.
          decoration: buildFormControlDecoration(
            labelText: widget.labelText,
          ).copyWith(alignLabelWithHint: false),
          child: SizedBox(
            height: saleFloatingLabelInputLineHeight,
            child: Row(
              children: [
                Expanded(
                  child: Focus(
                    onKeyEvent: _onKey,
                    child: TextField(
                      controller: _input,
                      focusNode: _inputFocus,
                      readOnly: full && _input.text.isEmpty,
                      style: saleFieldTextStyle.copyWith(
                        color: typingDup ? AppColors.error : null,
                      ),
                      decoration: InputDecoration(
                        hintText: _summary(),
                        hintStyle: saleFieldTextStyle.copyWith(
                          color: AppColors.textSecondary,
                        ),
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
                _badge(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
