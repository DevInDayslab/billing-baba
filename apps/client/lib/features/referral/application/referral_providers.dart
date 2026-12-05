import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/referral/data/referral_api.dart';
import 'package:billing_baba/features/referral/domain/referral_overview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final referralApiProvider = FutureProvider<ReferralApi>((ref) async {
  final client = await ref.watch(apiClientProvider.future);
  return ReferralApi(client.dio);
});

/// Own code, stats and history. Needs the network; the page shows a retry.
final FutureProvider<ReferralOverview> referralOverviewProvider =
    FutureProvider.autoDispose<ReferralOverview>((ref) async {
      final api = await ref.watch(referralApiProvider.future);
      return api.fetchOverview();
    });

/// Applies a friend's code, then refreshes the overview so the entry box hides.
Future<void> applyReferralCode(WidgetRef ref, String code) async {
  final api = await ref.read(referralApiProvider.future);
  await api.applyCode(code.trim());
  ref.invalidate(referralOverviewProvider);
}
