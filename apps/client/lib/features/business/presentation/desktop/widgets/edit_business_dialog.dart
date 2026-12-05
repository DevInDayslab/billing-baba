import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/bank_accounts/application/bank_account_providers.dart';
import 'package:billing_baba/features/bank_accounts/models/bank_account_models.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_profile_controller.dart';
import 'package:billing_baba/features/business/application/business_profile_sync.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/data/business_branding_repository.dart';
import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/business/models/create_business_input.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_avatar.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_form_fields.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_payment_details_dialog.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_signature_upload_field.dart';
import 'package:billing_baba/features/business/utils/business_category_value.dart';
import 'package:billing_baba/features/business/utils/business_type_value.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_single_date_picker.dart';
import 'package:billing_baba/shared/image/image_service.dart';
import 'package:billing_baba/shared/image/image_urls.dart';
import 'package:billing_baba/features/business/presentation/shared/business_branding_image_pick_crop.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/gst_company_limit.dart';
import 'package:billing_baba/shared/media/pick_media_image.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:billing_baba/shared/widgets/close_form_dialog.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:billing_baba/shared/widgets/optimistic_media_uploader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _editBusinessOutlinedBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(6)),
  borderSide: BorderSide(color: Color(0xFFCCCCCC)),
);

const double _compactBreakpoint = 860;
const double _dialogWideWidth = 1080;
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

/// Edits a company's profile, behind that company's passcode.
Future<bool?> showEditBusinessModal(
  BuildContext context, {
  required String businessId,
}) {
  final name = ProviderScope.containerOf(context, listen: false)
      .read(businessListProvider)
      .asData
      ?.value
      .where((business) => business.id == businessId)
      .firstOrNull
      ?.name;
  return runProtectedCompanyAction<bool?>(
    context,
    businessId: businessId,
    companyName: name,
    action: () => _loadAndShowEditForm(context, businessId),
  );
}

Future<bool?> _loadAndShowEditForm(
  BuildContext context,
  String businessId,
) async {
  if (!context.mounted) return null;
  final container = ProviderScope.containerOf(context, listen: false);
  final navigator = Navigator.of(context, rootNavigator: true);

  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: AppSpacing.md),
                Text('Loading company details...'),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  BusinessProfileModel profile;
  try {
    profile = await container
        .read(businessListProvider.notifier)
        .fetchProfileForEdit(businessId);
  } on BusinessSelectionFailed catch (error) {
    if (context.mounted) {
      navigator.pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
    return null;
  } on Object {
    if (context.mounted) {
      navigator.pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not load company details. Please try again.'),
        ),
      );
    }
    return null;
  }

  if (context.mounted) {
    navigator.pop();
  }

  if (!context.mounted) return null;

  container.invalidate(editBusinessProfileFormProvider);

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
        child: _EditBusinessSheet(
          profile: profile,
          businessId: businessId,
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
    builder: (context) => _EditBusinessSheet(
      profile: profile,
      businessId: businessId,
      isDialog: false,
    ),
  );
}

class _EditBusinessSheet extends ConsumerStatefulWidget {
  const _EditBusinessSheet({
    required this.profile,
    required this.businessId,
    required this.isDialog,
    this.maxWidth = _dialogWideWidth,
  });

  final BusinessProfileModel profile;
  final String businessId;
  final bool isDialog;
  final double maxWidth;

  @override
  ConsumerState<_EditBusinessSheet> createState() => _EditBusinessSheetState();
}

class _EditBusinessSheetState extends ConsumerState<_EditBusinessSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _businessNameController;
  late final TextEditingController _ownerNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _gstinController;
  late final TextEditingController _addressController;
  late final TextEditingController _pincodeController;
  late final TextEditingController _currencyDisplayController;
  late final TextEditingController _upiIdController;
  late final TextEditingController _bankDisplayNameController;
  late final TextEditingController _bankNameController;
  late final TextEditingController _accountNumberController;
  late final TextEditingController _ifscController;

  static const _pngOnly = {'image/png'};
  static const _logoMimes = {'image/png', 'image/jpeg', 'image/webp'};

  static const _businessTypes = [
    'Retail',
    'Wholesale',
    'Manufacturing',
    'Service',
    'Other',
  ];

  late List<String> _selectedBusinessTypes;
  late String? _businessCategory;
  late String? _state;
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  String? _logoUrl;
  String? _signatureUrl;
  String? _upiQrUrl;
  Uint8List? _logoOptimisticBytes;
  Uint8List? _signatureOptimisticBytes;
  Uint8List? _upiQrPreviewBytes;
  Uint8List? _pendingUpiQrBytes;
  String? _pendingUpiQrMimeType;
  var _upiQrMarkedForRemoval = false;

  bool _uploadingLogo = false;
  var _logoUploadGeneration = 0;
  var _signatureUploadGeneration = 0;

  String? _bankAccountId;
  BusinessBrandingRepository? _brandingRepository;

  String _initialBankDisplayName = '';
  String _initialBankName = '';
  String _initialAccountNumber = '';
  String _initialIfsc = '';
  var _bankSnapshotCaptured = false;

  final _accountBooksBeginningDatePickerKey =
      GlobalKey<SaleSingleDatePickerAnchorState>();
  late DateTime _accountBooksBeginningDate;
  late final String? _profileGstinAtLoad;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _profileGstinAtLoad = profile.gstin;
    _businessNameController = TextEditingController(text: profile.name);
    _ownerNameController = TextEditingController(text: profile.ownerName ?? '');
    _phoneController = TextEditingController(text: profile.phone ?? '');
    _emailController = TextEditingController(text: profile.email ?? '');
    _gstinController = TextEditingController(text: profile.gstin ?? '');
    _addressController = TextEditingController(text: profile.address ?? '');
    _pincodeController = TextEditingController(text: profile.pincode ?? '');
    _selectedBusinessTypes = parseBusinessTypes(profile.businessType);
    _businessCategory = profile.businessCategory;
    _state = profile.state;
    _accountBooksBeginningDate = _clampAccountBooksDate(
      profile.accountBooksBeginningDate ?? DateTime.now(),
    );
    _currencyDisplayController = TextEditingController(
      text: _currencyLabels[profile.currency] ?? profile.currency,
    );
    _upiIdController = TextEditingController(text: profile.upiId ?? '');
    _bankDisplayNameController = TextEditingController();
    _bankNameController = TextEditingController();
    _accountNumberController = TextEditingController();
    _ifscController = TextEditingController();
    _logoUrl = profile.logoUrl;
    _signatureUrl = profile.signatureUrl;
    _upiQrUrl = profile.upiQrUrl;
    for (final controller in [
      _businessNameController,
      _ownerNameController,
      _phoneController,
      _emailController,
      _gstinController,
      _addressController,
      _pincodeController,
      _upiIdController,
      _bankDisplayNameController,
      _bankNameController,
      _accountNumberController,
      _ifscController,
    ]) {
      controller.addListener(_onFormFieldChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initBrandingAndBank());
    });
  }

  void _onFormFieldChanged() => setState(() {});

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  DateTime _todayDateOnly() => _dateOnly(DateTime.now());

  DateTime _clampAccountBooksDate(DateTime date) {
    final normalized = _dateOnly(date);
    final today = _todayDateOnly();
    return normalized.isAfter(today) ? today : normalized;
  }

  Future<void> _initBrandingAndBank() async {
    final api = await ref.read(apiClientProvider.future);
    if (!mounted) return;
    setState(() => _brandingRepository = BusinessBrandingRepository(api.dio));
    await _loadBankAccount();
  }

  Future<void> _loadBankAccount() async {
    try {
      await ref.read(bankAccountsHydrationProvider.future);
      final accounts = await ref.read(bankAccountsStreamProvider.future);
      final bankAccounts = accounts
          .where((account) => !account.isCash && account.isActive)
          .toList();
      if (bankAccounts.isEmpty) return;

      BankAccountDto? selected;
      for (final account in bankAccounts) {
        if (account.isDefault) {
          selected = account;
          break;
        }
      }
      selected ??= bankAccounts.first;

      if (!mounted) return;
      setState(() {
        _bankAccountId = selected!.id;
        _bankDisplayNameController.text = selected.displayName;
        _bankNameController.text = selected.bankName ?? '';
        _accountNumberController.text = selected.accountNumber ?? '';
        _ifscController.text = selected.ifsc ?? '';
        _captureBankSnapshot();
      });
    } on Object {
      if (mounted) {
        setState(_captureBankSnapshot);
      }
    }
  }

  void _captureBankSnapshot() {
    _initialBankDisplayName = _bankDisplayNameController.text.trim();
    _initialBankName = _bankNameController.text.trim();
    _initialAccountNumber = _accountNumberController.text.trim();
    _initialIfsc = _ifscController.text.trim();
    _bankSnapshotCaptured = true;
  }

  UpdateBusinessProfileInput _initialProfileInput() {
    final profile = widget.profile;
    return UpdateBusinessProfileInput(
      name: profile.name,
      phone: profile.phone,
      email: profile.email,
      gstin: profile.gstin,
      businessType: profile.businessType,
      businessCategory: profile.businessCategory,
      state: profile.state,
      pincode: profile.pincode,
      address: profile.address,
      upiId: profile.upiId,
      accountBooksBeginningDate: profile.accountBooksBeginningDate,
    );
  }

  bool _hasBankChanges() {
    if (!_bankSnapshotCaptured) return false;
    return _bankDisplayNameController.text.trim() != _initialBankDisplayName ||
        _bankNameController.text.trim() != _initialBankName ||
        _accountNumberController.text.trim() != _initialAccountNumber ||
        _ifscController.text.trim() != _initialIfsc;
  }

  bool get _isDirty {
    final current = _buildInput().toRequest().toJson();
    final initial = _initialProfileInput().toRequest().toJson();
    if (current.toString() != initial.toString()) return true;

    final owner = _ownerNameController.text.trim();
    final initialOwner = widget.profile.ownerName?.trim() ?? '';
    if (owner != initialOwner) return true;

    if (_logoUrl != widget.profile.logoUrl || _logoOptimisticBytes != null) {
      return true;
    }
    if (_signatureUrl != widget.profile.signatureUrl ||
        _signatureOptimisticBytes != null) {
      return true;
    }
    if (_upiQrMarkedForRemoval ||
        _pendingUpiQrBytes != null ||
        _upiQrPreviewBytes != null) {
      return true;
    }
    if (_upiQrUrl != widget.profile.upiQrUrl && !_upiQrMarkedForRemoval) {
      return true;
    }
    if (_hasBankChanges()) return true;

    return false;
  }

  Future<void> _requestClose() async {
    final formState = ref.read(editBusinessProfileFormProvider);
    if (formState.isSubmitting) return;

    if (!_isDirty) {
      if (mounted) Navigator.of(context).pop(false);
      return;
    }

    final discard = await showCloseFormDialog(
      context,
      title: 'Discard company changes?',
    );
    if (discard && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  void _showSavedConfirmation() {
    if (!mounted) return;
    const message = 'Company details saved successfully';
    if (AppPlatform.current.isDesktop) {
      DesktopAppToast.show(
        context: context,
        message: message,
        variant: DesktopToastVariant.success,
        duration: const Duration(seconds: 3),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void dispose() {
    for (final controller in [
      _businessNameController,
      _ownerNameController,
      _phoneController,
      _emailController,
      _gstinController,
      _addressController,
      _pincodeController,
      _upiIdController,
      _bankDisplayNameController,
      _bankNameController,
      _accountNumberController,
      _ifscController,
    ]) {
      controller.removeListener(_onFormFieldChanged);
    }
    _businessNameController.dispose();
    _ownerNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _gstinController.dispose();
    _addressController.dispose();
    _pincodeController.dispose();
    _currencyDisplayController.dispose();
    _upiIdController.dispose();
    _bankDisplayNameController.dispose();
    _bankNameController.dispose();
    _accountNumberController.dispose();
    _ifscController.dispose();
    super.dispose();
  }

  UpdateBusinessProfileInput _buildInput() {
    return UpdateBusinessProfileInput(
      name: _businessNameController.text,
      phone: _phoneController.text,
      email: _emailController.text,
      gstin: _gstinController.text,
      businessType: _selectedBusinessTypes.isEmpty
          ? null
          : formatBusinessTypes(_selectedBusinessTypes),
      businessCategory: _businessCategory,
      state: _state,
      pincode: _pincodeController.text,
      address: _addressController.text,
      upiId: _upiIdController.text,
      accountBooksBeginningDate: _dateOnly(_accountBooksBeginningDate),
    );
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
      profileUpiId: widget.profile.upiId,
      upiQrUrl: _upiQrUrl,
      profileUpiQrUrl: widget.profile.upiQrUrl,
      upiQrPreviewBytes: _upiQrPreviewBytes,
      pendingUpiQrBytes: _pendingUpiQrBytes,
      upiQrMarkedForRemoval: _upiQrMarkedForRemoval,
    );
  }

  BusinessProfileModel _currentProfileSnapshot() {
    return widget.profile.copyWith(
      name: _businessNameController.text.trim(),
      logoUrl: _logoUrl,
      signatureUrl: _signatureUrl,
      clearUpiQrUrl: _upiQrMarkedForRemoval,
      upiQrUrl: _upiQrUrl,
      upiId: _upiIdController.text.trim(),
    );
  }

  void _patchProfileMedia({
    String? logoUrl,
    bool clearLogo = false,
    String? signatureUrl,
    bool clearSignature = false,
    String? upiQrUrl,
    bool clearUpiQr = false,
  }) {
    var profile = _currentProfileSnapshot();
    if (clearLogo) {
      profile = profile.copyWith(clearLogoUrl: true);
    } else if (logoUrl != null) {
      profile = profile.copyWith(logoUrl: logoUrl);
    }
    if (clearSignature) {
      profile = profile.copyWith(clearSignatureUrl: true);
    } else if (signatureUrl != null) {
      profile = profile.copyWith(signatureUrl: signatureUrl);
    }
    if (clearUpiQr) {
      profile = profile.copyWith(clearUpiQrUrl: true);
    } else if (upiQrUrl != null) {
      profile = profile.copyWith(upiQrUrl: upiQrUrl);
    }

    ref.read(businessProfileProvider.notifier).replaceWith(profile);
    unawaited(propagateBusinessProfileListUpdate(ref, profile));
  }

  Future<void> _uploadBranding({
    required Set<String> allowedMimes,
    required int maxBytes,
    required Future<Map<String, dynamic>> Function(
      BusinessBrandingRepository repo,
      Uint8List bytes,
      String mimeType,
    )
    upload,
    required void Function(bool value) setUploading,
    required void Function(String? url) setUrl,
    required void Function(Uint8List? bytes) setOptimisticBytes,
    required String? Function() currentUrl,
    required int Function() nextGeneration,
    required int Function() currentGeneration,
    required void Function(String? url) patchProfileMedia,
    required Future<BusinessBrandingImagePickResult?> Function() pick,
  }) async {
    final repo = _brandingRepository;
    if (repo == null) return;

    final picked = await pick();
    if (picked == null || !mounted) return;

    final generation = nextGeneration();
    final previousUrl = currentUrl();

    setState(() {
      setOptimisticBytes(picked.previewBytes);
      setUploading(true);
    });

    try {
      if (!mounted || currentGeneration() != generation) return;

      final result = await upload(repo, picked.bytes, picked.mimeType);
      if (!mounted || currentGeneration() != generation) return;

      final newUrl = result['url'] as String?;
      setState(() {
        setUrl(newUrl);
        setUploading(false);
      });
      patchProfileMedia(newUrl);
      unawaited(
        ref
            .read(imageServiceProvider)
            .replaceImage(
              oldUrl: previousUrl,
              newUrl: newUrl,
              oldCacheKey: buildImageCacheKey(fallbackUrl: previousUrl),
              newCacheKey: buildImageCacheKey(fallbackUrl: newUrl),
            ),
      );
    } on Exception catch (e) {
      if (!mounted || currentGeneration() != generation) return;
      setState(() {
        setOptimisticBytes(null);
        setUrl(previousUrl);
        setUploading(false);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed: $e')),
      );
    }
  }

  Future<void> _deleteBranding({
    required Future<void> Function(BusinessBrandingRepository repo) delete,
    required void Function(bool value) setUploading,
    required void Function(String? url) setUrl,
    required void Function(Uint8List? bytes) setOptimisticBytes,
    required String? Function() currentUrl,
    required int Function() nextGeneration,
    required int Function() currentGeneration,
    required void Function() patchProfileMediaCleared,
    required void Function(String? url) patchProfileMedia,
  }) async {
    final repo = _brandingRepository;
    if (repo == null) return;

    final generation = nextGeneration();
    final previousUrl = currentUrl();

    setState(() {
      setOptimisticBytes(null);
      setUrl(null);
      setUploading(true);
    });
    patchProfileMediaCleared();

    try {
      await delete(repo);
      if (!mounted || currentGeneration() != generation) return;
      setState(() => setUploading(false));
      unawaited(
        ref
            .read(imageServiceProvider)
            .invalidateImage(
              url: previousUrl,
              cacheKey: buildImageCacheKey(fallbackUrl: previousUrl),
            ),
      );
    } on Exception catch (e) {
      if (!mounted || currentGeneration() != generation) return;
      setState(() {
        setUrl(previousUrl);
        setUploading(false);
      });
      patchProfileMedia(previousUrl);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _uploadLogo() {
    return _uploadBranding(
      allowedMimes: _logoMimes,
      maxBytes: 2 * 1024 * 1024,
      pick: () => pickAndPrepareBusinessBrandingImage(
        context: context,
        allowedMimes: _logoMimes,
        maxBytes: 2 * 1024 * 1024,
      ),
      upload: (repo, bytes, mime) =>
          repo.uploadLogo(bytes: bytes, mimeType: mime),
      setUploading: (v) => _uploadingLogo = v,
      setUrl: (url) => _logoUrl = url,
      setOptimisticBytes: (bytes) => _logoOptimisticBytes = bytes,
      currentUrl: () => _logoUrl,
      nextGeneration: () => ++_logoUploadGeneration,
      currentGeneration: () => _logoUploadGeneration,
      patchProfileMedia: (url) => _patchProfileMedia(logoUrl: url),
    );
  }

  Future<void> _adjustLogoCrop() {
    final source = _logoOptimisticBytes;
    if (source == null) return Future.value();
    return _uploadBranding(
      allowedMimes: _logoMimes,
      maxBytes: 2 * 1024 * 1024,
      pick: () => recropBusinessBrandingImage(
        context: context,
        sourceBytes: source,
        maxBytes: 2 * 1024 * 1024,
        allowedOutputMimes: _logoMimes,
      ),
      upload: (repo, bytes, mime) =>
          repo.uploadLogo(bytes: bytes, mimeType: mime),
      setUploading: (v) => _uploadingLogo = v,
      setUrl: (url) => _logoUrl = url,
      setOptimisticBytes: (bytes) => _logoOptimisticBytes = bytes,
      currentUrl: () => _logoUrl,
      nextGeneration: () => ++_logoUploadGeneration,
      currentGeneration: () => _logoUploadGeneration,
      patchProfileMedia: (url) => _patchProfileMedia(logoUrl: url),
    );
  }

  Future<void> _deleteLogo() {
    return _deleteBranding(
      delete: (repo) => repo.deleteLogo(),
      setUploading: (v) => _uploadingLogo = v,
      setUrl: (url) => _logoUrl = url,
      setOptimisticBytes: (bytes) => _logoOptimisticBytes = bytes,
      currentUrl: () => _logoUrl,
      nextGeneration: () => ++_logoUploadGeneration,
      currentGeneration: () => _logoUploadGeneration,
      patchProfileMediaCleared: () => _patchProfileMedia(clearLogo: true),
      patchProfileMedia: (url) => _patchProfileMedia(logoUrl: url),
    );
  }

  Future<void> _uploadSignature() {
    return _uploadBranding(
      allowedMimes: _pngOnly,
      maxBytes: 1024 * 1024,
      pick: () => pickAndPrepareBusinessBrandingImage(
        context: context,
        allowedMimes: _pngOnly,
        maxBytes: 1024 * 1024,
      ),
      upload: (repo, bytes, mime) =>
          repo.uploadSignature(bytes: bytes, mimeType: mime),
      setUploading: (_) {},
      setUrl: (url) => _signatureUrl = url,
      setOptimisticBytes: (bytes) => _signatureOptimisticBytes = bytes,
      currentUrl: () => _signatureUrl,
      nextGeneration: () => ++_signatureUploadGeneration,
      currentGeneration: () => _signatureUploadGeneration,
      patchProfileMedia: (url) => _patchProfileMedia(signatureUrl: url),
    );
  }

  Future<void> _adjustSignatureCrop() {
    final source = _signatureOptimisticBytes;
    if (source == null) return Future.value();
    return _uploadBranding(
      allowedMimes: _pngOnly,
      maxBytes: 1024 * 1024,
      pick: () => recropBusinessBrandingImage(
        context: context,
        sourceBytes: source,
        maxBytes: 1024 * 1024,
        allowedOutputMimes: _pngOnly,
      ),
      upload: (repo, bytes, mime) =>
          repo.uploadSignature(bytes: bytes, mimeType: mime),
      setUploading: (_) {},
      setUrl: (url) => _signatureUrl = url,
      setOptimisticBytes: (bytes) => _signatureOptimisticBytes = bytes,
      currentUrl: () => _signatureUrl,
      nextGeneration: () => ++_signatureUploadGeneration,
      currentGeneration: () => _signatureUploadGeneration,
      patchProfileMedia: (url) => _patchProfileMedia(signatureUrl: url),
    );
  }

  Future<void> _deleteSignature() {
    return _deleteBranding(
      delete: (repo) => repo.deleteSignature(),
      setUploading: (_) {},
      setUrl: (url) => _signatureUrl = url,
      setOptimisticBytes: (bytes) => _signatureOptimisticBytes = bytes,
      currentUrl: () => _signatureUrl,
      nextGeneration: () => ++_signatureUploadGeneration,
      currentGeneration: () => _signatureUploadGeneration,
      patchProfileMediaCleared: () => _patchProfileMedia(clearSignature: true),
      patchProfileMedia: (url) => _patchProfileMedia(signatureUrl: url),
    );
  }

  Future<void> _persistBankDetails() async {
    final bank = CreateBusinessBankDetails(
      displayName: _bankDisplayNameController.text,
      bankName: _bankNameController.text,
      accountNumber: _accountNumberController.text,
      ifsc: _ifscController.text,
    );
    final body = bank.toCreateBankBody(
      fallbackDisplayName: _businessNameController.text,
    );
    if (body == null) return;

    try {
      final remote = await ref.read(bankAccountRemoteProvider.future);
      if (_bankAccountId != null) {
        await remote.updateBank(_bankAccountId!, body);
      } else {
        final created = await remote.createBank(body);
        _bankAccountId = created.id;
      }
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save bank details: $e')),
      );
    }
  }

  Future<void> _syncPaymentMedia() async {
    final repo = _brandingRepository;
    if (repo == null) return;

    if (_upiQrMarkedForRemoval) {
      try {
        await repo.deleteUpiQr();
        setState(() {
          _upiQrUrl = null;
          _upiQrPreviewBytes = null;
          _upiQrMarkedForRemoval = false;
        });
        _patchProfileMedia(clearUpiQr: true);
      } on Exception catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove UPI QR: $e')),
        );
      }
      return;
    }

    if (_pendingUpiQrBytes == null || _pendingUpiQrMimeType == null) return;

    try {
      final result = await repo.uploadUpiQr(
        bytes: _pendingUpiQrBytes!,
        mimeType: _pendingUpiQrMimeType!,
      );
      final newUrl = result['url'] as String?;
      if (!mounted) return;
      setState(() {
        _upiQrUrl = newUrl;
        _upiQrPreviewBytes = null;
        _pendingUpiQrBytes = null;
        _pendingUpiQrMimeType = null;
      });
      _patchProfileMedia(upiQrUrl: newUrl);
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not upload UPI QR: $e')),
      );
    }
  }

  Future<void> _openPaymentDetailsDialog() async {
    final formState = ref.read(editBusinessProfileFormProvider);
    final saved = await showBusinessPaymentDetailsDialog(
      context,
      displayNameController: _bankDisplayNameController,
      bankNameController: _bankNameController,
      accountNumberController: _accountNumberController,
      ifscController: _ifscController,
      upiIdController: _upiIdController,
      upiIdServerError: formState.errorFor('upi_id'),
      initialUpiQrPreviewBytes: _upiQrPreviewBytes,
      initialUpiQrImageUrl: _upiQrMarkedForRemoval ? null : _upiQrUrl,
      onPickUpiQr: () async {
        final picked = await pickAndPrepareMediaImage(context: context);
        if (picked == null) return null;
        _pendingUpiQrBytes = picked.bytes;
        _pendingUpiQrMimeType = picked.mimeType;
        _upiQrMarkedForRemoval = false;
        return picked.previewBytes;
      },
      onClearUpiQr: () {
        _pendingUpiQrBytes = null;
        _pendingUpiQrMimeType = null;
        _upiQrPreviewBytes = null;
        _upiQrMarkedForRemoval = true;
      },
    );
    if (!mounted) return;
    if (saved == true) {
      await _persistBankDetails();
      await _syncPaymentMedia();
    }
    setState(() {});
  }

  Future<void> _submit() async {
    final formState = ref.read(editBusinessProfileFormProvider);
    if (formState.isSubmitting) return;

    ref.read(editBusinessProfileFormProvider.notifier).clearErrors();

    setState(() => _autovalidateMode = AutovalidateMode.always);

    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    final updated = await ref
        .read(editBusinessProfileFormProvider.notifier)
        .submit(_buildInput(), existingGstin: _profileGstinAtLoad);
    if (!mounted) return;

    if (updated != null) {
      if (updated.id != widget.businessId) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Saved to a different company than expected. Please reopen the Company List and try again.',
            ),
          ),
        );
        return;
      }

      ref.invalidate(editBusinessProfileFormProvider);
      unawaited(propagateBusinessProfileListUpdate(ref, updated));
      if (!mounted) return;
      _showSavedConfirmation();
      Navigator.of(context).pop(true);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _formKey.currentState?.validate();
      });
    }
  }

  Widget _buildLogoColumn() {
    final displayName = _businessNameController.text.trim().isNotEmpty
        ? _businessNameController.text
        : widget.profile.name;

    return OptimisticMediaUploader(
      label: 'Logo',
      size: _logoSize,
      imageUrl: _logoUrl,
      optimisticBytes: _logoOptimisticBytes,
      isUploading: _uploadingLogo,
      replaceLabel: 'Replace logo',
      removeLabel: 'Remove logo',
      placeholder: BusinessAvatar(
        name: displayName,
        seed: widget.profile.id,
        diameter: _logoSize,
      ),
      onReplace: _uploadLogo,
      onAdjustCrop: _logoOptimisticBytes != null ? _adjustLogoCrop : null,
      onRemove:
          (_logoUrl != null && _logoUrl!.trim().isNotEmpty) ||
              _logoOptimisticBytes != null
          ? _deleteLogo
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final formState = ref.watch(editBusinessProfileFormProvider);
    final entitlements = ref.watch(accountEntitlementsProvider);
    final ownedBusinesses = ref.watch(authProvider).session?.businesses;
    final gstLimit = GstCompanyLimit.resolveLimit(entitlements);
    final gstFieldLocked =
        GstCompanyLimit.isLimitReached(
          entitlements: entitlements,
          ownedBusinesses: ownedBusinesses,
        ) &&
        (_profileGstinAtLoad == null || _profileGstinAtLoad!.trim().isEmpty);

    final content = _EditBusinessFormContent(
      formKey: _formKey,
      autovalidateMode: _autovalidateMode,
      formState: formState,
      logoColumn: _buildLogoColumn(),
      businessNameController: _businessNameController,
      ownerNameController: _ownerNameController,
      phoneController: _phoneController,
      emailController: _emailController,
      gstinController: _gstinController,
      addressController: _addressController,
      pincodeController: _pincodeController,
      selectedBusinessTypes: _selectedBusinessTypes,
      businessCategory: _businessCategory,
      state: _state,
      currencyDisplayController: _currencyDisplayController,
      businessTypes: _businessTypes,
      businessCategories: kBusinessCategories,
      states: SaleDropdownOptions.indianStates,
      onSelectedBusinessTypesChanged: (value) =>
          setState(() => _selectedBusinessTypes = value),
      onBusinessCategoryChanged: (value) =>
          setState(() => _businessCategory = value),
      onStateChanged: (value) => setState(() => _state = value),
      accountBooksBeginningDate: _accountBooksBeginningDate,
      accountBooksBeginningDatePickerKey: _accountBooksBeginningDatePickerKey,
      todayDateOnly: _todayDateOnly(),
      onAccountBooksBeginningDateChanged: (date) => setState(
        () => _accountBooksBeginningDate = _clampAccountBooksDate(date),
      ),
      hasPaymentDetails: _hasPaymentDetails,
      onOpenPaymentDetails: _openPaymentDetailsDialog,
      signaturePreviewBytes: _signatureOptimisticBytes,
      signatureImageUrl: _signatureUrl,
      onPickSignature: _uploadSignature,
      onAdjustSignature: _signatureOptimisticBytes != null
          ? _adjustSignatureCrop
          : null,
      onClearSignature:
          (_signatureUrl != null && _signatureUrl!.trim().isNotEmpty) ||
              _signatureOptimisticBytes != null
          ? _deleteSignature
          : null,
      onCancel: formState.isSubmitting ? null : _requestClose,
      onSubmit: _submit,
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
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: SingleChildScrollView(child: content),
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
            child: SingleChildScrollView(child: content),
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

class _EditBusinessFormContent extends StatelessWidget {
  const _EditBusinessFormContent({
    required this.formKey,
    required this.autovalidateMode,
    required this.formState,
    required this.logoColumn,
    required this.businessNameController,
    required this.ownerNameController,
    required this.phoneController,
    required this.emailController,
    required this.gstinController,
    required this.addressController,
    required this.pincodeController,
    required this.selectedBusinessTypes,
    required this.businessCategory,
    required this.state,
    required this.currencyDisplayController,
    required this.businessTypes,
    required this.businessCategories,
    required this.states,
    required this.onSelectedBusinessTypesChanged,
    required this.onBusinessCategoryChanged,
    required this.onStateChanged,
    required this.accountBooksBeginningDate,
    required this.accountBooksBeginningDatePickerKey,
    required this.todayDateOnly,
    required this.onAccountBooksBeginningDateChanged,
    required this.hasPaymentDetails,
    required this.onOpenPaymentDetails,
    required this.signaturePreviewBytes,
    required this.signatureImageUrl,
    required this.onPickSignature,
    required this.onCancel,
    required this.onSubmit,
    this.onClearSignature,
    this.onAdjustSignature,
    this.gstinReadOnly = false,
    this.gstCompanyLimitHint,
  });

  final GlobalKey<FormState> formKey;
  final AutovalidateMode autovalidateMode;
  final EditBusinessProfileFormState formState;
  final Widget logoColumn;
  final TextEditingController businessNameController;
  final TextEditingController ownerNameController;
  final TextEditingController phoneController;
  final TextEditingController emailController;
  final TextEditingController gstinController;
  final TextEditingController addressController;
  final TextEditingController pincodeController;
  final List<String> selectedBusinessTypes;
  final String? businessCategory;
  final String? state;
  final TextEditingController currencyDisplayController;
  final List<String> businessTypes;
  final List<String> businessCategories;
  final List<String> states;
  final ValueChanged<List<String>> onSelectedBusinessTypesChanged;
  final ValueChanged<String?> onBusinessCategoryChanged;
  final ValueChanged<String?> onStateChanged;
  final DateTime accountBooksBeginningDate;
  final GlobalKey<SaleSingleDatePickerAnchorState>
  accountBooksBeginningDatePickerKey;
  final DateTime todayDateOnly;
  final ValueChanged<DateTime> onAccountBooksBeginningDateChanged;
  final bool hasPaymentDetails;
  final VoidCallback onOpenPaymentDetails;
  final Uint8List? signaturePreviewBytes;
  final String? signatureImageUrl;
  final VoidCallback onPickSignature;
  final VoidCallback? onAdjustSignature;
  final VoidCallback? onClearSignature;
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
            'Edit Company',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Update your business details.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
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
                onPressed: formState.isSubmitting ? null : onSubmit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.primary.withValues(
                    alpha: 0.5,
                  ),
                  disabledForegroundColor: Colors.white.withValues(alpha: 0.8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm + 4,
                  ),
                ),
                child: formState.isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Save Changes'),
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
            hintText: '15-character GSTIN',
            readOnly: gstinReadOnly,
            serverError: formState.errorFor('gstin'),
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
        BusinessLabeledField(
          label: 'Account Books Beginning Date',
          child: SaleEditableSingleDateField(
            datePickerKey: accountBooksBeginningDatePickerKey,
            selectedDate: accountBooksBeginningDate,
            lastDate: todayDateOnly,
            onDateSelected: onAccountBooksBeginningDateChanged,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            decoration: const InputDecoration(
              hintText: 'DD/MM/YYYY',
              hintStyle: TextStyle(color: AppColors.textSecondary),
              border: _editBusinessOutlinedBorder,
              enabledBorder: _editBusinessOutlinedBorder,
              focusedBorder: _editBusinessOutlinedBorder,
              contentPadding: EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 4,
                vertical: AppSpacing.sm + 4,
              ),
            ),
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
          child: BusinessOutlinedField(
            controller: ownerNameController,
            hintText: 'Owner Name',
            readOnly: true,
            suffixIcon: const Icon(
              LucideIcons.user,
              size: 18,
              color: AppColors.textSecondary,
            ),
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
          child: BusinessOutlinedField(
            controller: currencyDisplayController,
            readOnly: true,
            hintText: 'Currency',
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
          imageUrl: signatureImageUrl,
          onPick: onPickSignature,
          onClear: onClearSignature,
          onAdjustCrop: onAdjustSignature,
        ),
      ],
    );
  }
}
