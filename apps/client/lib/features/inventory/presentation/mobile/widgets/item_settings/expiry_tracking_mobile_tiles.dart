import 'package:billing_baba/features/inventory/presentation/mobile/widgets/item_settings/item_settings_mobile_rows.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mobile Item Settings tiles for business-wide expiry tracking.
class ExpiryTrackingMobileTiles extends ConsumerWidget {
  const ExpiryTrackingMobileTiles({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(expiryTrackingValueProvider);
    final notifier = ref.read(expiryTrackingProvider.notifier);
    return Column(
      children: [
        ItemSettingsMobileSwitchTile(
          label: 'Track expiry dates',
          infoTooltip:
              'Ask for expiry on incoming stock and show items expiring soon.',
          value: settings.enabled,
          onChanged: notifier.setEnabled,
        ),
        if (settings.enabled)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: TextFormField(
              key: ValueKey('warn-${settings.warnDays}'),
              initialValue: '${settings.warnDays}',
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Warn me (days before expiry)',
              ),
              onFieldSubmitted: (value) {
                final days = int.tryParse(value.trim());
                if (days != null) notifier.setWarnDays(days);
              },
            ),
          ),
      ],
    );
  }
}
