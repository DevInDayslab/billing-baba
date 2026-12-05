import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_lock_repository.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/services/otp_service.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Company the signed-in session is scoped to. Known as soon as the session is,
/// well before the company profile has loaded.
String? sessionBusinessId(AuthState auth) {
  if (auth.status != AuthStatus.authenticated) return null;
  return JwtUtils.businessId(auth.session?.accessToken);
}

/// Passcode store of any company, whether or not it is the open one.
final appLockRepositoryFactoryProvider =
    Provider<Future<AppLockRepository> Function(String businessId)>((ref) {
      return (businessId) async => AppLockRepository(
        await ref.read(storageServiceProvider.future),
        businessId,
      );
    });

/// Passcode store of the current company.
final appLockRepositoryProvider = FutureProvider<AppLockRepository>((
  ref,
) async {
  final sessionId = ref.watch(authProvider.select(sessionBusinessId));
  final profileId = ref.watch(
    currentBusinessProvider.select((business) => business?.id ?? ''),
  );
  final storage = await ref.watch(storageServiceProvider.future);
  return AppLockRepository(storage, sessionId ?? profileId);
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
