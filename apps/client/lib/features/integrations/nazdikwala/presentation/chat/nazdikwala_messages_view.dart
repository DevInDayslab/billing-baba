import 'dart:async';

import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_chat_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_chat_list.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_chat_panel.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_chat_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Customer chats of the linked Nazdik Wala shop, laid out like its vendor web.
class NazdikwalaMessagesView extends ConsumerStatefulWidget {
  const NazdikwalaMessagesView({super.key});

  @override
  ConsumerState<NazdikwalaMessagesView> createState() =>
      _NazdikwalaMessagesViewState();
}

class _NazdikwalaMessagesViewState
    extends ConsumerState<NazdikwalaMessagesView> {
  static const _refreshEvery = Duration(seconds: 4);

  /// Below this width the list and the chat take turns.
  static const _twoPaneWidth = 720.0;

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Only while this screen is up: new messages should appear quickly here.
    _timer = Timer.periodic(_refreshEvery, (_) => _refresh());
    unawaited(Future.microtask(_refresh));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    unawaited(ref.read(nazdikwalaConversationsProvider.notifier).refresh());
    final selected = ref.read(nazdikwalaSelectedConversationProvider);
    if (selected != null &&
        ref.exists(nazdikwalaThreadProvider(selected))) {
      unawaited(
        ref.read(nazdikwalaThreadProvider(selected).notifier).refresh(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final phase = ref.watch(
      nazdikwalaIntegrationProvider.select((s) => s.phase),
    );
    if (phase != NazdikwalaIntegrationUiPhase.connected) {
      return const _ConnectPrompt();
    }
    // Connecting while this screen is open should fill the list at once.
    ref.listen(
      nazdikwalaIntegrationProvider.select((s) => s.status?.integrationId),
      (_, _) => unawaited(Future.microtask(_refresh)),
    );

    final conversations = ref.watch(nazdikwalaConversationsProvider);
    final selected = ref.watch(nazdikwalaSelectedConversationProvider);
    final selection = ref.read(
      nazdikwalaSelectedConversationProvider.notifier,
    );
    final matches = conversations.conversations.where((c) => c.id == selected);
    final listCustomer = matches.isEmpty ? null : matches.first.customer;

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoPanes = constraints.maxWidth >= _twoPaneWidth;
        final list = NazdikwalaChatList(
          state: conversations,
          selectedId: selected,
          onSelect: selection.select,
        );
        final chat = selected == null
            ? const _NoChatSelected()
            : NazdikwalaChatPanel(
                key: ValueKey(selected),
                conversationId: selected,
                listCustomer: listCustomer,
                onBack: twoPanes ? null : () => selection.select(null),
              );

        if (!twoPanes) return selected == null ? list : chat;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: (constraints.maxWidth * 0.3).clamp(300, 360),
              child: list,
            ),
            const VerticalDivider(
              width: 1,
              thickness: 1,
              color: NazdikwalaChatColors.border,
            ),
            Expanded(child: chat),
          ],
        );
      },
    );
  }
}

class _NoChatSelected extends StatelessWidget {
  const _NoChatSelected();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: NazdikwalaChatColors.wallpaper,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.messageCircleMore,
                size: 120,
                color: NazdikwalaChatColors.muted,
              ),
              const SizedBox(height: 20),
              Text(
                'Customer messages',
                style: AppTypography.inter(
                  fontSize: 20,
                  color: NazdikwalaChatColors.emptyTitle,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Select a chat from the list to continue the conversation.',
                textAlign: TextAlign.center,
                style: AppTypography.inter(
                  fontSize: 14,
                  height: 1.45,
                  color: NazdikwalaChatColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectPrompt extends StatelessWidget {
  const _ConnectPrompt();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.messageCircleMore,
              size: 56,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 16),
            Text(
              'Connect Nazdikwala to chat with your marketplace customers.',
              textAlign: TextAlign.center,
              style: AppTypography.inter(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () =>
                  context.push(AppRoutes.settingsIntegrationsNazdikwala),
              icon: const Icon(LucideIcons.link, size: 18),
              label: const Text('Connect Nazdikwala'),
            ),
          ],
        ),
      ),
    );
  }
}
