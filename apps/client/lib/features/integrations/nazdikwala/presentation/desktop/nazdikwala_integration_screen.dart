import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

class NazdikwalaIntegrationScreen extends ConsumerStatefulWidget {
  const NazdikwalaIntegrationScreen({super.key});

  @override
  ConsumerState<NazdikwalaIntegrationScreen> createState() =>
      _NazdikwalaIntegrationScreenState();
}

class _NazdikwalaIntegrationScreenState
    extends ConsumerState<NazdikwalaIntegrationScreen> {
  @override
  Widget build(BuildContext context) {
    if (!AppPlatform.current.isDesktop) {
      return const Center(child: Text('Nazdikwala integration is desktop-only.'));
    }

    final integration = ref.watch(nazdikwalaIntegrationProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ListView(
        padding: const EdgeInsets.all(32),
        children: [
          const Row(
            children: [
              Icon(LucideIcons.link2, color: AppColors.primary, size: 28),
              SizedBox(width: 12),
              Text(
                'Nazdikwala',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Connect your Billing Baba business with your Nazdikwala vendor '
            'account to synchronize supported business information.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.45),
          ),
          if (integration.errorMessage != null) ...[
            const SizedBox(height: 16),
            Text(
              integration.errorMessage!,
              style: const TextStyle(color: AppColors.error),
            ),
          ],
          const SizedBox(height: 28),
          switch (integration.phase) {
            NazdikwalaIntegrationUiPhase.disconnected =>
              _DisconnectedBody(integration: integration),
            NazdikwalaIntegrationUiPhase.pairing =>
              _PairingBody(integration: integration),
            NazdikwalaIntegrationUiPhase.connected =>
              _ConnectedBody(integration: integration),
          },
        ],
      ),
    );
  }
}

class _DisconnectedBody extends ConsumerWidget {
  const _DisconnectedBody({required this.integration});

  final NazdikwalaIntegrationState integration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FilledButton.icon(
      onPressed: integration.isBusy
          ? null
          : () => ref.read(nazdikwalaIntegrationProvider.notifier).startPairing(),
      icon: integration.isBusy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(LucideIcons.plugZap),
      label: const Text('Connect Nazdikwala'),
    );
  }
}

class _PairingBody extends ConsumerWidget {
  const _PairingBody({required this.integration});

  final NazdikwalaIntegrationState integration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challenge = integration.activeChallenge;
    if (challenge == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE0E0E0)),
            ),
            child: QrImageView(
              data: challenge.qrPayload,
              size: 220,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Pairing code: ${challenge.challengeCode}',
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: 6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Expires ${_formatExpiry(challenge.expiresAt)}',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: challenge.challengeCode));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Pairing code copied')),
                );
              },
              icon: const Icon(LucideIcons.copy, size: 18),
              label: const Text('Copy code'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: challenge.qrPayload));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Pairing link copied')),
                );
              },
              icon: const Icon(LucideIcons.link, size: 18),
              label: const Text('Copy pairing link'),
            ),
            TextButton(
              onPressed: integration.isBusy
                  ? null
                  : () =>
                      ref.read(nazdikwalaIntegrationProvider.notifier).cancelPairing(),
              child: const Text('Cancel'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Open Nazdikwala Vendor → Integrations → Billing Baba on your phone. '
          'Scan the QR code or enter the six-digit code, then confirm the connection.',
          style: TextStyle(height: 1.45),
        ),
      ],
    );
  }

  String _formatExpiry(DateTime expiresAt) {
    final local = expiresAt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')} '
        'on ${local.day}/${local.month}/${local.year}';
  }
}

class _ConnectedBody extends ConsumerWidget {
  const _ConnectedBody({required this.integration});

  final NazdikwalaIntegrationState integration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = integration.status;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(LucideIcons.circleCheck, color: AppColors.success, size: 20),
            SizedBox(width: 8),
            Text(
              'Connected',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        if (status?.nazdikwalaVendorId != null) ...[
          const SizedBox(height: 12),
          Text('Nazdikwala vendor: ${status!.nazdikwalaVendorId}'),
        ],
        if (status?.linkHealth != null) ...[
          const SizedBox(height: 8),
          Text('Link health: ${status!.linkHealth}'),
        ],
        if (status?.lastEventAt != null) ...[
          const SizedBox(height: 8),
          Text('Last event: ${status!.lastEventAt!.toLocal()}'),
        ],
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          children: [
            if (status?.status == 'DISCONNECTED')
              FilledButton(
                onPressed: integration.isBusy
                    ? null
                    : () =>
                        ref.read(nazdikwalaIntegrationProvider.notifier).reconnect(),
                child: const Text('Reconnect'),
              ),
            OutlinedButton(
              onPressed: integration.isBusy
                  ? null
                  : () => _confirmDisconnect(context, ref),
              child: const Text('Disconnect'),
            ),
            TextButton(
              onPressed: integration.isBusy
                  ? null
                  : () => ref.read(nazdikwalaIntegrationProvider.notifier).refresh(),
              child: const Text('Refresh status'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmDisconnect(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disconnect Nazdikwala?'),
        content: const Text(
          'This revokes the integration on Billing Baba. You can pair again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(nazdikwalaIntegrationProvider.notifier).disconnect();
    }
  }
}
