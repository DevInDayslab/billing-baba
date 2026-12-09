import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/referral/application/referral_providers.dart';
import 'package:billing_baba/features/referral/data/referral_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// "Have a friend's referral code?" for the checkout screens.
///
/// Appears only while the server says the account can still add a code
/// (before the first paid purchase, within the sign-up window). Entering a
/// code gives the friend their reward after this purchase; it does not change
/// the price.
class ReferralCodeSection extends ConsumerStatefulWidget {
  const ReferralCodeSection({super.key});

  @override
  ConsumerState<ReferralCodeSection> createState() =>
      _ReferralCodeSectionState();
}

class _ReferralCodeSectionState extends ConsumerState<ReferralCodeSection> {
  final _controller = TextEditingController();
  var _expanded = false;
  var _busy = false;
  var _applied = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_busy) return;
    final code = _controller.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter your friend’s code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await applyReferralCode(ref, code);
      if (mounted) setState(() => _applied = true);
    } on ReferralException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Could not add the code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(referralOverviewProvider);
    final canEnter = overview.value?.canEnterCode ?? false;

    if (_applied) {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          borderRadius: AppRadius.mdBorder,
          color: AppColors.successSoft,
        ),
        child: const Row(
          children: [
            Icon(LucideIcons.circleCheck, size: 18, color: AppColors.success),
            SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Friend’s referral code added',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.success,
                ),
              ),
            ),
          ],
        ),
      );
    }
    // Hidden when the server says no, or while it is still loading.
    if (!canEnter) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: AppRadius.mdBorder,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.gift,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Expanded(
                    child: Text(
                      'Did a friend refer you?',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      LucideIcons.chevronDown,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Enter their referral code. It does not change your '
                    'price; your friend gets their reward after this purchase.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _controller,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.characters,
                    onSubmitted: (_) => _apply(),
                    decoration: InputDecoration(
                      hintText: 'Referral code',
                      errorText: _error,
                      border: OutlineInputBorder(
                        borderRadius: AppRadius.mdBorder,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: _busy ? null : _apply,
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Add code'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
