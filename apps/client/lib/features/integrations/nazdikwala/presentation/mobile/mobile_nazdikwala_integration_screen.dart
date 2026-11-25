import 'dart:async';

import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_messages_screen.dart';
import 'package:billing_baba/core/shell/shell_system_back_scope.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_integration_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_catalog_import_dialog.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_online_orders_screen.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_order_popup_settings_section.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_bottom_navigation.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_card.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_header_icon_button.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_settings_detail_page.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shimmer/shimmer.dart';

Future<void> _resyncWithCatalogImport(
  BuildContext context,
  WidgetRef ref,
) async {
  final notifier = ref.read(nazdikwalaIntegrationProvider.notifier);
  await notifier.resync();
  if (!context.mounted) return;
  final repo = await ref.read(nazdikwalaIntegrationRepositoryProvider.future);
  await showNazdikwalaCatalogImportFlow(context, ref, repo);
}

class MobileNazdikwalaIntegrationScreen extends ConsumerStatefulWidget {
  const MobileNazdikwalaIntegrationScreen({super.key});

  @override
  ConsumerState<MobileNazdikwalaIntegrationScreen> createState() =>
      _MobileNazdikwalaIntegrationScreenState();
}

class _MobileNazdikwalaIntegrationScreenState
    extends ConsumerState<MobileNazdikwalaIntegrationScreen>
    with WidgetsBindingObserver {
  Timer? _statusPoll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final phase = ref.read(nazdikwalaIntegrationProvider).phase;
      if (phase != NazdikwalaIntegrationUiPhase.pairing) {
        ref.read(nazdikwalaIntegrationProvider.notifier).refresh(silent: true);
      }
      _startConnectedStatusPoll();
    });
  }

  @override
  void dispose() {
    _statusPoll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _startConnectedStatusPoll() {
    _statusPoll?.cancel();
    _statusPoll = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!mounted) return;
      final phase = ref.read(nazdikwalaIntegrationProvider).phase;
      if (phase == NazdikwalaIntegrationUiPhase.connected) {
        ref.read(nazdikwalaIntegrationProvider.notifier).refresh(silent: true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final phase = ref.read(nazdikwalaIntegrationProvider).phase;
      if (phase == NazdikwalaIntegrationUiPhase.pairing) return;
      ref.read(nazdikwalaIntegrationProvider.notifier).refresh(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final integration = ref.watch(nazdikwalaIntegrationProvider);

    final isConnected =
        integration.phase == NazdikwalaIntegrationUiPhase.connected;

    return MobileSettingsDetailPage(
      title: 'Nazdikwala',
      subtitle: isConnected
          ? null
          : 'Pair your vendor account to sync supported business information.',
      onBack: () => unawaited(navigateBackFromMobileSettingsSection(context)),
      actions: isConnected
          ? [
              if (integration.isBusy) const Padding(
                      padding: EdgeInsets.only(right: AppSpacing.sm),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                    ) else MobileHeaderIconButton(
                      icon: LucideIcons.refreshCw,
                      tooltip: 'Sync',
                      onPressed: () =>
                          _resyncWithCatalogImport(context, ref),
                    ),
            ]
          : null,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        MobileBottomNavigation.contentBottomPadding(context) + AppSpacing.xl,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (integration.errorMessage != null) ...[
            _ErrorBanner(message: integration.errorMessage!),
            const SizedBox(height: AppSpacing.md),
          ],
          switch (integration.phase) {
            NazdikwalaIntegrationUiPhase.disconnected =>
              _DisconnectedBody(integration: integration),
            NazdikwalaIntegrationUiPhase.pairing =>
              _PairingBody(integration: integration),
            NazdikwalaIntegrationUiPhase.connected =>
              integration.isHydrating && integration.status == null
                  ? const _ConnectedSkeleton()
                  : _ConnectedBody(integration: integration),
          },
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.circleAlert, color: AppColors.error, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.error, height: 1.4),
            ),
          ),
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
    return _MobileCard(
      title: 'Get started',
      children: [
        const _StepRow(
          number: 1,
          text: 'Tap Connect below to generate a QR code and six-digit code.',
        ),
        const SizedBox(height: AppSpacing.sm),
        const _StepRow(
          number: 2,
          text:
              'On the Nazdikwala Vendor app: Store → Integrations → Billing Baba.',
        ),
        const SizedBox(height: AppSpacing.sm),
        const _StepRow(
          number: 3,
          text: 'Scan the QR or enter the code, then confirm on your phone.',
        ),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: integration.isBusy
                ? null
                : () => ref
                    .read(nazdikwalaIntegrationProvider.notifier)
                    .startPairing(),
            icon: integration.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.link2),
            label: const Text('Connect Nazdikwala'),
          ),
        ),
        if (integration.isBusy) ...[
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: () => ref
                .read(nazdikwalaIntegrationProvider.notifier)
                .cancelPairing(),
            child: const Text('Cancel'),
          ),
        ],
      ],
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
      return const Center(child: CircularProgressIndicator());
    }

    return _MobileCard(
      title: 'Pair on your phone',
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: AppColors.warningSoft,
            borderRadius: AppRadius.smBorder,
          ),
          child: const Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Waiting for Nazdikwala vendor to confirm…',
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Center(
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.mdBorder,
              border: Border.all(color: AppColors.divider),
            ),
            child: QrImageView(
              data: challenge.qrPayload,
              size: 180,
              backgroundColor: AppColors.surface,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: AppRadius.smBorder,
              border: Border.all(color: AppColors.divider),
            ),
            child: Text(
              challenge.challengeCode,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: 6,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Center(
          child: Text(
            'Expires ${_formatExpiry(challenge.expiresAt)}',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          alignment: WrapAlignment.center,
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
              onPressed: () => ref
                  .read(nazdikwalaIntegrationProvider.notifier)
                  .cancelPairing(),
              child: const Text('Cancel pairing'),
            ),
          ],
        ),
      ],
    );
  }

  String _formatExpiry(DateTime expiresAt) {
    final local = expiresAt.toLocal();
    return DateFormat.jm().format(local);
  }
}

class _ConnectedBody extends ConsumerWidget {
  const _ConnectedBody({required this.integration});

  final NazdikwalaIntegrationState integration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = integration.status;
    if (status == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final storeName = status.displayStoreName ?? 'Linked vendor';
    final connectedOn = status.connectedAt != null
        ? DateFormat('d MMM yyyy').format(status.connectedAt!.toLocal())
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _NazdikwalaVisuals.connectedGradient,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFFB8DFC0).withValues(alpha: 0.85),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A16A34A),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: _LinkedActiveBadge()),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Syncs your Billing Baba catalog with your linked vendor.',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: AppColors.textPrimary.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                MobileCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  backgroundColor: AppColors.surface,
                  child: _VendorStoreRow(
                    status: status,
                    storeName: storeName,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                _IntegrationStatsRow(
                  businessType: status.nazdikwalaBusinessType,
                  connectedOn: connectedOn,
                  syncStatus: status.displaySyncStatus,
                  inSync: status.linkHealth == 'ok',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const NazdikwalaOrderPopupSettingsSection(),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          onPressed: integration.isBusy
              ? null
              : () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NazdikwalaOnlineOrdersScreen(),
                    ),
                  );
                },
          icon: const Icon(LucideIcons.shoppingBag, size: 18),
          label: const Text('Marketplace orders'),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          onPressed: integration.isBusy
              ? null
              : () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NazdikwalaMessagesScreen(),
                    ),
                  );
                },
          icon: const Icon(LucideIcons.messageCircleMore, size: 18),
          label: const Text('Customer messages'),
        ),
        const SizedBox(height: AppSpacing.xl),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: integration.isBusy
                    ? null
                    : () => _confirmDisconnect(context, ref),
                icon: const Icon(LucideIcons.ban, size: 18),
                label: const Text('Disconnect'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.error),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: FilledButton.icon(
                onPressed: integration.isBusy
                    ? null
                    : () => _resyncWithCatalogImport(context, ref),
                icon: integration.isBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(LucideIcons.refreshCw, size: 18),
                label: const Text('Resync'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (status.status == 'DISCONNECTED') ...[
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: integration.isBusy
                  ? null
                  : () => ref
                      .read(nazdikwalaIntegrationProvider.notifier)
                      .reconnect(),
              child: const Text('Reconnect'),
            ),
          ),
        ],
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
      final notifier = ref.read(nazdikwalaIntegrationProvider.notifier);
      await notifier.disconnect();
      if (!context.mounted) return;
      final error = ref.read(nazdikwalaIntegrationProvider).errorMessage;
      if (error != null && error.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error)),
        );
      }
    }
  }
}

abstract final class _NazdikwalaVisuals {
  static const connectedGradient = <Color>[
    Color(0xFFDDF3E2),
    Color(0xFFE8F7EB),
    Color(0xFFF2FBF4),
  ];

}

class _LinkedActiveBadge extends StatelessWidget {
  const _LinkedActiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.success,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.success.withValues(alpha: 0.22),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.circleCheck, size: 16, color: Colors.white),
          SizedBox(width: 8),
          Text(
            'Linked & Active',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _VendorStoreRow extends StatelessWidget {
  const _VendorStoreRow({
    required this.status,
    required this.storeName,
  });

  final NazdikwalaIntegrationStatus status;
  final String storeName;

  @override
  Widget build(BuildContext context) {
    final imageUrl = status.resolvedVendorImageUrl;
    final shopId = status.friendlyShopId;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 72,
            height: 72,
            child: imageUrl != null
                ? CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    memCacheWidth: 144,
                    placeholder: (_, _) => const _StorePlaceholder(),
                    errorWidget: (_, _, _) => const _StorePlaceholder(),
                  )
                : const _StorePlaceholder(),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                storeName,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (shopId != null) ...[
                const SizedBox(height: 2),
                Text(
                  shopId,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              if (status.nazdikwalaVendorVerified) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE8EAED)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.badgeCheck,
                        size: 16,
                        color: AppColors.success,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Verified Vendor',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _IntegrationStatsRow extends StatelessWidget {
  const _IntegrationStatsRow({
    required this.businessType,
    required this.connectedOn,
    required this.syncStatus,
    required this.inSync,
  });

  final String? businessType;
  final String? connectedOn;
  final String syncStatus;
  final bool inSync;

  static const _statIconColor = Color(0xFF0D9488);

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _StatTile(
              icon: LucideIcons.store,
              iconColor: _statIconColor,
              label: 'Business Type',
              value: businessType ?? '—',
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: _StatTile(
              icon: LucideIcons.calendar,
              iconColor: _statIconColor,
              label: 'Connected On',
              value: connectedOn ?? '—',
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: _StatTile(
              icon: LucideIcons.refreshCw,
              iconColor: inSync ? AppColors.success : AppColors.warning,
              label: 'Sync Status',
              value: syncStatus,
              valueColor: inSync ? AppColors.success : AppColors.warning,
              showStatusDot: true,
              inSync: inSync,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.valueColor,
    this.showStatusDot = false,
    this.inSync = true,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color? valueColor;
  final bool showStatusDot;
  final bool inSync;

  @override
  Widget build(BuildContext context) {
    return MobileCard(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      backgroundColor: AppColors.surface,
      borderColor: const Color(0xFFE8EAED),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                height: 1.25,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showStatusDot) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: inSync ? AppColors.success : AppColors.warning,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Expanded(
                  child: Text(
                    value,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: valueColor ?? AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StorePlaceholder extends StatelessWidget {
  const _StorePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.surface,
      child: Icon(LucideIcons.store, color: AppColors.textSecondary),
    );
  }
}

class _ConnectedSkeleton extends StatelessWidget {
  const _ConnectedSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.divider,
      highlightColor: AppColors.surface,
      child: Column(
        children: [
          Container(
            height: 280,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.lgBorder,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: List.generate(
              3,
              (_) => Expanded(
                child: Container(
                  height: 96,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.lgBorder,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileCard extends StatelessWidget {
  const _MobileCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: AppColors.primary.withValues(alpha: 0.12),
          child: Text(
            '$number',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(height: 1.4, fontSize: 14),
          ),
        ),
      ],
    );
  }
}
