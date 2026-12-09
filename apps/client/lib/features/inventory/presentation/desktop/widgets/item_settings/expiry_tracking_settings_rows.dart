import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_vyapar_form_widgets.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop Item Settings → Inventory rows for business-wide expiry tracking.
class ExpiryTrackingSettingsRows extends ConsumerWidget {
  const ExpiryTrackingSettingsRows({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(expiryTrackingValueProvider);
    final notifier = ref.read(expiryTrackingProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ItemSettingsVyaparCheckboxRow(
          label: 'Track expiry dates',
          value: settings.enabled,
          onChanged: (value) => notifier.setEnabled(value ?? false),
        ),
        if (settings.enabled)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xl),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Warn me',
                  style: AppTypography.inter(
                    fontSize: AppTypography.bodyMediumSize,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                SizedBox(
                  width: 64,
                  child: _WarnDaysField(
                    key: ValueKey('warn-${settings.warnDays}'),
                    initial: settings.warnDays,
                    onSubmitted: notifier.setWarnDays,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  'days before expiry',
                  style: AppTypography.inter(
                    fontSize: AppTypography.bodyMediumSize,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _WarnDaysField extends StatefulWidget {
  const _WarnDaysField({
    required this.initial,
    required this.onSubmitted,
    super.key,
  });

  final int initial;
  final ValueChanged<int> onSubmitted;

  @override
  State<_WarnDaysField> createState() => _WarnDaysFieldState();
}

class _WarnDaysFieldState extends State<_WarnDaysField> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.initial}',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = int.tryParse(_controller.text.trim());
    widget.onSubmitted(parsed ?? widget.initial);
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (focused) {
        if (!focused) _commit();
      },
      child: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(isDense: true),
        onSubmitted: (_) => _commit(),
      ),
    );
  }
}
