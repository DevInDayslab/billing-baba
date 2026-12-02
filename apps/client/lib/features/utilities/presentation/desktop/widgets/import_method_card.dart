import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Selectable card used by the desktop "Select Import Method" pickers.
class ImportMethodCard extends StatelessWidget {
  const ImportMethodCard({
    required this.isSelected,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.showRecommended = false,
    super.key,
  });

  final bool isSelected;
  final bool showRecommended;
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  static const _activeBlue = Color(0xFF1976D2);
  static const _cardBorder = Color(0xFFE0E0E0);
  static const _iconBackground = Color(0xFFE3F2FD);
  static const _recommendedGreen = Color(0xFF2E7D32);
  static const _recommendedBackground = Color(0xFFE8F5E9);
  static const _recommendedBadgeHeight = 20.0;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdBorder,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          height: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.mdBorder,
            border: Border.all(
              color: isSelected ? _activeBlue : _cardBorder,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: _recommendedBadgeHeight,
                    child: showRecommended
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _recommendedBackground,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'RECOMMENDED',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: _recommendedGreen,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: _iconBackground,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: _activeBlue, size: 26),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    description,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
              Positioned(
                top: 0,
                right: 0,
                child: _SelectionRadio(isSelected: isSelected),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionRadio extends StatelessWidget {
  const _SelectionRadio({required this.isSelected});

  final bool isSelected;

  static const _activeBlue = Color(0xFF1976D2);
  static const _cardBorder = Color(0xFFBDBDBD);

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected ? _activeBlue : _cardBorder,
          width: 2,
        ),
      ),
      child: isSelected
          ? Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: _activeBlue,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}
