import 'dart:math' as math;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Number of digits in an app lock PIN.
const kAppLockPinLength = 4;

const _boxWidth = 52.0;
const _boxHeight = 60.0;
const _motion = Duration(milliseconds: 180);

/// Four PIN boxes: the active box lifts and blinks a caret, each digit pops in
/// as a dot, and the row shakes whenever [shakeCount] increases.
class AppLockPinBoxes extends StatelessWidget {
  const AppLockPinBoxes({
    required this.length,
    super.key,
    this.active = true,
    this.hasError = false,
    this.shakeCount = 0,
  });

  /// Digits entered so far.
  final int length;

  /// Whether the next box is highlighted as awaiting input.
  final bool active;
  final bool hasError;
  final int shakeCount;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      label: 'Passcode, $length of $kAppLockPinLength digits entered',
      child: TweenAnimationBuilder<double>(
        // A new key restarts the shake for every failed attempt.
        key: ValueKey(shakeCount),
        tween: Tween(begin: shakeCount == 0 ? 1 : 0, end: 1),
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 420),
        builder: (context, t, child) => Transform.translate(
          offset: Offset(math.sin(t * math.pi * 6) * 10 * (1 - t), 0),
          child: child,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < kAppLockPinLength; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.md),
              _PinBox(
                filled: i < length,
                focused: active && i == length,
                hasError: hasError,
                reduceMotion: reduceMotion,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PinBox extends StatelessWidget {
  const _PinBox({
    required this.filled,
    required this.focused,
    required this.hasError,
    required this.reduceMotion,
  });

  final bool filled;
  final bool focused;
  final bool hasError;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final accent = hasError ? AppColors.error : AppColors.primary;
    final highlighted = filled || focused || hasError;
    final duration = reduceMotion ? Duration.zero : _motion;

    return AnimatedScale(
      scale: focused ? 1.07 : 1,
      duration: duration,
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOut,
        width: _boxWidth,
        height: _boxHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? accent.withValues(alpha: 0.08) : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted
                ? accent
                : AppColors.textSecondary.withValues(alpha: 0.3),
            width: focused ? 2 : 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: focused ? 0.22 : 0),
              blurRadius: focused ? 12 : 0,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedScale(
              scale: filled ? 1 : 0,
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent,
                ),
              ),
            ),
            if (focused) _Caret(color: accent, blink: !reduceMotion),
          ],
        ),
      ),
    );
  }
}

class _Caret extends StatefulWidget {
  const _Caret({required this.color, required this.blink});

  final Color color;
  final bool blink;

  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.blink) _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _controller,
      child: Container(
        width: 2,
        height: 24,
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
  }
}

/// [AppLockPinBoxes] driven by the system number keyboard. An invisible text
/// field on top of the boxes receives taps, typing and deletion.
class AppLockPinField extends StatefulWidget {
  const AppLockPinField({
    required this.controller,
    super.key,
    this.onSubmitted,
    this.hasError = false,
    this.shakeCount = 0,
  });

  final TextEditingController controller;
  final VoidCallback? onSubmitted;
  final bool hasError;
  final int shakeCount;

  @override
  State<AppLockPinField> createState() => _AppLockPinFieldState();
}

class _AppLockPinFieldState extends State<AppLockPinField> {
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Vertical room for the lifted box and its shadow.
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: ListenableBuilder(
            listenable: Listenable.merge([widget.controller, _focusNode]),
            builder: (context, _) => AppLockPinBoxes(
              length: widget.controller.text.length,
              active: _focusNode.hasFocus,
              hasError: widget.hasError,
              shakeCount: widget.shakeCount,
            ),
          ),
        ),
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextField(
              controller: widget.controller,
              focusNode: _focusNode,
              autofocus: true,
              expands: true,
              maxLines: null,
              showCursor: false,
              enableInteractiveSelection: false,
              enableSuggestions: false,
              autocorrect: false,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(kAppLockPinLength),
              ],
              decoration: const InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
              ),
              // Tapping the boxes again reopens a dismissed keyboard.
              onTap: () =>
                  SystemChannels.textInput.invokeMethod<void>('TextInput.show'),
              onSubmitted: (_) => widget.onSubmitted?.call(),
            ),
          ),
        ),
      ],
    );
  }
}
