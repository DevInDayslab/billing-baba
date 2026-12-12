import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/drive/application/drive_upload_queue.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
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

/// Every folder and file of the business's Drive.
final FutureProvider<DriveLibrary> driveTreeProvider =
    FutureProvider.autoDispose<DriveLibrary>((ref) async {
      final api = await ref.watch(driveApiProvider.future);
      return api.tree();
    });

/// Lives outside the screen, so leaving Drive does not stop an upload.
final driveUploadQueueProvider = Provider<DriveUploadQueue>((ref) {
  Future<DriveApi> api() => ref.read(driveApiProvider.future);
  final queue = DriveUploadQueue(
    createFolder: (name, parentId, id) async =>
        (await (await api()).createFolder(name, parentId, id: id)).id,
    upload: (path, name, folderId, onProgress, cancel, id) async {
      await (await api()).upload(
        path: path,
        name: name,
        mimeType: driveMimeType(name),
        folderId: folderId,
        id: id,
        cancel: cancel,
        onProgress: (sent, total) {
          if (total > 0) onProgress(sent / total);
        },
      );
    },
  );
  ref.onDispose(queue.close);
  return queue;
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
    ..invalidate(driveTreeProvider)
    ..invalidate(driveMeProvider);
}
