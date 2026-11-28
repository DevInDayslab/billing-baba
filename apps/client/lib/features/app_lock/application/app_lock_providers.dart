import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_lock_repository.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/services/otp_service.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appLockRepositoryProvider = FutureProvider<AppLockRepository>((
  ref,
) async {
  final businessId = ref.watch(
    currentBusinessProvider.select((business) => business?.id ?? ''),
  );
  final storage = await ref.watch(storageServiceProvider.future);
  return AppLockRepository(storage, businessId);
});

/// OTP sender used to reset a forgotten passcode.
final appPasscodeOtpServiceProvider = Provider<OtpService>((ref) {
  return OtpService();
});

/// Registered phone number of the signed-in account (empty when unknown).
final appPasscodeAccountPhoneProvider = Provider<String>((ref) {
  final auth = ref.watch(authProvider);
  final sessionPhone = auth.session?.user.phone ?? '';
  return sessionPhone.isNotEmpty ? sessionPhone : auth.phone;
});
