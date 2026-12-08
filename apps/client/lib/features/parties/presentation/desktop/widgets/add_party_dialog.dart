import 'dart:async';
import 'dart:math' as math;

import 'package:billing_baba/core/network/api_validation_exception.dart';
import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/routing/app_navigator_key.dart';
import 'package:billing_baba/core/theme/app_scroll_behavior.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/license_required_exception.dart';
import 'package:billing_baba/features/licensing/presentation/license_required_ui.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_dialog.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/application/commerce_settings_provider.dart';
import 'package:billing_baba/features/parties/application/device_contact_import_service.dart';
import 'package:billing_baba/features/parties/application/gstin_verification_error_mapper.dart';
import 'package:billing_baba/features/parties/application/gstin_verification_service.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_error_mapper.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/models/add_party_result.dart';
import 'package:billing_baba/features/parties/models/gstin_verification_response.dart';
import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/models/party_relationship_status.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_relationship_status_dot_row.dart';
import 'package:billing_baba/features/parties/models/party_additional_phone_detail.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/add_party_additional_phone_dialog.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_actions.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/create_party_group_dialog.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_profile_image_editor.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_settings_side_panel.dart';
import 'package:billing_baba/features/parties/presentation/mobile/mobile_bulk_contact_import.dart';
import 'package:billing_baba/features/parties/presentation/mobile/widgets/add_party/mobile_add_party_tab_bar.dart';
import 'package:billing_baba/features/parties/presentation/mobile/widgets/add_party/mobile_add_party_theme.dart';
import 'package:billing_baba/features/parties/presentation/mobile/widgets/device_contact_picker_sheet.dart';
import 'package:billing_baba/features/parties/presentation/widgets/gstin_verification_dialogs.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/settings/application/party_settings_provider.dart';
import 'package:billing_baba/features/settings/models/party_settings.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/features/parties/utils/party_group_preference.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_indian_state_select_dropdown.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_searchable_select_dropdown.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_single_date_picker.dart';
import 'package:billing_baba/shared/constants/item_price_limits.dart';
import 'package:billing_baba/shared/utils/clear_zero_decimal_on_focus.dart';
import 'package:billing_baba/shared/utils/gstin_auto_verification.dart';
import 'package:billing_baba/shared/utils/gstin_validator.dart';
import 'package:billing_baba/shared/utils/gstin_verification_autofill.dart';
import 'package:billing_baba/shared/utils/indian_address_parser.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:billing_baba/shared/widgets/close_form_dialog.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_sheet_models.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_sheets.dart';
import 'package:billing_baba/shared/widgets/text_input_dialog.dart';
import 'package:billing_baba/shared/widgets/transaction_success_toast.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';

export 'package:billing_baba/features/parties/models/add_party_result.dart';

const _cardBorder = Color(0xFFE0E0E0);
const _partySectionPanelFill = Color(0xFFF7F8FA);
const _partySectionPanelBorder = Color(0xFFE8EAED);
const _gstLeftColumnWidth = 220.0;
const _defaultDecimal = '0.00';
const _defaultState = 'Andhra Pradesh';
const _saveBlue = Color(0xFF42A5F5);
const _vyaparReceiveRadioColor = Color(0xFF00897B);
const _openingBalanceAmountFieldWidth = 196.0;
const _openingBalanceDateFieldWidth = 196.0;

enum _PartyDialogDensityTier { comfortable, compact, tight }

/// Responsive spacing and control sizes so the party dialog fits with less scrolling.
class _PartyDialogDensity {
  const _PartyDialogDensity({
    required this.tier,
    required this.pagePaddingH,
    required this.pagePaddingTop,
    required this.pagePaddingBottom,
    required this.sectionGap,
    required this.gridRowGap,
    required this.profileImageSize,
    required this.addressMinLines,
    required this.showHeaderSubtitle,
    required this.headerTitleSize,
    required this.gstTwoColumnMinWidth,
    required this.gstLeftColumnWidth,
    required this.tabIconSize,
    required this.footerVerticalPadding,
    required this.controlHeight,
    required this.fieldFontSize,
  });

  final _PartyDialogDensityTier tier;
  final double pagePaddingH;
  final double pagePaddingTop;
  final double pagePaddingBottom;
  final double sectionGap;
  final double gridRowGap;
  final double profileImageSize;
  final int addressMinLines;
  final bool showHeaderSubtitle;
  final double headerTitleSize;
  final double gstTwoColumnMinWidth;
  final double gstLeftColumnWidth;
  final double tabIconSize;
  final double footerVerticalPadding;
  final double controlHeight;
  final double fieldFontSize;

  bool get useCompactFields => tier != _PartyDialogDensityTier.comfortable;
  bool get isTight => tier == _PartyDialogDensityTier.tight;

  _PartyDialogDensity copyWith({
    double? controlHeight,
    double? fieldFontSize,
  }) {
    return _PartyDialogDensity(
      tier: tier,
      pagePaddingH: pagePaddingH,
      pagePaddingTop: pagePaddingTop,
      pagePaddingBottom: pagePaddingBottom,
      sectionGap: sectionGap,
      gridRowGap: gridRowGap,
      profileImageSize: profileImageSize,
      addressMinLines: addressMinLines,
      showHeaderSubtitle: showHeaderSubtitle,
      headerTitleSize: headerTitleSize,
      gstTwoColumnMinWidth: gstTwoColumnMinWidth,
      gstLeftColumnWidth: gstLeftColumnWidth,
      tabIconSize: tabIconSize,
      footerVerticalPadding: footerVerticalPadding,
      controlHeight: controlHeight ?? this.controlHeight,
      fieldFontSize: fieldFontSize ?? this.fieldFontSize,
    );
  }

  static const comfortable = _PartyDialogDensity(
    tier: _PartyDialogDensityTier.comfortable,
    pagePaddingH: FormSpacing.page,
    pagePaddingTop: FormSpacing.section + 4,
    pagePaddingBottom: FormSpacing.section + 8,
    sectionGap: FormSpacing.section,
    gridRowGap: 20,
    profileImageSize: 108,
    addressMinLines: 3,
    showHeaderSubtitle: true,
    headerTitleSize: 18,
    gstTwoColumnMinWidth: 720,
    gstLeftColumnWidth: _gstLeftColumnWidth,
    tabIconSize: 16,
    footerVerticalPadding: AppSpacing.sm,
    controlHeight: saleFieldHeight,
    fieldFontSize: 14,
  );

  static const compact = _PartyDialogDensity(
    tier: _PartyDialogDensityTier.compact,
    pagePaddingH: 14,
    pagePaddingTop: 8,
    pagePaddingBottom: 8,
    sectionGap: 6,
    gridRowGap: 10,
    profileImageSize: 80,
    addressMinLines: 2,
    showHeaderSubtitle: true,
    headerTitleSize: 16,
    gstTwoColumnMinWidth: 920,
    gstLeftColumnWidth: 188,
    tabIconSize: 14,
    footerVerticalPadding: 5,
    controlHeight: 36,
    fieldFontSize: 13,
  );

  static const tight = _PartyDialogDensity(
    tier: _PartyDialogDensityTier.tight,
    pagePaddingH: 10,
    pagePaddingTop: 6,
    pagePaddingBottom: 6,
    sectionGap: 4,
    gridRowGap: 6,
    profileImageSize: 64,
    addressMinLines: 1,
    showHeaderSubtitle: false,
    headerTitleSize: 15,
    gstTwoColumnMinWidth: 10000,
    gstLeftColumnWidth: 180,
    tabIconSize: 13,
    footerVerticalPadding: 3,
    controlHeight: saleCompactFieldHeight,
    fieldFontSize: 12,
  );

  static _PartyDialogDensity from(BoxConstraints constraints) {
    final height = constraints.maxHeight;
    final width = constraints.maxWidth;
    if (!height.isFinite || height <= 0) return comfortable;

    final minSide = math.min(height, width);
    final _PartyDialogDensity base;
    if (minSide < 660 || height < 680 || width < 860) {
      base = tight;
    } else if (minSide < 820 || height < 820 || width < 1000) {
      base = compact;
    } else {
      base = comfortable;
    }

    // Scale single-line control height and text with viewport height.
    final h = height.clamp(560.0, 1040.0);
    final t = (h - 560) / (1040 - 560);
    final controlHeight =
        saleCompactFieldHeight + t * (saleFieldHeight - saleCompactFieldHeight);
    final fieldFontSize = 12.0 + t * 2.0;

    return base.copyWith(
      controlHeight: controlHeight,
      fieldFontSize: fieldFontSize,
    );
  }
}

class _PartyDialogDensityScope extends InheritedWidget {
  const _PartyDialogDensityScope({
    required this.density,
    required super.child,
  });

  final _PartyDialogDensity density;

  static _PartyDialogDensity of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_PartyDialogDensityScope>()
            ?.density ??
        _PartyDialogDensity.comfortable;
  }

  @override
  bool updateShouldNotify(_PartyDialogDensityScope oldWidget) {
    return density != oldWidget.density;
  }
}

/// Wider/taller than default ERP modals — party form has tabs and address blocks.
const _addPartyDialogWidth = 1280.0;
const _addPartyDialogMaxWidth = 1320.0;
const _addPartyDialogMaxHeightFactor = 0.93;

Future<AddPartyResult?> _showPartyDesktopDialog(
  BuildContext context, {
  required Widget child,
}) {
  return showFormDialog<AddPartyResult>(
    context: context,
    maxWidth: _addPartyDialogMaxWidth,
    maxHeightFactor: _addPartyDialogMaxHeightFactor,
    child: child,
  );
}

/// Shows the Add Party modal from sale forms and party pickers.
Future<AddPartyResult?> showAddPartyDialog(BuildContext context) {
  if (AppPlatform.current.isMobile) {
    return _showPartyFormMobileRoute(
      context,
      child: const AddPartyDialog(),
    );
  }
  return _showPartyDesktopDialog(
    context,
    child: const AddPartyDialog(),
  );
}

Future<AddPartyResult?> showAddPartyDialogWithContactPrefill(
  BuildContext context, {
  required DeviceContactPrefill prefill,
}) {
  if (AppPlatform.current.isMobile) {
    return _showPartyFormMobileRoute(
      context,
      child: AddPartyDialog(contactPrefill: prefill),
    );
  }
  return _showPartyDesktopDialog(
    context,
    child: AddPartyDialog(contactPrefill: prefill),
  );
}

/// Opens the same form pre-filled for editing an existing party.
Future<AddPartyResult?> showEditPartyDialog(
  BuildContext context, {
  required PartyModel party,
}) {
  if (AppPlatform.current.isMobile) {
    return _showPartyFormMobileRoute(
      context,
      child: AddPartyDialog(partyToEdit: party),
    );
  }
  return _showPartyDesktopDialog(
    context,
    child: AddPartyDialog(partyToEdit: party),
  );
}

/// Opens the add form prefilled from an existing party (new record on save).
Future<AddPartyResult?> showDuplicatePartyDialog(
  BuildContext context, {
  required PartyModel party,
}) {
  if (AppPlatform.current.isMobile) {
    return _showPartyFormMobileRoute(
      context,
      child: AddPartyDialog(duplicateFrom: party),
    );
  }
  return _showPartyDesktopDialog(
    context,
    child: AddPartyDialog(duplicateFrom: party),
  );
}

Future<AddPartyResult?> _showPartyFormMobileRoute(
  BuildContext context, {
  required Widget child,
}) {
  return Navigator.of(context).push<AddPartyResult>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => child,
    ),
  );
}

/// Entry point for adding a party — on mobile offers manual entry or contact import.
Future<AddPartyResult?> showAddPartyEntry(
  BuildContext context,
  WidgetRef ref,
) async {
  if (!AppPlatform.current.isMobile) {
    return showAddPartyDialog(context);
  }

  await showMobileAddOptionsSheet(
    context: context,
    title: 'Add Party',
    options: [
      MobileAddOption(
        label: 'Add manually',
        subtitle: 'Enter party details yourself',
        icon: Icons.person_add_outlined,
        onTap: () => showAddPartyDialog(context),
      ),
      MobileAddOption(
        label: 'Import from contacts',
        subtitle: 'Pick a contact from your phone',
        icon: Icons.contacts_outlined,
        iconColor: AppColors.primary,
        onTap: () => _openAddPartyFromContactImport(context, ref),
      ),
      MobileAddOption(
        label: 'Import multiple from contacts',
        subtitle: 'Create several parties at once',
        icon: Icons.contact_page_outlined,
        iconColor: AppColors.primary,
        onTap: () => openMobileBulkContactImport(context, ref),
      ),
    ],
  );
  return null;
}

Future<AddPartyResult?> _openAddPartyFromContactImport(
  BuildContext context,
  WidgetRef ref,
) async {
  final service = ref.read(deviceContactImportServiceProvider);
  if (!service.isSupported) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Contact import is only available on mobile devices.'),
        ),
      );
    }
    return showAddPartyDialog(context);
  }

  final permission = await service.requestAccess();
  if (!context.mounted) return null;

  switch (permission) {
    case DeviceContactPermissionResult.denied:
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Contacts permission denied. You can still add the party manually.',
          ),
        ),
      );
      return showAddPartyDialog(context);
    case DeviceContactPermissionResult.permanentlyDenied:
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Contacts permission required'),
          content: const Text(
            'Enable contacts access in system settings to import party details '
            'from your phone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(openAppSettings());
              },
              child: const Text('Open Settings'),
            ),
          ],
        ),
      );
      return showAddPartyDialog(context);
    case DeviceContactPermissionResult.unavailable:
      return showAddPartyDialog(context);
    case DeviceContactPermissionResult.granted:
      break;
  }

  final selected = await showDeviceContactPickerSheet(context);
  if (!context.mounted) return null;
  if (selected == null) return null;

  return _showPartyFormMobileRoute(
    context,
    child: AddPartyDialog(contactPrefill: selected.toPrefill()),
  );
}

class AddPartyDialog extends ConsumerStatefulWidget {
  const AddPartyDialog({
    this.partyToEdit,
    this.duplicateFrom,
    this.contactPrefill,
    super.key,
  });

  final PartyModel? partyToEdit;
  final PartyModel? duplicateFrom;
  final DeviceContactPrefill? contactPrefill;

  @override
  ConsumerState<AddPartyDialog> createState() => _AddPartyDialogState();
}

class _AddPartyDialogState extends ConsumerState<AddPartyDialog>
    with SingleTickerProviderStateMixin {
  static const _gstTypes = [
    'Unregistered/Consumer',
    'Registered Business - Regular',
    'Registered Business - Composition',
    'SEZ',
    'Overseas',
  ];

  static const _partyTypes = ['customer', 'supplier', 'both'];
  static const _partyTypeLabels = {
    'customer': 'Customer',
    'supplier': 'Supplier',
    'both': 'Both',
  };

  late final TabController _tabController;
  late final ScrollController _topFieldsScrollController;
  late final List<ScrollController> _tabScrollControllers;
  final _partyNameController = TextEditingController();
  final _legalNameController = TextEditingController();
  final _aliasController = TextEditingController();
  final _areaCodeController = TextEditingController();
  final _gstinController = TextEditingController();
  final _gstinFocusNode = FocusNode();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _billingAddressController = TextEditingController();
  final _shippingAddressController = TextEditingController();
  final _billingAddressLineController = TextEditingController();
  final _billingCityController = TextEditingController();
  final _billingPincodeController = TextEditingController();
  final _shippingAddressLineController = TextEditingController();
  final _shippingCityController = TextEditingController();
  final _shippingPincodeController = TextEditingController();
  final _openingBalanceController = TextEditingController();
  final _loyaltyPointsOpeningBalanceController = TextEditingController();
  final _creditLimitController = TextEditingController();
  final _openingBalanceFocusNode = FocusNode();
  final _loyaltyPointsFocusNode = FocusNode();
  final _creditLimitFocusNode = FocusNode();
  final _additionalField1Controller = TextEditingController();
  final _additionalField2Controller = TextEditingController();
  final _additionalField3Controller = TextEditingController();
  final _additionalField4DatePickerKey =
      GlobalKey<SaleSingleDatePickerAnchorState>();
  final List<PartyAdditionalPhoneDetail> _additionalPhoneEntries = [];
  final List<String?> _additionalPhoneErrors = [];
  final MenuController _partyPhonesMenuController = MenuController();
  final _openingBalanceAsOfDatePickerKey =
      GlobalKey<SaleSingleDatePickerAnchorState>();

  DateTime _openingBalanceAsOfDate = DateTime.now();
  OpeningBalanceDirection _openingBalanceDirection =
      OpeningBalanceDirection.toReceive;
  bool _useCustomCreditLimit = false;
  bool _additionalField1Enabled = false;
  bool _additionalField2Enabled = false;
  bool _additionalField3Enabled = false;
  bool _additionalField4Enabled = false;
  DateTime _additionalField4Date = DateTime.now();

  final _profileImageEditorKey = GlobalKey<PartyProfileImageEditorState>();
  String? _profileImageUrl;
  String? _profileMediaAssetId;

  String _gstType = 'Unregistered/Consumer';
  String _state = _defaultState;
  String _billingDetailState = _defaultState;
  String _shippingDetailState = _defaultState;
  static const _partyGroupSubgroupNone = 'No subgroup';

  String _partyGroupParent = '';
  String _partyGroupSubgroup = '';
  String _pinnedGroup = '';
  String _pinnedSubgroup = '';
  String _billingCountry = 'India';
  String _shippingCountry = 'India';
  bool _showShippingAddress = false;
  bool _shippingSameAsBilling = false;
  bool _shippingSameAsBillingManuallyUnchecked = false;
  bool _showDetailedBillingAddress = false;
  bool _showDetailedShippingAddress = false;
  String? _partyNameError;
  String? _phoneError;
  String? _emailError;
  String? _gstinError;
  String? _partyGroupError;
  String? _openingBalanceError;
  String? _creditLimitError;
  String? _loyaltyBalanceError;
  String _partyType = 'customer';
  PartyRelationshipStatus _partyStatusSelection =
      PartyRelationshipStatus.regular;
  String _defaultPriceTier = PriceTier.retail;
  bool _isSaving = false;
  bool _isVerifyingGstin = false;
  bool _allowPop = false;
  bool _isClosing = false;
  AddPartyResult? _initialPartySnapshot;
  String? _initialProfileImageUrl;
  String? _verifiedGstin;
  GstinVerificationResponse? _lastVerificationResponse;

  String get _closeFormTitle =>
      _isEditMode ? 'Close Edit Party' : 'Close Add Party';

  String _savedBillingAddressLine = '';
  String _savedBillingCity = '';
  String _savedBillingPincode = '';
  String _savedBillingState = _defaultState;
  String _savedBillingCountry = 'India';

  String _savedShippingAddressLine = '';
  String _savedShippingCity = '';
  String _savedShippingPincode = '';
  String _savedShippingState = _defaultState;
  String _savedShippingCountry = 'India';

  bool get _isEditMode => widget.partyToEdit != null;

  bool get _requiresGstin =>
      _gstType == 'Registered Business - Regular' ||
      _gstType == 'Registered Business - Composition' ||
      _gstType == 'SEZ';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _topFieldsScrollController = ScrollController();
    _tabScrollControllers = List.generate(3, (_) => ScrollController());
    _tabController.addListener(_onPartyTabChanged);
    _loyaltyPointsOpeningBalanceController.text = _defaultDecimal;
    final party = widget.partyToEdit;
    final duplicateFrom = widget.duplicateFrom;
    if (party != null) {
      _populateFromParty(party);
    } else if (duplicateFrom != null) {
      _populateFromParty(duplicateFrom, duplicateNameSuffix: ' (Copy)');
    } else {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _applyCreateDefaults(),
      );
    }

    ClearZeroDecimalOnFocus.bind(
      controller: _openingBalanceController,
      focusNode: _openingBalanceFocusNode,
    );
    ClearZeroDecimalOnFocus.bind(
      controller: _loyaltyPointsOpeningBalanceController,
      focusNode: _loyaltyPointsFocusNode,
    );
    ClearZeroDecimalOnFocus.bind(
      controller: _creditLimitController,
      focusNode: _creditLimitFocusNode,
    );

    final prefill = widget.contactPrefill;
    if (prefill != null) {
      _applyContactPrefill(prefill);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _capturePartyFormSnapshot();
    });
  }

  void _capturePartyFormSnapshot() {
    _initialPartySnapshot = _buildResult();
    _initialProfileImageUrl = _profileImageUrl;
  }

  bool _hasUnsavedPartyChanges() {
    final initial = _initialPartySnapshot;
    if (initial == null) return false;
    if (!_partyResultsEqual(initial, _buildResult())) return true;
    if (_profileImageUrl != _initialProfileImageUrl) return true;
    final editor = _profileImageEditorKey.currentState;
    if (editor != null && editor.hasPendingUpload) return true;
    return false;
  }

  bool _partyResultsEqual(AddPartyResult a, AddPartyResult b) {
    bool sameDate(DateTime? x, DateTime? y) {
      if (x == null && y == null) return true;
      if (x == null || y == null) return false;
      return _dateOnly(x) == _dateOnly(y);
    }

    bool samePhoneDetails(
      List<PartyAdditionalPhoneDetail> left,
      List<PartyAdditionalPhoneDetail> right,
    ) {
      if (left.length != right.length) return false;
      for (var i = 0; i < left.length; i++) {
        if (left[i].phone != right[i].phone ||
            left[i].label != right[i].label) {
          return false;
        }
      }
      return true;
    }

    return a.partyName == b.partyName &&
        a.legalName == b.legalName &&
        a.alias == b.alias &&
        a.partyType == b.partyType &&
        a.relationshipStatus == b.relationshipStatus &&
        a.isActive == b.isActive &&
        a.gstin == b.gstin &&
        a.phone == b.phone &&
        a.gstType == b.gstType &&
        a.state == b.state &&
        a.email == b.email &&
        a.billingAddress == b.billingAddress &&
        a.shippingAddress == b.shippingAddress &&
        a.partyGroup == b.partyGroup &&
        a.areaCode == b.areaCode &&
        a.addressLine == b.addressLine &&
        a.city == b.city &&
        a.pincode == b.pincode &&
        a.country == b.country &&
        a.shippingAddressLine == b.shippingAddressLine &&
        a.shippingCity == b.shippingCity &&
        a.shippingPincode == b.shippingPincode &&
        a.shippingCountry == b.shippingCountry &&
        a.openingBalance == b.openingBalance &&
        sameDate(a.openingBalanceAsOfDate, b.openingBalanceAsOfDate) &&
        a.loyaltyPointsOpeningBalance == b.loyaltyPointsOpeningBalance &&
        sameDate(a.loyaltyPointsAsOfDate, b.loyaltyPointsAsOfDate) &&
        a.hasCustomCreditLimit == b.hasCustomCreditLimit &&
        a.creditLimit == b.creditLimit &&
        a.additionalField1Enabled == b.additionalField1Enabled &&
        a.additionalField1 == b.additionalField1 &&
        a.additionalField2Enabled == b.additionalField2Enabled &&
        a.additionalField2 == b.additionalField2 &&
        a.additionalField3Enabled == b.additionalField3Enabled &&
        a.additionalField3 == b.additionalField3 &&
        a.additionalField4Enabled == b.additionalField4Enabled &&
        a.additionalField4 == b.additionalField4 &&
        a.defaultPriceTier == b.defaultPriceTier &&
        _listEquals(a.additionalPhones, b.additionalPhones) &&
        samePhoneDetails(a.additionalPhoneDetails, b.additionalPhoneDetails);
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _requestClose() async {
    if (_isClosing || _allowPop || _isSaving) return;
    _isClosing = true;
    try {
      if (_hasUnsavedPartyChanges()) {
        final confirmed = await showCloseFormDialog(
          context,
          title: _closeFormTitle,
        );
        if (!confirmed || !mounted) return;
      }
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    } finally {
      _isClosing = false;
    }
  }

  void _popDialog([AddPartyResult? result]) {
    _allowPop = true;
    Navigator.of(context).pop(result);
  }

  Widget _wrapWithCloseGuard(Widget child) {
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _requestClose();
      },
      child: child,
    );
  }

  void _applyCreateDefaults() {
    if (!mounted || _isEditMode || widget.duplicateFrom != null) return;

    final businessState = ref
        .read(businessProfileProvider)
        .asData
        ?.value
        .state
        ?.trim();
    final resolvedState =
        businessState != null &&
            businessState.isNotEmpty &&
            SaleDropdownOptions.indianStates.contains(businessState)
        ? businessState
        : _defaultState;

    final groups = ref.read(partyGroupsProvider);
    final generalGroup = groups
        .where((group) => group.name.toLowerCase() == 'general')
        .map((group) => group.name)
        .firstOrNull;

    setState(() {
      _state = resolvedState;
      _billingDetailState = resolvedState;
      _shippingDetailState = resolvedState;
      _savedBillingState = resolvedState;
      _savedShippingState = resolvedState;
      if (generalGroup != null) {
        _applyStoredPartyGroup(generalGroup, groups);
      }
    });
    unawaited(_applyPinnedPartyGroup());
  }

  String? get _businessId => ref.read(currentBusinessProvider)?.id;

  /// Loads the pinned default group/subgroup; applies it to a new party when
  /// [apply] is true and the pinned entries still exist.
  Future<void> _applyPinnedPartyGroup({bool apply = true}) async {
    final businessId = _businessId;
    if (businessId == null) return;
    final pinned = await PartyGroupPreference.read(businessId);
    if (!mounted) return;
    final entries = ref.read(partyGroupsProvider);
    bool exists(String name) =>
        name.isNotEmpty &&
        entries.any((e) => e.name.toLowerCase() == name.toLowerCase());
    final group = exists(pinned.group) ? pinned.group : '';
    final subgroup = group.isNotEmpty && exists(pinned.subgroup)
        ? pinned.subgroup
        : '';
    setState(() {
      _pinnedGroup = group;
      _pinnedSubgroup = subgroup;
      if (apply && group.isNotEmpty) {
        _applyStoredPartyGroup(subgroup.isNotEmpty ? subgroup : group, entries);
      }
    });
  }

  Future<void> _togglePinGroup() async {
    final businessId = _businessId;
    final group = _partyGroupParent.trim();
    if (businessId == null || group.isEmpty) return;
    if (_pinnedGroup == group) {
      await PartyGroupPreference.clearGroup(businessId);
    } else {
      await PartyGroupPreference.writeGroup(
        businessId,
        group,
        keepSubgroup: false,
      );
    }
    await _applyPinnedPartyGroup(apply: false);
  }

  Future<void> _togglePinSubgroup() async {
    final businessId = _businessId;
    final group = _partyGroupParent.trim();
    final subgroup = _partyGroupSubgroup.trim();
    if (businessId == null || group.isEmpty || subgroup.isEmpty) return;
    if (_pinnedSubgroup == subgroup) {
      await PartyGroupPreference.clearSubgroup(businessId);
    } else {
      await PartyGroupPreference.writeSubgroup(
        businessId,
        group: group,
        subgroup: subgroup,
      );
    }
    await _applyPinnedPartyGroup(apply: false);
  }

  String get _storedPartyGroup {
    final subgroup = _partyGroupSubgroup.trim();
    if (subgroup.isNotEmpty) return subgroup;
    return _partyGroupParent.trim();
  }

  void _applyStoredPartyGroup(
    String stored,
    List<PartyGroupEntry> entries,
  ) {
    final trimmed = stored.trim();
    if (trimmed.isEmpty) {
      _partyGroupParent = '';
      _partyGroupSubgroup = '';
      return;
    }
    final parent = parentPartyGroupName(entries, trimmed);
    if (parent != null && parent.isNotEmpty) {
      _partyGroupParent = parent;
      _partyGroupSubgroup = trimmed;
      return;
    }
    _partyGroupParent = trimmed;
    _partyGroupSubgroup = '';
  }

  String _resolvedBusinessState() {
    final businessState = ref
        .read(businessProfileProvider)
        .asData
        ?.value
        .state
        ?.trim();
    if (businessState != null &&
        businessState.isNotEmpty &&
        SaleDropdownOptions.indianStates.contains(businessState)) {
      return businessState;
    }
    return _defaultState;
  }

  void _applyContactPrefill(DeviceContactPrefill prefill) {
    if (prefill.displayName.trim().isNotEmpty) {
      _partyNameController.text = prefill.displayName.trim();
    }
    if (prefill.phones.isNotEmpty) {
      _phoneController.text = prefill.phones.first;
      if (prefill.phones.length > 1) {
        _setAdditionalPhoneEntries(
          prefill.phones
              .sublist(1)
              .map((phone) => PartyAdditionalPhoneDetail(phone: phone))
              .toList(),
        );
      }
    }
    final email = prefill.email?.trim();
    if (email != null && email.isNotEmpty) {
      _emailController.text = email;
    }
    final address = prefill.address?.trim();
    if (address != null && address.isNotEmpty) {
      _billingAddressController.text = address;
    }
  }

  Future<void> _importContactIntoForm() async {
    final service = ref.read(deviceContactImportServiceProvider);
    if (!service.isSupported) return;

    final permission = await service.requestAccess();
    if (!mounted) return;

    switch (permission) {
      case DeviceContactPermissionResult.denied:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Contacts permission denied. Enter details manually.',
            ),
          ),
        );
        return;
      case DeviceContactPermissionResult.permanentlyDenied:
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Contacts permission required'),
            content: const Text(
              'Enable contacts access in system settings to import details.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  unawaited(openAppSettings());
                },
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
        return;
      case DeviceContactPermissionResult.unavailable:
        return;
      case DeviceContactPermissionResult.granted:
        break;
    }

    final selected = await showDeviceContactPickerSheet(context);
    if (!mounted || selected == null) return;
    setState(() => _applyContactPrefill(selected.toPrefill()));
  }

  void _setAdditionalPhoneEntries(List<PartyAdditionalPhoneDetail> entries) {
    _additionalPhoneEntries
      ..clear()
      ..addAll(entries.take(kMaxPartyAdditionalPhones));
    _additionalPhoneErrors.clear();
  }

  Future<void> _promptAdditionalPhone({int? editIndex}) async {
    if (editIndex == null &&
        _additionalPhoneEntries.length >= kMaxPartyAdditionalPhones) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('You can add up to $kMaxPartyAdditionalPhones numbers'),
        ),
      );
      return;
    }

    final initial = editIndex != null
        ? _additionalPhoneEntries[editIndex]
        : null;
    final entry = await showAddPartyAdditionalPhoneDialog(
      context,
      initial: initial,
      onDelete: editIndex != null
          ? () => _removeAdditionalPhoneEntry(editIndex)
          : null,
    );
    if (!mounted || entry == null) return;

    final normalized = PartyModel.normalizePhone(entry.phone);
    if (normalized.isEmpty) return;

    final primary = PartyModel.normalizePhone(_phoneController.text);
    if (normalized == primary && editIndex == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This number matches the primary mobile')),
      );
      return;
    }

    for (var i = 0; i < _additionalPhoneEntries.length; i++) {
      if (editIndex != null && i == editIndex) continue;
      if (PartyModel.normalizePhone(_additionalPhoneEntries[i].phone) ==
          normalized) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This number is already added')),
        );
        return;
      }
    }

    final duplicateError = _checkDuplicatePhoneNumber(normalized);
    if (duplicateError != null &&
        (editIndex == null ||
            PartyModel.normalizePhone(
                  _additionalPhoneEntries[editIndex].phone,
                ) !=
                normalized)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(duplicateError)),
      );
      return;
    }

    setState(() {
      if (editIndex != null) {
        _additionalPhoneEntries[editIndex] = entry;
      } else {
        _additionalPhoneEntries.add(entry);
      }
    });
  }

  void _removeAdditionalPhoneEntry(int index) {
    setState(() {
      _additionalPhoneEntries.removeAt(index);
      if (index < _additionalPhoneErrors.length) {
        _additionalPhoneErrors.removeAt(index);
      }
    });
  }

  void _promoteAdditionalPhoneToPrimary(int index) {
    if (index < 0 || index >= _additionalPhoneEntries.length) return;
    setState(() {
      final selected = _additionalPhoneEntries[index];
      final formerPrimary = PartyModel.normalizePhone(_phoneController.text);
      _phoneController.text = PartyModel.normalizePhone(selected.phone);
      _additionalPhoneEntries[index] = PartyAdditionalPhoneDetail(
        phone: formerPrimary,
        label: selected.label,
      );
      if (index < _additionalPhoneErrors.length) {
        _additionalPhoneErrors[index] = null;
      }
      _phoneError = null;
    });
  }

  void _populateFromParty(PartyModel party, {String? duplicateNameSuffix}) {
    _partyNameController.text = Validators.normalizeMasterName(
      duplicateNameSuffix == null
          ? party.name
          : '${party.name}$duplicateNameSuffix',
    );
    _legalNameController.text = party.legalName.trim().isEmpty
        ? ''
        : Validators.capitalizeFirstLetter(party.legalName);
    _aliasController.text = party.alias;
    _areaCodeController.text = party.areaCode;
    _partyType = party.partyType;
    _partyStatusSelection = party.isActive
        ? party.relationshipStatus
        : PartyRelationshipStatus.inactive;
    _gstinController.text = party.gstin.trim().isEmpty
        ? ''
        : GstinValidator.normalize(party.gstin);
    if (party.phone != '+91 00000 00000') {
      final normalizedPhone = PartyModel.normalizePhone(party.phone);
      if (normalizedPhone.isNotEmpty) {
        _phoneController.text = normalizedPhone;
      }
    }
    _setAdditionalPhoneEntries(party.additionalPhoneDetails);
    _emailController.text = party.email;
    _billingAddressController.text = party.billingAddress;
    _shippingAddressController.text = party.shippingAddress;
    _gstType = party.gstType.isNotEmpty
        ? party.gstType
        : 'Unregistered/Consumer';
    _state = party.state.isNotEmpty ? party.state : _resolvedBusinessState();
    _applyStoredPartyGroup(
      party.partyGroup,
      ref.read(partyGroupsProvider),
    );
    if (duplicateNameSuffix == null) {
      _profileImageUrl = party.profileImageUrl;
      _profileMediaAssetId = party.profileMediaAssetId;
    }

    final resolvedState = party.state.isNotEmpty
        ? party.state
        : _resolvedBusinessState();
    _savedBillingAddressLine = party.addressLine;
    _savedBillingCity = party.city;
    _savedBillingPincode = Validators.normalizePincode(party.pincode) ?? '';
    _savedBillingState = resolvedState;
    _savedBillingCountry = party.country.isNotEmpty ? party.country : 'India';
    _billingAddressLineController.text = party.addressLine;
    _billingCityController.text = party.city;
    _billingPincodeController.text =
        Validators.normalizePincode(party.pincode) ?? '';
    _billingDetailState = _savedBillingState;
    _billingCountry = _savedBillingCountry;

    _savedShippingAddressLine = party.shippingAddressLine;
    _savedShippingCity = party.shippingCity;
    _savedShippingPincode =
        Validators.normalizePincode(party.shippingPincode) ?? '';
    _savedShippingState = party.state.isNotEmpty
        ? party.state
        : _resolvedBusinessState();
    _savedShippingCountry = party.shippingCountry.isNotEmpty
        ? party.shippingCountry
        : 'India';
    _shippingAddressLineController.text = party.shippingAddressLine;
    _shippingCityController.text = party.shippingCity;
    _shippingPincodeController.text =
        Validators.normalizePincode(party.shippingPincode) ?? '';
    _shippingDetailState = _savedShippingState;
    _shippingCountry = _savedShippingCountry;

    _showShippingAddress =
        party.shippingAddress.isNotEmpty ||
        party.shippingAddressLine.isNotEmpty;
    _shippingSameAsBilling =
        _showShippingAddress && _shippingMatchesBillingFields();
    _shippingSameAsBillingManuallyUnchecked =
        _showShippingAddress && !_shippingSameAsBilling;
    _showDetailedShippingAddress =
        _savedShippingAddressLine.isNotEmpty ||
        _savedShippingCity.isNotEmpty ||
        _savedShippingPincode.isNotEmpty;

    _openingBalanceDirection = PartyModel.openingBalanceDirection(
      party.openingBalance,
    );
    final openingMagnitude = party.openingBalance.abs();
    _openingBalanceController.text = openingMagnitude == 0
        ? ''
        : formatIndianDecimalInput(openingMagnitude);
    _openingBalanceAsOfDate = party.openingBalanceAsOfDate ?? DateTime.now();

    _loyaltyPointsOpeningBalanceController.text =
        party.loyaltyPointsOpeningBalance.trim().isEmpty
        ? _defaultDecimal
        : party.loyaltyPointsOpeningBalance.trim();

    _useCustomCreditLimit = party.hasCustomCreditLimit;
    _creditLimitController.text = party.hasCustomCreditLimit
        ? _optionalIndianAmountField(
            double.tryParse(party.creditLimit.replaceAll(',', '')) ?? 0,
          )
        : '';

    _additionalField1Enabled = party.additionalField1.isNotEmpty;
    _additionalField1Controller.text = party.additionalField1;
    _additionalField2Enabled = party.additionalField2.isNotEmpty;
    _additionalField2Controller.text = party.additionalField2;
    _additionalField3Enabled = party.additionalField3.isNotEmpty;
    _additionalField3Controller.text = party.additionalField3;
    _additionalField4Enabled = party.additionalField4.isNotEmpty;
    final field4Parsed = DateTime.tryParse(party.additionalField4);
    _additionalField4Date = field4Parsed != null
        ? _dateOnly(field4Parsed)
        : _dateOnly(DateTime.now());
    _defaultPriceTier = party.defaultPriceTier;
  }

  List<String> _collectAdditionalPhones() {
    return _additionalPhoneEntries
        .map((entry) => entry.phone.trim())
        .where((phone) => phone.isNotEmpty)
        .toList();
  }

  void _onPartyTabChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onPartyTabChanged);
    _tabController.dispose();
    _topFieldsScrollController.dispose();
    for (final controller in _tabScrollControllers) {
      controller.dispose();
    }
    _partyNameController.dispose();
    _legalNameController.dispose();
    _aliasController.dispose();
    _areaCodeController.dispose();
    _gstinController.dispose();
    _gstinFocusNode.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _billingAddressController.dispose();
    _shippingAddressController.dispose();
    _billingAddressLineController.dispose();
    _billingCityController.dispose();
    _billingPincodeController.dispose();
    _shippingAddressLineController.dispose();
    _shippingCityController.dispose();
    _shippingPincodeController.dispose();
    _openingBalanceController.dispose();
    _loyaltyPointsOpeningBalanceController.dispose();
    _creditLimitController.dispose();
    _openingBalanceFocusNode.dispose();
    _loyaltyPointsFocusNode.dispose();
    _creditLimitFocusNode.dispose();
    _additionalField1Controller.dispose();
    _additionalField2Controller.dispose();
    _additionalField3Controller.dispose();
    super.dispose();
  }

  PartyRelationshipStatus _resolvedRelationshipStatusForSave() {
    if (_partyStatusSelection == PartyRelationshipStatus.inactive) {
      return widget.partyToEdit?.relationshipStatus ??
          widget.duplicateFrom?.relationshipStatus ??
          PartyRelationshipStatus.regular;
    }
    return _partyStatusSelection;
  }

  AddPartyResult _buildResult() {
    _prepareAddressesForSave();
    return AddPartyResult(
      partyName: Validators.normalizeMasterName(_partyNameController.text),
      legalName: _legalNameController.text.trim().isEmpty
          ? ''
          : Validators.capitalizeFirstLetter(_legalNameController.text),
      alias: _aliasController.text.trim(),
      partyType: _partyType,
      relationshipStatus: _resolvedRelationshipStatusForSave(),
      isActive: _partyStatusSelection != PartyRelationshipStatus.inactive,
      gstin: _gstinController.text.trim().isEmpty
          ? ''
          : GstinValidator.normalize(_gstinController.text),
      phone: _phoneController.text.trim(),
      additionalPhones: _collectAdditionalPhones(),
      additionalPhoneDetails: List<PartyAdditionalPhoneDetail>.from(
        _additionalPhoneEntries,
      ),
      gstType: _gstType,
      state: _state,
      email: _emailController.text.trim(),
      billingAddress: _billingAddressController.text.trim(),
      shippingAddress: _showShippingAddress
          ? (_shippingSameAsBilling
                ? _billingAddressController.text.trim()
                : _shippingAddressController.text.trim())
          : '',
      partyGroup: _storedPartyGroup,
      areaCode: _areaCodeController.text.trim(),
      addressLine: _savedBillingAddressLine,
      city: _savedBillingCity,
      pincode: _savedBillingPincode,
      country: _savedBillingCountry,
      shippingAddressLine: _shippingSameAsBilling && _showShippingAddress
          ? _savedBillingAddressLine
          : _savedShippingAddressLine,
      shippingCity: _shippingSameAsBilling && _showShippingAddress
          ? _savedBillingCity
          : _savedShippingCity,
      shippingPincode: _shippingSameAsBilling && _showShippingAddress
          ? _savedBillingPincode
          : _savedShippingPincode,
      shippingCountry: _shippingSameAsBilling && _showShippingAddress
          ? _savedBillingCountry
          : _savedShippingCountry,
      openingBalance: PartyModel.signedOpeningBalanceString(
        magnitude: _normalizedDecimal(_openingBalanceController.text),
        direction: _openingBalanceDirection,
      ),
      openingBalanceAsOfDate: _openingBalanceAsOfDate,
      loyaltyPointsOpeningBalance: _normalizedDecimal(
        _loyaltyPointsOpeningBalanceController.text,
      ),
      loyaltyPointsAsOfDate: _openingBalanceAsOfDate,
      hasCustomCreditLimit: _useCustomCreditLimit,
      creditLimit: _useCustomCreditLimit
          ? _normalizedDecimal(_creditLimitController.text)
          : '',
      additionalField1Enabled: _additionalField1Enabled,
      additionalField1: _additionalField1Enabled
          ? _additionalField1Controller.text.trim()
          : '',
      additionalField2Enabled: _additionalField2Enabled,
      additionalField2: _additionalField2Enabled
          ? _additionalField2Controller.text.trim()
          : '',
      additionalField3Enabled: _additionalField3Enabled,
      additionalField3: _additionalField3Enabled
          ? _additionalField3Controller.text.trim()
          : '',
      additionalField4Enabled: _additionalField4Enabled,
      additionalField4: _additionalField4Enabled
          ? _serializedAdditionalField4()
          : '',
      defaultPriceTier: _defaultPriceTier,
    );
  }

  String _serializedAdditionalField4() {
    final date = _dateOnly(_additionalField4Date);
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  String _normalizedDecimal(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? _defaultDecimal : trimmed;
  }

  String _optionalIndianAmountField(double value) {
    final clamped = ItemPriceLimits.clamp(value);
    if (clamped == 0) return '';
    return formatIndianDecimalInput(clamped);
  }

  String? _validateCreditLimitAmount(String value) {
    final formatError = Validators.nonNegativeDecimalAmount(value);
    if (formatError != null) return formatError;
    final parsed = parseIndianDecimalInput(value);
    if (parsed > ItemPriceLimits.maxAmount) {
      return 'Maximum credit limit is ₹${ItemPriceLimits.maxAmountIndianLabel}';
    }
    return null;
  }

  String? _validateOpeningBalanceAmount(String value) {
    final formatError = Validators.nonNegativeDecimalAmount(value);
    if (formatError != null) return formatError;
    final parsed = parseIndianDecimalInput(value);
    if (parsed > ItemPriceLimits.maxAmount) {
      return 'Maximum opening balance is ₹${ItemPriceLimits.maxAmountIndianLabel}';
    }
    return null;
  }

  String _composeAddress({
    required String addressLine,
    required String city,
    required String state,
    required String pincode,
    required String country,
  }) {
    final lines = <String>[
      if (addressLine.isNotEmpty) addressLine,
      if (city.isNotEmpty || state.isNotEmpty || pincode.isNotEmpty)
        [
          city,
          if (state.isNotEmpty) state,
          if (pincode.isNotEmpty) pincode,
        ].where((part) => part.isNotEmpty).join(', '),
      if (country.isNotEmpty && country != 'India') country,
    ];
    return lines.join('\n');
  }

  bool _billingAddressHasContent() {
    return _billingAddressController.text.trim().isNotEmpty ||
        _savedBillingAddressLine.trim().isNotEmpty ||
        _savedBillingCity.trim().isNotEmpty ||
        _savedBillingPincode.trim().isNotEmpty;
  }

  bool _shippingMatchesBillingFields() {
    return _shippingAddressController.text.trim() ==
            _billingAddressController.text.trim() &&
        _savedShippingAddressLine == _savedBillingAddressLine &&
        _savedShippingCity == _savedBillingCity &&
        _savedShippingPincode == _savedBillingPincode &&
        _savedShippingState == _savedBillingState &&
        _savedShippingCountry == _savedBillingCountry;
  }

  void _applyBillingDetailedDraftToSavedAndCompose() {
    final addressLine = _billingAddressLineController.text.trim();
    final city = _billingCityController.text.trim();
    final pincode =
        Validators.normalizePincode(_billingPincodeController.text.trim()) ??
        '';
    _savedBillingAddressLine = addressLine;
    _savedBillingCity = city;
    _savedBillingPincode = pincode;
    _billingPincodeController.text = pincode;
    _savedBillingState = _billingDetailState;
    _savedBillingCountry = _billingCountry;
    _billingAddressController.text = _composeAddress(
      addressLine: addressLine,
      city: city,
      state: _billingDetailState,
      pincode: pincode,
      country: _billingCountry,
    );
  }

  void _applyShippingDetailedDraftToSavedAndCompose() {
    final addressLine = _shippingAddressLineController.text.trim();
    final city = _shippingCityController.text.trim();
    final pincode =
        Validators.normalizePincode(_shippingPincodeController.text.trim()) ??
        '';
    _savedShippingAddressLine = addressLine;
    _savedShippingCity = city;
    _savedShippingPincode = pincode;
    _shippingPincodeController.text = pincode;
    _savedShippingState = _shippingDetailState;
    _savedShippingCountry = _shippingCountry;
    _shippingAddressController.text = _composeAddress(
      addressLine: addressLine,
      city: city,
      state: _shippingDetailState,
      pincode: pincode,
      country: _shippingCountry,
    );
  }

  void _syncShippingFromBilling({bool includeOpenBillingDraft = false}) {
    if (includeOpenBillingDraft && _showDetailedBillingAddress) {
      _applyBillingDetailedDraftToSavedAndCompose();
    }

    _shippingAddressController.text = _billingAddressController.text;
    _shippingAddressLineController.text = _billingAddressLineController.text;
    _shippingCityController.text = _billingCityController.text;
    _shippingPincodeController.text = _billingPincodeController.text;
    _shippingDetailState = _billingDetailState;
    _shippingCountry = _billingCountry;
    _savedShippingAddressLine = _savedBillingAddressLine;
    _savedShippingCity = _savedBillingCity;
    _savedShippingPincode = _savedBillingPincode;
    _savedShippingState = _savedBillingState;
    _savedShippingCountry = _savedBillingCountry;
  }

  void _prepareAddressesForSave() {
    if (_showDetailedBillingAddress) {
      _applyBillingDetailedDraftToSavedAndCompose();
    } else if (_showDetailedShippingAddress && !_shippingSameAsBilling) {
      _applyShippingDetailedDraftToSavedAndCompose();
    }
    if (_shippingSameAsBilling) {
      _syncShippingFromBilling();
    }
  }

  void _onBillingDetailedDraftChanged() {
    setState(() {
      _applyShippingAutoFillFromBilling(includeOpenBillingDraft: true);
    });
  }

  void _applyShippingAutoFillFromBilling({
    bool includeOpenBillingDraft = false,
  }) {
    final shippingEnabled = ref.read(partyShippingAddressEnabledProvider);
    if (!shippingEnabled || !_billingAddressHasContent()) return;

    _showShippingAddress = true;
    if (!_shippingSameAsBillingManuallyUnchecked) {
      _shippingSameAsBilling = true;
    }
    if (_shippingSameAsBilling) {
      _syncShippingFromBilling(
        includeOpenBillingDraft: includeOpenBillingDraft,
      );
      if (_showDetailedBillingAddress) {
        _showDetailedShippingAddress = true;
      }
    }
  }

  void _onBillingAddressChanged(String value) {
    setState(() {
      if (value.trim().isNotEmpty || _billingAddressHasContent()) {
        _applyShippingAutoFillFromBilling(
          includeOpenBillingDraft: _showDetailedBillingAddress,
        );
      } else if (_shippingSameAsBilling) {
        _syncShippingFromBilling();
      }
    });
  }

  void _restoreBillingDetailedDraft() {
    _billingAddressLineController.text = _savedBillingAddressLine;
    _billingCityController.text = _savedBillingCity;
    _billingPincodeController.text = _savedBillingPincode;
    _billingDetailState = _savedBillingState;
    _billingCountry = _savedBillingCountry;
  }

  /// When the one-line billing summary holds text that the structured parts
  /// don't describe (GST autofill, or text typed into the summary), split it
  /// into parts so opening the detailed view doesn't wipe the address.
  void _syncSavedBillingPartsFromSummary() {
    final summary = _billingAddressController.text.trim();
    if (summary.isEmpty) return;
    final composed = _composeAddress(
      addressLine: _savedBillingAddressLine,
      city: _savedBillingCity,
      state: _savedBillingState,
      pincode: _savedBillingPincode,
      country: _savedBillingCountry,
    );
    if (summary == composed.trim()) return;

    final parsed = IndianAddressParser.parse(summary);
    _savedBillingAddressLine = parsed.addressLine;
    _savedBillingCity = parsed.city;
    _savedBillingPincode = parsed.pincode;
    if (parsed.state != null) _savedBillingState = parsed.state!;
  }

  void _syncSavedShippingPartsFromSummary() {
    final summary = _shippingAddressController.text.trim();
    if (summary.isEmpty) return;
    final composed = _composeAddress(
      addressLine: _savedShippingAddressLine,
      city: _savedShippingCity,
      state: _savedShippingState,
      pincode: _savedShippingPincode,
      country: _savedShippingCountry,
    );
    if (summary == composed.trim()) return;

    final parsed = IndianAddressParser.parse(summary);
    _savedShippingAddressLine = parsed.addressLine;
    _savedShippingCity = parsed.city;
    _savedShippingPincode = parsed.pincode;
    if (parsed.state != null) _savedShippingState = parsed.state!;
  }

  void _restoreShippingDetailedDraft() {
    _shippingAddressLineController.text = _savedShippingAddressLine;
    _shippingCityController.text = _savedShippingCity;
    _shippingPincodeController.text = _savedShippingPincode;
    _shippingDetailState = _savedShippingState;
    _shippingCountry = _savedShippingCountry;
  }

  void _cancelDetailedBillingAddress() {
    setState(() {
      _restoreBillingDetailedDraft();
      _showDetailedBillingAddress = false;
    });
  }

  void _saveDetailedBillingAddress() {
    setState(() {
      _applyBillingDetailedDraftToSavedAndCompose();
      _applyShippingAutoFillFromBilling();
      _showDetailedBillingAddress = false;
      if (_shippingSameAsBilling) {
        _syncShippingFromBilling();
      }
    });
  }

  void _cancelDetailedShippingAddress() {
    setState(() {
      _restoreShippingDetailedDraft();
      _showDetailedShippingAddress = false;
    });
  }

  void _saveDetailedShippingAddress() {
    setState(() {
      _applyShippingDetailedDraftToSavedAndCompose();
      _showDetailedShippingAddress = false;
    });
  }

  String? _validateGstinField() {
    final value = _gstinController.text.trim();
    if (_requiresGstin && value.isEmpty) {
      return 'GSTIN is required for registered businesses';
    }
    return Validators.gstin(value);
  }

  Future<void> _verifyGstin() async {
    if (_isVerifyingGstin) return;

    final gstin = GstinValidator.normalize(_gstinController.text);
    if (!GstinValidator.isValid(gstin)) {
      setState(() => _gstinError = 'Please enter a valid GSTIN.');
      _gstinFocusNode.requestFocus();
      return;
    }

    setState(() {
      _isVerifyingGstin = true;
      _gstinError = null;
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
    } catch (error) {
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
    if (_gstinError != null || shouldClearVerified) {
      setState(() {
        if (_gstinError != null) _gstinError = null;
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
    final normalized = GstinValidator.normalize(_gstinController.text);
    final isVerified =
        _verifiedGstin != null &&
        normalized.isNotEmpty &&
        normalized == _verifiedGstin;
    final mobile = AppPlatform.current.isMobile;
    final iconSize = mobile ? MobileAddPartyTheme.gstinVerifyIconSize : 18.0;
    final constraints = mobile
        ? MobileAddPartyTheme.gstinVerifyIconConstraints
        : BoxConstraints.tightFor(
            width: _partyDensity().controlHeight - 8,
            height: _partyDensity().controlHeight - 2,
          );

    Widget suffixButton({
      required VoidCallback? onPressed,
      required Widget icon,
      required String tooltip,
    }) {
      final button = IconButton(
        onPressed: onPressed,
        icon: icon,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: constraints,
        visualDensity: VisualDensity.compact,
        alignment: mobile ? Alignment.centerRight : Alignment.center,
      );
      if (!mobile || MobileAddPartyTheme.gstinVerifyTrailingInset == 0) {
        return button;
      }
      return Padding(
        padding: const EdgeInsets.only(
          right: MobileAddPartyTheme.gstinVerifyTrailingInset,
        ),
        child: button,
      );
    }

    if (isVerified) {
      return suffixButton(
        onPressed: _isVerifyingGstin
            ? null
            : _showStoredGstinVerificationDetails,
        icon: Icon(Icons.check_circle, size: iconSize, color: verifiedColor),
        tooltip: 'View GST details',
      );
    }

    return suffixButton(
      onPressed: _isVerifyingGstin ? null : _verifyGstin,
      icon: Icon(
        Icons.search,
        size: iconSize,
        color: AppColors.textSecondary,
      ),
      tooltip: 'Verify GSTIN',
    );
  }

  /// Mobile GSTIN uses [InputDecoration.suffixIcon] so the icon pins to the
  /// trailing edge (Figma). Desktop keeps [SaleTextField]'s row suffix layout.
  Widget _buildMobileGstinField({
    required String hint,
    required bool hasError,
    String? errorText,
  }) {
    final density = _partyDensity();
    final fieldHeight = density.controlHeight;
    final fontSize = density.fieldFontSize;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: fieldHeight,
          child: TextField(
            controller: _gstinController,
            focusNode: _gstinFocusNode,
            style: _partyFieldTextStyle(),
            inputFormatters: gstinInputFormatters,
            maxLength: 15,
            buildCounter:
                (
                  context, {
                  required currentLength,
                  required isFocused,
                  maxLength,
                }) => null,
            onChanged: _handleGstinChanged,
            decoration:
                buildSaleFieldDecoration(
                  hint: hint,
                  hasError: hasError,
                  compact: density.useCompactFields,
                  suffixIcon: _buildGstinSuffixIcon(),
                  suffixIconConstraints:
                      MobileAddPartyTheme.gstinVerifyIconConstraints,
                ).copyWith(
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: saleSingleLineFieldPadding(
                      fieldHeight: fieldHeight,
                      fontSize: fontSize,
                    ).top,
                  ),
                ),
          ),
        ),
        if (hasError && errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 2),
            child: Text(
              errorText,
              style: const TextStyle(fontSize: 11, color: saleFieldErrorColor),
            ),
          ),
      ],
    );
  }

  void _applyGstinVerification(GstinDetails data) {
    final billingWasEmpty = _billingAddressController.text.trim().isEmpty;
    final partyName = data.tradeName.trim().isNotEmpty
        ? data.tradeName.trim()
        : data.legalName.trim();
    final legalName = data.legalName.trim();

    setState(() {
      _setControllerIfEmpty(_partyNameController, partyName);
      if (legalName.isNotEmpty) {
        _legalNameController.text =
            CapitalizeFirstLetterFormatter.capitalizeWordStarts(legalName);
      }
      _setControllerIfEmpty(_gstinController, data.gstin);
      _setControllerIfEmpty(_billingAddressController, data.address);

      if (billingWasEmpty &&
          data.state.trim().isNotEmpty &&
          SaleDropdownOptions.indianStates.contains(data.state)) {
        _state = data.state;
        _billingDetailState = data.state;
        _savedBillingState = data.state;
      }

      // Store structured parts too, so the detailed view and the saved party
      // record (address line / city / pincode) match the autofilled address.
      if (billingWasEmpty && data.address.trim().isNotEmpty) {
        _syncSavedBillingPartsFromSummary();
        _restoreBillingDetailedDraft();
        if (_shippingSameAsBilling) _syncShippingFromBilling();
      }

      _gstType = GstinVerificationAutofill.gstTypeForVerifiedDetails(data);
    });
  }

  void _setControllerIfEmpty(TextEditingController controller, String value) {
    if (controller.text.trim().isEmpty && value.trim().isNotEmpty) {
      controller.text = value.trim();
    }
  }

  bool _validate() {
    final partyNameError = Validators.partyName(_partyNameController.text);
    // Optional: walk-in and cash parties often have no number.
    final phoneError = Validators.phone(_phoneController.text.trim());
    final emailError = Validators.email(_emailController.text);
    final gstinError = _validateGstinField();
    final partyGroupingEnabled = ref.read(partyGroupingEnabledProvider);
    String? partyGroupError;
    if (partyGroupingEnabled) {
      partyGroupError = Validators.requiredSelection(
        _partyGroupParent,
        fieldName: 'Party group',
      );
    }
    final openingBalanceError = _validateOpeningBalanceAmount(
      _openingBalanceController.text,
    );
    final creditLimitError = _useCustomCreditLimit
        ? _validateCreditLimitAmount(_creditLimitController.text)
        : null;
    final loyaltyBalanceError = Validators.nonNegativeDecimalAmount(
      _loyaltyPointsOpeningBalanceController.text,
    );

    final mobileDuplicateError = _checkDuplicateMobile();
    final gstinDuplicateError = _checkDuplicateGstin();
    final additionalPhoneErrors = _validateAdditionalPhones();

    setState(() {
      _partyNameError = partyNameError;
      _phoneError = phoneError ?? mobileDuplicateError;
      _emailError = emailError;
      _gstinError = gstinError ?? gstinDuplicateError;
      _partyGroupError = partyGroupError;
      _openingBalanceError = openingBalanceError;
      _creditLimitError = creditLimitError;
      _loyaltyBalanceError = loyaltyBalanceError;
      _additionalPhoneErrors
        ..clear()
        ..addAll(additionalPhoneErrors);
    });

    final additionalPhonesValid = additionalPhoneErrors.every(
      (error) => error == null,
    );

    final isValid =
        partyNameError == null &&
        _phoneError == null &&
        additionalPhonesValid &&
        _emailError == null &&
        _gstinError == null &&
        partyGroupError == null &&
        _openingBalanceError == null &&
        _creditLimitError == null &&
        _loyaltyBalanceError == null;

    if (!isValid) {
      _showValidationFeedback();
      if (_tabController.index != 0 &&
          (partyGroupError != null ||
              _emailError != null ||
              gstinError != null ||
              gstinDuplicateError != null)) {
        _tabController.index = 0;
      } else if (_tabController.index != 1 &&
          (_openingBalanceError != null ||
              _creditLimitError != null ||
              _loyaltyBalanceError != null)) {
        _tabController.index = 1;
      }
    }

    return isValid;
  }

  void _showValidationFeedback() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please fill in all required fields correctly'),
      ),
    );
  }

  List<String?> _validateAdditionalPhones() {
    final seen = <String>{
      PartyModel.normalizePhone(_phoneController.text),
    };
    final errors = <String?>[];

    for (final entry in _additionalPhoneEntries) {
      final value = entry.phone.trim();
      if (value.isEmpty) {
        errors.add('Enter a phone number or remove this entry');
        continue;
      }

      final formatError = Validators.phone(value);
      if (formatError != null) {
        errors.add(formatError);
        continue;
      }

      final normalized = PartyModel.normalizePhone(value);
      if (seen.contains(normalized)) {
        errors.add('Duplicate phone number');
        continue;
      }

      final duplicateError = _checkDuplicatePhoneNumber(normalized);
      if (duplicateError != null) {
        errors.add(duplicateError);
        continue;
      }

      seen.add(normalized);
      errors.add(null);
    }

    return errors;
  }

  String? _checkDuplicatePhoneNumber(String normalized) {
    if (normalized.isEmpty) return null;

    final parties = ref.read(partiesListProvider);
    final currentId = widget.partyToEdit?.id;
    final conflict = parties.any((party) {
      if (party.id == currentId) return false;
      final allPhones = [
        PartyModel.normalizePhone(party.phone),
        ...party.additionalPhones.map(PartyModel.normalizePhone),
      ];
      return allPhones.any(
        (phone) => phone.isNotEmpty && phone == normalized,
      );
    });

    return conflict
        ? 'This mobile number is already registered to another party'
        : null;
  }

  String? _checkDuplicateMobile() {
    final normalized = PartyModel.normalizePhone(_phoneController.text);
    return _checkDuplicatePhoneNumber(normalized);
  }

  String? _checkDuplicateGstin() {
    final gstin = _gstinController.text.trim().toUpperCase();
    if (gstin.isEmpty) return null;

    final parties = ref.read(partiesListProvider);
    final currentId = widget.partyToEdit?.id;
    final conflict = parties.any((party) {
      if (party.id == currentId) return false;
      return party.gstin.trim().toUpperCase() == gstin;
    });

    return conflict
        ? 'This GSTIN is already registered to another party'
        : null;
  }

  void _applyApiValidationErrors(ApiValidationException exception) {
    setState(() {
      _phoneError =
          exception.fieldErrors['mobile'] ??
          (exception.fieldErrors.containsKey('mobile')
              ? exception.message
              : _phoneError);
      _gstinError = exception.fieldErrors['gstin'] ?? _gstinError;
      _emailError = exception.fieldErrors['email'] ?? _emailError;
      if (exception.fieldErrors['name'] != null) {
        _partyNameError = exception.fieldErrors['name'];
      }
      _openingBalanceError =
          exception.fieldErrors['opening_balance'] ?? _openingBalanceError;
      _creditLimitError =
          exception.fieldErrors['credit_limit'] ?? _creditLimitError;
    });
  }

  void _showSaveFeedback({
    required String message,
    required bool isError,
  }) {
    if (!mounted) return;
    if (isError) {
      showTransactionErrorToast(context, message: message);
      return;
    }
    showTransactionSuccessToast(context, message: message);
  }

  Future<void> _save({required bool saveAndNew}) async {
    if (_isSaving) return;
    if (!_validate()) return;

    if (ref.read(isDemoExperienceProvider)) {
      await showSubscriptionRequiredDialog(context, ref: ref);
      return;
    }

    final result = _buildResult();

    if (_isEditMode) {
      await _updateParty(result);
      return;
    }

    await _createParty(
      result,
      resetForm: saveAndNew,
      selectCreated: !saveAndNew,
    );
  }

  Future<void> _updateParty(AddPartyResult result) async {
    final party = widget.partyToEdit;
    if (party == null) return;

    setState(() => _isSaving = true);

    try {
      debugPrint(
        '[PartyUpdate] dialog save partyId=${party.id} '
        'name="${result.partyName}" phone="${result.phone}"',
      );
      // Finish any in-flight photo upload before PATCHing / closing the dialog.
      // Otherwise Update overwrites list/detail with a party that still has no
      // profile image, and a disposed editor never patches the final URL.
      final editor = _profileImageEditorKey.currentState;
      if (editor != null) {
        try {
          await editor.waitForIdle();
        } on Object catch (error, stackTrace) {
          debugPrint('[PartyUpdate] waitForIdle: $error\n$stackTrace');
        }
        if (!mounted) return;
        _profileImageUrl = editor.imageUrl ?? _profileImageUrl;
        _profileMediaAssetId = editor.mediaAssetId ?? _profileMediaAssetId;
      }

      if (!mounted) return;

      final updated = await ref
          .read(partyListProvider.notifier)
          .updateParty(
            party.id,
            result,
            isActive: result.isActive,
            seedParty: party,
          );

      if (!mounted) return;

      // If Update raced ahead of bind on the server, keep the uploaded image.
      final imageUrl = _profileImageUrl ?? updated.profileImageUrl;
      final mediaId = _profileMediaAssetId ?? updated.profileMediaAssetId;
      if (imageUrl != updated.profileImageUrl ||
          mediaId != updated.profileMediaAssetId) {
        try {
          await ref
              .read(partyListProvider.notifier)
              .patchProfileImage(
                party.id,
                profileImageUrl: imageUrl,
                profileMediaAssetId: mediaId,
                clear: imageUrl == null && mediaId == null,
              );
        } on Object {
          // Profile image is optional; do not fail the whole save.
        }
      }

      if (!mounted) return;

      _showSaveFeedback(
        message: 'Party "${result.partyName}" updated successfully',
        isError: false,
      );
      _popDialog(result);
    } on PartyOfflineException {
      if (!mounted) return;
      _showSaveFeedback(
        message: 'Update saved offline. It will sync when you are back online.',
        isError: false,
      );
      _popDialog(result);
      ref.invalidate(partyListProvider);
    } on ApiValidationException catch (e) {
      if (!mounted) return;
      _applyApiValidationErrors(e);
      _showSaveFeedback(message: e.message, isError: true);
    } on PartyException catch (e, stackTrace) {
      debugPrint('[PartyUpdate] PartyException: ${e.message}\n$stackTrace');
      if (!mounted) return;
      _showSaveFeedback(message: e.message, isError: true);
    } on PartyBusinessNotSelectedException {
      if (!mounted) return;
      _showSaveFeedback(
        message: 'Business not selected. Please select a business first.',
        isError: true,
      );
    } on LicenseRequiredException catch (error) {
      if (!mounted) return;
      await presentSubscriptionRequiredForError(context, error, ref: ref);
    } on Object catch (error, stackTrace) {
      debugPrint('[PartyUpdate] dialog catch: $error\n$stackTrace');
      if (!mounted) return;
      _showSaveFeedback(
        message: PartyErrorMapper.messageFor(error),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _createParty(
    AddPartyResult result, {
    required bool resetForm,
    required bool selectCreated,
  }) async {
    setState(() => _isSaving = true);

    try {
      final created = await ref
          .read(partyListProvider.notifier)
          .createParty(
            result,
            selectCreated: selectCreated,
          );
      if (!mounted) return;

      final editor = _profileImageEditorKey.currentState;
      if (editor != null && editor.hasPendingUpload) {
        try {
          await editor.flushPendingUpload(created.id);
          await ref
              .read(partyListProvider.notifier)
              .patchProfileImage(
                created.id,
                profileImageUrl: _profileImageUrl,
                profileMediaAssetId: _profileMediaAssetId,
              );
        } on Object {
          if (!mounted) return;
          const warningMessage =
              'Party saved, but profile photo upload failed. You can retry from Edit.';
          if (resetForm) {
            _showSaveFeedback(message: warningMessage, isError: true);
            _resetFormAfterSave();
          } else {
            _popDialog(result);
            final rootContext = rootNavigatorKey.currentContext;
            if (rootContext != null && rootContext.mounted) {
              showTransactionErrorToast(rootContext, message: warningMessage);
            }
          }
          return;
        }
      }

      _showSaveFeedback(
        message: 'Party "${result.partyName}" saved successfully',
        isError: false,
      );

      if (resetForm) {
        _resetFormAfterSave();
      } else {
        _popDialog(result);
      }
    } on PartyOfflineException {
      if (!mounted) return;
      _showSaveFeedback(
        message: 'Party saved offline. It will sync when you are back online.',
        isError: false,
      );
      if (resetForm) {
        _resetFormAfterSave();
      } else {
        _popDialog(result);
      }
      ref.invalidate(partyListProvider);
    } on ApiValidationException catch (e) {
      if (!mounted) return;
      _applyApiValidationErrors(e);
      _showSaveFeedback(message: e.message, isError: true);
    } on PartyException catch (e) {
      if (!mounted) return;
      _showSaveFeedback(message: e.message, isError: true);
    } on PartyBusinessNotSelectedException {
      if (!mounted) return;
      _showSaveFeedback(
        message: 'Business not selected. Please select a business first.',
        isError: true,
      );
    } on LicenseRequiredException catch (error) {
      if (!mounted) return;
      await presentSubscriptionRequiredForError(context, error, ref: ref);
    } on Object catch (_) {
      if (!mounted) return;
      _showSaveFeedback(
        message: 'Failed to save party. Please try again.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _resetFormAfterSave() {
    _partyNameController.clear();
    _legalNameController.clear();
    _aliasController.clear();
    _areaCodeController.clear();
    _gstinController.clear();
    _phoneController.clear();
    _emailController.clear();
    _billingAddressController.clear();
    _shippingAddressController.clear();
    _billingAddressLineController.clear();
    _billingCityController.clear();
    _billingPincodeController.clear();
    _shippingAddressLineController.clear();
    _shippingCityController.clear();
    _shippingPincodeController.clear();
    _openingBalanceController.clear();
    _loyaltyPointsOpeningBalanceController.text = _defaultDecimal;
    _creditLimitController.clear();
    _additionalField1Controller.clear();
    _additionalField2Controller.clear();
    _additionalField3Controller.clear();
    _setAdditionalPhoneEntries(const []);
    final defaultState = _resolvedBusinessState();
    setState(() {
      _gstType = 'Unregistered/Consumer';
      _state = defaultState;
      _billingDetailState = defaultState;
      _shippingDetailState = defaultState;
      _partyGroupParent = '';
      _partyGroupSubgroup = '';
      _billingCountry = 'India';
      _shippingCountry = 'India';
      _openingBalanceAsOfDate = DateTime.now();
      _openingBalanceDirection = OpeningBalanceDirection.toReceive;
      _useCustomCreditLimit = false;
      _additionalField1Enabled = false;
      _additionalField2Enabled = false;
      _additionalField3Enabled = false;
      _additionalField4Enabled = false;
      _additionalField4Date = _dateOnly(DateTime.now());
      _showShippingAddress = false;
      _shippingSameAsBilling = false;
      _shippingSameAsBillingManuallyUnchecked = false;
      _showDetailedBillingAddress = false;
      _showDetailedShippingAddress = false;
      _savedBillingAddressLine = '';
      _savedBillingCity = '';
      _savedBillingPincode = '';
      _savedBillingState = defaultState;
      _savedBillingCountry = 'India';
      _savedShippingAddressLine = '';
      _savedShippingCity = '';
      _savedShippingPincode = '';
      _savedShippingState = defaultState;
      _savedShippingCountry = 'India';
      _partyNameError = null;
      _profileImageUrl = null;
      _profileMediaAssetId = null;
      _phoneError = null;
      _emailError = null;
      _gstinError = null;
      _partyGroupError = null;
      _openingBalanceError = null;
      _creditLimitError = null;
      _loyaltyBalanceError = null;
      _partyType = 'customer';
      _partyStatusSelection = PartyRelationshipStatus.regular;
      _defaultPriceTier = PriceTier.retail;
      _verifiedGstin = null;
      _lastVerificationResponse = null;
      _isVerifyingGstin = false;
    });
    // Must not change TabController.index inside setState — AnimatedBuilder
    // listens to the controller and would rebuild during this frame.
    if (_tabController.index != 0) {
      _tabController.index = 0;
    }
    _applyCreateDefaults();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _capturePartyFormSnapshot();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = AppPlatform.current.isMobile;
    final content = _buildDialogContent(
      showHeader: !isMobile,
      rounded: !isMobile,
    );

    if (isMobile) {
      final title = _isEditMode ? 'Edit Party' : 'Add Party';
      return _wrapWithCloseGuard(
        Scaffold(
          backgroundColor: MobileAddPartyTheme.pageBackground,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: _isSaving ? null : _requestClose,
            ),
            title: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            actions: [
              if (_isEditMode)
                IconButton(
                  tooltip: 'Delete party',
                  onPressed: _isSaving ? null : _confirmAndDeleteParty,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.error,
                  ),
                ),
            ],
          ),
          body: SafeArea(top: false, child: content),
        ),
      );
    }

    final media = MediaQuery.sizeOf(context);
    final availableWidth = media.width - 48;
    final preferredWidth = availableWidth >= _addPartyDialogWidth
        ? _addPartyDialogWidth
        : availableWidth.clamp(0, _addPartyDialogMaxWidth);

    final fallbackHeight = media.height * _addPartyDialogMaxHeightFactor;

    return _wrapWithCloseGuard(
      LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : fallbackHeight;

          return SizedBox(
            width: preferredWidth.toDouble(),
            height: height,
            child: content,
          );
        },
      ),
    );
  }

  Widget _buildDialogContent({
    required bool showHeader,
    required bool rounded,
  }) {
    if (AppPlatform.current.isMobile) {
      return _buildMobileDialogContent();
    }

    return Material(
      color: AppColors.surface,
      borderRadius: rounded ? AppRadius.lgBorder : BorderRadius.zero,
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final density = _PartyDialogDensity.from(constraints);
          return _PartyDialogDensityScope(
            density: density,
            child: Stack(
              children: [
                Column(
                  mainAxisSize: MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showHeader) ...[
                      _buildHeader(),
                      const Divider(height: 1, color: _cardBorder),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 4,
                            child: AppScrollbar(
                              controller: _topFieldsScrollController,
                              child: SingleChildScrollView(
                                controller: _topFieldsScrollController,
                                padding: EdgeInsets.fromLTRB(
                                  density.pagePaddingH,
                                  density.pagePaddingTop,
                                  density.pagePaddingH,
                                  density.pagePaddingBottom,
                                ),
                                child: _buildTopFields(),
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: density.pagePaddingH,
                            ),
                            child: _buildTabBar(),
                          ),
                          const Divider(height: 1, color: _cardBorder),
                          Expanded(
                            flex: 5,
                            child: ClipRect(
                              child: IndexedStack(
                                index: _tabController.index,
                                sizing: StackFit.expand,
                                children: [
                                  _buildPartyTabScrollBody(
                                    density: density,
                                    scrollController: _tabScrollControllers[0],
                                    child: _buildGstAddressTab(),
                                  ),
                                  _buildPartyTabScrollBody(
                                    density: density,
                                    scrollController: _tabScrollControllers[1],
                                    child: _buildCreditBalanceTab(),
                                  ),
                                  _buildPartyTabScrollBody(
                                    density: density,
                                    scrollController: _tabScrollControllers[2],
                                    child: _buildAdditionalFieldsTab(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: _cardBorder),
                    _buildFooter(),
                  ],
                ),
                if (_isSaving)
                  Positioned.fill(
                    child: AbsorbPointer(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.08),
                        child: const Center(
                          child: CircularProgressIndicator(),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  _PartyDialogDensity _mobilePartyDensity() {
    return const _PartyDialogDensity(
      tier: _PartyDialogDensityTier.compact,
      pagePaddingH: MobileAddPartyTheme.horizontalPadding,
      pagePaddingTop: MobileAddPartyTheme.sectionSpacing,
      pagePaddingBottom: MobileAddPartyTheme.sectionSpacing,
      sectionGap: MobileAddPartyTheme.sectionSpacing,
      gridRowGap: MobileAddPartyTheme.fieldSpacing,
      profileImageSize: MobileAddPartyTheme.profilePhotoSize,
      addressMinLines: 2,
      showHeaderSubtitle: true,
      headerTitleSize: 16,
      gstTwoColumnMinWidth: 920,
      gstLeftColumnWidth: 188,
      tabIconSize: 14,
      footerVerticalPadding: 5,
      controlHeight: 40,
      fieldFontSize: 14,
    );
  }

  Widget _buildMobileDialogContent() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final density = _mobilePartyDensity();
        const bottomScrollInset = 24.0;

        return _PartyDialogDensityScope(
          density: density,
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ColoredBox(
                      color: MobileAddPartyTheme.pageBackground,
                      child: AppScrollbar(
                        controller: _topFieldsScrollController,
                        child: SingleChildScrollView(
                          controller: _topFieldsScrollController,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  density.pagePaddingH,
                                  density.pagePaddingTop,
                                  density.pagePaddingH,
                                  0,
                                ),
                                child: _buildTopFields(),
                              ),
                              _buildMobileTabBar(),
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  density.pagePaddingH,
                                  MobileAddPartyTheme.sectionSpacing,
                                  density.pagePaddingH,
                                  bottomScrollInset,
                                ),
                                child: AnimatedSize(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeInOut,
                                  alignment: Alignment.topCenter,
                                  child: switch (_tabController.index) {
                                    0 => _buildGstAddressTab(),
                                    1 => _buildCreditBalanceTab(),
                                    _ => _buildAdditionalFieldsTab(),
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  _buildFooter(),
                ],
              ),
              if (_isSaving)
                Positioned.fill(
                  child: AbsorbPointer(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.08),
                      child: const Center(
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMobileTabBar() {
    return MobileAddPartyTabBar(
      tabs: MobileAddPartyTabBar.defaultTabs,
      activeIndex: _tabController.index,
      onTabSelected: (index) {
        if (index == _tabController.index) return;
        FocusManager.instance.primaryFocus?.unfocus();
        _tabController.index = index;
      },
    );
  }

  _PartyDialogDensity _partyDensity() => _PartyDialogDensityScope.of(context);

  /// Tab panes need a bounded height from [IndexedStack]; each tab scrolls when
  /// content is taller than the pane (unlike nesting scroll views in [TabBarView]).
  Widget _buildPartyTabScrollBody({
    required _PartyDialogDensity density,
    required ScrollController scrollController,
    required Widget child,
  }) {
    return AppScrollbar(
      controller: scrollController,
      child: ListView(
        controller: scrollController,
        padding: EdgeInsets.all(density.pagePaddingH),
        children: [child],
      ),
    );
  }

  TextStyle _partyFieldTextStyle() => saleFieldTextStyle.copyWith(
    fontSize: _partyDensity().fieldFontSize,
    height: 1,
  );

  SaleTextField _partySaleTextField({
    required TextEditingController controller,
    String? hint,
    bool hasError = false,
    bool enabled = true,
    bool autofocus = false,
    bool borderless = false,
    FocusNode? focusNode,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    int? maxLength,
    Widget? prefix,
    Widget? suffixIcon,
    ValueChanged<String>? onChanged,
    VoidCallback? onTap,
    TextCapitalization textCapitalization = TextCapitalization.none,
    double? controlHeight,
  }) {
    final density = _partyDensity();
    return SaleTextField(
      controller: controller,
      hint: hint,
      hasError: hasError,
      enabled: enabled,
      borderless: borderless,
      compact: density.useCompactFields,
      controlHeight: controlHeight ?? density.controlHeight,
      style: _partyFieldTextStyle(),
      autofocus: autofocus,
      focusNode: focusNode,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLength: maxLength,
      prefix: prefix,
      suffixIcon: suffixIcon,
      onChanged: onChanged,
      onTap: onTap,
      textCapitalization: textCapitalization,
    );
  }

  Widget _buildHeader() {
    final density = _partyDensity();
    final subtitle = _isEditMode
        ? 'Update contact, tax, and address details for this party.'
        : 'Enter party details to create a new party.';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        density.pagePaddingH,
        density.footerVerticalPadding + 4,
        density.pagePaddingH,
        density.footerVerticalPadding + 4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEditMode ? 'Edit Party' : 'Add Party',
                  style: TextStyle(
                    fontSize: density.headerTitleSize,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (density.showHeaderSubtitle) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: _isSaving
                ? null
                : () => unawaited(
                    showPartySettingsSidePanel(context: context),
                  ),
            icon: const Icon(
              Icons.settings_outlined,
              color: AppColors.textSecondary,
            ),
            tooltip: 'Party settings',
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            onPressed: _isSaving ? null : () => unawaited(_requestClose()),
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildTopFields() {
    final density = _PartyDialogDensityScope.of(context);

    final partyNameField = _buildInlineTextField(
      controller: _partyNameController,
      hint: 'Trade Name *',
      hasError: _partyNameError != null,
      errorText: _partyNameError,
      autofocus: !_isEditMode,
      maxLength: Validators.partyNameMaxLength,
      inputFormatters: [
        const UpperCaseTextFormatter(),
        LengthLimitingTextInputFormatter(Validators.partyNameMaxLength),
        FilteringTextInputFormatter.allow(Validators.businessNameInputPattern),
      ],
      onChanged: (_) {
        if (_partyNameError != null) {
          setState(() => _partyNameError = null);
        }
      },
    );

    final legalNameField = _buildInlineTextField(
      controller: _legalNameController,
      hint: 'Legal Name',
      inputFormatters: const [CapitalizeFirstLetterFormatter()],
    );

    final gstinHint = _requiresGstin ? 'GSTIN *' : 'GSTIN';
    final gstinField = AppPlatform.current.isMobile
        ? _buildMobileGstinField(
            hint: gstinHint,
            hasError: _gstinError != null,
            errorText: _gstinError,
          )
        : _buildInlineTextField(
            controller: _gstinController,
            focusNode: _gstinFocusNode,
            hint: gstinHint,
            hasError: _gstinError != null,
            errorText: _gstinError,
            maxLength: 15,
            inputFormatters: gstinInputFormatters,
            onChanged: _handleGstinChanged,
            suffixIcon: _buildGstinSuffixIcon(),
          );

    final phoneField = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _phoneController,
      builder: (context, _, __) {
        return _buildInlineTextField(
          controller: _phoneController,
          hint: 'Mobile Number',
          keyboardType: TextInputType.number,
          maxLength: 10,
          prefix: AppPlatform.current.isMobile
              ? _buildMobileIndiaPhonePrefix()
              : Icon(
                  LucideIcons.phone,
                  size: 18,
                  color: AppColors.textSecondary.withValues(alpha: 0.55),
                ),
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          hasError: _phoneError != null,
          errorText: _phoneError,
          suffixIcon: _buildMobileNumberSuffixActions(),
          onChanged: (_) {
            if (_phoneError != null) {
              setState(() => _phoneError = null);
            }
          },
        );
      },
    );

    const gridSpan = 4;
    final showGstinField = ref.watch(enableGstinOnPartyProvider);
    final partyGroupingEnabled = ref.watch(partyGroupingEnabledProvider);

    final primaryCells = <FormGridCell>[
      FormGridCell(span: gridSpan, child: partyNameField),
      if (showGstinField) FormGridCell(span: gridSpan, child: gstinField),
      FormGridCell(span: gridSpan, child: phoneField),
      if (partyGroupingEnabled)
        FormGridCell(span: gridSpan, child: _buildPartyGroupControls()),
      FormGridCell(span: gridSpan, child: legalNameField),
      FormGridCell(span: gridSpan, child: _buildDefaultPriceTierField()),
    ];

    final seed =
        widget.partyToEdit?.id ??
        widget.duplicateFrom?.id ??
        _partyNameController.text.trim();

    final profileEditor = PartyProfileImageEditor(
      key: _profileImageEditorKey,
      partyId: widget.partyToEdit?.id,
      partyName: _partyNameController.text,
      seed: seed.isEmpty ? 'party' : seed,
      size: density.profileImageSize,
      initialImageUrl: _profileImageUrl,
      initialMediaAssetId: _profileMediaAssetId,
      onChanged: ({required imageUrl, required mediaAssetId}) {
        _profileImageUrl = imageUrl;
        _profileMediaAssetId = mediaAssetId;
        final partyId = widget.partyToEdit?.id;
        if (partyId != null) {
          unawaited(
            ref
                .read(partyListProvider.notifier)
                .patchProfileImage(
                  partyId,
                  profileImageUrl: imageUrl,
                  profileMediaAssetId: mediaAssetId,
                  clear: imageUrl == null && mediaAssetId == null,
                ),
          );
        }
      },
    );

    final tagRow = PartyRelationshipStatusDotRow(
      selected: _partyStatusSelection,
      enabled: !_isSaving,
      dotSize: AppPlatform.current.isMobile ? 12 : 10,
      onSelected: (status) {
        setState(() => _partyStatusSelection = status);
      },
    );

    final basicDetailsBody = AppPlatform.current.isMobile
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  profileEditor,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: MobileAddPartyTheme.photoColumnHeaderInset,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          partyNameField,
                          if (showGstinField) ...[
                            SizedBox(height: density.gridRowGap),
                            gstinField,
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: density.gridRowGap),
              phoneField,
              if (partyGroupingEnabled) ...[
                SizedBox(height: density.gridRowGap),
                _buildPartyGroupControls(),
              ],
              SizedBox(height: density.gridRowGap),
              legalNameField,
              SizedBox(height: density.gridRowGap),
              _buildDefaultPriceTierField(),
              if (_firstAdditionalPhoneError() != null) ...[
                SizedBox(height: density.sectionGap / 2),
                Text(
                  _firstAdditionalPhoneError()!,
                  style: const TextStyle(fontSize: 11, color: AppColors.error),
                ),
              ],
              SizedBox(height: density.sectionGap),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _partyNameController,
                builder: (context, value, _) {
                  final name = value.text.trim();
                  final label = name.isEmpty ? '<Trade Name>' : "'$name'";
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          '$label will be printed on your invoice.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'TAG:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          tagRow,
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  profileEditor,
                  const SizedBox(width: FormSpacing.gutter),
                  Expanded(
                    child: FormGrid(
                      rowGap: density.gridRowGap,
                      cells: primaryCells,
                    ),
                  ),
                ],
              ),
              if (_firstAdditionalPhoneError() != null) ...[
                SizedBox(height: density.sectionGap / 2),
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Text(
                    _firstAdditionalPhoneError()!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
              SizedBox(height: density.sectionGap),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _partyNameController,
                builder: (context, value, _) {
                  final name = value.text.trim();
                  final label = name.isEmpty ? '<Trade Name>' : "'$name'";
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          '$label will be printed on your invoice.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      tagRow,
                    ],
                  );
                },
              ),
            ],
          );

    return _buildPartySectionPanel(
      title: 'Basic Details',
      titleIcon: LucideIcons.userPlus,
      titleIconColor: AppColors.primary,
      child: basicDetailsBody,
    );
  }

  String? _firstAdditionalPhoneError() {
    for (final error in _additionalPhoneErrors) {
      if (error != null && error.isNotEmpty) return error;
    }
    return null;
  }

  String _secondaryPhoneRoleLabel(int index) {
    if (_additionalPhoneEntries.length <= 1) return 'S';
    return '+${index + 1}';
  }

  bool get _primaryMobileComplete =>
      PartyModel.normalizePhone(_phoneController.text).length == 10;

  Widget _buildMobileIndiaPhonePrefix() {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '+91',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 1,
            height: 22,
            color: _cardBorder,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget? _buildMobileNumberSuffixActions() {
    if (!_primaryMobileComplete) {
      if (!AppPlatform.current.isMobile) {
        return null;
      }
      return IconButton(
        icon: const Icon(Icons.contacts_outlined, size: 19),
        tooltip: 'Import from contacts',
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        onPressed: _importContactIntoForm,
      );
    }

    if (_additionalPhoneEntries.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: _buildPartyPhonesDropdownSuffix(),
      );
    }

    final addAnother = IconButton(
      icon: Icon(
        Icons.add_circle_outline,
        size: 20,
        color: AppColors.primary.withValues(alpha: 0.95),
      ),
      tooltip: 'Add another number',
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onPressed: () => _promptAdditionalPhone(),
    );

    if (!AppPlatform.current.isMobile) {
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: addAnother,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.contacts_outlined, size: 19),
            tooltip: 'Import from contacts',
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: _importContactIntoForm,
          ),
          addAnother,
        ],
      ),
    );
  }

  Widget _buildPartyPhonesDropdownSuffix() {
    final primary = PartyModel.normalizePhone(_phoneController.text);

    return MenuAnchor(
      controller: _partyPhonesMenuController,
      alignmentOffset: const Offset(-12, 6),
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
        elevation: const WidgetStatePropertyAll(8),
        shadowColor: const WidgetStatePropertyAll(Colors.black26),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(300, 0)),
      ),
      menuChildren: [
        MenuItemButton(
          onPressed: () {},
          child: _PartyPhoneMenuRow(
            phone: primary,
            role: 'P',
            roleKind: _PartyPhoneRoleKind.primary,
            isSelected: true,
          ),
        ),
        for (var i = 0; i < _additionalPhoneEntries.length; i++)
          MenuItemButton(
            onPressed: () => _promoteAdditionalPhoneToPrimary(i),
            child: _PartyPhoneMenuRow(
              phone: _additionalPhoneEntries[i].phone,
              role: _secondaryPhoneRoleLabel(i),
              roleKind: _PartyPhoneRoleKind.secondary,
              label: _additionalPhoneEntries[i].label,
              onEdit: () {
                _partyPhonesMenuController.close();
                unawaited(_promptAdditionalPhone(editIndex: i));
              },
            ),
          ),
        if (_additionalPhoneEntries.length < kMaxPartyAdditionalPhones) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Divider(height: 1, color: _cardBorder),
          ),
          MenuItemButton(
            onPressed: () {
              _partyPhonesMenuController.close();
              unawaited(_promptAdditionalPhone());
            },
            child: const Row(
              children: [
                Icon(Icons.add, size: 18, color: AppColors.primary),
                SizedBox(width: 8),
                Text(
                  'Add another number',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      builder: (context, controller, child) {
        return IconButton(
          icon: Icon(
            Icons.arrow_drop_down_circle,
            size: 22,
            color: AppColors.primary.withValues(alpha: 0.95),
          ),
          tooltip: 'All numbers',
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
        );
      },
    );
  }

  Widget _buildDefaultPriceTierField() {
    final tierLabels = ref.watch(pricingTierLabelsProvider);
    final density = _partyDensity();
    return SaleGenericSelectDropdown(
      value: PriceTier.labelFor(
        _defaultPriceTier,
        apiTierLabels: tierLabels,
      ),
      options: PriceTier.dropdownOptionsFor(apiTierLabels: tierLabels),
      hintText: 'Default Price Tier',
      compact: density.useCompactFields,
      triggerHeight: density.controlHeight,
      onSelected: (label) => setState(
        () => _defaultPriceTier = PriceTier.keyFromLabel(
          label,
          apiTierLabels: tierLabels,
        ),
      ),
    );
  }

  Widget _buildPartyGroupControls() {
    final entries = ref.watch(partyGroupsProvider);
    final rootNames = rootPartyGroups(
      entries,
    ).map((entry) => entry.name).toList();
    final parent = _partyGroupParent;
    final subgroupNames = parent.isNotEmpty
        ? subgroupsOf(entries, parent).map((entry) => entry.name).toList()
        : const <String>[];
    final density = _partyDensity();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SaleSearchableSelectDropdown(
                value: parent,
                options: rootNames,
                hintText: 'Party Group *',
                searchHint: 'Search group',
                isPinned: parent.isNotEmpty && parent == _pinnedGroup,
                onTogglePin: _togglePinGroup,
                pinTooltip: 'Pin as default group',
                unpinTooltip: 'Unpin default group',
                hasError: _partyGroupError != null,
                compact: density.useCompactFields,
                triggerHeight: density.controlHeight,
                footerActionLabel: 'Add new group',
                onFooterAction: _showAddPartyGroupDialog,
                onSelected: (value) => setState(() {
                  _partyGroupParent = value;
                  _partyGroupSubgroup = '';
                  _partyGroupError = null;
                }),
              ),
            ),
            ...[
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: SaleSearchableSelectDropdown(
                  value: _partyGroupSubgroup,
                  options: [
                    if (_partyGroupSubgroup.isNotEmpty) _partyGroupSubgroupNone,
                    ...subgroupNames,
                  ],
                  hintText: 'Select subgroup',
                  searchHint: 'Search subgroup',
                  isPinned:
                      _partyGroupSubgroup.isNotEmpty &&
                      _partyGroupSubgroup == _pinnedSubgroup,
                  onTogglePin: _togglePinSubgroup,
                  pinTooltip: 'Pin as default subgroup',
                  unpinTooltip: 'Unpin default subgroup',
                  compact: density.useCompactFields,
                  triggerHeight: density.controlHeight,
                  footerActionLabel: 'Add subgroup',
                  onFooterAction: () => _showAddPartySubgroupDialog(parent),
                  onSelected: (value) => setState(() {
                    _partyGroupSubgroup = value == _partyGroupSubgroupNone
                        ? ''
                        : value;
                    _partyGroupError = null;
                  }),
                ),
              ),
            ],
          ],
        ),
        if (_partyGroupError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 2),
            child: Text(
              _partyGroupError!,
              style: const TextStyle(fontSize: 11, color: saleFieldErrorColor),
            ),
          ),
      ],
    );
  }

  Future<void> _showAddPartyGroupDialog() async {
    final created = await createPartyGroupFromDialog(context, ref);
    if (created == null || !mounted) return;
    setState(() {
      _applyStoredPartyGroup(created, ref.read(partyGroupsProvider));
    });
  }

  Future<void> _showAddPartySubgroupDialog(String parentName) async {
    final created = await createPartyGroupFromDialog(
      context,
      ref,
      initialParentName: parentName.isEmpty ? null : parentName,
      initialAsSubgroup: true,
    );
    if (created == null || !mounted) return;
    // The dialog lets the user change the parent, so resolve it from the registry.
    final resolvedParent = parentPartyGroupName(
      ref.read(partyGroupsProvider),
      created,
    );
    setState(() {
      _partyGroupParent = resolvedParent ?? parentName;
      _partyGroupSubgroup = created;
      _partyGroupError = null;
    });
  }

  Widget _buildInlineTextField({
    required TextEditingController controller,
    required String hint,
    bool hasError = false,
    String? errorText,
    bool autofocus = false,
    FocusNode? focusNode,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    int? maxLength,
    Widget? prefix,
    Widget? suffixIcon,
    ValueChanged<String>? onChanged,
    double? controlHeight,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _partySaleTextField(
          controller: controller,
          hint: hint,
          hasError: hasError,
          autofocus: autofocus,
          focusNode: focusNode,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          maxLength: maxLength,
          prefix: prefix,
          suffixIcon: suffixIcon,
          onChanged: onChanged,
          controlHeight: controlHeight,
        ),
        if (hasError && errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 2),
            child: Text(
              errorText,
              style: const TextStyle(fontSize: 11, color: saleFieldErrorColor),
            ),
          ),
      ],
    );
  }

  Widget _buildTabBar() {
    final density = _PartyDialogDensityScope.of(context);
    final tabIconSize = density.tabIconSize;

    return TabBar(
      controller: _tabController,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelColor: AppColors.primary,
      unselectedLabelColor: AppColors.textSecondary,
      indicatorColor: AppColors.primary,
      labelPadding: EdgeInsets.symmetric(
        horizontal: density.isTight ? 8 : 12,
      ),
      labelStyle: TextStyle(
        fontSize: density.isTight ? 12 : 13,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelStyle: TextStyle(
        fontSize: density.isTight ? 12 : 13,
        fontWeight: FontWeight.w500,
      ),
      tabs: [
        Tab(
          height: density.isTight ? 32 : (density.useCompactFields ? 36 : 40),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.house,
                size: tabIconSize,
                color: _tabController.index == 0
                    ? AppColors.primary
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              const Text('GST & Address'),
            ],
          ),
        ),
        Tab(
          height: density.isTight ? 32 : (density.useCompactFields ? 36 : 40),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.creditCard,
                size: tabIconSize,
                color: _tabController.index == 1
                    ? AppColors.primary
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              const Text('Credit & Balance'),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const Text(
                  'New',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        Tab(
          height: density.isTight ? 32 : (density.useCompactFields ? 36 : 40),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.settings,
                size: tabIconSize,
                color: _tabController.index == 2
                    ? AppColors.primary
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              const Text('Additional Fields'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobilePartySectionHeader({
    required String title,
    required IconData titleIcon,
    required Color titleIconColor,
    required _PartyDialogDensity density,
    Widget? titleTrailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: titleIconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(titleIcon, size: 18, color: titleIconColor),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: density.fieldFontSize + 2,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            if (titleTrailing != null) ...[
              const Spacer(),
              titleTrailing,
            ],
          ],
        ),
        const SizedBox(height: 12),
        const Divider(height: 1, color: Color(0xFFE8EAED)),
      ],
    );
  }

  Widget _buildPartySectionPanel({
    required String title,
    required IconData titleIcon,
    required Color titleIconColor,
    required Widget child,
    Widget? titleTrailing,
    bool expandToMaxHeight = false,
  }) {
    final density = _partyDensity();
    final inset = AppPlatform.current.isMobile
        ? MobileAddPartyTheme.cardPadding
        : (density.isTight ? 10.0 : 14.0);

    final header = AppPlatform.current.isMobile
        ? _buildMobilePartySectionHeader(
            title: title,
            titleIcon: titleIcon,
            titleIconColor: titleIconColor,
            titleTrailing: titleTrailing,
            density: density,
          )
        : Row(
            children: [
              Icon(titleIcon, size: 18, color: titleIconColor),
              const SizedBox(width: AppSpacing.sm),
              Text(
                title,
                style: TextStyle(
                  fontSize: density.fieldFontSize + 1,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (titleTrailing != null) ...[
                const Spacer(),
                titleTrailing,
              ],
            ],
          );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: expandToMaxHeight ? MainAxisSize.max : MainAxisSize.min,
      children: [
        header,
        SizedBox(
          height: AppPlatform.current.isMobile
              ? density.sectionGap
              : density.sectionGap + 2,
        ),
        if (expandToMaxHeight)
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: child,
            ),
          )
        else
          child,
      ],
    );

    if (AppPlatform.current.isMobile) {
      return Container(
        margin: const EdgeInsets.only(
          bottom: MobileAddPartyTheme.sectionSpacing,
        ),
        padding: EdgeInsets.all(inset),
        decoration: MobileAddPartyTheme.sectionCardDecoration(),
        child: body,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: _partySectionPanelFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _partySectionPanelBorder),
      ),
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: body,
      ),
    );
  }

  Widget _partyFieldLeadingIcon(IconData icon) {
    return Icon(
      icon,
      size: 18,
      color: AppColors.textSecondary.withValues(alpha: 0.65),
    );
  }

  Widget _partyIconInputShell({
    required IconData icon,
    required Widget field,
    double? height,
  }) {
    final density = _partyDensity();
    final shellHeight = height ?? density.controlHeight;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: SizedBox(
          height: shellHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _partyFieldLeadingIcon(icon),
              const SizedBox(width: 10),
              Expanded(child: field),
            ],
          ),
        ),
      ),
    );
  }

  Widget _partyGstDropdownField({
    required String label,
    required IconData icon,
    required String value,
    required List<String> options,
    required ValueChanged<String> onSelected,
    String hintText = 'Select',
  }) {
    final density = _partyDensity();
    return _LabeledField(
      label: label,
      child: _partyIconInputShell(
        icon: icon,
        field: options == SaleDropdownOptions.indianStates
            ? SaleIndianStateSelectDropdown(
                value: value,
                borderless: true,
                triggerHeight: density.controlHeight,
                onSelected: onSelected,
              )
            : SaleGenericSelectDropdown(
                value: value,
                options: options,
                hintText: hintText,
                compact: density.useCompactFields,
                borderless: true,
                triggerHeight: density.controlHeight,
                onSelected: onSelected,
              ),
      ),
    );
  }

  Widget _buildGstAddressTab() {
    final shippingAddressEnabled = ref.watch(
      partyShippingAddressEnabledProvider,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final density = _PartyDialogDensityScope.of(context);
        final gap = density.sectionGap;
        final columnGap = density.isTight ? 10.0 : FormSpacing.gutter;
        final isNarrow = constraints.maxWidth < 640;

        final gstDetailsPanel = _buildPartySectionPanel(
          title: 'GST Details',
          titleIcon: LucideIcons.fileText,
          titleIconColor: const Color(0xFF3B82F6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _partyGstDropdownField(
                label: 'Party Type',
                icon: LucideIcons.user,
                value: _partyTypeLabels[_partyType] ?? 'Customer',
                options: _partyTypes
                    .map((type) => _partyTypeLabels[type]!)
                    .toList(),
                hintText: 'Party Type',
                onSelected: (label) {
                  final type = _partyTypeLabels.entries
                      .where((entry) => entry.value == label)
                      .map((entry) => entry.key)
                      .firstOrNull;
                  if (type != null) setState(() => _partyType = type);
                },
              ),
              SizedBox(height: gap),
              _partyGstDropdownField(
                label: 'GST Type',
                icon: LucideIcons.fileText,
                value: _gstType,
                options: _gstTypes,
                onSelected: (value) => setState(() {
                  _gstType = value;
                  if (!_requiresGstin && _gstinError != null) {
                    _gstinError = null;
                  }
                }),
              ),
              SizedBox(height: gap),
              _partyGstDropdownField(
                label: 'State',
                icon: LucideIcons.mapPin,
                value: _state,
                options: SaleDropdownOptions.indianStates,
                onSelected: (value) => setState(() => _state = value),
              ),
              SizedBox(height: gap),
              _LabeledField(
                label: 'Email ID',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _partyIconInputShell(
                      icon: LucideIcons.mail,
                      field: _partySaleTextField(
                        controller: _emailController,
                        hint: 'Enter email ID (optional)',
                        borderless: true,
                        hasError: _emailError != null,
                        keyboardType: TextInputType.emailAddress,
                        onChanged: (_) {
                          if (_emailError != null) {
                            setState(() => _emailError = null);
                          }
                        },
                      ),
                    ),
                    if (_emailError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 2),
                        child: Text(
                          _emailError!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );

        final showShippingBlock =
            shippingAddressEnabled &&
            (_showShippingAddress || _billingAddressHasContent());

        final billingBody = _buildAddressSection(
          addressController: _billingAddressController,
          onAddressChanged: _onBillingAddressChanged,
          showDetailed: _showDetailedBillingAddress,
          onToggleDetailed: () {
            setState(() {
              if (_showDetailedBillingAddress) {
                _showDetailedBillingAddress = false;
              } else {
                _syncSavedBillingPartsFromSummary();
                _restoreBillingDetailedDraft();
                _showDetailedBillingAddress = true;
                _applyShippingAutoFillFromBilling(
                  includeOpenBillingDraft: true,
                );
              }
            });
          },
          detailedFields: _buildDetailedAddressFields(
            addressLineController: _billingAddressLineController,
            cityController: _billingCityController,
            pincodeController: _billingPincodeController,
            detailState: _billingDetailState,
            onStateChanged: (value) {
              setState(() {
                _billingDetailState = value;
                if (_shippingSameAsBilling) {
                  _syncShippingFromBilling(includeOpenBillingDraft: true);
                }
              });
            },
            country: _billingCountry,
            onCountryChanged: (value) {
              setState(() {
                _billingCountry = value;
                if (_shippingSameAsBilling) {
                  _syncShippingFromBilling(includeOpenBillingDraft: true);
                }
              });
            },
            onCancel: _cancelDetailedBillingAddress,
            onSave: _saveDetailedBillingAddress,
            onFieldChanged: _onBillingDetailedDraftChanged,
          ),
        );

        final shippingBody = showShippingBlock
            ? _buildAddressSection(
                isShipping: true,
                addressController: _shippingAddressController,
                readOnly: _shippingSameAsBilling,
                showDetailed: _showDetailedShippingAddress,
                onToggleDetailed: () {
                  setState(() {
                    if (_showDetailedShippingAddress) {
                      _showDetailedShippingAddress = false;
                    } else {
                      if (_shippingSameAsBilling) {
                        _syncShippingFromBilling(includeOpenBillingDraft: true);
                      } else {
                        _syncSavedShippingPartsFromSummary();
                        _restoreShippingDetailedDraft();
                      }
                      _showDetailedShippingAddress = true;
                    }
                  });
                },
                detailedFields: _shippingSameAsBilling
                    ? _buildDetailedAddressFields(
                        readOnly: true,
                        showActions: false,
                        addressLineController: _billingAddressLineController,
                        cityController: _billingCityController,
                        pincodeController: _billingPincodeController,
                        detailState: _billingDetailState,
                        onStateChanged: (_) {},
                        country: _billingCountry,
                        onCountryChanged: (_) {},
                        onCancel: () {},
                        onSave: () {},
                      )
                    : _buildDetailedAddressFields(
                        addressLineController: _shippingAddressLineController,
                        cityController: _shippingCityController,
                        pincodeController: _shippingPincodeController,
                        detailState: _shippingDetailState,
                        onStateChanged: (value) =>
                            setState(() => _shippingDetailState = value),
                        country: _shippingCountry,
                        onCountryChanged: (value) =>
                            setState(() => _shippingCountry = value),
                        onCancel: _cancelDetailedShippingAddress,
                        onSave: _saveDetailedShippingAddress,
                      ),
              )
            : null;

        final nestShippingInBilling = !AppPlatform.current.isMobile;

        final billingPanel = _buildPartySectionPanel(
          title: 'Billing Address',
          titleIcon: LucideIcons.mapPin,
          titleIconColor: AppColors.primary,
          titleTrailing: !shippingAddressEnabled || showShippingBlock
              ? null
              : _buildEnableShippingAddressLink(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              billingBody,
              if (nestShippingInBilling && shippingBody != null) ...[
                SizedBox(height: gap + 4),
                _buildShippingAddressHeader(density),
                SizedBox(height: density.isTight ? 4 : FormSpacing.label),
                shippingBody,
              ],
            ],
          ),
        );

        final mobileShippingPanel =
            !nestShippingInBilling && shippingBody != null
            ? _buildPartySectionPanel(
                title: 'Shipping Address',
                titleIcon: LucideIcons.truck,
                titleIconColor: const Color(0xFFF97316),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_billingAddressHasContent())
                      Padding(
                        padding: EdgeInsets.only(bottom: density.sectionGap),
                        child: _buildShippingAddressHeader(density),
                      ),
                    shippingBody,
                  ],
                ),
              )
            : null;

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              gstDetailsPanel,
              SizedBox(height: columnGap),
              billingPanel,
              if (mobileShippingPanel != null) ...[
                SizedBox(height: columnGap),
                mobileShippingPanel,
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: gstDetailsPanel),
            SizedBox(width: columnGap),
            Expanded(child: billingPanel),
          ],
        );
      },
    );
  }

  Widget _buildShippingAddressHeader(_PartyDialogDensity density) {
    final titleStyle = TextStyle(
      fontSize: density.fieldFontSize,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );

    if (!_billingAddressHasContent()) {
      return Text('Shipping Address', style: titleStyle);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: Text('Shipping Address', style: titleStyle)),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: _shippingSameAsBilling,
                  activeColor: AppColors.primary,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  onChanged: (checked) {
                    setState(() {
                      final same = checked ?? false;
                      _shippingSameAsBilling = same;
                      if (same) {
                        _shippingSameAsBillingManuallyUnchecked = false;
                        _showShippingAddress = true;
                        _syncShippingFromBilling(includeOpenBillingDraft: true);
                        if (_showDetailedBillingAddress) {
                          _showDetailedShippingAddress = true;
                        }
                      } else {
                        _shippingSameAsBillingManuallyUnchecked = true;
                      }
                    });
                  },
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      final same = !_shippingSameAsBilling;
                      _shippingSameAsBilling = same;
                      if (same) {
                        _shippingSameAsBillingManuallyUnchecked = false;
                        _showShippingAddress = true;
                        _syncShippingFromBilling(includeOpenBillingDraft: true);
                        if (_showDetailedBillingAddress) {
                          _showDetailedShippingAddress = true;
                        }
                      } else {
                        _shippingSameAsBillingManuallyUnchecked = true;
                      }
                    });
                  },
                  child: Text(
                    'Same as billing address',
                    style: TextStyle(
                      fontSize: density.fieldFontSize - 1,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEnableShippingAddressLink() {
    final compact = AppPlatform.current.isMobile;
    return TextButton(
      onPressed: () => setState(() {
        _showShippingAddress = true;
        _applyShippingAutoFillFromBilling(
          includeOpenBillingDraft: _showDetailedBillingAddress,
        );
      }),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 8,
          vertical: 4,
        ),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        '+ Enable Shipping Address',
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildAddressSection({
    required TextEditingController addressController,
    required bool showDetailed,
    required VoidCallback onToggleDetailed,
    required Widget detailedFields,
    bool isShipping = false,
    bool readOnly = false,
    bool showDetailedToggle = true,
    ValueChanged<String>? onAddressChanged,
  }) {
    final density = _PartyDialogDensityScope.of(context);
    final addressLines = density.addressMinLines;
    const addressRadius = BorderRadius.vertical(top: Radius.circular(8));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: addressRadius,
            border: const Border(
              top: BorderSide(color: _cardBorder),
              left: BorderSide(color: _cardBorder),
              right: BorderSide(color: _cardBorder),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: _partyFieldLeadingIcon(LucideIcons.house),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: addressController,
                    readOnly: readOnly,
                    style: _partyFieldTextStyle().copyWith(
                      color: readOnly
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: buildSaleFieldDecoration(
                      fixedHeight: false,
                      compact: density.useCompactFields,
                      borderless: true,
                      hint: isShipping
                          ? 'Enter complete shipping address'
                          : 'Enter complete billing address',
                    ),
                    minLines: addressLines,
                    maxLines: addressLines,
                    onChanged: onAddressChanged,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDetailedToggle) ...[
          _buildDetailedAddressToggleBar(
            showDetailed: showDetailed,
            onPressed: onToggleDetailed,
          ),
          if (showDetailed) ...[
            SizedBox(height: density.sectionGap),
            detailedFields,
          ],
        ],
      ],
    );
  }

  Widget _buildDetailedAddressToggleBar({
    required bool showDetailed,
    required VoidCallback onPressed,
  }) {
    final density = _partyDensity();
    return Material(
      color: AppColors.primary.withValues(alpha: 0.08),
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
      child: InkWell(
        onTap: onPressed,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            vertical: density.isTight ? 8 : 10,
            horizontal: 12,
          ),
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: _cardBorder),
              right: BorderSide(color: _cardBorder),
              bottom: BorderSide(color: _cardBorder),
            ),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(8)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                showDetailed ? LucideIcons.eyeOff : LucideIcons.eye,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                showDetailed
                    ? 'Hide detailed address'
                    : 'Show detailed address',
                style: TextStyle(
                  fontSize: density.fieldFontSize,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailedAddressFields({
    required TextEditingController addressLineController,
    required TextEditingController cityController,
    required TextEditingController pincodeController,
    required String detailState,
    required ValueChanged<String> onStateChanged,
    required String country,
    required ValueChanged<String> onCountryChanged,
    required VoidCallback onCancel,
    required VoidCallback onSave,
    bool readOnly = false,
    bool showActions = true,
    VoidCallback? onFieldChanged,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 400;

        final density = _partyDensity();

        final addressLineField = _LabeledField(
          label: 'Address',
          child: _partySaleTextField(
            controller: addressLineController,
            hint: 'Street, building, area',
            textCapitalization: TextCapitalization.sentences,
            enabled: !readOnly,
            onChanged: onFieldChanged == null ? null : (_) => onFieldChanged(),
          ),
        );

        final cityField = _LabeledField(
          label: 'City',
          child: _partySaleTextField(
            controller: cityController,
            hint: 'City',
            textCapitalization: TextCapitalization.words,
            enabled: !readOnly,
            onChanged: onFieldChanged == null ? null : (_) => onFieldChanged(),
          ),
        );

        final stateField = _LabeledField(
          label: 'State',
          child: IgnorePointer(
            ignoring: readOnly,
            child: SaleIndianStateSelectDropdown(
              value: detailState,
              triggerHeight: density.controlHeight,
              onSelected: onStateChanged,
            ),
          ),
        );

        final pincodeField = _LabeledField(
          label: 'Pincode',
          child: _partySaleTextField(
            controller: pincodeController,
            hint: 'Pincode',
            keyboardType: TextInputType.number,
            inputFormatters: indianPincodeInputFormatters,
            maxLength: 6,
            enabled: !readOnly,
            onChanged: onFieldChanged == null ? null : (_) => onFieldChanged(),
          ),
        );

        final countryField = _LabeledField(
          label: 'Country',
          child: IgnorePointer(
            ignoring: readOnly,
            child: SaleGenericSelectDropdown(
              value: country,
              options: SaleDropdownOptions.countries,
              compact: density.useCompactFields,
              triggerHeight: density.controlHeight,
              onSelected: onCountryChanged,
            ),
          ),
        );

        final locationFields = isNarrow
            ? Column(
                children: [
                  cityField,
                  const SizedBox(height: AppSpacing.md),
                  stateField,
                  const SizedBox(height: AppSpacing.md),
                  pincodeField,
                  const SizedBox(height: AppSpacing.md),
                  countryField,
                ],
              )
            : Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cityField),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: stateField),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: pincodeField),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: countryField),
                    ],
                  ),
                ],
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            addressLineField,
            const SizedBox(height: AppSpacing.md),
            locationFields,
            if (showActions) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      side: const BorderSide(color: _cardBorder),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: onSave,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Save',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCreditBalanceTab() {
    final loyaltyEnabled = ref.watch(partyLoyaltyPointsEnabledProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final density = _PartyDialogDensityScope.of(context);
        final columnGap = density.isTight ? 10.0 : FormSpacing.gutter;
        final isNarrow = constraints.maxWidth < 640;

        final expandPanels = !isNarrow && !AppPlatform.current.isMobile;

        final openingBalancePanel = _buildPartySectionPanel(
          title: 'Opening Balance',
          titleIcon: LucideIcons.user,
          titleIconColor: AppColors.primary,
          expandToMaxHeight: expandPanels,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildVyaparOpeningBalanceDateRow(),
              SizedBox(height: density.sectionGap),
              _buildVyaparOpeningBalanceTypeRadios(),
            ],
          ),
        );

        final creditLimitPanel = _buildPartySectionPanel(
          title: 'Credit Limit',
          titleIcon: LucideIcons.circleMinus,
          titleIconColor: AppColors.primary,
          expandToMaxHeight: expandPanels,
          child: _buildVyaparCreditLimitSection(),
        );

        final panels = isNarrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  openingBalancePanel,
                  SizedBox(height: columnGap),
                  creditLimitPanel,
                ],
              )
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: openingBalancePanel,
                    ),
                    SizedBox(width: columnGap),
                    Expanded(
                      flex: 5,
                      child: creditLimitPanel,
                    ),
                  ],
                ),
              );

        if (!loyaltyEnabled) {
          return panels;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            panels,
            SizedBox(height: columnGap),
            _buildPartySectionPanel(
              title: 'Loyalty Points',
              titleIcon: LucideIcons.award,
              titleIconColor: AppColors.primary,
              child: _buildVyaparLoyaltyPointsField(),
            ),
          ],
        );
      },
    );
  }

  Widget _buildVyaparOpeningBalanceDateRow() {
    final gap = _partyDensity().sectionGap;
    final openingBalance = _buildVyaparOutlinedAmountField(
      label: 'Opening Balance',
      controller: _openingBalanceController,
      focusNode: _openingBalanceFocusNode,
      errorText: _openingBalanceError,
      inputFormatters: const [indianPartyOpeningBalanceInputFormatter],
      onChanged: () {
        if (_openingBalanceError != null) {
          setState(() => _openingBalanceError = null);
        }
      },
    );
    final asOfDate = _buildVyaparOutlinedDateField(
      label: 'As Of Date',
      selectedDate: _openingBalanceAsOfDate,
      datePickerKey: _openingBalanceAsOfDatePickerKey,
      onDateSelected: (date) =>
          setState(() => _openingBalanceAsOfDate = _dateOnly(date)),
    );

    if (AppPlatform.current.isMobile) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: openingBalance),
          SizedBox(width: gap),
          Expanded(child: asOfDate),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: _openingBalanceAmountFieldWidth,
          child: openingBalance,
        ),
        SizedBox(width: gap),
        SizedBox(
          width: _openingBalanceDateFieldWidth,
          child: asOfDate,
        ),
      ],
    );
  }

  Widget _buildVyaparOutlinedAmountField({
    required String label,
    required TextEditingController controller,
    FocusNode? focusNode,
    String? errorText,
    Widget? prefix,
    VoidCallback? onChanged,
    List<TextInputFormatter>? inputFormatters,
    bool enabled = true,
    String? hintText,
  }) {
    final density = _partyDensity();
    final verticalPad = density.isTight
        ? 8.0
        : (density.useCompactFields ? 10.0 : 12.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          style: _partyFieldTextStyle(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters:
              inputFormatters ?? [nonNegativeDecimalInputFormatter],
          onChanged: (_) => onChanged?.call(),
          decoration:
              buildFormControlDecoration(
                labelText: label,
                hasError: errorText != null,
                fixedHeight: false,
              ).copyWith(
                hintText: hintText,
                prefix: prefix,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: verticalPad,
                ),
              ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 2),
            child: Text(
              errorText,
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _buildVyaparOutlinedDateField({
    required String label,
    required DateTime selectedDate,
    required GlobalKey<SaleSingleDatePickerAnchorState> datePickerKey,
    required ValueChanged<DateTime> onDateSelected,
  }) {
    return SaleEditableSingleDateField(
      datePickerKey: datePickerKey,
      selectedDate: selectedDate,
      onDateSelected: onDateSelected,
      style: _partyFieldTextStyle(),
      decoration: buildFormControlDecoration(
        labelText: label,
        fixedHeight: false,
      ),
    );
  }

  Widget _buildVyaparOpeningBalanceTypeRadios() {
    final gap = _partyDensity().sectionGap + 4;
    return Row(
      children: [
        _buildVyaparBalanceDirectionRadio(OpeningBalanceDirection.toPay),
        SizedBox(width: gap),
        _buildVyaparBalanceDirectionRadio(OpeningBalanceDirection.toReceive),
      ],
    );
  }

  Widget _buildVyaparBalanceDirectionRadio(OpeningBalanceDirection direction) {
    final density = _partyDensity();
    final selected = _openingBalanceDirection == direction;
    final selectedColor = direction == OpeningBalanceDirection.toReceive
        ? _vyaparReceiveRadioColor
        : AppColors.primary;

    return InkWell(
      onTap: () => setState(() => _openingBalanceDirection = direction),
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Radio<OpeningBalanceDirection>(
              value: direction,
              groupValue: _openingBalanceDirection,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              fillColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return selectedColor;
                }
                return AppColors.primary;
              }),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _openingBalanceDirection = value);
              },
            ),
            Text(
              direction.label,
              style: TextStyle(
                fontSize: density.fieldFontSize,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVyaparLoyaltyPointsField() {
    return _buildVyaparOutlinedAmountField(
      label: 'Loyalty Points Opening Balance',
      controller: _loyaltyPointsOpeningBalanceController,
      focusNode: _loyaltyPointsFocusNode,
      errorText: _loyaltyBalanceError,
      onChanged: () {
        if (_loyaltyBalanceError != null) {
          setState(() => _loyaltyBalanceError = null);
        }
      },
    );
  }

  Widget _buildVyaparCreditLimitSection() {
    final noLimitActive = !_useCustomCreditLimit;
    final density = _partyDensity();
    final gap = density.sectionGap;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'No Limit',
              style: TextStyle(
                fontSize: density.fieldFontSize,
                fontWeight: noLimitActive ? FontWeight.w700 : FontWeight.w500,
                color: noLimitActive
                    ? AppColors.primary
                    : AppColors.textSecondary,
              ),
            ),
            Switch(
              value: _useCustomCreditLimit,
              activeColor: AppColors.primary,
              trackOutlineColor: WidgetStateProperty.all(
                AppColors.primary.withValues(alpha: 0.35),
              ),
              onChanged: (useCustom) {
                setState(() {
                  _useCustomCreditLimit = useCustom;
                  if (!useCustom) {
                    _creditLimitController.clear();
                    _creditLimitError = null;
                  }
                });
              },
            ),
            Text(
              'Custom Limit',
              style: TextStyle(
                fontSize: density.fieldFontSize,
                fontWeight: !noLimitActive ? FontWeight.w700 : FontWeight.w500,
                color: !noLimitActive
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ),
        if (_useCustomCreditLimit) ...[
          SizedBox(height: gap),
          _buildVyaparOutlinedAmountField(
            label: 'Custom Limit',
            controller: _creditLimitController,
            focusNode: _creditLimitFocusNode,
            errorText: _creditLimitError,
            hintText: 'Enter credit limit amount',
            inputFormatters: const [indianPartyCreditLimitInputFormatter],
            prefix: const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Text('₹', style: saleFieldTextStyle),
            ),
            onChanged: () {
              if (_creditLimitError != null) {
                setState(() => _creditLimitError = null);
              }
            },
          ),
        ],
      ],
    );
  }

  Widget _buildAdditionalFieldsTab() {
    final partySettings = ref.watch(partySettingsProvider).value;
    final configs =
        partySettings?.additionalFields ??
        PartyAdditionalFieldCatalog.defaultFields();

    final rows = <Widget>[];
    for (
      var i = 0;
      i < configs.length && i < PartyAdditionalFieldCatalog.fieldCount;
      i++
    ) {
      final config = configs[i];
      if (!config.enabled) continue;
      final label = config.label.trim().isEmpty
          ? PartyAdditionalFieldCatalog.defaultLabelForIndex(i)
          : config.label.trim();
      if (i == 3 && config.valueKind == PartyAdditionalFieldValueKind.date) {
        rows.add(
          _buildAdditionalDateFieldRow(
            label: label,
            enabled: _additionalField4Enabled,
            selectedDate: _additionalField4Date,
            onEnabledChanged: (value) =>
                setState(() => _additionalField4Enabled = value),
            onDateSelected: (date) =>
                setState(() => _additionalField4Date = _dateOnly(date)),
          ),
        );
      } else {
        final controller = switch (i) {
          0 => _additionalField1Controller,
          1 => _additionalField2Controller,
          2 => _additionalField3Controller,
          _ => _additionalField3Controller,
        };
        final enabled = switch (i) {
          0 => _additionalField1Enabled,
          1 => _additionalField2Enabled,
          2 => _additionalField3Enabled,
          _ => false,
        };
        rows.add(
          _buildAdditionalFieldRow(
            label: label,
            enabled: enabled,
            controller: controller,
            onEnabledChanged: (value) => setState(() {
              switch (i) {
                case 0:
                  _additionalField1Enabled = value;
                case 1:
                  _additionalField2Enabled = value;
                case 2:
                  _additionalField3Enabled = value;
              }
            }),
          ),
        );
      }
      rows.add(const SizedBox(height: AppSpacing.md));
    }
    if (rows.isNotEmpty) rows.removeLast();

    if (rows.isEmpty) {
      return Text(
        'Enable additional fields in Settings → Party.',
        style: AppTypography.inter(
          fontSize: AppTypography.bodyMediumSize,
          color: AppColors.textSecondary,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  Widget _buildAdditionalFieldRow({
    required String label,
    required bool enabled,
    required TextEditingController controller,
    required ValueChanged<bool> onEnabledChanged,
  }) {
    return Row(
      children: [
        Checkbox(
          value: enabled,
          onChanged: (value) => onEnabledChanged(value ?? false),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          activeColor: AppColors.primary,
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: _partySaleTextField(
            controller: controller,
            hint: label,
            enabled: enabled,
          ),
        ),
      ],
    );
  }

  Widget _buildAdditionalDateFieldRow({
    required String label,
    required bool enabled,
    required DateTime selectedDate,
    required ValueChanged<bool> onEnabledChanged,
    required ValueChanged<DateTime> onDateSelected,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: enabled,
          onChanged: (value) => onEnabledChanged(value ?? false),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          activeColor: AppColors.primary,
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Opacity(
            opacity: enabled ? 1 : 0.45,
            child: IgnorePointer(
              ignoring: !enabled,
              child: _buildVyaparOutlinedDateField(
                label: label,
                selectedDate: selectedDate,
                datePickerKey: _additionalField4DatePickerKey,
                onDateSelected: onDateSelected,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final isMobile = AppPlatform.current.isMobile;
    if (isMobile && !_isEditMode) {
      return _buildMobileCreateFooter();
    }
    if (isMobile && _isEditMode) {
      return _buildMobileEditFooter();
    }

    final density = _PartyDialogDensityScope.of(context);
    final compactFooter = density.useCompactFields;
    final buttonHeight = density.controlHeight;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          density.pagePaddingH,
          density.footerVerticalPadding,
          density.pagePaddingH,
          density.footerVerticalPadding,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 480;

            final saveButton = FilledButton(
              onPressed: _isSaving ? null : () => _save(saveAndNew: false),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: EdgeInsets.symmetric(
                  horizontal: compactFooter ? 18 : 24,
                  vertical: compactFooter ? 8 : 10,
                ),
                minimumSize: Size(0, buttonHeight),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: Text(
                _isEditMode ? 'Update' : 'Save',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            );

            final saveAndNewButton = OutlinedButton(
              onPressed: _isSaving ? null : () => _save(saveAndNew: true),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                padding: EdgeInsets.symmetric(
                  horizontal: compactFooter ? 16 : 20,
                  vertical: compactFooter ? 8 : 10,
                ),
                minimumSize: Size(0, buttonHeight),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: const Text(
                'Save & New',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            );

            final deleteButton = OutlinedButton(
              onPressed: _isSaving ? null : _confirmAndDeleteParty,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
                padding: EdgeInsets.symmetric(
                  horizontal: compactFooter ? 16 : 20,
                  vertical: compactFooter ? 8 : 10,
                ),
                minimumSize: Size(0, buttonHeight),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: const Text(
                'Delete',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            );

            if (_isEditMode) {
              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    deleteButton,
                    const SizedBox(height: AppSpacing.sm),
                    saveButton,
                  ],
                );
              }

              return Row(
                children: [
                  deleteButton,
                  const Spacer(),
                  saveButton,
                ],
              );
            }

            if (isNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  saveAndNewButton,
                  const SizedBox(height: AppSpacing.sm),
                  saveButton,
                ],
              );
            }

            return Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                saveAndNewButton,
                const SizedBox(width: AppSpacing.sm),
                saveButton,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMobileCreateFooter() {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isSaving ? null : () => _save(saveAndNew: true),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: Color(0xFFD0D5DD)),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.mdBorder,
                  ),
                ),
                child: Text(
                  'Save & New',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: FilledButton(
                onPressed: _isSaving ? null : () => _save(saveAndNew: false),
                style: FilledButton.styleFrom(
                  backgroundColor: _saveBlue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.mdBorder,
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileEditFooter() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: FilledButton(
          onPressed: _isSaving ? null : () => _save(saveAndNew: false),
          style: FilledButton.styleFrom(
            backgroundColor: _saveBlue,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Update'),
        ),
      ),
    );
  }

  Future<void> _confirmAndDeleteParty() async {
    final party = widget.partyToEdit;
    if (party == null) return;

    await PartyActions.delete(
      context,
      ref,
      party,
      onSuccess: () {
        if (mounted) {
          _popDialog();
        }
      },
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final density = _PartyDialogDensityScope.of(context);
    final labelGap = density.isTight
        ? 3.0
        : (density.useCompactFields ? 4.0 : FormSpacing.label);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: saleFieldLabelStyle.copyWith(
            fontSize: density.fieldFontSize,
          ),
        ),
        SizedBox(height: labelGap),
        child,
      ],
    );
  }
}

enum _PartyPhoneRoleKind { primary, secondary }

class _PartyPhoneMenuRow extends StatelessWidget {
  const _PartyPhoneMenuRow({
    required this.phone,
    required this.role,
    required this.roleKind,
    this.label = '',
    this.isSelected = false,
    this.onEdit,
  });

  static const _primaryRoleColor = Color(0xFF2E7D32);
  static const _secondaryRoleColor = Color(0xFFC62828);

  final String phone;
  final String role;
  final _PartyPhoneRoleKind roleKind;
  final String label;
  final bool isSelected;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final tag = label.trim();
    final roleColor = roleKind == _PartyPhoneRoleKind.primary
        ? _primaryRoleColor
        : _secondaryRoleColor;

    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  PartyModel.normalizePhone(phone),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                role,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: roleColor,
                ),
              ),
              if (tag.isNotEmpty) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: _PartyPhoneLabelChip(label: tag),
                ),
              ],
            ],
          ),
        ),
        if (onEdit != null)
          IconButton(
            tooltip: 'Edit number',
            onPressed: onEdit,
            icon: Icon(
              LucideIcons.pencil,
              size: 16,
              color: AppColors.textSecondary.withValues(alpha: 0.85),
            ),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
        if (isSelected)
          const Icon(
            Icons.check,
            size: 18,
            color: AppColors.primary,
          ),
      ],
    );
  }
}

class _PartyPhoneLabelChip extends StatelessWidget {
  const _PartyPhoneLabelChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final normalized = label.toLowerCase();
    final isWhatsApp = normalized.contains('whatsapp') || normalized == 'wa';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        isWhatsApp ? 'whatsapp' : label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.primary,
        ),
      ),
    );
  }
}
