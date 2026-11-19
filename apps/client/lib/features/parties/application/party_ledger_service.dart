import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/parties/application/party_projection_service.dart';
import 'package:billing_baba/features/parties/utils/party_outstanding_sync.dart';
import 'package:billing_baba/features/parties/data/party_ledger_local_data_source.dart';
import 'package:billing_baba/features/parties/models/party_ledger_model.dart';
import 'package:billing_baba/features/parties/models/party_projection_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'party_ledger_service.g.dart';

class PartyLedgerService {
  PartyLedgerService(this._projection);

  final PartyProjectionService _projection;

  Future<PartyLedgerModel> fetchPartyLedger({
    required String businessId,
    required String partyId,
    PartyLedgerFilter filter = PartyLedgerFilter.all,
  }) {
    return _projection.buildLedger(
      businessId: businessId,
      partyId: partyId,
      filter: filter,
    );
  }

  Future<PartyProjection> fetchProjection({
    required String businessId,
    required String partyId,
    PartyLedgerFilter filter = PartyLedgerFilter.all,
  }) {
    return _projection.buildProjection(
      businessId: businessId,
      partyId: partyId,
      filter: filter,
    );
  }

  void invalidateCache({String? partyId}) {
    _projection.invalidateCache(partyId: partyId);
  }

  Future<Map<String, double>> fetchOutstandingIndex({
    required String businessId,
  }) {
    return _projection.buildOutstandingIndex(businessId: businessId);
  }

  Future<({double receivable, double payable})> fetchOutstandingTotalsAsOf({
    required String businessId,
    required DateTime asOfInclusive,
  }) {
    return _projection.buildOutstandingTotalsAsOf(
      businessId: businessId,
      asOfInclusive: asOfInclusive,
    );
  }
}

@Riverpod(keepAlive: true)
Future<PartyLedgerService> partyLedgerService(Ref ref) async {
  final db = ref.watch(appDatabaseProvider);
  final projection = PartyProjectionService(PartyLedgerLocalDataSource(db));
  ref.onDispose(projection.invalidateCache);
  return PartyLedgerService(projection);
}

@Riverpod(keepAlive: true)
Future<String> partyLedgerBusinessId(Ref ref) async {
  final fromProfile = ref.watch(currentBusinessProvider)?.id.trim();
  if (fromProfile != null && fromProfile.isNotEmpty) {
    return fromProfile;
  }

  final businessService = await ref.watch(businessServiceProvider.future);
  final resolved = await businessService.resolveActiveBusinessId();
  if (resolved != null && resolved.trim().isNotEmpty) {
    return resolved.trim();
  }

  throw StateError('Business must be selected');
}

@Riverpod(keepAlive: true)
class PartyProfileProjection extends _$PartyProfileProjection {
  @override
  Future<PartyProjection> build(String partyId) async {
    await syncPartyLedgerPaymentDocuments(ref);
    final service = await ref.watch(partyLedgerServiceProvider.future);
    final businessId = await ref.watch(partyLedgerBusinessIdProvider.future);
    return service.fetchProjection(
      businessId: businessId,
      partyId: partyId,
    );
  }

  Future<void> refresh() async {
    final service = await ref.read(partyLedgerServiceProvider.future);
    service.invalidateCache(partyId: partyId);
    ref.invalidateSelf();
    await future;
  }
}

@riverpod
class PartyTimeline extends _$PartyTimeline {
  var _refreshGeneration = 0;

  @override
  Future<PartyLedgerModel> build(String partyId) async {
    ref.onDispose(() => _refreshGeneration++);
    await syncPartyLedgerPaymentDocuments(ref);
    final service = await ref.watch(partyLedgerServiceProvider.future);
    final businessId = await ref.watch(partyLedgerBusinessIdProvider.future);
    return service.fetchPartyLedger(
      businessId: businessId,
      partyId: partyId,
    );
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;

    final generation = ++_refreshGeneration;
    state = const AsyncLoading();

    await syncPartyLedgerPaymentDocuments(ref);
    if (!ref.mounted || generation != _refreshGeneration) return;

    final service = await ref.read(partyLedgerServiceProvider.future);
    service.invalidateCache(partyId: partyId);
    if (!ref.mounted || generation != _refreshGeneration) return;

    final businessId = await ref.read(partyLedgerBusinessIdProvider.future);
    if (!ref.mounted || generation != _refreshGeneration) return;

    final next = await AsyncValue.guard(
      () => service.fetchPartyLedger(
        businessId: businessId,
        partyId: partyId,
      ),
    );
    if (!ref.mounted || generation != _refreshGeneration) return;
    state = next;
  }
}

@riverpod
class PartyLedger extends _$PartyLedger {
  var _refreshGeneration = 0;

  @override
  Future<PartyLedgerModel> build(String partyId) async {
    ref.onDispose(() => _refreshGeneration++);
    await syncPartyLedgerPaymentDocuments(ref);
    final service = await ref.watch(partyLedgerServiceProvider.future);
    final businessId = await ref.watch(partyLedgerBusinessIdProvider.future);
    return service.fetchPartyLedger(
      businessId: businessId,
      partyId: partyId,
    );
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;

    final generation = ++_refreshGeneration;
    state = const AsyncLoading();

    await syncPartyLedgerPaymentDocuments(ref);
    if (!ref.mounted || generation != _refreshGeneration) return;

    final service = await ref.read(partyLedgerServiceProvider.future);
    service.invalidateCache(partyId: partyId);
    if (!ref.mounted || generation != _refreshGeneration) return;

    final businessId = await ref.read(partyLedgerBusinessIdProvider.future);
    if (!ref.mounted || generation != _refreshGeneration) return;

    final next = await AsyncValue.guard(
      () => service.fetchPartyLedger(
        businessId: businessId,
        partyId: partyId,
      ),
    );
    if (!ref.mounted || generation != _refreshGeneration) return;
    state = next;
  }
}
