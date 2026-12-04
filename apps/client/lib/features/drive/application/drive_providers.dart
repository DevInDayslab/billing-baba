import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final driveApiProvider = FutureProvider<DriveApi>((ref) async {
  final client = await ref.watch(apiClientProvider.future);
  return DriveApi(client.dio);
});

/// Plan and access of the current person for the open business.
final FutureProvider<DriveMe> driveMeProvider =
    FutureProvider.autoDispose<DriveMe>((ref) async {
      final api = await ref.watch(driveApiProvider.future);
      return api.me();
    });

final FutureProvider<DriveUsage> driveUsageProvider =
    FutureProvider.autoDispose<DriveUsage>((ref) async {
      final api = await ref.watch(driveApiProvider.future);
      return api.usage();
    });

/// Files matching the search text (empty = newest files).
final driveFilesProvider = FutureProvider.autoDispose
    .family<List<DriveFile>, String>((ref, query) async {
      final api = await ref.watch(driveApiProvider.future);
      return api.list(q: query);
    });

/// Members the owner can give Drive access to.
final FutureProvider<List<DriveMember>> driveMembersProvider =
    FutureProvider.autoDispose<List<DriveMember>>((ref) async {
      final api = await ref.watch(driveApiProvider.future);
      return api.members();
    });

/// Reloads everything the Drive screen shows (after upload or delete).
void refreshDrive(WidgetRef ref) {
  ref
    ..invalidate(driveUsageProvider)
    ..invalidate(driveFilesProvider)
    ..invalidate(driveMeProvider);
}
