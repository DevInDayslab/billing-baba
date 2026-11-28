import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_integration_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_catalog_import_dialog.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_online_orders_screen.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_order_popup_settings_section.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_form_widgets.dart';
import 'package:billing_baba/features/settings/presentation/settings_scroll_insets.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shimmer/shimmer.dart';

class NazdikwalaIntegrationScreen extends ConsumerStatefulWidget {
  const NazdikwalaIntegrationScreen({super.key});

  @override
  ConsumerState<NazdikwalaIntegrationScreen> createState() =>
      _NazdikwalaIntegrationScreenState();
}

class _NazdikwalaIntegrationScreenState
    extends ConsumerState<NazdikwalaIntegrationScreen>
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
    if (!AppPlatform.current.isDesktop) {
      return const Center(
        child: Text('Nazdikwala integration is desktop-only.'),
      );
    }

    final integration = ref.watch(nazdikwalaIntegrationProvider);
    final bottomInset = SettingsScrollInsets.maybeBottom(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ListView(
        padding: SettingsScrollInsets.scrollPadding(
          context,
          EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg + bottomInset,
          ),
        ),
        children: [
          _PageHeader(
            onBack: () => context.go(AppRoutes.settingsGeneral),
          ),
          if (integration.errorMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            _ErrorBanner(message: integration.errorMessage!),
          ],
          const SizedBox(height: AppSpacing.lg),
          switch (integration.phase) {
            NazdikwalaIntegrationUiPhase.disconnected => _DisconnectedBody(
              integration: integration,
            ),
            NazdikwalaIntegrationUiPhase.pairing => _PairingBody(
              integration: integration,
            ),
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

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.onBack});

  final VoidCallback onBack;

  static const _subtitle =
      'Connect your Billing Baba business with your Nazdikwala vendor '
      'account to synchronize supported business information.';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconButton(
          onPressed: onBack,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.smBorder,
              side: const BorderSide(color: AppColors.divider),
            ),
            minimumSize: const Size(40, 40),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: AppRadius.mdBorder,
              ),
              child: const Icon(
                LucideIcons.link2,
                color: AppColors.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nazdikwala',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    _subtitle,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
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
    return GeneralSettingsSectionCard(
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
        Align(
          alignment: Alignment.centerLeft,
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
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => ref
                  .read(nazdikwalaIntegrationProvider.notifier)
                  .cancelPairing(),
              child: const Text('Cancel'),
            ),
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

    return GeneralSettingsSectionCard(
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
              border: Border.all(color: listPanelCardBorder),
            ),
            child: QrImageView(
              data: challenge.qrPayload,
              size: 200,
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
              border: Border.all(color: listPanelCardBorder),
            ),
            child: Text(
              challenge.challengeCode,
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                letterSpacing: 8,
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
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')} '
        'on ${local.day}/${local.month}/${local.year}';
  }
}

class _ConnectedSkeleton extends StatelessWidget {
  const _ConnectedSkeleton();

  static const _cardGreen = Color(0xFFE9F7EC);
  static const _borderGreen = Color(0xFFB8DFC0);

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: _cardGreen,
      highlightColor: AppColors.surface,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: _cardGreen,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _borderGreen),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 18,
                        width: 140,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 12,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 16,
                        width: 160,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 12,
                        width: 100,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: List.generate(
                3,
                (index) => Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 12,
                          width: 72,
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 14,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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

class _ConnectedBody extends ConsumerWidget {
  const _ConnectedBody({required this.integration});

  final NazdikwalaIntegrationState integration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = integration.status;
    if (status == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LinkedActiveCard(
          status: status,
          isBusy: integration.isBusy,
        ),
        const SizedBox(height: AppSpacing.lg),
        const NazdikwalaOrderPopupSettingsSection(),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _IntegrationActionChip(
              icon: LucideIcons.ban,
              label: 'Disconnect',
              destructive: true,
              onPressed: integration.isBusy
                  ? null
                  : () => _confirmDisconnect(context, ref),
            ),
            _IntegrationActionChip(
              icon: LucideIcons.rotateCw,
              label: 'Resync',
              loading: integration.isBusy,
              onPressed: integration.isBusy
                  ? null
                  : () => _resyncWithCatalogImport(context, ref),
            ),
            _IntegrationActionChip(
              icon: LucideIcons.shoppingBag,
              label: 'Marketplace orders',
              onPressed: integration.isBusy
                  ? null
                  : () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const NazdikwalaOnlineOrdersScreen(),
                        ),
                      );
                    },
            ),
            if (status.status == 'DISCONNECTED')
              FilledButton(
                onPressed: integration.isBusy
                    ? null
                    : () => ref
                          .read(nazdikwalaIntegrationProvider.notifier)
                          .reconnect(),
                child: const Text('Reconnect'),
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

class _LinkedActiveCard extends ConsumerWidget {
  const _LinkedActiveCard({
    required this.status,
    required this.isBusy,
  });

  final NazdikwalaIntegrationStatus status;
  final bool isBusy;

  static const _cardGreen = Color(0xFFE9F7EC);
  static const _borderGreen = Color(0xFFB8DFC0);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storeName = status.displayStoreName ?? 'Nazdikwala vendor';
    final lastSynced = _formatLastSynced(status.lastEventAt);
    final connectedOn = _formatConnectedOn(status.connectedAt);
    final location = status.displayLocation;
    final businessType = status.nazdikwalaBusinessType;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: _cardGreen,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderGreen),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.circleCheck,
                color: AppColors.success,
                size: 28,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Linked & Active',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your Billing Baba business is connected with Nazdikwala.',
                      style: TextStyle(
                        color: AppColors.textPrimary.withValues(alpha: 0.72),
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (lastSynced != null)
                Material(
                  color: AppColors.surface,
                  shape: const StadiumBorder(
                    side: BorderSide(color: _borderGreen),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: isBusy
                        ? null
                        : () => _resyncWithCatalogImport(context, ref),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isBusy)
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.success.withValues(alpha: 0.9),
                              ),
                            )
                          else
                            Icon(
                              LucideIcons.refreshCw,
                              size: 14,
                              color: AppColors.success.withValues(alpha: 0.9),
                            ),
                          const SizedBox(width: 6),
                          Text(
                            'Last synced: $lastSynced',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final useColumn = constraints.maxWidth < 920;
              if (useColumn) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _VendorProfileSection(status: status, storeName: storeName),
                    const SizedBox(height: AppSpacing.md),
                    _VendorMetaGrid(
                      businessType: businessType,
                      location: location,
                      connectedOn: connectedOn,
                      syncStatus: status.displaySyncStatus,
                      inSync: status.linkHealth == 'ok',
                    ),
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 4,
                      child: _VendorProfileSection(
                        status: status,
                        storeName: storeName,
                      ),
                    ),
                    const _VerticalRule(color: _borderGreen),
                    Expanded(
                      flex: 6,
                      child: _VendorMetaGrid(
                        businessType: businessType,
                        location: location,
                        connectedOn: connectedOn,
                        syncStatus: status.displaySyncStatus,
                        inSync: status.linkHealth == 'ok',
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  String? _formatLastSynced(DateTime? at) {
    if (at == null) return null;
    final local = at.toLocal();
    final now = DateTime.now();
    final time = DateFormat.jm().format(local);
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return 'Today, $time';
    }
    return '${DateFormat('d MMM yyyy').format(local)}, $time';
  }

  String? _formatConnectedOn(DateTime? at) {
    if (at == null) return null;
    return DateFormat('d MMM yyyy').format(at.toLocal());
  }
}

class _VendorProfileSection extends StatelessWidget {
  const _VendorProfileSection({
    required this.status,
    required this.storeName,
  });

  final NazdikwalaIntegrationStatus status;
  final String storeName;

  @override
  Widget build(BuildContext context) {
    final shopId = status.friendlyShopId;
    final imageUrl = status.resolvedVendorImageUrl;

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
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    memCacheWidth: 144,
                    placeholder: (_, _) => const _StoreImagePlaceholder(),
                    errorWidget: (_, _, _) => const _StoreImagePlaceholder(),
                  )
                : const _StoreImagePlaceholder(),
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
                  fontSize: 18,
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
                const _VerifiedVendorBadge(),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StoreImagePlaceholder extends StatelessWidget {
  const _StoreImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.surface,
      child: Icon(
        LucideIcons.store,
        color: AppColors.textSecondary,
        size: 28,
      ),
    );
  }
}

class _VerifiedVendorBadge extends StatelessWidget {
  const _VerifiedVendorBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.badgeCheck, size: 16, color: AppColors.success),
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
    );
  }
}

class _VendorMetaGrid extends StatelessWidget {
  const _VendorMetaGrid({
    required this.businessType,
    required this.location,
    required this.connectedOn,
    required this.syncStatus,
    required this.inSync,
  });

  final String? businessType;
  final String? location;
  final String? connectedOn;
  final String syncStatus;
  final bool inSync;

  static const _ruleColor = Color(0xFFB8DFC0);

  @override
  Widget build(BuildContext context) {
    final columns = <Widget>[
      Expanded(
        child: _MetaColumn(
          icon: LucideIcons.store,
          label: 'Business Type',
          value: businessType ?? '—',
        ),
      ),
    ];

    void addColumn(Widget column) {
      columns.add(const _VerticalRule(color: _ruleColor));
      columns.add(Expanded(child: column));
    }

    if (location != null && location!.trim().isNotEmpty) {
      addColumn(
        _MetaColumn(
          icon: LucideIcons.mapPin,
          label: 'Location',
          value: location!,
        ),
      );
    }

    addColumn(
      _MetaColumn(
        icon: LucideIcons.calendar,
        label: 'Connected On',
        value: connectedOn ?? '—',
      ),
    );

    addColumn(
      _MetaColumn(
        icon: LucideIcons.refreshCw,
        label: 'Sync Status',
        value: syncStatus,
        valueColor: inSync ? AppColors.success : AppColors.warning,
        showLiveDot: inSync,
      ),
    );

    return Row(children: columns);
  }
}

class _MetaColumn extends StatelessWidget {
  const _MetaColumn({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.showLiveDot = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final bool showLiveDot;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.success),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (showLiveDot) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: valueColor ?? AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VerticalRule extends StatelessWidget {
  const _VerticalRule({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return VerticalDivider(
      width: 24,
      thickness: 1,
      color: color,
    );
  }
}

class _IntegrationActionChip extends StatelessWidget {
  const _IntegrationActionChip({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.destructive = false,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool destructive;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final foreground = destructive ? AppColors.error : AppColors.primary;
    final border = destructive
        ? AppColors.error.withValues(alpha: 0.35)
        : AppColors.divider;
    final background = destructive ? AppColors.dangerSoft : AppColors.surface;

    final button = OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        side: BorderSide(color: border),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      icon: loading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, size: 18),
      label: Text(loading ? '$label…' : label),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip, child: button);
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
          radius: 14,
          backgroundColor: AppColors.primary.withValues(alpha: 0.12),
          child: Text(
            '$number',
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
      ],
    );
  }
}
