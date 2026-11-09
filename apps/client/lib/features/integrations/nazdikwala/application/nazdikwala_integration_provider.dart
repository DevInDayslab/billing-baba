import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_integration_models.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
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
    this.errorMessage,
  });

  final NazdikwalaIntegrationUiPhase phase;
  final NazdikwalaIntegrationStatus? status;
  final NazdikwalaLinkChallenge? activeChallenge;
  final bool isBusy;
  final String? errorMessage;

  NazdikwalaIntegrationState copyWith({
    NazdikwalaIntegrationUiPhase? phase,
    NazdikwalaIntegrationStatus? status,
    NazdikwalaLinkChallenge? activeChallenge,
    bool clearChallenge = false,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NazdikwalaIntegrationState(
      phase: phase ?? this.phase,
      status: status ?? this.status,
      activeChallenge:
          clearChallenge ? null : (activeChallenge ?? this.activeChallenge),
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class NazdikwalaIntegrationNotifier
    extends Notifier<NazdikwalaIntegrationState> {
  @override
  NazdikwalaIntegrationState build() {
    Future.microtask(() async {
      if (state.phase != NazdikwalaIntegrationUiPhase.pairing) {
        await refresh();
      }
    });
    return const NazdikwalaIntegrationState();
  }

  String? _businessId() {
    final token = ref.read(authProvider).session?.accessToken;
    if (token == null || token.isEmpty) return null;
    return JwtUtils.businessId(token);
  }

  Future<NazdikwalaIntegrationRepository> _repo() =>
      ref.read(nazdikwalaIntegrationRepositoryProvider.future);

  Future<void> refresh() async {
    try {
      final repo = await _repo();
      final status = await repo.getStatus();
      final phase = status.connected
          ? NazdikwalaIntegrationUiPhase.connected
          : NazdikwalaIntegrationUiPhase.disconnected;
      state = state.copyWith(
        phase: phase,
        status: status,
        isBusy: false,
        clearError: true,
        clearChallenge:
            !status.connected && state.phase != NazdikwalaIntegrationUiPhase.pairing,
      );
    } on Object catch (e) {
      state = state.copyWith(
        isBusy: false,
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
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final repo = await _repo();
      final challenge = await repo.initiateLink(businessId: businessId);
      state = state.copyWith(
        phase: NazdikwalaIntegrationUiPhase.pairing,
        activeChallenge: challenge,
        isBusy: false,
      );
    } on Object catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _mapError(e),
      );
    }
  }

  void cancelPairing() {
    state = state.copyWith(
      phase: NazdikwalaIntegrationUiPhase.disconnected,
      clearChallenge: true,
      clearError: true,
    );
  }

  Future<void> disconnect() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final repo = await _repo();
      await repo.disconnect();
      await refresh();
    } on Object catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: _mapError(e));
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
