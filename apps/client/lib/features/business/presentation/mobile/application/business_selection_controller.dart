import 'dart:async';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/business_selection_retry_guard.dart';
import 'package:billing_baba/core/providers/business_scope_invalidation.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/utils/business_open_debug_log.dart';
import 'package:billing_baba/features/collaboration/application/collaboration_repository_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// UI state for the mobile business selection flow.
class MobileBusinessSelectionState {
  const MobileBusinessSelectionState({
    this.selectedId,
    this.isOpening = false,
  });

  final String? selectedId;
  final bool isOpening;

  bool get canContinue => selectedId != null && !isOpening;

  MobileBusinessSelectionState copyWith({
    String? selectedId,
    bool? isOpening,
    bool clearSelection = false,
  }) {
    return MobileBusinessSelectionState(
      selectedId: clearSelection ? null : (selectedId ?? this.selectedId),
      isOpening: isOpening ?? this.isOpening,
    );
  }
}

/// Mobile company picker. Owned companies come from the local cache first so
/// the list can accept taps immediately. Shared companies are merged after the
/// first frame — they must not keep the screen on a blocking loader.
class MobileBusinessPicker extends AsyncNotifier<List<CompanyListEntry>> {
  var _generation = 0;

  @override
  Future<List<CompanyListEntry>> build() async {
    final generation = ++_generation;
    final owned = await _loadOwned();
    unawaited(_syncLatest(generation));
    return owned;
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    await _syncLatest(generation, replaceImmediately: true);
  }

  /// Shows [id] as pending deletion before the server confirms it. Returns a
  /// callback that puts the row back if the request fails.
  void Function() markPendingDeletion(String id) {
    final previous = state.asData?.value
        .where((entry) => entry.id == id)
        .firstOrNull;
    if (previous == null) return () {};

    void replace(CompanyListEntry replacement) {
      final current = state.asData?.value;
      if (!ref.mounted || current == null) return;
      // An in-flight sync started earlier must not overwrite this change.
      _generation++;
      state = AsyncData([
        for (final entry in current) entry.id == id ? replacement : entry,
      ]);
    }

    replace(
      previous.copyWith(
        scheduledDeletionAt: DateTime.now().add(const Duration(days: 30)),
      ),
    );
    return () => replace(previous);
  }

  /// Cache paints first. Owned companies and shared companies then refresh
  /// together so logos, deletions, and invites land on the first open.
  Future<void> _syncLatest(
    int generation, {
    bool replaceImmediately = false,
  }) async {
    if (replaceImmediately) {
      final cached = state.asData?.value
          .where((entry) => entry.relationship.isOwner)
          .toList();
      if (cached != null && cached.isNotEmpty && ref.mounted) {
        state = AsyncData(cached);
      }
    }

    List<CompanyListEntry>? remoteOwned;
    List<CompanyListEntry>? remoteShared;

    void publish() {
      if (!ref.mounted || generation != _generation) return;
      final current = state.asData?.value ?? const <CompanyListEntry>[];
      final owned =
          remoteOwned ??
          current.where((entry) => entry.relationship.isOwner).toList();
      final shared =
          remoteShared ??
          current.where((entry) => !entry.relationship.isOwner).toList();
      state = AsyncData([...owned, ...shared]);
    }

    await Future.wait([
      () async {
        try {
          remoteOwned = await _loadOwned(forceRefresh: true);
          publish();
        } on Object {
          // Keep the cached owned list when the network is unavailable.
        }
      }(),
      () async {
        remoteShared = await _loadShared();
        publish();
      }(),
    ]);
  }

  Future<List<CompanyListEntry>> _loadOwned({bool forceRefresh = false}) async {
    final service = await ref.read(businessServiceProvider.future);
    final owned = await service.fetchBusinesses(forceRefresh: forceRefresh);
    return owned
        .map(CompanyListEntry.fromBusinessModel)
        .map(
          (entry) => entry.copyWith(relationship: CompanyRelationship.owner),
        )
        .toList();
  }

  Future<List<CompanyListEntry>> _loadShared() async {
    try {
      return await ref.read(collaborationRepositoryProvider).loadCompanies();
    } on Object {
      return const [];
    }
  }
}

final mobileBusinessPickerProvider =
    AsyncNotifierProvider<MobileBusinessPicker, List<CompanyListEntry>>(
      MobileBusinessPicker.new,
    );

final mobileBusinessSelectionProvider =
    NotifierProvider<
      MobileBusinessSelectionNotifier,
      MobileBusinessSelectionState
    >(
      MobileBusinessSelectionNotifier.new,
    );

/// Selection + open-company orchestration for the mobile business picker.
class MobileBusinessSelectionNotifier
    extends Notifier<MobileBusinessSelectionState> {
  @override
  MobileBusinessSelectionState build() {
    // Listen only. Watching the list re-runs build and wipes [state], so a
    // tap made while shared companies are still loading is discarded.
    ref.listen(mobileBusinessPickerProvider, (_, next) {
      final entries = next.asData?.value;
      if (entries != null) {
        unawaited(Future(() => _applyInitialSelection(entries)));
      }
    });

    final entries = ref.read(mobileBusinessPickerProvider).asData?.value;
    if (entries != null) {
      unawaited(Future(() => _applyInitialSelection(entries)));
    }

    return const MobileBusinessSelectionState();
  }

  void _applyInitialSelection(List<CompanyListEntry> entries) {
    if (!ref.mounted) return;
    seedInitialSelection(entries);
  }

  void reset() => state = const MobileBusinessSelectionState();

  void seedInitialSelection(List<CompanyListEntry> entries) {
    if (state.selectedId != null) return;

    final openable = entries.where(_isOpenable).toList();
    if (openable.isEmpty) return;

    final current = openable.where((e) => e.isCurrent).firstOrNull;
    if (current != null) {
      state = state.copyWith(selectedId: current.id);
      return;
    }

    if (openable.length == 1) {
      state = state.copyWith(selectedId: openable.first.id);
    }
  }

  void select(String? id) {
    if (state.isOpening) return;
    state = state.copyWith(selectedId: id);
  }

  CompanyListEntry? selectedEntry(List<CompanyListEntry> entries) {
    final id = state.selectedId;
    if (id == null) return null;
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  Future<String?> openSelectedCompany(List<CompanyListEntry> entries) async {
    final entry = selectedEntry(entries);
    if (entry == null) {
      return 'Select a business to continue.';
    }
    if (!_isOpenable(entry)) {
      return 'This business cannot be opened yet.';
    }

    if (ref.read(businessSessionLoadingProvider) != null) {
      return null;
    }

    state = state.copyWith(isOpening: true);
    BusinessSelectionRetryGuard.reset();
    try {
      BusinessOpenDebugLog.step('mobile-ui', 'calling openCompany');
      final sessionService = await readCompanySessionService(ref);
      await sessionService.openCompany(entry);
      BusinessOpenDebugLog.step('mobile-ui', 'openCompany returned');

      final auth = ref.read(authProvider);
      final session = ref.read(companySessionProvider);
      if (auth.status != AuthStatus.authenticated || session == null) {
        return 'Could not open company. Please try again.';
      }

      ref.invalidate(companyDirectoryProvider);
      return null;
    } on CompanySessionOpenBlocked catch (error) {
      return error.message;
    } on BusinessSelectionFailed catch (error) {
      return error.message;
    } on BusinessServerUnavailable catch (error) {
      return error.toString();
    } on Object catch (error) {
      return error is DioException
          ? ApiErrorParser.userFacingMessage(error)
          : 'Could not open company. Please try again.';
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isOpening: false);
      }
    }
  }

  bool _isOpenable(CompanyListEntry entry) {
    return !entry.relationship.isPending && !entry.relationship.isExpired;
  }
}
