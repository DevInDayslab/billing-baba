import 'dart:async';

import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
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
import 'package:billing_baba/features/business/utils/business_category_value.dart';
import 'package:billing_baba/features/business/utils/business_type_value.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_single_date_picker.dart';
import 'package:billing_baba/shared/image/image_service.dart';
import 'package:billing_baba/shared/image/image_urls.dart';
import 'package:billing_baba/features/business/presentation/shared/business_branding_image_pick_crop.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/gst_company_limit.dart';
import 'package:billing_baba/shared/media/pick_media_image.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:billing_baba/shared/widgets/optimistic_media_uploader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

const _editProfileOutlinedBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(6)),
  borderSide: BorderSide(color: Color(0xFFCCCCCC)),
);

class DesktopEditProfilePage extends ConsumerStatefulWidget {
  const DesktopEditProfilePage({this.embedded = false, super.key});

  /// When true, omit page chrome meant for the standalone `/edit-profile` route
  /// (used inside the Settings Business Profile tab).
  final bool embedded;

  @override
  ConsumerState<DesktopEditProfilePage> createState() =>
      _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<DesktopEditProfilePage> {
  static const _saveButtonColor = Color(0xFFD32F2F);
  static const _compactBreakpoint = 860.0;
  static const _logoSize = 120.0;
  static const _signatureWidth = 220.0;
  static const _signatureHeight = 96.0;
  static const double _mediaColumnWidth = _signatureWidth + 8;
  static const _mediaToFormGap = 40.0;

  static const _pngOnly = {'image/png'};
  static const _logoMimes = {'image/png', 'image/jpeg', 'image/webp'};

  static const _businessTypes = [
    'Retail',
    'Wholesale',
    'Manufacturing',
    'Service',
    'Other',
  ];

  static const _indianStates = [
    'Delhi',
    'Maharashtra',
    'Karnataka',
    'Tamil Nadu',
    'Uttar Pradesh',
    'Gujarat',
    'Rajasthan',
    'West Bengal',
    'Madhya Pradesh',
    'Andhra Pradesh',
    'Telangana',
    'Kerala',
    'Punjab',
    'Haryana',
    'Bihar',
    'Odisha',
    'Assam',
    'Jharkhand',
    'Uttarakhand',
    'Himachal Pradesh',
    'Goa',
    'Chhattisgarh',
  ];

  final _businessNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _gstinController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  final _pincodeController = TextEditingController();
  final _upiIdController = TextEditingController();
  final _bankDisplayNameController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _accountNumberController = TextEditingController();
  final _ifscController = TextEditingController();
  final _accountBooksBeginningDatePickerKey =
      GlobalKey<SaleSingleDatePickerAnchorState>();

  DateTime _accountBooksBeginningDate = DateTime.now();

  List<String> _selectedBusinessTypes = [];
  String? _businessCategory;
  String? _state;
  String? _profileSeed;
  String? _hydratedProfileId;
  String? _profileGstinAtLoad;

  String? _logoUrl;
  String? _signatureUrl;
  String? _upiQrUrl;
  Uint8List? _logoOptimisticBytes;
  Uint8List? _signatureOptimisticBytes;
  Uint8List? _upiQrPreviewBytes;
  Uint8List? _pendingUpiQrBytes;
  String? _pendingUpiQrMimeType;
  var _upiQrMarkedForRemoval = false;
  String? _bankAccountId;

  bool _uploadingLogo = false;
  bool _uploadingSignature = false;
  var _logoUploadGeneration = 0;
  var _signatureUploadGeneration = 0;

  BusinessBrandingRepository? _brandingRepository;

  List<TextEditingController> get _paymentDetailControllers => [
    _upiIdController,
    _bankDisplayNameController,
    _bankNameController,
    _accountNumberController,
    _ifscController,
  ];

  void _onPaymentFieldsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _businessNameController.addListener(() => setState(() {}));
    for (final controller in _paymentDetailControllers) {
      controller.addListener(_onPaymentFieldsChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final profile = ref.read(businessProfileProvider).asData?.value;
      if (profile != null && mounted) {
        setState(() => _hydrateFromProfile(profile));
      }
      _initRepository();
    });
  }

  Future<void> _initRepository() async {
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
      });
    } on Object {
      // Bank details are optional; keep empty fields on load failure.
    }
  }

  @override
  void dispose() {
    for (final controller in _paymentDetailControllers) {
      controller.removeListener(_onPaymentFieldsChanged);
    }
    _businessNameController.dispose();
    _phoneController.dispose();
    _gstinController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _pincodeController.dispose();
    _upiIdController.dispose();
    _bankDisplayNameController.dispose();
    _bankNameController.dispose();
    _accountNumberController.dispose();
    _ifscController.dispose();
    super.dispose();
  }

  void _hydrateFromProfile(
    BusinessProfileModel profile, {
    bool force = false,
  }) {
    if (!force && _hydratedProfileId == profile.id) return;

    _businessNameController.text = profile.name;
    _phoneController.text =
        Validators.normalizeIndianPhone(profile.phone) ?? '';
    _gstinController.text = profile.gstin ?? '';
    _profileGstinAtLoad = profile.gstin;
    _emailController.text = profile.email ?? '';
    _addressController.text = profile.address ?? '';
    _pincodeController.text =
        Validators.normalizePincode(profile.pincode) ?? '';
    _upiIdController.text = profile.upiId ?? '';
    _selectedBusinessTypes = parseBusinessTypes(profile.businessType);
    _businessCategory = profile.businessCategory;
    _state = profile.state;
    _accountBooksBeginningDate = _clampAccountBooksDate(
      profile.accountBooksBeginningDate ?? DateTime.now(),
    );
    _profileSeed = profile.id;
    _hydratedProfileId = profile.id;
    _logoUrl = profile.logoUrl;
    _signatureUrl = profile.signatureUrl;
    _upiQrUrl = profile.upiQrUrl;
    _logoOptimisticBytes = null;
    _signatureOptimisticBytes = null;
    _upiQrPreviewBytes = null;
    _pendingUpiQrBytes = null;
    _pendingUpiQrMimeType = null;
    _upiQrMarkedForRemoval = false;
  }

  Future<void> _refreshProfile({bool syncFormFields = false}) async {
    final service = await ref.read(businessServiceProvider.future);
    final profile = await service.fetchBusinessProfile(forceRefresh: true);
    ref.read(businessProfileProvider.notifier).replaceWith(profile);
    if (!mounted) return;

    setState(() {
      _logoUrl = profile.logoUrl;
      _signatureUrl = profile.signatureUrl;
      _profileSeed = profile.id;
      // Keep optimistic local previews until the user picks a new image.
      if (syncFormFields || _hydratedProfileId != profile.id) {
        _hydrateFromProfile(profile, force: true);
      }
    });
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

    // Paint local preview immediately — do not wait for the network.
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

  void _patchLogoOnProfile(String? url) {
    final current = ref.read(businessProfileProvider).asData?.value;
    if (current == null) return;
    final updated = url == null
        ? current.copyWith(clearLogoUrl: true)
        : current.copyWith(logoUrl: url);
    ref.read(businessProfileProvider.notifier).replaceWith(updated);
    unawaited(propagateBusinessProfileListUpdate(ref, updated));
  }

  void _patchSignatureOnProfile(String? url) {
    final current = ref.read(businessProfileProvider).asData?.value;
    if (current == null) return;
    ref
        .read(businessProfileProvider.notifier)
        .replaceWith(
          url == null
              ? current.copyWith(clearSignatureUrl: true)
              : current.copyWith(signatureUrl: url),
        );
  }

  void _patchUpiQrOnProfile({String? upiQrUrl, bool clearUpiQr = false}) {
    final current = ref.read(businessProfileProvider).asData?.value;
    if (current == null) return;
    final updated = clearUpiQr
        ? current.copyWith(clearUpiQrUrl: true)
        : current.copyWith(upiQrUrl: upiQrUrl);
    ref.read(businessProfileProvider.notifier).replaceWith(updated);
    unawaited(propagateBusinessProfileListUpdate(ref, updated));
  }

  bool _hasPaymentDetails([BusinessProfileModel? profile]) {
    return hasBusinessPaymentDetails(
      bank: CreateBusinessBankDetails(
        displayName: _bankDisplayNameController.text,
        bankName: _bankNameController.text,
        accountNumber: _accountNumberController.text,
        ifsc: _ifscController.text,
      ),
      upiId: _upiIdController.text,
      profileUpiId: profile?.upiId,
      upiQrUrl: _upiQrUrl,
      profileUpiQrUrl: profile?.upiQrUrl,
      upiQrPreviewBytes: _upiQrPreviewBytes,
      pendingUpiQrBytes: _pendingUpiQrBytes,
      upiQrMarkedForRemoval: _upiQrMarkedForRemoval,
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
        _patchUpiQrOnProfile(clearUpiQr: true);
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
      _patchUpiQrOnProfile(upiQrUrl: newUrl);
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
      patchProfileMedia: _patchLogoOnProfile,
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
      patchProfileMedia: _patchLogoOnProfile,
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
      patchProfileMediaCleared: () => _patchLogoOnProfile(null),
      patchProfileMedia: _patchLogoOnProfile,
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
      setUploading: (v) => _uploadingSignature = v,
      setUrl: (url) => _signatureUrl = url,
      setOptimisticBytes: (bytes) => _signatureOptimisticBytes = bytes,
      currentUrl: () => _signatureUrl,
      nextGeneration: () => ++_signatureUploadGeneration,
      currentGeneration: () => _signatureUploadGeneration,
      patchProfileMedia: _patchSignatureOnProfile,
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
      setUploading: (v) => _uploadingSignature = v,
      setUrl: (url) => _signatureUrl = url,
      setOptimisticBytes: (bytes) => _signatureOptimisticBytes = bytes,
      currentUrl: () => _signatureUrl,
      nextGeneration: () => ++_signatureUploadGeneration,
      currentGeneration: () => _signatureUploadGeneration,
      patchProfileMedia: _patchSignatureOnProfile,
    );
  }

  Future<void> _deleteSignature() {
    return _deleteBranding(
      delete: (repo) => repo.deleteSignature(),
      setUploading: (v) => _uploadingSignature = v,
      setUrl: (url) => _signatureUrl = url,
      setOptimisticBytes: (bytes) => _signatureOptimisticBytes = bytes,
      currentUrl: () => _signatureUrl,
      nextGeneration: () => ++_signatureUploadGeneration,
      currentGeneration: () => _signatureUploadGeneration,
      patchProfileMediaCleared: () => _patchSignatureOnProfile(null),
      patchProfileMedia: _patchSignatureOnProfile,
    );
  }

  List<String> _dropdownOptions(List<String> options, String? selected) {
    if (selected == null || selected.isEmpty || options.contains(selected)) {
      return options;
    }
    return [selected, ...options];
  }

  Future<void> _save() async {
    ref.read(editBusinessProfileFormProvider.notifier).clearErrors();

    final input = UpdateBusinessProfileInput(
      name: _businessNameController.text,
      phone: Validators.normalizeIndianPhone(_phoneController.text),
      email: _emailController.text,
      gstin: _gstinController.text,
      address: _addressController.text,
      businessType: _selectedBusinessTypes.isEmpty
          ? null
          : formatBusinessTypes(_selectedBusinessTypes),
      businessCategory: _businessCategory,
      state: _state,
      pincode: Validators.normalizePincode(_pincodeController.text),
      upiId: _upiIdController.text,
      accountBooksBeginningDate: _dateOnly(_accountBooksBeginningDate),
    );

    final updated = await ref
        .read(editBusinessProfileFormProvider.notifier)
        .submit(input, existingGstin: _profileGstinAtLoad);

    if (!mounted) return;

    if (updated != null) {
      _syncDropdownsFromProfile(updated);
      await _refreshProfile();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Business profile saved successfully')),
      );
      return;
    }

    final formState = ref.read(editBusinessProfileFormProvider);
    final message =
        formState.generalError ??
        (formState.fieldErrors.isNotEmpty
            ? formState.fieldErrors.values.first
            : null);
    if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  void _syncDropdownsFromProfile(BusinessProfileModel profile) {
    setState(() {
      _selectedBusinessTypes = parseBusinessTypes(profile.businessType);
      _businessCategory = profile.businessCategory;
      _state = profile.state;
      _profileSeed = profile.id;
      _logoUrl = profile.logoUrl;
      _signatureUrl = profile.signatureUrl;
      _phoneController.text =
          Validators.normalizeIndianPhone(profile.phone) ?? '';
      _pincodeController.text =
          Validators.normalizePincode(profile.pincode) ?? '';
    });
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  DateTime _todayDateOnly() => _dateOnly(DateTime.now());

  DateTime _clampAccountBooksDate(DateTime date) {
    final normalized = _dateOnly(date);
    final today = _todayDateOnly();
    return normalized.isAfter(today) ? today : normalized;
  }

  Widget _buildBusinessDetailsColumn(
    EditBusinessProfileFormState formState, {
    required bool gstFieldLocked,
    String? gstLimitHint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(title: 'Business Details'),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'Business Name',
          required: true,
          errorText: formState.errorFor('name'),
          child: _OutlinedField(
            controller: _businessNameController,
            hintText: 'Business Name',
            inputFormatters: [
              const CapitalizeFirstLetterFormatter(),
              LengthLimitingTextInputFormatter(
                Validators.businessNameMaxLength,
              ),
              FilteringTextInputFormatter.allow(
                Validators.businessNameInputPattern,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'Phone Number',
          errorText: formState.errorFor('phone'),
          child: _OutlinedField(
            controller: _phoneController,
            hintText: 'Phone Number',
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'GSTIN',
          errorText: formState.errorFor('gstin'),
          child: _OutlinedField(
            controller: _gstinController,
            hintText: 'GSTIN',
            readOnly: gstFieldLocked,
            inputFormatters: gstinInputFormatters,
          ),
        ),
        if (gstLimitHint != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            gstLimitHint,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'Email ID',
          errorText: formState.errorFor('email'),
          child: _OutlinedField(
            controller: _emailController,
            hintText: 'Email ID',
            keyboardType: TextInputType.emailAddress,
            inputFormatters: [
              LengthLimitingTextInputFormatter(200),
              FilteringTextInputFormatter.allow(
                RegExp(
                  r'[\w\-.@+'
                  ']',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'Account Books Beginning Date',
          errorText: formState.errorFor('account_books_beginning_date'),
          child: SaleEditableSingleDateField(
            datePickerKey: _accountBooksBeginningDatePickerKey,
            selectedDate: _accountBooksBeginningDate,
            lastDate: _todayDateOnly(),
            onDateSelected: (date) => setState(
              () => _accountBooksBeginningDate = _clampAccountBooksDate(date),
            ),
            style: const TextStyle(color: Colors.black87),
            decoration: const InputDecoration(
              hintText: 'DD/MM/YYYY',
              hintStyle: TextStyle(color: Colors.grey),
              border: _editProfileOutlinedBorder,
              enabledBorder: _editProfileOutlinedBorder,
              focusedBorder: _editProfileOutlinedBorder,
              contentPadding: EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 4,
                vertical: AppSpacing.sm + 4,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'Business Address',
          errorText: formState.errorFor('address'),
          child: _OutlinedField(
            controller: _addressController,
            hintText: 'Business Address',
            minLines: 4,
            maxLines: 4,
            inputFormatters: const [CapitalizeFirstLetterFormatter()],
          ),
        ),
      ],
    );
  }

  Widget _buildMoreDetailsColumn(
    EditBusinessProfileFormState formState,
    BusinessProfileModel profile,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(title: 'More Details'),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'Business Type',
          errorText: formState.errorFor('business_type'),
          child: BusinessSearchableDropdown(
            hintText: 'Business Type',
            items: businessTypeDropdownItems(
              _businessTypes,
              _selectedBusinessTypes,
            ),
            multiSelect: true,
            selectedValues: _selectedBusinessTypes,
            onSelectedValuesChanged: (value) =>
                setState(() => _selectedBusinessTypes = value),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'Business Category',
          errorText: formState.errorFor('business_category'),
          child: _OutlinedDropdown<String>(
            value: _businessCategory,
            hintText: 'Business Category',
            items: businessCategoryDropdownItems(
              kBusinessCategories,
              _businessCategory,
            ),
            onChanged: (value) => setState(() => _businessCategory = value),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'State',
          errorText: formState.errorFor('state'),
          child: _OutlinedDropdown<String>(
            value: _state,
            hintText: 'State',
            items: _dropdownOptions(_indianStates, _state),
            onChanged: (value) => setState(() => _state = value),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _LabeledField(
          label: 'Pincode',
          errorText: formState.errorFor('pincode'),
          child: _OutlinedField(
            controller: _pincodeController,
            hintText: 'Pincode',
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        BusinessPaymentDetailsButton(
          hasPaymentDetails: _hasPaymentDetails(profile),
          onPressed: () => unawaited(_openPaymentDetailsDialog()),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(businessProfileProvider);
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
    final gstLimitHint = gstFieldLocked
        ? GstCompanyLimit.fieldBlockedHint(gstLimit)
        : null;

    ref.listen(businessProfileProvider, (previous, next) {
      next.whenData((profile) {
        if (_hydratedProfileId != profile.id && mounted) {
          setState(() => _hydrateFromProfile(profile));
        }
      });
    });

    return ColoredBox(
      color: AppColors.surface,
      child: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: 'Unable to load business profile. Please try again.',
          onRetry: () => ref.invalidate(businessProfileProvider),
        ),
        data: (profile) {
          final displayName = _businessNameController.text.isNotEmpty
              ? _businessNameController.text
              : profile.name;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.embedded) ...[
                  const Text(
                    'Edit Profile',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                if (formState.generalError != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.sm + 4),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.08),
                      borderRadius: AppRadius.smBorder,
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      formState.generalError!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: const Color(0xFFE0E0E0)),
                    borderRadius: AppRadius.mdBorder,
                  ),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final stacked =
                              constraints.maxWidth < _compactBreakpoint;
                          final mediaColumn = Column(
                            children: [
                              OptimisticMediaUploader(
                                label: 'Logo',
                                imageUrl: _logoUrl,
                                optimisticBytes: _logoOptimisticBytes,
                                isUploading: _uploadingLogo,
                                replaceLabel: 'Replace Business Logo',
                                removeLabel: 'Remove Business Logo',
                                placeholder: BusinessAvatar(
                                  name: displayName,
                                  seed: _profileSeed ?? profile.id,
                                  diameter: _logoSize,
                                ),
                                onReplace: _uploadLogo,
                                onAdjustCrop: _logoOptimisticBytes != null
                                    ? _adjustLogoCrop
                                    : null,
                                onRemove:
                                    (_logoUrl != null &&
                                            _logoUrl!.trim().isNotEmpty) ||
                                        _logoOptimisticBytes != null
                                    ? _deleteLogo
                                    : null,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              OptimisticMediaUploader(
                                label: 'Signature',
                                width: _signatureWidth,
                                height: _signatureHeight,
                                imageUrl: _signatureUrl,
                                optimisticBytes: _signatureOptimisticBytes,
                                isUploading: _uploadingSignature,
                                shape: OptimisticMediaShape.roundedRect,
                                replaceLabel: 'Replace Signature',
                                removeLabel: 'Remove Signature',
                                emptyLabel: 'Sign',
                                onReplace: _uploadSignature,
                                onAdjustCrop: _signatureOptimisticBytes != null
                                    ? _adjustSignatureCrop
                                    : null,
                                onRemove:
                                    (_signatureUrl != null &&
                                            _signatureUrl!.trim().isNotEmpty) ||
                                        _signatureOptimisticBytes != null
                                    ? _deleteSignature
                                    : null,
                              ),
                            ],
                          );
                          final details = _buildBusinessDetailsColumn(
                            formState,
                            gstFieldLocked: gstFieldLocked,
                            gstLimitHint: gstLimitHint,
                          );
                          final more = _buildMoreDetailsColumn(
                            formState,
                            profile,
                          );

                          if (stacked) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(child: mediaColumn),
                                const SizedBox(height: AppSpacing.lg),
                                details,
                                const SizedBox(height: AppSpacing.lg),
                                more,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: _mediaColumnWidth,
                                child: mediaColumn,
                              ),
                              const SizedBox(width: _mediaToFormGap),
                              Expanded(child: details),
                              const SizedBox(width: AppSpacing.lg),
                              Expanded(child: more),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      const Divider(color: Color(0xFFE0E0E0)),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (!widget.embedded) ...[
                            OutlinedButton(
                              onPressed: formState.isSubmitting
                                  ? null
                                  : () => context.pop(),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.sm + 4,
                                ),
                              ),
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: AppSpacing.sm + 4),
                          ] else ...[
                            OutlinedButton(
                              onPressed: formState.isSubmitting
                                  ? null
                                  : () {
                                      final current = ref
                                          .read(businessProfileProvider)
                                          .asData
                                          ?.value;
                                      if (current == null) return;
                                      setState(
                                        () => _hydrateFromProfile(current),
                                      );
                                      ref
                                          .read(
                                            editBusinessProfileFormProvider
                                                .notifier,
                                          )
                                          .clearErrors();
                                    },
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.sm + 4,
                                ),
                              ),
                              child: const Text('Reset'),
                            ),
                            const SizedBox(width: AppSpacing.sm + 4),
                          ],
                          FilledButton(
                            onPressed: formState.isSubmitting ? null : _save,
                            style: FilledButton.styleFrom(
                              backgroundColor: _saveButtonColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                                vertical: AppSpacing.sm + 4,
                              ),
                            ),
                            child: formState.isSubmitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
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
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.child,
    this.required = false,
    this.errorText,
  });

  final String label;
  final Widget child;
  final bool required;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
            if (required)
              const Text(
                ' *',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.error,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        child,
        if (errorText != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            errorText!,
            style: const TextStyle(fontSize: 12, color: AppColors.error),
          ),
        ],
      ],
    );
  }
}

class _OutlinedField extends StatelessWidget {
  const _OutlinedField({
    required this.controller,
    required this.hintText,
    this.keyboardType,
    this.minLines = 1,
    this.maxLines = 1,
    this.inputFormatters,
    this.readOnly = false,
  });

  static const _fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(6)),
    borderSide: BorderSide(color: Color(0xFFCCCCCC)),
  );

  final TextEditingController controller;
  final String hintText;
  final TextInputType? keyboardType;
  final int minLines;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      minLines: minLines,
      maxLines: maxLines,
      readOnly: readOnly,
      inputFormatters: inputFormatters,
      style: const TextStyle(color: Colors.black87),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(color: Colors.grey),
        border: _fieldBorder,
        enabledBorder: _fieldBorder,
        focusedBorder: _fieldBorder,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 4,
          vertical: AppSpacing.sm + 4,
        ),
      ),
    );
  }
}

class _OutlinedDropdown<T> extends StatelessWidget {
  const _OutlinedDropdown({
    required this.value,
    required this.hintText,
    required this.items,
    required this.onChanged,
  });

  static const _fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(6)),
    borderSide: BorderSide(color: Color(0xFFCCCCCC)),
  );

  final T? value;
  final String hintText;
  final List<T> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      hint: Text(
        'Select $hintText',
        style: const TextStyle(color: Colors.grey),
      ),
      dropdownColor: Colors.white,
      style: const TextStyle(color: Colors.black87),
      decoration: const InputDecoration(
        border: _fieldBorder,
        enabledBorder: _fieldBorder,
        focusedBorder: _fieldBorder,
        contentPadding: EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 4,
          vertical: AppSpacing.sm + 4,
        ),
      ),
      isExpanded: true,
      items: items
          .map(
            (item) => DropdownMenuItem<T>(
              value: item,
              child: Text(
                item.toString(),
                style: const TextStyle(color: Colors.black87),
              ),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
  }
}
