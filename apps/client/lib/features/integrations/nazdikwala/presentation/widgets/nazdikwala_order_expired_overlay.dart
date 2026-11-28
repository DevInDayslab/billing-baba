import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Full-bleed dim overlay with centered card — matches Nazdikwala vendor web UX.
class NazdikwalaOrderExpiredOverlay extends StatelessWidget {
  const NazdikwalaOrderExpiredOverlay({
    required this.onBackToOrders,
    super.key,
  });

  final VoidCallback onBackToOrders;

  static const _accent = Color(0xFFF97316);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.45),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Order expired',
                      textAlign: TextAlign.center,
                      style: AppTypography.inter(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'This order request has expired and is no longer '
                      'available to accept.',
                      textAlign: TextAlign.center,
                      style: AppTypography.inter(
                        fontSize: 15,
                        color: AppColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 28),
                    FilledButton(
                      onPressed: onBackToOrders,
                      style: FilledButton.styleFrom(
                        backgroundColor: _accent,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Back to orders'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
