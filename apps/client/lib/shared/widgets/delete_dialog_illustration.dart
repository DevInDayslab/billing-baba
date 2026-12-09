import 'package:flutter/material.dart';

const _iconCircleBg = Color(0xFFE8F0FE);
const _iconAccent = Color(0xFF5C9CE6);
const _iconAccentDark = Color(0xFF1565C0);

class DeleteDialogIllustration extends StatelessWidget {
  const DeleteDialogIllustration({super.key});

  static const _dotColor = Color(0xFFB3D4F5);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 108,
      height: 108,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          const _DecorativeDot(left: 6, top: 28, size: 6),
          const _DecorativeDot(right: 4, top: 18, size: 5),
          const _DecorativeDot(left: 18, bottom: 10, size: 4),
          const _DecorativeDot(right: 16, bottom: 14, size: 6),
          const _DecorativeDot(left: 42, top: 2, size: 4),
          Container(
            width: 88,
            height: 88,
            decoration: const BoxDecoration(
              color: _iconCircleBg,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(
            width: 44,
            height: 48,
            child: Stack(
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  left: 4,
                  child: Transform.rotate(
                    angle: -0.18,
                    child: Container(
                      width: 14,
                      height: 18,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: _iconAccent, width: 1.2),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 2,
                  right: 2,
                  child: Transform.rotate(
                    angle: 0.22,
                    child: Container(
                      width: 12,
                      height: 16,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD6E8FA),
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: _iconAccent, width: 1.2),
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 40,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(6),
                    ),
                    border: Border.all(color: _iconAccent, width: 1.5),
                  ),
                ),
                Positioned(
                  top: 10,
                  child: Container(
                    width: 44,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _iconAccentDark,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: _iconAccentDark),
                    ),
                  ),
                ),
                ...List.generate(3, (index) {
                  return Positioned(
                    bottom: 8,
                    left: 10 + (index * 8.0),
                    child: Container(
                      width: 2,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _iconAccent.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DecorativeDot extends StatelessWidget {
  const _DecorativeDot({
    required this.size,
    this.left,
    this.right,
    this.top,
    this.bottom,
  });

  final double? left;
  final double? right;
  final double? top;
  final double? bottom;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: DeleteDialogIllustration._dotColor,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
