import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/business/models/business_model.dart';
import 'package:flutter/material.dart';

/// Firm picker that asks for a locked firm's passcode before selecting it.
class TransactionFirmDropdown extends StatelessWidget {
  const TransactionFirmDropdown({
    required this.businesses,
    required this.selectedFirmId,
    required this.fallbackName,
    required this.decoration,
    required this.onSelected,
    super.key,
  });

  final List<BusinessModel> businesses;
  final String selectedFirmId;

  /// Shown while the company list is empty.
  final String fallbackName;
  final InputDecoration decoration;
  final ValueChanged<String> onSelected;

  Future<void> _select(BuildContext context, String id) async {
    final matches = businesses.where((b) => b.id == id);
    final passcode = await confirmCompanyPasscode(
      context,
      businessId: id,
      companyName: matches.isEmpty ? null : matches.first.name,
    );
    if (!context.mounted || passcode == CompanyPasscodeResult.denied) return;
    onSelected(id);
  }

  @override
  Widget build(BuildContext context) {
    // Controlled, so a cancelled passcode leaves the previous firm showing.
    return InputDecorator(
      decoration: decoration,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selectedFirmId.isEmpty ? null : selectedFirmId,
          isExpanded: true,
          isDense: true,
          dropdownColor: AppColors.surface,
          // Same text as the prefix fields: small when closed, body in the menu.
          style: AppTypography.inter(
            fontSize: AppTypography.bodySize,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
          selectedItemBuilder: (context) => [
            for (final name in [
              for (final b in businesses) b.name,
              if (businesses.isEmpty && selectedFirmId.isNotEmpty) fallbackName,
            ])
              Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.inter(
                  fontSize: AppTypography.bodySmallSize,
                  color: AppColors.textPrimary,
                ),
              ),
          ],
          items: [
            for (final b in businesses)
              DropdownMenuItem(value: b.id, child: Text(b.name)),
            if (businesses.isEmpty && selectedFirmId.isNotEmpty)
              DropdownMenuItem(
                value: selectedFirmId,
                child: Text(fallbackName),
              ),
          ],
          onChanged: (id) {
            if (id != null) unawaited(_select(context, id));
          },
        ),
      ),
    );
  }
}
