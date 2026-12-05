import 'package:flutter_riverpod/flutter_riverpod.dart';

enum CompanyBackupPhase { idle, syncing, succeeded, failed }

class CompanyBackupUiState {
  const CompanyBackupUiState({
    required this.phase,
    this.completedAt,
  });

  const CompanyBackupUiState.idle() : this(phase: CompanyBackupPhase.idle);

  final CompanyBackupPhase phase;
  final DateTime? completedAt;

  bool get isSyncing => phase == CompanyBackupPhase.syncing;
}

class CompanyListBackupNotifier
    extends Notifier<Map<String, CompanyBackupUiState>> {
  @override
  Map<String, CompanyBackupUiState> build() => {};

  CompanyBackupUiState stateFor(String companyId) =>
      state[companyId] ?? const CompanyBackupUiState.idle();

  bool isSyncing(String companyId) => stateFor(companyId).isSyncing;

  void setSyncing(String companyId) {
    state = {
      ...state,
      companyId: const CompanyBackupUiState(phase: CompanyBackupPhase.syncing),
    };
  }

  void setSucceeded(String companyId, DateTime completedAt) {
    state = {
      ...state,
      companyId: CompanyBackupUiState(
        phase: CompanyBackupPhase.succeeded,
        completedAt: completedAt,
      ),
    };
  }

  void setFailed(String companyId) {
    state = {
      ...state,
      companyId: const CompanyBackupUiState(phase: CompanyBackupPhase.failed),
    };
  }

  void clear(String companyId) {
    if (!state.containsKey(companyId)) return;
    final next = Map<String, CompanyBackupUiState>.from(state);
    next.remove(companyId);
    state = next;
  }
}

final companyListBackupProvider =
    NotifierProvider<
      CompanyListBackupNotifier,
      Map<String, CompanyBackupUiState>
    >(
      CompanyListBackupNotifier.new,
    );
