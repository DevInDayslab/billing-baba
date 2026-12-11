import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/recycle_bin/application/recycle_bin_service.dart';
import 'package:billing_baba/features/recycle_bin/models/recycle_bin_item.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final recycleBinListProvider =
    AsyncNotifierProvider<RecycleBinListNotifier, List<RecycleBinItem>>(
      RecycleBinListNotifier.new,
    );

class RecycleBinListNotifier extends AsyncNotifier<List<RecycleBinItem>> {
  @override
  Future<List<RecycleBinItem>> build() async {
    final businessId = ref.watch(currentBusinessProvider)?.id;
    if (businessId == null) return [];
    final service = await ref.watch(recycleBinServiceProvider.future);
    return service.list(businessId: businessId);
  }

  /// Reloads the list. Keeps showing the current rows while it loads.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  /// Returns an error message, or null on success.
  Future<String?> restore(RecycleBinItem item) {
    return _run(item, (service) => service.restore(item));
  }

  /// Returns an error message, or null on success.
  Future<String?> purge(RecycleBinItem item) {
    return _run(item, (service) => service.purge(item));
  }

  Future<String?> _run(
    RecycleBinItem item,
    Future<void> Function(RecycleBinService service) action,
  ) async {
    try {
      final service = await ref.read(recycleBinServiceProvider.future);
      await action(service);
      // Drop the row immediately; the reload below confirms it.
      final current = state.value;
      if (current != null) {
        state = AsyncData(
          current.where((other) => other.key != item.key).toList(),
        );
      }
      ref.invalidateSelf();
      return null;
    } on Object catch (error) {
      return OfflineUiMessages.messageFor(error);
    }
  }
}
