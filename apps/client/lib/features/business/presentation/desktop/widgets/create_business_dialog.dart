import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/create_business_controller.dart';
import 'package:billing_baba/features/business/models/create_business_input.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_avatar.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_form_fields.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_payment_details_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_signature_upload_field.dart';
import 'package:billing_baba/features/business/utils/business_category_value.dart';
import 'package:billing_baba/features/business/utils/business_type_value.dart';
import 'package:billing_baba/features/parties/application/gstin_verification_error_mapper.dart';
import 'package:billing_baba/features/parties/application/gstin_verification_service.dart';
import 'package:billing_baba/features/parties/models/gstin_verification_response.dart';
import 'package:billing_baba/features/parties/presentation/widgets/gstin_verification_dialogs.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/business/presentation/shared/business_branding_image_pick_crop.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/gst_company_limit.dart';
import 'package:billing_baba/features/licensing/presentation/license_required_ui.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_dialog.dart';
import 'package:billing_baba/shared/media/pick_media_image.dart';
import 'package:billing_baba/shared/utils/gstin_auto_verification.dart';
import 'package:billing_baba/shared/utils/gstin_validator.dart';
import 'package:billing_baba/shared/utils/gstin_verification_autofill.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:billing_baba/shared/widgets/close_form_dialog.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const double _compactBreakpoint = 860;
const double _dialogWideWidth = 1120;
const _cardBorder = Color(0xFFE0E0E0);
const double _logoSize = 120;
const double _mediaColumnWidth = 180;

const Map<String, String> _currencyLabels = {
  'INR': 'INR (₹)',
  'USD': r'USD ($)',
  'EUR': 'EUR (€)',
  'GBP': 'GBP (£)',
  'AED': 'AED',
};

Future<bool?> showCreateBusinessModal(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= 600) {
    final maxWidth = width >= 860
        ? _dialogWideWidth
        : width >= 720
        ? 740.0
        : 560.0;
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: _CreateBusinessSheet(
          isDialog: true,
          maxWidth: maxWidth,
        ),
      ),
    );
  }
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => const _CreateBusinessSheet(isDialog: false),
  );
}

class _CreateBusinessSheet extends ConsumerStatefulWidget {
  const _CreateBusinessSheet({
    required this.isDialog,
    this.maxWidth = _dialogWideWidth,
  });

  final bool isDialog;
  final double maxWidth;

  @override
  ConsumerState<_CreateBusinessSheet> createState() =>
      _CreateBusinessSheetState();
}

class _CreateBusinessSheetState extends ConsumerState<_CreateBusinessSheet> {
  final _formKey = GlobalKey<FormState>();
  final _businessNameController = TextEditingController();
  final _businessNameFocusNode = FocusNode();
  final _ownerNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _gstinController = TextEditingController();
  final _gstinFocusNode = FocusNode();
  final _addressController = TextEditingController();
  final _pincodeController = TextEditingController();
  final _upiIdController = TextEditingController();
  final _bankDisplayNameController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _accountNumberController = TextEditingController();
  final _ifscController = TextEditingController();

  static const _businessTypes = [
    'Retail',
    'Wholesale',
    'Manufacturing',
    'Service',
    'Other',
  ];

  static const _currencies = ['INR', 'USD', 'EUR', 'GBP', 'AED'];

  List<String> _selectedBusinessTypes = [];
  String? _businessCategory;
  String? _state;
  String _currency = 'INR';
  Uint8List? _logoBytes;
  Uint8List? _logoPreviewBytes;
  String? _logoMimeType;
  Uint8List? _signatureBytes;
  Uint8List? _signaturePreviewBytes;
  String? _signatureMimeType;
  Uint8List? _upiQrBytes;
  Uint8List? _upiQrPreviewBytes;
  String? _upiQrMimeType;
  var _prefilled = false;
  Map<String, dynamic>? _initialFormJson;
  var _isVerifyingGstin = false;
  String? _verifiedGstin;
  GstinVerificationResponse? _lastVerificationResponse;
  String? _gstinClientError;
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  @override
  void initState() {
    super.initState();
    _businessNameController.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _focusBusinessNameField(),
    );
  }

  void _focusBusinessNameField() {
    if (!mounted) return;
    _businessNameFocusNode.requestFocus();
    final text = _businessNameController.text;
    _businessNameController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: text.length,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final auth = ref.read(authProvider);
    final phone = auth.session?.user.phone ?? auth.phone;
    if (phone.length >= 10) {
      _phoneController.text = phone.substring(phone.length - 10);
    }
    _initialFormJson = _buildInput().toRequest().toJson();
  }

  bool get _isDirty {
    final initial = _initialFormJson;
    if (initial == null) return false;

    final current = _buildInput().toRequest().toJson();
    if (current.toString() != initial.toString()) return true;

    if (_logoPreviewBytes != null) return true;
    if (_signaturePreviewBytes != null) return true;
    if (_upiQrPreviewBytes != null) return true;

    return false;
  }

  Future<void> _requestClose() async {
    final formState = ref.read(createBusinessFormProvider);
    if (formState.isSubmitting) return;

    if (!_isDirty) {
      if (mounted) Navigator.of(context).pop(false);
      return;
    }

    final discard = await showCloseFormDialog(
      context,
      title: 'Discard business details?',
    );
    if (discard && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _verifyGstin() async {
    if (_isVerifyingGstin) return;

    final gstin = GstinValidator.normalize(_gstinController.text);
    if (!GstinValidator.isValid(gstin)) {
      setState(() => _gstinClientError = 'Please enter a valid GSTIN.');
      _gstinFocusNode.requestFocus();
      return;
    }

    setState(() {
      _isVerifyingGstin = true;
      _gstinClientError = null;
    });
    showGstinVerificationLoadingDialog(context);
    try {
      final service = await ref.read(gstinVerificationServiceProvider.future);
      final response = await service.verify(gstin);
      await hideGstinVerificationLoadingDialog();
      if (!mounted) return;
      if (!gstinFieldMatchesVerified(gstin, _gstinController.text)) return;

      setState(() {
        _verifiedGstin = gstin;
        _lastVerificationResponse = response;
      });

      final useDetails = await showGstinVerificationConfirmationDialog(
        context,
        response.data,
      );
      if (useDetails == true) {
        _applyGstinVerification(response.data);
      }
    } on DioException catch (error) {
      await hideGstinVerificationLoadingDialog();
      if (!mounted) return;
      await showGstinVerificationErrorDialog(
        context,
        message: GstinVerificationErrorMapper.messageFor(error),
      );
    } on Object catch (error) {
      await hideGstinVerificationLoadingDialog();
      if (!mounted) return;
      await showGstinVerificationErrorDialog(
        context,
        message: GstinVerificationErrorMapper.messageFor(error),
      );
    } finally {
      await hideGstinVerificationLoadingDialog();
      if (mounted) {
        setState(() => _isVerifyingGstin = false);
      }
    }
  }

  Future<void> _showStoredGstinVerificationDetails() async {
    final response = _lastVerificationResponse;
    if (response == null) return;

    final useDetails = await showGstinVerificationConfirmationDialog(
      context,
      response.data,
    );
    if (useDetails == true) {
      _applyGstinVerification(response.data);
    }
  }

  void _handleGstinChanged(String value) {
    final normalized = GstinValidator.normalize(value);
    final shouldClearVerified =
        _verifiedGstin != null && normalized != _verifiedGstin;
    if (_gstinClientError != null || shouldClearVerified) {
      setState(() {
        if (_gstinClientError != null) _gstinClientError = null;
        if (shouldClearVerified) {
          _verifiedGstin = null;
          _lastVerificationResponse = null;
        }
      });
    }

    scheduleGstinAutoVerificationIfNeeded(
      state: this,
      rawGstin: value,
      verifiedGstin: _verifiedGstin,
      isVerifying: _isVerifyingGstin,
      verify: _verifyGstin,
    );
  }

  Widget _buildGstinSuffixIcon() {
    const verifiedColor = Color(0xFF2E7D32);
    const iconSize = 40.0;
    final normalized = GstinValidator.normalize(_gstinController.text);
    final isVerified =
        _verifiedGstin != null &&
        normalized.isNotEmpty &&
        normalized == _verifiedGstin;

    if (isVerified) {
      return IconButton(
        onPressed: _isVerifyingGstin
            ? null
            : _showStoredGstinVerificationDetails,
        icon: const Icon(Icons.check_circle, size: 18, color: verifiedColor),
        color: verifiedColor,
        tooltip: 'View GST details',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(
          width: iconSize - 8,
          height: iconSize - 2,
        ),
        visualDensity: VisualDensity.compact,
      );
    }

    return IconButton(
      onPressed: _isVerifyingGstin ? null : _verifyGstin,
      icon: _isVerifyingGstin
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.search, size: 18),
      color: AppColors.textSecondary,
      tooltip: 'Verify GSTIN',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: iconSize - 8,
        height: iconSize - 2,
      ),
      visualDensity: VisualDensity.compact,
    );
  }

  void _applyGstinVerification(GstinDetails data) {
    final businessName = data.tradeName.trim().isNotEmpty
        ? data.tradeName.trim()
        : data.legalName.trim();
    _setControllerIfEmpty(_businessNameController, businessName);
    _setControllerIfEmpty(_ownerNameController, data.legalName);
    _setControllerIfEmpty(_gstinController, data.gstin);
    _setControllerIfEmpty(_addressController, data.address);

    final pincode = GstinVerificationAutofill.extractPincode(data.address);
    if (pincode != null) {
      _setControllerIfEmpty(_pincodeController, pincode);
    }

    final resolvedState = GstinVerificationAutofill.resolveIndianStateName(
      verificationState: data.state,
      gstin: data.gstin,
    );

    final mappedTypes = GstinVerificationAutofill.mapNatureOfBusinessToTypes(
      data.natureOfBusiness,
      _businessTypes,
    );

    setState(() {
      if (_state == null && resolvedState != null) {
        _state = resolvedState;
      }
      if (mappedTypes.isNotEmpty) {
        if (_selectedBusinessTypes.isEmpty) {
          _selectedBusinessTypes = mappedTypes;
        } else {
          final merged = {..._selectedBusinessTypes, ...mappedTypes}.toList();
          _selectedBusinessTypes = _businessTypes
              .where(merged.contains)
              .toList();
        }
      }
    });
  }

  void _setControllerIfEmpty(TextEditingController controller, String value) {
    if (controller.text.trim().isEmpty && value.trim().isNotEmpty) {
      controller.text = value.trim();
    }
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _businessNameFocusNode.dispose();
    _ownerNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _gstinController.dispose();
    _gstinFocusNode.dispose();
    _addressController.dispose();
    _pincodeController.dispose();
    _upiIdController.dispose();
    _bankDisplayNameController.dispose();
    _bankNameController.dispose();
    _accountNumberController.dispose();
    _ifscController.dispose();
    super.dispose();
  }

  CreateBusinessInput _buildInput() {
    return CreateBusinessInput(
      name: _businessNameController.text,
      ownerName: _ownerNameController.text,
      phone: _phoneController.text,
      email: _emailController.text,
      gstin: _gstinController.text,
      businessType: formatBusinessTypes(_selectedBusinessTypes),
      businessCategory: _businessCategory ?? '',
      state: _state ?? '',
      currency: _currency,
      address: _addressController.text,
      pincode: _pincodeController.text,
      upiId: _upiIdController.text,
      bankDetails: CreateBusinessBankDetails(
        displayName: _bankDisplayNameController.text,
        bankName: _bankNameController.text,
        accountNumber: _accountNumberController.text,
        ifsc: _ifscController.text,
      ),
    );
  }

  Future<void> _pickLogo() async {
    final picked = await pickAndPrepareBusinessBrandingImage(context: context);
    if (picked == null || !mounted) return;
    setState(() {
      _logoBytes = picked.bytes;
      _logoPreviewBytes = picked.previewBytes;
      _logoMimeType = picked.mimeType;
    });
  }

  Future<void> _recropLogo() async {
    final source = _logoPreviewBytes;
    if (source == null) return;
    final picked = await recropBusinessBrandingImage(
      context: context,
      sourceBytes: source,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _logoBytes = picked.bytes;
      _logoPreviewBytes = picked.previewBytes;
      _logoMimeType = picked.mimeType;
    });
  }

  Future<void> _pickSignature() async {
    final picked = await pickAndPrepareBusinessBrandingImage(context: context);
    if (picked == null || !mounted) return;
    setState(() {
      _signatureBytes = picked.bytes;
      _signaturePreviewBytes = picked.previewBytes;
      _signatureMimeType = picked.mimeType;
    });
  }

  Future<void> _recropSignature() async {
    final source = _signaturePreviewBytes;
    if (source == null) return;
    final picked = await recropBusinessBrandingImage(
      context: context,
      sourceBytes: source,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _signatureBytes = picked.bytes;
      _signaturePreviewBytes = picked.previewBytes;
      _signatureMimeType = picked.mimeType;
    });
  }

  void _clearSignature() {
    setState(() {
      _signatureBytes = null;
      _signaturePreviewBytes = null;
      _signatureMimeType = null;
    });
  }

  void _clearUpiQr() {
    setState(() {
      _upiQrBytes = null;
      _upiQrPreviewBytes = null;
      _upiQrMimeType = null;
    });
  }

  bool get _hasPaymentDetails {
    return hasBusinessPaymentDetails(
      bank: CreateBusinessBankDetails(
        displayName: _bankDisplayNameController.text,
        bankName: _bankNameController.text,
        accountNumber: _accountNumberController.text,
        ifsc: _ifscController.text,
      ),
      upiId: _upiIdController.text,
      upiQrPreviewBytes: _upiQrPreviewBytes,
      pendingUpiQrBytes: _upiQrBytes,
    );
  }

  Future<void> _openPaymentDetailsDialog() async {
    final formState = ref.read(createBusinessFormProvider);
    final saved = await showBusinessPaymentDetailsDialog(
      context,
      displayNameController: _bankDisplayNameController,
      bankNameController: _bankNameController,
      accountNumberController: _accountNumberController,
      ifscController: _ifscController,
      upiIdController: _upiIdController,
      ifscServerError: formState.errorFor('bank_ifsc'),
      upiIdServerError: formState.errorFor('upi_id'),
      initialUpiQrPreviewBytes: _upiQrPreviewBytes,
      onPickUpiQr: () async {
        final picked = await pickAndPrepareMediaImage(context: context);
        if (picked == null) return null;
        _upiQrBytes = picked.bytes;
        _upiQrPreviewBytes = picked.previewBytes;
        _upiQrMimeType = picked.mimeType;
        return picked.previewBytes;
      },
      onClearUpiQr: _clearUpiQr,
    );
    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    final formState = ref.read(createBusinessFormProvider);
    if (formState.isSubmitting) return;

    ref.read(createBusinessFormProvider.notifier).clearErrors();

    setState(() => _autovalidateMode = AutovalidateMode.always);

    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    if (ref.read(isDemoExperienceProvider)) {
      await showSubscriptionRequiredDialog(context, ref: ref);
      return;
    }

    final created = await ref
        .read(createBusinessFormProvider.notifier)
        .submit(
          _buildInput(),
          logoBytes: _logoBytes,
          logoMimeType: _logoMimeType,
          signatureBytes: _signatureBytes,
          signatureMimeType: _signatureMimeType,
          upiQrBytes: _upiQrBytes,
          upiQrMimeType: _upiQrMimeType,
        );
    if (!mounted) return;

    if (created != null) {
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      ref.invalidate(createBusinessFormProvider);
      Navigator.of(context).pop(true);
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _formKey.currentState?.validate();
    });
  }

  void _showCreateErrorDialog(String message) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Could not create business'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoColumn() {
    final displayName = _businessNameController.text.trim().isNotEmpty
        ? _businessNameController.text
        : 'Business';

    final avatar = _logoPreviewBytes != null
        ? ClipOval(
            child: Image.memory(
              _logoPreviewBytes!,
              width: _logoSize,
              height: _logoSize,
              fit: BoxFit.cover,
            ),
          )
        : BusinessAvatar(
            name: displayName,
            seed: 'new-business',
            diameter: _logoSize,
          );

    return Column(
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Logo',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(width: AppSpacing.xs),
            Tooltip(
              message: 'JPG, PNG or SVG. Max 2MB',
              child: Icon(
                Icons.info_outline,
                size: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            avatar,
            if (_logoPreviewBytes != null)
              Positioned(
                right: -4,
                top: -4,
                child: PopupMenuButton<_CreateLogoMenuAction>(
                  tooltip: 'Edit logo',
                  offset: const Offset(0, 8),
                  onSelected: (action) {
                    switch (action) {
                      case _CreateLogoMenuAction.replace:
                        unawaited(_pickLogo());
                      case _CreateLogoMenuAction.adjust:
                        unawaited(_recropLogo());
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: _CreateLogoMenuAction.replace,
                      child: Text('Replace logo'),
                    ),
                    PopupMenuItem(
                      value: _CreateLogoMenuAction.adjust,
                      child: Text('Adjust crop'),
                    ),
                  ],
                  child: Material(
                    color: AppColors.surface,
                    shape: CircleBorder(side: BorderSide(color: _cardBorder)),
                    elevation: 1,
                    child: const SizedBox(
                      width: 28,
                      height: 28,
                      child: Icon(
                        Icons.edit_outlined,
                        size: 14,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        OutlinedButton.icon(
          onPressed: _pickLogo,
          icon: const Icon(LucideIcons.upload, size: 16),
          label: Text(
            _logoPreviewBytes != null ? 'Replace Logo' : 'Upload Logo',
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.primary),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'JPG, PNG or SVG. Max 2MB',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final formState = ref.watch(createBusinessFormProvider);
    final entitlements = ref.watch(accountEntitlementsProvider);
    final ownedBusinesses = ref.watch(authProvider).session?.businesses;
    final gstLimit = GstCompanyLimit.resolveLimit(entitlements);
    final gstFieldLocked = GstCompanyLimit.isLimitReached(
      entitlements: entitlements,
      ownedBusinesses: ownedBusinesses,
    );

    ref.listen<CreateBusinessFormState>(createBusinessFormProvider, (
      prev,
      next,
    ) {
      if (next.showErrorDialog &&
          (prev == null || !prev.showErrorDialog) &&
          next.generalError != null) {
        final message = next.generalError!;
        if (isSubscriptionRequiredMessage(message)) {
          ref.read(createBusinessFormProvider.notifier).clearErrors();
          unawaited(showSubscriptionRequiredDialog(context, ref: ref));
        } else {
          _showCreateErrorDialog(message);
          ref
              .read(createBusinessFormProvider.notifier)
              .acknowledgeErrorDialog();
        }
      }
    });

    final content = _CreateBusinessFormContent(
      formKey: _formKey,
      autovalidateMode: _autovalidateMode,
      formState: formState,
      logoColumn: _buildLogoColumn(),
      businessNameController: _businessNameController,
      businessNameFocusNode: _businessNameFocusNode,
      ownerNameController: _ownerNameController,
      phoneController: _phoneController,
      emailController: _emailController,
      gstinController: _gstinController,
      gstinFocusNode: _gstinFocusNode,
      gstinSuffixIcon: _buildGstinSuffixIcon(),
      onGstinChanged: _handleGstinChanged,
      addressController: _addressController,
      pincodeController: _pincodeController,
      selectedBusinessTypes: _selectedBusinessTypes,
      businessCategory: _businessCategory,
      state: _state,
      currency: _currency,
      businessTypes: _businessTypes,
      businessCategories: kBusinessCategories,
      states: SaleDropdownOptions.indianStates,
      currencies: _currencies,
      onSelectedBusinessTypesChanged: (value) =>
          setState(() => _selectedBusinessTypes = value),
      onBusinessCategoryChanged: (value) =>
          setState(() => _businessCategory = value),
      onStateChanged: (value) => setState(() => _state = value),
      onCurrencyChanged: (value) {
        if (value != null) setState(() => _currency = value);
      },
      signaturePreviewBytes: _signaturePreviewBytes,
      onPickSignature: _pickSignature,
      onAdjustSignature: _signaturePreviewBytes != null
          ? _recropSignature
          : null,
      hasPaymentDetails: _hasPaymentDetails,
      onOpenPaymentDetails: _openPaymentDetailsDialog,
      onCancel: formState.isSubmitting ? null : _requestClose,
      onSubmit: _submit,
      gstinClientError: _gstinClientError,
      onClearSignature: _signaturePreviewBytes != null ? _clearSignature : null,
      gstinReadOnly: gstFieldLocked,
      gstCompanyLimitHint: gstFieldLocked
          ? GstCompanyLimit.fieldBlockedHint(gstLimit)
          : null,
    );

    final shell = widget.isDialog
        ? Material(
            color: Colors.transparent,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: widget.maxWidth,
                maxHeight: MediaQuery.sizeOf(context).height * 0.9,
              ),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: AppShadows.elevated,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: SingleChildScrollView(child: content),
                  ),
                  if (formState.isSubmitting || formState.submitSucceeded)
                    _CreateBusinessSubmitOverlay(formState: formState),
                ],
              ),
            ),
          )
        : Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              top: AppSpacing.lg,
              bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
            ),
            child: Stack(
              children: [
                SingleChildScrollView(child: content),
                if (formState.isSubmitting || formState.submitSucceeded)
                  _CreateBusinessSubmitOverlay(formState: formState),
              ],
            ),
          );

    return PopScope(
      canPop: !formState.isSubmitting && !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_requestClose());
      },
      child: shell,
    );
  }
}

class _CreateBusinessSubmitOverlay extends StatelessWidget {
  const _CreateBusinessSubmitOverlay({required this.formState});

  final CreateBusinessFormState formState;

  @override
  Widget build(BuildContext context) {
    final succeeded = formState.submitSucceeded;
    final progress = formState.submitProgress.clamp(0, 100);
    final stage = formState.submitStage;

    return Positioned.fill(
      child: AbsorbPointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (succeeded) ...[
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 52,
                        color: AppColors.success,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const Text(
                        'Business created',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ] else ...[
                      Text(
                        '$progress%',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress / 100,
                          minHeight: 6,
                          backgroundColor: AppColors.primary.withValues(
                            alpha: 0.12,
                          ),
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                    if (stage != null && stage.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        stage,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateBusinessFormContent extends StatelessWidget {
  const _CreateBusinessFormContent({
    required this.formKey,
    required this.autovalidateMode,
    required this.formState,
    required this.logoColumn,
    required this.businessNameController,
    required this.businessNameFocusNode,
    required this.ownerNameController,
    required this.phoneController,
    required this.emailController,
    required this.gstinController,
    required this.gstinFocusNode,
    required this.gstinSuffixIcon,
    required this.onGstinChanged,
    required this.addressController,
    required this.pincodeController,
    required this.selectedBusinessTypes,
    required this.businessCategory,
    required this.state,
    required this.currency,
    required this.businessTypes,
    required this.businessCategories,
    required this.states,
    required this.currencies,
    required this.onSelectedBusinessTypesChanged,
    required this.onBusinessCategoryChanged,
    required this.onStateChanged,
    required this.onCurrencyChanged,
    required this.signaturePreviewBytes,
    required this.onPickSignature,
    required this.hasPaymentDetails,
    required this.onOpenPaymentDetails,
    required this.onCancel,
    required this.onSubmit,
    this.gstinClientError,
    this.onClearSignature,
    this.onAdjustSignature,
    this.gstinReadOnly = false,
    this.gstCompanyLimitHint,
  });

  final GlobalKey<FormState> formKey;
  final AutovalidateMode autovalidateMode;
  final CreateBusinessFormState formState;
  final Widget logoColumn;
  final TextEditingController businessNameController;
  final FocusNode businessNameFocusNode;
  final TextEditingController ownerNameController;
  final TextEditingController phoneController;
  final TextEditingController emailController;
  final TextEditingController gstinController;
  final FocusNode gstinFocusNode;
  final Widget gstinSuffixIcon;
  final String? gstinClientError;
  final ValueChanged<String> onGstinChanged;
  final TextEditingController addressController;
  final TextEditingController pincodeController;
  final List<String> selectedBusinessTypes;
  final String? businessCategory;
  final String? state;
  final String currency;
  final List<String> businessTypes;
  final List<String> businessCategories;
  final List<String> states;
  final List<String> currencies;
  final ValueChanged<List<String>> onSelectedBusinessTypesChanged;
  final ValueChanged<String?> onBusinessCategoryChanged;
  final ValueChanged<String?> onStateChanged;
  final ValueChanged<String?> onCurrencyChanged;
  final Uint8List? signaturePreviewBytes;
  final VoidCallback onPickSignature;
  final VoidCallback? onAdjustSignature;
  final VoidCallback? onClearSignature;
  final bool hasPaymentDetails;
  final VoidCallback onOpenPaymentDetails;
  final VoidCallback? onCancel;
  final VoidCallback onSubmit;
  final bool gstinReadOnly;
  final String? gstCompanyLimitHint;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      autovalidateMode: autovalidateMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Create Business',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            "Let's set up your first business.",
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final stacked = constraints.maxWidth < _compactBreakpoint;
                  final details = _buildBusinessDetailsColumn();
                  final more = _buildMoreDetailsColumn();
                  final address = _buildAddressColumn();

                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(child: logoColumn),
                        const SizedBox(height: AppSpacing.lg),
                        details,
                        const SizedBox(height: AppSpacing.lg),
                        more,
                        const SizedBox(height: AppSpacing.lg),
                        address,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: _mediaColumnWidth,
                        child: logoColumn,
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(child: details),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(child: more),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(child: address),
                    ],
                  );
                },
              ),
              if (formState.generalError != null) ...[
                const SizedBox(height: AppSpacing.lg),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.08),
                    borderRadius: AppRadius.smBorder,
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.cloud_off_outlined,
                        size: 18,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          formState.generalError!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              const Divider(color: _cardBorder),
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm + 4,
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.sm + 4),
                  FilledButton(
                    onPressed:
                        formState.isSubmitting || formState.submitSucceeded
                        ? null
                        : onSubmit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.primary.withValues(
                        alpha: 0.5,
                      ),
                      disabledForegroundColor: Colors.white.withValues(
                        alpha: 0.8,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm + 4,
                      ),
                    ),
                    child: formState.isSubmitting
                        ? Text(
                            'Creating… ${formState.submitProgress.clamp(0, 100)}%',
                          )
                        : const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Create Business'),
                              SizedBox(width: AppSpacing.sm),
                              Icon(Icons.arrow_forward, size: 16),
                            ],
                          ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessDetailsColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BusinessProfileSectionHeader(
          title: 'Business Details',
          icon: LucideIcons.store,
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Business Name',
          required: true,
          child: BusinessOutlinedField(
            controller: businessNameController,
            focusNode: businessNameFocusNode,
            autofocus: true,
            hintText: 'Business Name',
            textCapitalization: TextCapitalization.words,
            suffixIcon: const Icon(
              LucideIcons.idCard,
              size: 18,
              color: AppColors.textSecondary,
            ),
            serverError: formState.errorFor('name'),
            inputFormatters: [
              const CapitalizeFirstLetterFormatter(),
              LengthLimitingTextInputFormatter(
                Validators.businessNameMaxLength,
              ),
              FilteringTextInputFormatter.allow(
                Validators.businessNameInputPattern,
              ),
            ],
            validator: Validators.businessName,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Phone',
          required: true,
          child: BusinessOutlinedField(
            controller: phoneController,
            hintText: 'Phone Number',
            keyboardType: TextInputType.phone,
            suffixIcon: const Icon(
              LucideIcons.phone,
              size: 18,
              color: AppColors.textSecondary,
            ),
            serverError: formState.errorFor('phone'),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            validator: Validators.requiredPhone,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'GSTIN',
          child: BusinessOutlinedField(
            controller: gstinController,
            focusNode: gstinFocusNode,
            hintText: '15-character GSTIN',
            suffixIcon: gstinReadOnly ? null : gstinSuffixIcon,
            onChanged: gstinReadOnly ? null : onGstinChanged,
            readOnly: gstinReadOnly,
            serverError: gstinClientError ?? formState.errorFor('gstin'),
            inputFormatters: gstinInputFormatters,
            validator: gstinReadOnly ? (_) => null : Validators.gstin,
          ),
        ),
        if (gstCompanyLimitHint != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            gstCompanyLimitHint!,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Email',
          child: BusinessOutlinedField(
            controller: emailController,
            hintText: 'Email ID',
            keyboardType: TextInputType.emailAddress,
            suffixIcon: const Icon(
              LucideIcons.mail,
              size: 18,
              color: AppColors.textSecondary,
            ),
            serverError: formState.errorFor('email'),
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty) return null;
              return Validators.email(trimmed);
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessPaymentDetailsButton(
          hasPaymentDetails: hasPaymentDetails,
          onPressed: onOpenPaymentDetails,
        ),
      ],
    );
  }

  Widget _buildMoreDetailsColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BusinessProfileSectionHeader(
          title: 'More Details',
          icon: LucideIcons.user,
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Owner Name',
          required: true,
          child: BusinessOutlinedField(
            controller: ownerNameController,
            hintText: 'Owner Name',
            textCapitalization: TextCapitalization.words,
            suffixIcon: const Icon(
              LucideIcons.user,
              size: 18,
              color: AppColors.textSecondary,
            ),
            serverError: formState.errorFor('owner_name'),
            inputFormatters: [
              const CapitalizeFirstLetterFormatter(),
              LengthLimitingTextInputFormatter(Validators.ownerNameMaxLength),
              FilteringTextInputFormatter.allow(
                Validators.businessNameInputPattern,
              ),
            ],
            validator: Validators.ownerName,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Business Type',
          required: true,
          child: BusinessSearchableDropdown(
            hintText: 'Business Type',
            items: businessTypes,
            multiSelect: true,
            selectedValues: selectedBusinessTypes,
            serverError: formState.errorFor('business_type'),
            onSelectedValuesChanged: onSelectedBusinessTypesChanged,
            validator: (value) => Validators.requiredSelection(
              value,
              fieldName: 'Business type',
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Business Category',
          child: BusinessSearchableDropdown(
            value: businessCategory,
            hintText: 'Business Category',
            items: businessCategoryDropdownItems(
              businessCategories,
              businessCategory,
            ),
            serverError: formState.errorFor('business_category'),
            onChanged: onBusinessCategoryChanged,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'State',
          required: true,
          child: BusinessSearchableDropdown(
            key: ValueKey('state-$state'),
            value: state,
            hintText: 'State',
            items: states,
            serverError: formState.errorFor('state'),
            onChanged: onStateChanged,
            validator: (value) =>
                Validators.requiredSelection(value, fieldName: 'State'),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Currency',
          required: true,
          child: BusinessSearchableDropdown(
            value: currency,
            hintText: 'Currency',
            items: currencies,
            itemLabel: (code) => _currencyLabels[code] ?? code,
            serverError: formState.errorFor('currency'),
            onChanged: onCurrencyChanged,
            validator: (value) =>
                Validators.requiredSelection(value, fieldName: 'Currency'),
          ),
        ),
      ],
    );
  }

  Widget _buildAddressColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BusinessProfileSectionHeader(
          title: 'Address',
          icon: LucideIcons.mapPin,
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Address',
          child: BusinessOutlinedField(
            controller: addressController,
            hintText: 'Business Address',
            minLines: 3,
            maxLines: 6,
            suffixIcon: const Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: Icon(
                LucideIcons.mapPin,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ),
            serverError: formState.errorFor('address'),
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: const [CapitalizeFirstLetterFormatter()],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessLabeledField(
          label: 'Pincode',
          child: BusinessOutlinedField(
            controller: pincodeController,
            hintText: '6-digit pincode',
            keyboardType: TextInputType.number,
            serverError: formState.errorFor('pincode'),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            validator: Validators.pincode,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessSignatureUploadField(
          previewBytes: signaturePreviewBytes,
          onPick: onPickSignature,
          onClear: onClearSignature,
          onAdjustCrop: onAdjustSignature,
        ),
      ],
    );
  }
}

enum _CreateLogoMenuAction { replace, adjust }
