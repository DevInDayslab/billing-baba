import 'dart:async';

import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_local_cache.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_integration_models.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final nazdikwalaIntegrationRepositoryProvider =
    FutureProvider<NazdikwalaIntegrationRepository>((ref) async {
      final api = await ref.watch(apiClientProvider.future);
      return NazdikwalaIntegrationRepository(api.dio);
    });

enum NazdikwalaIntegrationUiPhase { disconnected, pairing, connected }

class NazdikwalaIntegrationState {
  const NazdikwalaIntegrationState({
    this.phase = NazdikwalaIntegrationUiPhase.disconnected,
    this.status,
    this.activeChallenge,
    this.isBusy = false,
    this.isHydrating = false,
    this.errorMessage,
  });

  final NazdikwalaIntegrationUiPhase phase;
  final NazdikwalaIntegrationStatus? status;
  final NazdikwalaLinkChallenge? activeChallenge;
  final bool isBusy;

  /// True while the first remote status load runs after restoring local cache.
  final bool isHydrating;
  final String? errorMessage;

  NazdikwalaIntegrationState copyWith({
    NazdikwalaIntegrationUiPhase? phase,
    NazdikwalaIntegrationStatus? status,
    NazdikwalaLinkChallenge? activeChallenge,
    bool clearChallenge = false,
    bool? isBusy,
    bool? isHydrating,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NazdikwalaIntegrationState(
      phase: phase ?? this.phase,
      status: status ?? this.status,
      activeChallenge: clearChallenge
          ? null
          : (activeChallenge ?? this.activeChallenge),
      isBusy: isBusy ?? this.isBusy,
      isHydrating: isHydrating ?? this.isHydrating,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class NazdikwalaIntegrationNotifier
    extends Notifier<NazdikwalaIntegrationState> {
  static const _pairingPollInterval = Duration(seconds: 3);

  Timer? _pairingPoll;
  Future<void>? _ongoingRefresh;
  int _pairingEpoch = 0;

  bool _pairingCancelled(int epoch) => epoch != _pairingEpoch;

  @override
  NazdikwalaIntegrationState build() {
    ref.onDispose(_stopPairingPoll);
    ref.listen(authProvider, (previous, next) {
      final prevBiz = _businessIdFromSession(previous?.session?.accessToken);
      final nextBiz = _businessIdFromSession(next.session?.accessToken);
      if (prevBiz != nextBiz) {
        state = _initialStateFromCache();
        unawaited(refresh(hydrating: state.isHydrating));
      }
    });
    unawaited(
      Future.microtask(() async {
        if (state.phase == NazdikwalaIntegrationUiPhase.pairing) {
          _startPairingPoll();
        } else {
          await refresh(hydrating: state.isHydrating);
        }
      }),
    );
    return _initialStateFromCache();
  }

  NazdikwalaIntegrationState _initialStateFromCache() {
    final storage = ref.read(storageServiceProvider).asData?.value;
    final businessId = _businessId();
    if (storage == null || businessId == null) {
      return const NazdikwalaIntegrationState();
    }
    final cached = NazdikwalaIntegrationLocalCache.read(storage, businessId);
    if (cached == null || !cached.connected) {
      return const NazdikwalaIntegrationState();
    }
    return NazdikwalaIntegrationState(
      phase: NazdikwalaIntegrationUiPhase.connected,
      status: cached,
      isBusy: true,
      isHydrating: true,
    );
  }

  void _startPairingPoll() {
    if (_pairingPoll != null) return;
    _pairingPoll = Timer.periodic(_pairingPollInterval, (_) {
      unawaited(_pollPairingStatus());
    });
  }

  Future<void> _pollPairingStatus() async {
    await refresh(silent: true);
    if (state.phase == NazdikwalaIntegrationUiPhase.connected) {
      _stopPairingPoll();
      await refresh();
    }
  }

  void _stopPairingPoll() {
    _pairingPoll?.cancel();
    _pairingPoll = null;
  }

  String? _businessIdFromSession(String? token) {
    if (token == null || token.isEmpty) return null;
    return JwtUtils.businessId(token);
  }

  String? _businessId() {
    final token = ref.read(authProvider).session?.accessToken;
    return _businessIdFromSession(token);
  }

  Future<NazdikwalaIntegrationRepository> _repo() =>
      ref.read(nazdikwalaIntegrationRepositoryProvider.future);

  Future<void> _persistStatus(NazdikwalaIntegrationStatus status) async {
    final businessId = _businessId();
    if (businessId == null) return;
    final storage = await ref.read(storageServiceProvider.future);
    await NazdikwalaIntegrationLocalCache.write(storage, businessId, status);
  }

  Future<void> refresh({bool hydrating = false, bool silent = false}) async {
    if (_ongoingRefresh != null) {
      if (silent) return;
      try {
        await _ongoingRefresh;
      } on Object {
        // Surface only from the caller's own attempt below.
      }
    }
    final job = _refreshImpl(hydrating: hydrating, silent: silent);
    _ongoingRefresh = job;
    try {
      await job;
    } finally {
      if (identical(_ongoingRefresh, job)) {
        _ongoingRefresh = null;
      }
    }
  }

  Future<void> _refreshImpl({
    required bool hydrating,
    required bool silent,
  }) async {
    final epoch = _pairingEpoch;
    final markHydrating = hydrating || state.isHydrating;
    if (!silent) {
      state = state.copyWith(
        isBusy: true,
        isHydrating: markHydrating,
        clearError: true,
      );
    }
    try {
      final repo = await _repo();
      final status = await repo.getStatus();
      if (_pairingCancelled(epoch)) return;
      final pairing = state.phase == NazdikwalaIntegrationUiPhase.pairing;
      final phase = status.connected
          ? NazdikwalaIntegrationUiPhase.connected
          : pairing
          ? NazdikwalaIntegrationUiPhase.pairing
          : NazdikwalaIntegrationUiPhase.disconnected;
      if (status.connected) {
        _stopPairingPoll();
        await _persistStatus(status);
      } else if (!pairing) {
        final businessId = _businessId();
        if (businessId != null) {
          final storage = await ref.read(storageServiceProvider.future);
          await NazdikwalaIntegrationLocalCache.clear(storage, businessId);
        }
      }
      state = state.copyWith(
        phase: phase,
        status: status,
        isBusy: false,
        isHydrating: false,
        clearError: true,
        clearChallenge: status.connected || !pairing,
      );
    } on Object catch (e) {
      if (silent) return;
      if (state.phase == NazdikwalaIntegrationUiPhase.connected &&
          state.status?.connected == true) {
        state = state.copyWith(isBusy: false, isHydrating: false);
        return;
      }
      state = state.copyWith(
        isBusy: false,
        isHydrating: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> startPairing() async {
    final businessId = _businessId();
    if (businessId == null) {
      state = state.copyWith(
        errorMessage: 'Select a business before connecting Nazdikwala.',
      );
      return;
    }
    final epoch = _pairingEpoch;
    state = state.copyWith(isBusy: true, clearError: true, isHydrating: false);
    try {
      final repo = await _repo();
      final challenge = await repo.initiateLink(businessId: businessId);
      if (_pairingCancelled(epoch)) return;
      state = state.copyWith(
        phase: NazdikwalaIntegrationUiPhase.pairing,
        activeChallenge: challenge,
        isBusy: false,
      );
      _startPairingPoll();
    } on Object catch (e) {
      if (_pairingCancelled(epoch)) return;
      state = state.copyWith(
        isBusy: false,
        errorMessage: _mapError(e),
      );
    }
  }

  void cancelPairing() {
    _pairingEpoch++;
    _stopPairingPoll();
    state = state.copyWith(
      phase: NazdikwalaIntegrationUiPhase.disconnected,
      clearChallenge: true,
      clearError: true,
      isHydrating: false,
      isBusy: false,
    );
  }

  Future<void> disconnect() async {
    state = state.copyWith(isBusy: true, clearError: true);
    await _applyDisconnectedLocal();
    try {
      final repo = await _repo();
      await repo.disconnect();
      state = state.copyWith(isBusy: false);
      await refresh(silent: true);
    } on DioException catch (e) {
      if (_disconnectTreatedAsSuccess(e)) {
        await _applyDisconnectedLocal();
        await refresh();
        return;
      }
      state = state.copyWith(isBusy: false, errorMessage: _mapError(e));
      await refresh(silent: true);
    } on Object catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: _mapError(e));
      await refresh(silent: true);
    }
  }

  bool _disconnectTreatedAsSuccess(DioException e) {
    final status = e.response?.statusCode;
    if (status == 404) return true;
    final data = e.response?.data;
    if (data is Map) {
      final error = data['error'];
      if (error is Map) {
        final code = error['code']?.toString() ?? '';
        if (code == 'INTEGRATION_INVALID_STATE') return true;
      }
    }
    final message = e.message?.toLowerCase() ?? '';
    return message.contains('not connected');
  }

  Future<void> _applyDisconnectedLocal() async {
    final businessId = _businessId();
    if (businessId != null) {
      final storage = await ref.read(storageServiceProvider.future);
      await NazdikwalaIntegrationLocalCache.clear(storage, businessId);
    }
    state = state.copyWith(
      phase: NazdikwalaIntegrationUiPhase.disconnected,
      clearChallenge: true,
      isHydrating: false,
    );
  }

  Future<void> resync() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final repo = await _repo();
      final status = await repo.resync();
      await _persistStatus(status);
      state = state.copyWith(
        phase: NazdikwalaIntegrationUiPhase.connected,
        status: status,
        isBusy: false,
        isHydrating: false,
        clearError: true,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        await refresh();
        return;
      }
      state = state.copyWith(isBusy: false, errorMessage: _mapError(e));
    } on Object catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: _mapError(e));
    }
  }

  Future<void> setOrderPopupsEnabled(bool enabled) async {
    final current = state.status;
    if (current == null || !current.connected) return;
    if (current.orderPopupsEnabled == enabled) return;

    final previous = current.orderPopupsEnabled;
    final optimistic = current.copyWith(orderPopupsEnabled: enabled);
    state = state.copyWith(status: optimistic, clearError: true);
    unawaited(_persistStatus(optimistic));

    try {
      final repo = await _repo();
      final confirmed = await repo.patchOrderPopupsEnabled(enabled: enabled);
      if (confirmed != enabled) {
        final reconciled = optimistic.copyWith(orderPopupsEnabled: confirmed);
        state = state.copyWith(status: reconciled);
        unawaited(_persistStatus(reconciled));
      }
    } on Object catch (e) {
      state = state.copyWith(
        status: current.copyWith(orderPopupsEnabled: previous),
        errorMessage: _mapError(e),
      );
      unawaited(_persistStatus(current));
    }
  }

  Future<void> reconnect() async {
    final vendorId = state.status?.nazdikwalaVendorId;
    if (vendorId == null || vendorId.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Cannot reconnect until a vendor link exists.',
      );
      return;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final repo = await _repo();
      await repo.reconnect(nazdikwalaVendorId: vendorId);
      await refresh();
    } on Object catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: _mapError(e));
    }
  }

  String _mapError(Object e) {
    final text = e.toString();
    if (text.contains('403')) {
      return 'Only business owners or managers can manage this integration.';
    }
    if (text.contains('409')) {
      return 'This business is already connected or the challenge was used.';
    }
    return text.replaceFirst('Exception: ', '');
  }
}

final nazdikwalaIntegrationProvider =
    NotifierProvider<NazdikwalaIntegrationNotifier, NazdikwalaIntegrationState>(
      NazdikwalaIntegrationNotifier.new,
    );
