import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_lock_repository.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appLockRepositoryProvider = FutureProvider<AppLockRepository>((ref) async {
  final storage = await ref.watch(storageServiceProvider.future);
  final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
  return AppLockRepository(storage, businessId);
});
