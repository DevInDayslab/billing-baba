import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/providers/business_scope_invalidation.dart';
import 'package:billing_baba/core/routing/app_router.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_lock_pin_boxes.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_lock_pin_pad.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_passcode_reset_flow.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_avatar.dart';
import 'package:billing_baba/features/collaboration/application/account_company_access.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppLockScreen extends ConsumerStatefulWidget {
  const AppLockScreen({super.key});

  @override
  ConsumerState<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<AppLockScreen> {
  final _desktopPinController = TextEditingController();
  final _desktopPinFocus = FocusNode();
  String _mobilePin = '';
  var _shakeCount = 0;
  Timer? _cooldownTicker;
  var _wasInCooldown = false;
  var _resettingPin = false;
  var _switchingCompany = false;
  String? _switchError;

  @override
  void initState() {
    super.initState();
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final inCooldown = ref.read(appLockProvider).isInCooldown;
      // One extra rebuild after the cooldown ends re-enables the input.
      if (inCooldown || _wasInCooldown) {
        setState(() {});
      }
      _wasInCooldown = inCooldown;
    });
  }

  @override
  void dispose() {
    _cooldownTicker?.cancel();
    _desktopPinController.dispose();
    _desktopPinFocus.dispose();
    super.dispose();
  }

  Future<void> _submitPin(String pin) async {
    if (pin.length != 4) return;
    final notifier = ref.read(appLockProvider.notifier);
    final ok = await notifier.tryUnlock(pin);
    if (!mounted) return;
    if (!ok) {
      _mobilePin = '';
      _shakeCount++;
      _desktopPinController.clear();
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _desktopPinFocus.requestFocus();
      });
    }
  }

  void _onMobileDigit(int d) {
    final lock = ref.read(appLockProvider);
    if (!lock.enabledForInput) return;
    if (_mobilePin.length >= 4) return;
    setState(() => _mobilePin += '$d');
    if (_mobilePin.length == 4) {
      unawaited(_submitPin(_mobilePin));
    }
  }

  void _onMobileBackspace() {
    if (_mobilePin.isEmpty) return;
    setState(
      () => _mobilePin = _mobilePin.substring(0, _mobilePin.length - 1),
    );
  }

  void _setResettingPin(bool value) {
    ref.read(appLockProvider.notifier).clearError();
    _desktopPinController.clear();
    setState(() {
      _mobilePin = '';
      _resettingPin = value;
    });
  }

  /// Leaves the locked company for the company list. Opening it again asks for
  /// the passcode again.
  Future<void> _switchCompany() async {
    if (_switchingCompany) return;
    // This screen is removed during the switch, so do not navigate through ref.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _switchingCompany = true;
      _switchError = null;
    });
    try {
      await switchToBusinessSelection(
        ref,
        navigateToBusinessList: () async {
          container.read(appRouterProvider).go(AppRoutes.businessList);
        },
      );
    } on Object {
      // Reported below if this company is still open.
    }
    if (!mounted) return;
    final stillOpen = ref.read(authProvider).status == AuthStatus.authenticated;
    setState(() {
      _switchingCompany = false;
      _switchError = stillOpen
          ? 'Could not switch company. Check your internet connection and '
                'try again.'
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    final business = ref.watch(currentBusinessProvider);
    final canSwitchCompany = AccountCompanyAccess.showCompanySwitcher(
      ref.watch(authProvider.select((auth) => auth.session)),
    );

    return Actions(
      actions: {
        DoNothingAndStopPropagationIntent: DoNothingAction(),
      },
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.escape):
              DoNothingAndStopPropagationIntent(),
        },
        child: PopScope(
          canPop: false,
          child: Material(
            color: AppColors.background,
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (canSwitchCompany) _switchCompanyBar(),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (business != null) ...[
                                Center(
                                  child: BusinessAvatar(
                                    name: business.name,
                                    seed: business.id,
                                    diameter: 72,
                                    logoUrl: business.logoUrl,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Text(
                                  business.name,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ] else
                                const Icon(
                                  Icons.lock_outline_rounded,
                                  size: 48,
                                  color: AppColors.primary,
                                ),
                              const SizedBox(height: AppSpacing.lg),
                              Text(
                                _resettingPin
                                    ? 'Reset passcode'
                                    : 'Enter passcode',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              if (_resettingPin)
                                AppPasscodeResetFlow(
                                  onCancel: () => _setResettingPin(false),
                                )
                              else
                                ..._pinEntry(context, lock),
                            ],
                          ),
                        ),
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

  Widget _switchCompanyBar() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton.icon(
            onPressed: _switchingCompany
                ? null
                : () => unawaited(_switchCompany()),
            icon: _switchingCompany
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('Switch Company'),
          ),
          if (_switchError != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _switchError!,
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
                color: AppColors.error,
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _pinEntry(BuildContext context, AppLockState lock) {
    final isMobile = !AppPlatform.current.isDesktop;
    final cooldown = lock.cooldownSecondsRemaining;

    return [
      Text(
        'Enter your 4-digit passcode to unlock Billing Baba.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.textSecondary,
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: AppSpacing.xl),
      if (isMobile) ...[
        AppLockPinBoxes(
          length: _mobilePin.length,
          active: lock.enabledForInput,
          hasError: _mobilePin.isEmpty && lock.errorMessage != null,
          shakeCount: _shakeCount,
        ),
        const SizedBox(height: AppSpacing.lg),
      ] else
        TextField(
          controller: _desktopPinController,
          focusNode: _desktopPinFocus,
          autofocus: true,
          obscureText: true,
          enabled: lock.enabledForInput,
          keyboardType: TextInputType.number,
          maxLength: 4,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Passcode',
            errorText: lock.errorMessage,
            counterText: '',
          ),
          onSubmitted: (_) => _submitPin(_desktopPinController.text),
        ),
      if (lock.errorMessage != null && isMobile) ...[
        Text(
          lock.errorMessage!,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.error),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      if (cooldown != null) ...[
        Text(
          'Try again in ${cooldown}s',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (isMobile)
        AppLockPinPad(
          enabled: lock.enabledForInput,
          onDigit: _onMobileDigit,
          onBackspace: _onMobileBackspace,
        )
      else ...[
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: lock.enabledForInput
              ? () => _submitPin(_desktopPinController.text)
              : null,
          child: lock.isProcessing
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Unlock'),
        ),
      ],
      const SizedBox(height: AppSpacing.lg),
      TextButton(
        onPressed: lock.isProcessing ? null : () => _setResettingPin(true),
        child: const Text('Forgot PIN?'),
      ),
    ];
  }
}

class DoNothingAndStopPropagationIntent extends Intent {
  const DoNothingAndStopPropagationIntent();
}

extension on AppLockState {
  bool get enabledForInput => !isInCooldown && !isProcessing;
}
