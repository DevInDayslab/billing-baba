import 'dart:async';
import 'dart:typed_data';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/utils/business_open_debug_log.dart';
import 'package:billing_baba/core/network/api_validation_exception.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/data/business_branding_repository.dart';
import 'package:billing_baba/features/bank_accounts/application/bank_account_providers.dart';
import 'package:billing_baba/features/business/models/business_model.dart';
import 'package:billing_baba/features/business/models/create_business_input.dart';
import 'package:billing_baba/features/business/utils/create_business_error_messages.dart';
import 'package:billing_baba/features/business/utils/create_business_validator.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'create_business_controller.g.dart';

class CreateBusinessFormState {
  const CreateBusinessFormState({
    this.isSubmitting = false,
    this.submitProgress = 0,
    this.submitStage,
    this.submitSucceeded = false,
    this.fieldErrors = const {},
    this.generalError,
    this.showErrorDialog = false,
  });

  final bool isSubmitting;
  final int submitProgress;
  final String? submitStage;
  final bool submitSucceeded;
  final Map<String, String> fieldErrors;
  final String? generalError;
  final bool showErrorDialog;

  String? errorFor(String field) => fieldErrors[field];

  CreateBusinessFormState copyWith({
    bool? isSubmitting,
    int? submitProgress,
    String? submitStage,
    bool? submitSucceeded,
    Map<String, String>? fieldErrors,
    String? generalError,
    bool? showErrorDialog,
    bool clearFieldErrors = false,
    bool clearGeneralError = false,
    bool clearErrorDialog = false,
    bool clearSubmitFeedback = false,
  }) {
    return CreateBusinessFormState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submitProgress: clearSubmitFeedback
          ? 0
          : submitProgress ?? this.submitProgress,
      submitStage: clearSubmitFeedback ? null : submitStage ?? this.submitStage,
      submitSucceeded:
          !clearSubmitFeedback && (submitSucceeded ?? this.submitSucceeded),
      fieldErrors: clearFieldErrors
          ? const {}
          : fieldErrors ?? this.fieldErrors,
      generalError: clearGeneralError
          ? null
          : generalError ?? this.generalError,
      showErrorDialog:
          !clearErrorDialog && (showErrorDialog ?? this.showErrorDialog),
    );
  }
}

@riverpod
class CreateBusinessForm extends _$CreateBusinessForm {
  @override
  CreateBusinessFormState build() => const CreateBusinessFormState();

  void clearErrors() {
    state = state.copyWith(
      clearFieldErrors: true,
      clearGeneralError: true,
      clearErrorDialog: true,
    );
  }

  void acknowledgeErrorDialog() {
    state = state.copyWith(clearErrorDialog: true);
  }

  void _failSubmit(Object error, {Map<String, String>? fieldErrors}) {
    final message = CreateBusinessErrorMessages.fromError(error);
    state = state.copyWith(
      isSubmitting: false,
      clearSubmitFeedback: true,
      fieldErrors: fieldErrors ?? const {},
      generalError: fieldErrors == null || fieldErrors.isEmpty ? message : null,
      showErrorDialog: fieldErrors == null || fieldErrors.isEmpty,
    );
  }

  void _reportProgress(int progress, String message) {
    state = state.copyWith(
      submitProgress: progress.clamp(0, 100),
      submitStage: message,
    );
  }

  Future<BusinessModel?> submit(
    CreateBusinessInput input, {
    Uint8List? logoBytes,
    String? logoMimeType,
    Uint8List? signatureBytes,
    String? signatureMimeType,
    Uint8List? upiQrBytes,
    String? upiQrMimeType,
  }) async {
    if (state.isSubmitting) return null;

    final entitlements = ref.read(accountEntitlementsProvider);
    final ownedBusinesses = ref.read(authProvider).session?.businesses;
    final clientErrors = CreateBusinessValidator.validate(
      input,
      entitlements: entitlements,
      ownedBusinesses: ownedBusinesses,
    );
    if (clientErrors.isNotEmpty) {
      state = state.copyWith(
        fieldErrors: clientErrors,
        clearGeneralError: true,
        clearErrorDialog: true,
      );
      return null;
    }

    state = state.copyWith(
      isSubmitting: true,
      submitProgress: 2,
      submitStage: 'Validating details…',
      clearFieldErrors: true,
      clearGeneralError: true,
      clearErrorDialog: true,
      submitSucceeded: false,
    );

    try {
      final created = await ref
          .read(businessListProvider.notifier)
          .createBusiness(
            input.toRequest(),
            onProgress: ({required progress, required message}) {
              scheduleMicrotask(() {
                if (!ref.mounted) return;
                _reportProgress(progress, message);
              });
            },
          );

      var progress = 84;
      if (logoBytes != null && logoMimeType != null) {
        _reportProgress(progress, 'Uploading logo…');
        try {
          final api = await ref.read(apiClientProvider.future);
          await BusinessBrandingRepository(api.dio).uploadLogo(
            bytes: logoBytes,
            mimeType: logoMimeType,
          );
        } on Object {
          // Business is created; logo can be added later in profile.
        }
        progress = 92;
      }

      if (signatureBytes != null && signatureMimeType != null) {
        _reportProgress(progress, 'Uploading signature…');
        try {
          final api = await ref.read(apiClientProvider.future);
          await BusinessBrandingRepository(api.dio).uploadSignature(
            bytes: signatureBytes,
            mimeType: signatureMimeType,
          );
        } on Object {
          // Business is created; signature can be added later in profile.
        }
        progress = 90;
      }

      if (upiQrBytes != null && upiQrMimeType != null) {
        _reportProgress(progress, 'Uploading UPI QR…');
        try {
          final api = await ref.read(apiClientProvider.future);
          await BusinessBrandingRepository(api.dio).uploadUpiQr(
            bytes: upiQrBytes,
            mimeType: upiQrMimeType,
          );
        } on Object {
          // Business is created; UPI QR can be added later in profile.
        }
        progress = 94;
      }

      final bankBody = input.bankDetails.toCreateBankBody(
        fallbackDisplayName: created.name,
      );
      if (bankBody != null) {
        _reportProgress(progress, 'Saving bank details…');
        try {
          final remote = await ref.read(bankAccountRemoteProvider.future);
          await remote.createBank(bankBody);
        } on Object {
          // Business is created; bank account can be added later.
        }
      }

      state = state.copyWith(
        isSubmitting: false,
        submitProgress: 100,
        submitStage: '${created.name} is ready to use.',
        submitSucceeded: true,
      );
      if (input.toRequest().gstin?.trim().isNotEmpty == true) {
        await ref.read(accountEntitlementsProvider.notifier).refresh();
      }
      return created;
    } on ApiValidationException catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        clearSubmitFeedback: true,
        fieldErrors: e.fieldErrors,
        clearGeneralError: true,
        clearErrorDialog: true,
      );
      return null;
    } on BusinessOfflineException catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        clearSubmitFeedback: true,
        generalError: CreateBusinessErrorMessages.fromError(e),
        showErrorDialog: false,
      );
      return null;
    } on BusinessSelectionFailed catch (e) {
      _failSubmit(e);
      return null;
    } on DioException catch (e) {
      final validation = ApiErrorParser.parseValidation(e);
      if (validation != null) {
        state = state.copyWith(
          isSubmitting: false,
          clearSubmitFeedback: true,
          fieldErrors: validation.fieldErrors,
          clearGeneralError: true,
          clearErrorDialog: true,
        );
        return null;
      }
      _failSubmit(e);
      return null;
    } on Object catch (e, stackTrace) {
      BusinessOpenDebugLog.step('createBusiness', 'failed ($e)\n$stackTrace');
      _failSubmit(e);
      return null;
    }
  }
}
