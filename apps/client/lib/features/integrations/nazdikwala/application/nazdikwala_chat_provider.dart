import 'dart:async';
import 'dart:typed_data';

import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_messaging_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_chat_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final nazdikwalaMessagingRepositoryProvider =
    FutureProvider<NazdikwalaMessagingRepository>((ref) async {
      final api = await ref.watch(apiClientProvider.future);
      return NazdikwalaMessagingRepository(api.dio);
    });

/// The chat open on screen, or the one a notification asked to open.
class NazdikwalaSelectedConversation extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? conversationId) => state = conversationId;
}

final nazdikwalaSelectedConversationProvider =
    NotifierProvider<NazdikwalaSelectedConversation, String?>(
      NazdikwalaSelectedConversation.new,
    );

class NazdikwalaConversationsState {
  const NazdikwalaConversationsState({
    this.conversations = const [],
    this.isLoading = true,
    this.errorMessage,
  });

  final List<NazdikwalaConversation> conversations;
  final bool isLoading;
  final String? errorMessage;

  int get unreadCount => conversations.fold(0, (sum, c) => sum + c.unreadCount);
}

class NazdikwalaConversationsNotifier
    extends Notifier<NazdikwalaConversationsState> {
  bool _inFlight = false;

  @override
  NazdikwalaConversationsState build() {
    // Another company's chats must never linger after a switch or disconnect.
    ref.watch(
      nazdikwalaIntegrationProvider.select(
        (s) => (s.phase, s.status?.integrationId),
      ),
    );
    _inFlight = false;
    return const NazdikwalaConversationsState();
  }

  Future<void> refresh() async {
    final phase = ref.read(nazdikwalaIntegrationProvider).phase;
    if (_inFlight || phase != NazdikwalaIntegrationUiPhase.connected) return;
    _inFlight = true;
    try {
      final repo = await ref.read(nazdikwalaMessagingRepositoryProvider.future);
      final conversations = await repo.listConversations();
      state = NazdikwalaConversationsState(
        conversations: conversations,
        isLoading: false,
      );
    } on Object catch (e) {
      state = NazdikwalaConversationsState(
        conversations: state.conversations,
        isLoading: false,
        errorMessage: nazdikwalaErrorMessage(e),
      );
    } finally {
      _inFlight = false;
    }
  }

  void update(
    String conversationId,
    NazdikwalaConversation Function(NazdikwalaConversation) change,
  ) {
    state = NazdikwalaConversationsState(
      conversations: [
        for (final c in state.conversations)
          if (c.id == conversationId) change(c) else c,
      ],
      isLoading: state.isLoading,
      errorMessage: state.errorMessage,
    );
  }
}

final nazdikwalaConversationsProvider =
    NotifierProvider<
      NazdikwalaConversationsNotifier,
      NazdikwalaConversationsState
    >(
      NazdikwalaConversationsNotifier.new,
    );

class NazdikwalaThreadState {
  const NazdikwalaThreadState({
    this.customer,
    this.messages = const [],
    this.pending = const [],
    this.isLoading = true,
    this.errorMessage,
  });

  final NazdikwalaChatCustomer? customer;
  final List<NazdikwalaChatMessage> messages;

  /// Messages shown while they are being sent.
  final List<NazdikwalaChatMessage> pending;
  final bool isLoading;
  final String? errorMessage;

  List<NazdikwalaChatMessage> get visibleMessages => [...messages, ...pending];

  NazdikwalaThreadState copyWith({
    NazdikwalaChatCustomer? customer,
    List<NazdikwalaChatMessage>? messages,
    List<NazdikwalaChatMessage>? pending,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NazdikwalaThreadState(
      customer: customer ?? this.customer,
      messages: messages ?? this.messages,
      pending: pending ?? this.pending,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class NazdikwalaThreadNotifier extends Notifier<NazdikwalaThreadState> {
  NazdikwalaThreadNotifier(this.conversationId);

  final String conversationId;

  bool _inFlight = false;
  int _revision = 0;
  int _nextLocalId = 0;

  @override
  NazdikwalaThreadState build() {
    Future.microtask(refresh);
    return const NazdikwalaThreadState();
  }

  Future<void> refresh() async {
    if (!ref.mounted || _inFlight) return;
    _inFlight = true;
    final revision = _revision;
    try {
      final repo = await ref.read(nazdikwalaMessagingRepositoryProvider.future);
      final (customer, messages) = await repo.getThread(conversationId);
      if (!ref.mounted) return;
      state = state.copyWith(
        customer: customer,
        // A message sent meanwhile is newer than this answer.
        messages: revision == _revision ? messages : null,
        isLoading: false,
        clearError: true,
      );
      if (messages.any((m) => !m.isFromShop && !m.isRead)) {
        await _markRead(repo);
      }
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: nazdikwalaErrorMessage(e),
      );
    } finally {
      _inFlight = false;
    }
  }

  /// Returns false when the message was not sent.
  Future<bool> send({String? body, Uint8List? image}) async {
    final now = DateTime.now();
    final local = NazdikwalaChatMessage(
      id: 'local-${_nextLocalId++}',
      isFromShop: true,
      body: body ?? '',
      createdAt: now,
      timeLabel: nazdikwalaChatTimeLabel(now),
      pendingImage: image,
    );
    state = state.copyWith(
      pending: [...state.pending, local],
      clearError: true,
    );
    final conversations = ref.read(nazdikwalaConversationsProvider.notifier);
    try {
      final repo = await ref.read(nazdikwalaMessagingRepositoryProvider.future);
      final sent = await repo.sendMessage(
        conversationId,
        body: body,
        image: image,
      );
      conversations.update(
        conversationId,
        (c) => c.copyWith(
          lastMessagePreview: sent.body.isEmpty ? 'Photo' : sent.body,
        ),
      );
      if (!ref.mounted) return true;
      _revision++;
      state = state.copyWith(
        messages: [
          ...state.messages.where((m) => m.id != sent.id),
          sent,
        ],
        pending: state.pending.where((m) => m.id != local.id).toList(),
      );
      return true;
    } on Object catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        pending: state.pending.where((m) => m.id != local.id).toList(),
        errorMessage: nazdikwalaErrorMessage(e),
      );
      return false;
    }
  }

  Future<void> _markRead(NazdikwalaMessagingRepository repo) async {
    final conversations = ref.read(nazdikwalaConversationsProvider.notifier);
    try {
      await repo.markRead(conversationId);
      conversations.update(conversationId, (c) => c.copyWith(unreadCount: 0));
    } on Object {
      // Staff without edit rights can read chats but not mark them read.
    }
  }
}

final nazdikwalaThreadProvider = NotifierProvider.autoDispose
    .family<NazdikwalaThreadNotifier, NazdikwalaThreadState, String>(
      NazdikwalaThreadNotifier.new,
    );

/// An image sent in a chat. Kept once loaded: it never changes.
final nazdikwalaChatImageProvider = FutureProvider.autoDispose
    .family<Uint8List, ({String conversationId, String assetId})>((
      ref,
      key,
    ) async {
      final repo = await ref.read(nazdikwalaMessagingRepositoryProvider.future);
      final bytes = await repo.getMessageImage(key.conversationId, key.assetId);
      ref.keepAlive();
      return bytes;
    });
