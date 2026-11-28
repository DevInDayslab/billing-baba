import 'dart:async';
import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/collaboration/application/members_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/inventory/application/rack_shelf_employee_provider.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/features/inventory/models/item_location_history_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/widgets/item_qty_unit_suffix.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/constants/item_quantity_limits.dart';
import 'package:billing_baba/shared/utils/desktop_text_selection_guard.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/image/image_service.dart';
import 'package:billing_baba/shared/image/image_urls.dart'
    show
        buildImageCacheKey,
        coalesceStorageMediaAssetId,
        extractMediaAssetIdFromUrl,
        stripUrlQuery;
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/shared/media/media_upload_client.dart';
import 'package:billing_baba/shared/media/prepare_media_upload_bytes.dart';
import 'package:billing_baba/shared/media/rack_photo_stamp.dart';
import 'package:billing_baba/shared/widgets/app_network_image.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:billing_baba/shared/widgets/transaction_success_toast.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _rackPhotoAllowedMimes = {'image/png', 'image/jpeg', 'image/webp'};
const int _rackPhotoMaxBytes = 2 * 1024 * 1024;

/// Matches server retention ([InventoryService.rackLocationHistoryLimit]).
const int _maxRackLocationHistory = 5;
const double _rackListThumbSize = 100;
const double _rackSuffixIconSize = 32;
const _rackFormTextHeightBehavior = TextHeightBehavior(
  applyHeightToFirstAscent: false,
  applyHeightToLastDescent: false,
);
const double _rackPhotoDetailDialogWidth = 440.0;
const double _rackPhotoDetailImageHeight = 320.0;

class _RackGalleryPhoto {
  const _RackGalleryPhoto({
    this.url,
    this.mediaAssetId,
    this.bytes,
    this.isPending = false,
    this.createdAt,
    this.rackLabel,
    this.employeeLabel,
  });

  final String? url;
  final String? mediaAssetId;
  final Uint8List? bytes;
  final bool isPending;
  final DateTime? createdAt;
  final String? rackLabel;
  final String? employeeLabel;
}

/// True when saving should sync rack/shelf (location, photo, or employee log).
bool rackShelfHasPendingWork({
  required String rack,
  required String initialRack,
  required String employee,
  required Uint8List? pendingPhoto,
  String? locationId,
}) {
  if (pendingPhoto != null) return true;
  final rackChanged = rack != initialRack;
  if (rackChanged) return true;
  if (locationId == null && rack.isNotEmpty) return true;
  return false;
}

String? validateRackShelfEmployee({
  required String rack,
  required String initialRack,
  required String employee,
  required Uint8List? pendingPhoto,
  String? locationId,
}) {
  if (pendingPhoto != null) {
    if (rack.trim().isEmpty) {
      return 'Rack is required before uploading a photo.';
    }
    if (employee.trim().isEmpty) {
      return 'Employee name or ID is required before uploading a rack photo.';
    }
  }
  if (!rackShelfHasPendingWork(
    rack: rack,
    initialRack: initialRack,
    employee: employee,
    pendingPhoto: pendingPhoto,
    locationId: locationId,
  )) {
    return null;
  }
  return null;
}

/// Compact rack/shelf field with camera + history actions and optional employee log.
class RackShelfSection extends ConsumerStatefulWidget {
  const RackShelfSection({
    required this.locationController,
    required this.employeeController,
    required this.onLocationChanged,
    this.locationId,
    this.photoUrl,
    this.photoTakenAt,
    this.lastUpdatedAt,
    this.history = const [],
    this.onPhotoChanged,
    this.onHistoryRefresh,
    this.pendingPhotoBytes,
    this.onPendingPhotoChanged,
    this.pendingRawPhotoBytes,
    this.onPendingRawPhotoChanged,
    this.initialRackLocation = '',
    this.employeeError,
    this.onEmployeeChanged,
    this.onRackPhotoUploaded,
    this.onRackLocationSynced,
    this.itemId,
    this.godownId,
    this.rackCapacity = 0,
    this.onServerLocationIdResolved,
    this.rackCapacityController,
    this.onRackCapacityChanged,
    this.rackCapacityUnitOptions = const [],
    this.baseUnitId,
    this.secondaryUnitId,
    this.baseToSecondaryRate,
    this.rackCapacityUnitId,
    this.onRackCapacityUnitSelected,
    this.onRackCapacityDisplayChanged,
    this.rackCapacityInputFormatter,
    this.formatRackCapacityDisplay,
    this.stockTabInputWidth,
    super.key,
  });

  /// When set (Add Item → Stock tab), text fields use this width so section cards hug content.
  final double? stockTabInputWidth;

  final TextEditingController locationController;
  final TextEditingController employeeController;
  final ValueChanged<String> onLocationChanged;
  final String? locationId;
  final String? photoUrl;
  final DateTime? photoTakenAt;
  final DateTime? lastUpdatedAt;
  final List<ItemLocationHistoryModel> history;
  final void Function(String? url, DateTime? takenAt)? onPhotoChanged;
  final Future<void> Function()? onHistoryRefresh;
  final Uint8List? pendingPhotoBytes;
  final ValueChanged<Uint8List?>? onPendingPhotoChanged;
  final Uint8List? pendingRawPhotoBytes;
  final ValueChanged<Uint8List?>? onPendingRawPhotoChanged;
  final String initialRackLocation;
  final String? employeeError;
  final VoidCallback? onEmployeeChanged;
  final VoidCallback? onRackPhotoUploaded;
  final ValueChanged<String>? onRackLocationSynced;
  final String? itemId;
  final String? godownId;
  final int rackCapacity;
  final ValueChanged<String>? onServerLocationIdResolved;
  final TextEditingController? rackCapacityController;
  final ValueChanged<int>? onRackCapacityChanged;
  final List<InventoryUnit> rackCapacityUnitOptions;
  final String? baseUnitId;
  final String? secondaryUnitId;
  final double? baseToSecondaryRate;
  final String? rackCapacityUnitId;
  final ValueChanged<String>? onRackCapacityUnitSelected;
  final void Function(String text, String? displayUnitId)?
  onRackCapacityDisplayChanged;
  final TextInputFormatter? rackCapacityInputFormatter;
  final String Function(double displayQty)? formatRackCapacityDisplay;

  @override
  ConsumerState<RackShelfSection> createState() => _RackShelfSectionState();
}

class _RackShelfSectionState extends ConsumerState<RackShelfSection> {
  Widget _stockTabInput(Widget child) {
    final width = widget.stockTabInputWidth;
    if (width == null) return child;
    return SizedBox(width: width, child: child);
  }

  bool _isUploading = false;
  String? _photoUrl;
  bool _sectionExpanded = false;
  bool _logEmployee = false;
  Uint8List? _lastPickedRawBytes;
  Timer? _stampRefreshDebounce;
  DateTime? _previewStampedAt;
  String? _historyRefreshForLocationId;
  final _focusNode = FocusNode();
  DesktopTextSelectionGuard? _rackSelectionGuard;

  void _requestHistoryRefreshIfNeeded() {
    final locationId = widget.locationId;
    if (locationId == null || widget.onHistoryRefresh == null) return;
    if (_historyRefreshForLocationId == locationId) return;
    _historyRefreshForLocationId = locationId;
    unawaited(widget.onHistoryRefresh!());
  }

  String? _rackPhotoIdentity({String? url, String? mediaAssetId}) {
    final id = mediaAssetId?.trim();
    if (id != null && id.isNotEmpty) return id;
    return extractMediaAssetIdFromUrl(url) ?? stripUrlQuery(url);
  }

  @override
  void initState() {
    super.initState();
    _lastPickedRawBytes = widget.pendingRawPhotoBytes;
    _photoUrl = widget.photoUrl;
    _logEmployee =
        widget.employeeController.text.trim().isNotEmpty ||
        widget.pendingPhotoBytes != null ||
        (widget.photoUrl != null && widget.photoUrl!.isNotEmpty);
    _sectionExpanded =
        _logEmployee ||
        widget.locationId != null ||
        widget.locationController.text.trim().isNotEmpty ||
        widget.pendingPhotoBytes != null ||
        widget.history.isNotEmpty;
    _focusNode.addListener(_onFocusChange);
    _rackSelectionGuard = DesktopTextSelectionGuard(
      controller: widget.locationController,
      focusNode: _focusNode,
    )..attach();
    if (widget.history.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _requestHistoryRefreshIfNeeded();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final defaultLabel = ref.read(rackShelfDefaultEmployeeLabelProvider);
      if (defaultLabel == null || defaultLabel.isEmpty) return;
      if (widget.employeeController.text.trim().isNotEmpty) return;
      _setEmployeeLabel(defaultLabel);
    });
  }

  @override
  void didUpdateWidget(covariant RackShelfSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.locationId != oldWidget.locationId) {
      _historyRefreshForLocationId = null;
      if (widget.history.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _requestHistoryRefreshIfNeeded();
        });
      }
    }
    if (widget.photoUrl != oldWidget.photoUrl) {
      _photoUrl = widget.photoUrl;
    }
    if (widget.pendingPhotoBytes != oldWidget.pendingPhotoBytes &&
        widget.pendingPhotoBytes != null) {
      _sectionExpanded = true;
      _logEmployee = true;
    }
    if (widget.pendingRawPhotoBytes != oldWidget.pendingRawPhotoBytes) {
      _lastPickedRawBytes = widget.pendingRawPhotoBytes;
    }
  }

  @override
  void dispose() {
    _stampRefreshDebounce?.cancel();
    _rackSelectionGuard?.dispose();
    _focusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      setState(() => _sectionExpanded = true);
    }
  }

  void _activateSection() {
    setState(() => _sectionExpanded = true);
  }

  bool _ensureReadyForPhotoUpload() {
    setState(() => _sectionExpanded = true);
    final rack = widget.locationController.text.trim();
    if (rack.isEmpty) {
      showOverlaySnackBar(
        context,
        message: 'Enter rack name before adding a photo.',
      );
      return false;
    }
    if (widget.employeeController.text.trim().isEmpty) {
      showOverlaySnackBar(
        context,
        message: 'Enter employee name or ID before adding a photo.',
      );
      return false;
    }
    return true;
  }

  bool _hasActiveRackPhoto() {
    if (widget.pendingPhotoBytes != null) return true;
    final url = (_photoUrl ?? widget.photoUrl)?.trim();
    return url != null && url.isNotEmpty;
  }

  /// Unsaved pick in this edit session only (not prior uploads).
  _RackGalleryPhoto? _primaryPreviewPhoto() {
    return _pendingUploadPreview();
  }

  bool _historyEntryMatchesPreview(
    _RackGalleryPhoto entry,
    _RackGalleryPhoto preview,
  ) {
    if (!preview.isPending) return false;
    final previewKey = _rackPhotoIdentity(
      url: preview.url,
      mediaAssetId: preview.mediaAssetId,
    );
    final entryKey = _rackPhotoIdentity(
      url: entry.url,
      mediaAssetId: entry.mediaAssetId,
    );
    return previewKey != null &&
        previewKey.isNotEmpty &&
        previewKey == entryKey;
  }

  Future<void> _removePreviewPhoto(_RackGalleryPhoto photo) async {
    widget.onPendingPhotoChanged?.call(null);
    widget.onPendingRawPhotoChanged?.call(null);
    _lastPickedRawBytes = null;
    if (mounted) setState(() {});
  }

  Widget _buildRackPhotoPreviewStrip(_RackGalleryPhoto photo) {
    assert(photo.isPending);
    final canRemove = !_isUploading;
    final subtitle = widget.locationId == null
        ? 'Saves when you save the item'
        : (_isUploading ? 'Uploading…' : 'Tap to view — uploads when you save');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'New rack photo (this session)',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Material(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _isUploading ? null : () => unawaited(_viewRackPhoto(photo)),
            child: SizedBox(
              width: _rackListThumbSize + 8,
              height: _rackListThumbSize + 8,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Center(child: _RackShelfThumbImage(photo: photo)),
                  ),
                  if (_isUploading)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.35),
                        child: const Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: canRemove
                            ? () => unawaited(_removePreviewPhoto(photo))
                            : null,
                        customBorder: const CircleBorder(),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            LucideIcons.x,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  _RackGalleryPhoto? _pendingUploadPreview() {
    final bytes = widget.pendingPhotoBytes;
    if (bytes == null) return null;
    final employee = widget.employeeController.text.trim();
    final rack = widget.locationController.text.trim();
    return _RackGalleryPhoto(
      bytes: bytes,
      isPending: true,
      createdAt: _previewStampedAt,
      rackLabel: rack.isEmpty ? null : rack,
      employeeLabel: employee.isEmpty ? null : employee,
    );
  }

  List<_RackGalleryPhoto> _readonlyHistoryPhotos() {
    final sortedHistory = [...widget.history]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final seenKeys = <String>{};
    final photos = <_RackGalleryPhoto>[];

    for (final entry in sortedHistory) {
      if (photos.length >= _maxRackLocationHistory) break;
      final url = entry.photoUrl?.trim();
      if (url == null || url.isEmpty) continue;
      final mediaAssetId = coalesceStorageMediaAssetId(
        storedMediaAssetId: entry.photoMediaAssetId,
        imageUrl: url,
      );
      final key = _rackPhotoIdentity(
        url: url,
        mediaAssetId: mediaAssetId,
      );
      if (key == null || key.isEmpty || !seenKeys.add(key)) continue;

      final rackOnly = entry.rack?.trim();
      photos.add(
        _RackGalleryPhoto(
          url: url,
          mediaAssetId: mediaAssetId,
          createdAt: entry.createdAt,
          rackLabel: (rackOnly == null || rackOnly.isEmpty) ? null : rackOnly,
          employeeLabel: entry.employeeLabel,
        ),
      );
    }
    return photos;
  }

  void _scheduleStampPreviewRefresh() {
    _stampRefreshDebounce?.cancel();
    _stampRefreshDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_refreshStampPreview());
    });
  }

  Future<void> _refreshStampPreview() async {
    final raw = _lastPickedRawBytes;
    if (raw == null || widget.locationId != null) return;

    final stamped = await _stampBytes(raw);
    if (!mounted) return;
    widget.onPendingPhotoChanged?.call(stamped.bytes);
    setState(() {});
  }

  Future<({Uint8List bytes, String mimeType})> _stampBytes(Uint8List raw) {
    final employee = widget.employeeController.text.trim();
    final takenAt = DateTime.now();
    _previewStampedAt = takenAt;
    return stampRackPhoto(
      bytes: raw,
      takenAt: takenAt,
      rackShelfLabel: widget.locationController.text,
      employeeLabel: employee.isEmpty ? null : employee,
    );
  }

  Future<void> _viewRackPhoto(_RackGalleryPhoto photo) async {
    final imageKey = photo.bytes != null
        ? ValueKey(photo.bytes.hashCode)
        : ValueKey(photo.url);
    final dateFormat = DateFormat('dd MMM yyyy');
    final timeFormat = DateFormat('hh:mm a');
    final when = photo.createdAt?.toLocal();
    final employee = photo.employeeLabel?.trim();
    final rack = photo.rackLabel?.trim();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: _rackPhotoDetailDialogWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Rack photo details',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: ColoredBox(
                    color: const Color(0xFFF5F5F5),
                    child: SizedBox(
                      width: double.infinity,
                      height: _rackPhotoDetailImageHeight,
                      child: InteractiveViewer(
                        minScale: 0.5,
                        maxScale: 4,
                        child: photo.bytes != null
                            ? Image.memory(
                                photo.bytes!,
                                key: imageKey,
                                fit: BoxFit.contain,
                              )
                            : AppNetworkImage(
                                imageUrl: photo.url!,
                                sourceMediaAssetId: photo.mediaAssetId,
                                displayContext: ImageDisplayContext.zoom,
                                fit: BoxFit.contain,
                                width:
                                    _rackPhotoDetailDialogWidth -
                                    AppSpacing.md * 2,
                                height: _rackPhotoDetailImageHeight,
                                loadWhenVisible: false,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (when != null) ...[
                      _RackPhotoDetailRow(
                        label: 'Date',
                        value: dateFormat.format(when),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      _RackPhotoDetailRow(
                        label: 'Time',
                        value: timeFormat.format(when),
                      ),
                    ] else
                      const _RackPhotoDetailRow(
                        label: 'Last updated',
                        value: 'Not recorded',
                      ),
                    const SizedBox(height: AppSpacing.xs),
                    _RackPhotoDetailRow(
                      label: 'Employee',
                      value: (employee == null || employee.isEmpty)
                          ? 'Not recorded'
                          : employee,
                    ),
                    if (rack != null && rack.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      _RackPhotoDetailRow(label: 'Rack', value: rack),
                    ],
                    if (photo.isPending) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        widget.locationId == null
                            ? 'This preview uploads when you save the item.'
                            : _isUploading
                            ? 'Uploading to your business storage…'
                            : 'Stamped with rack, employee, and time on this device.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: AppSpacing.sm),
                      const Text(
                        'Past rack photos are read-only. Upload a new photo to record another update.',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Close'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openLatestRackPhotoDetails() async {
    final snapshot = _resolveLatestUploadSnapshot();
    final photo = snapshot.photo;
    if (photo == null) {
      showOverlaySnackBar(
        context,
        message: snapshot.emptyMessage ?? 'No rack photo uploaded yet.',
      );
      return;
    }
    await _viewRackPhoto(photo);
  }

  bool _canViewRackPhotoDetails() {
    return _resolveLatestUploadSnapshot().photo != null;
  }

  Widget _buildRackAuditGallery() {
    final dateFormat = DateFormat('dd MMM yyyy, hh:mm a');
    if (widget.locationId == null) {
      return const Text(
        'Save the item to track rack photos (last 5 updates).',
        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
      );
    }

    final previewPhoto = _primaryPreviewPhoto();
    final historyPhotos = _readonlyHistoryPhotos()
        .where(
          (entry) =>
              previewPhoto == null ||
              !_historyEntryMatchesPreview(entry, previewPhoto),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Add rack photo',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            if (_isUploading) ...[
              const SizedBox(width: AppSpacing.sm),
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          _canStartPhotoUpload()
              ? 'Fill rack and employee above, then tap New. Date and time are stamped on the image before upload.'
              : 'Enter rack name and who is updating (employee name or ID) to enable photo upload.',
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.sm),
        const Text(
          'Recent rack photos (last 5)',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (var i = 0; i < historyPhotos.length; i++)
              _RackAuditTile(
                photo: historyPhotos[i],
                showLatestBadge: i == 0,
                dateFormat: dateFormat,
                onTap: () => unawaited(_viewRackPhoto(historyPhotos[i])),
              ),
            if (_canStartPhotoUpload())
              _RackUploadTile(
                onTap: _isUploading
                    ? null
                    : () => unawaited(_onCameraPressed()),
              ),
          ],
        ),
        if (historyPhotos.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              _canStartPhotoUpload()
                  ? 'No rack photos yet. Tap New to add one (last five are kept, read-only).'
                  : 'No rack photos yet. Your last five uploads will appear here (read-only).',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }

  Future<({Uint8List bytes, String mimeType})?> _pickImage() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );

    if (result.isEmpty) return null;
    final file = result.single;

    final bytes = await file.readAsBytes();
    final mime = mimeTypeFromFilename(file.name);
    if (!isAllowedMime(mime, _rackPhotoAllowedMimes)) {
      if (mounted) {
        showOverlaySnackBar(
          context,
          message: 'Unsupported file type: ${file.name}',
        );
      }
      return null;
    }

    if (bytes.length > _rackPhotoMaxBytes) {
      if (mounted) {
        showOverlaySnackBar(
          context,
          message: 'Image must be 2 MB or smaller',
        );
      }
      return null;
    }

    return (bytes: bytes, mimeType: mime);
  }

  Future<void> _upload() async {
    if (_isUploading) return;
    if (!_ensureReadyForPhotoUpload()) return;

    final picked = await _pickImage();
    if (picked == null) return;

    _lastPickedRawBytes = picked.bytes;
    widget.onPendingRawPhotoChanged?.call(picked.bytes);
    if (mounted) {
      setState(() => _isUploading = true);
    }
    unawaited(_processAndUploadRackPhoto(picked));
  }

  Future<void> _processAndUploadRackPhoto(
    ({Uint8List bytes, String mimeType}) picked,
  ) async {
    try {
      final itemId = widget.itemId?.trim();
      final godownRaw = widget.godownId?.trim();
      final godownId = godownRaw == null || godownRaw.isEmpty
          ? null
          : godownRaw;
      final rack = widget.locationController.text.trim();
      final service = await ref.read(inventoryServiceProvider.future);

      if (itemId == null || itemId.isEmpty) {
        if (mounted) {
          showOverlaySnackBar(
            context,
            message: 'Save the item before uploading a rack photo.',
          );
        }
        return;
      }

      final ensured = await service.ensureServerItemLocationForGodown(
        itemId: itemId,
        godownId: godownId,
        rack: rack,
        rackCapacity: widget.rackCapacity,
      );
      if (ensured == null) {
        if (mounted) {
          showOverlaySnackBar(
            context,
            message:
                'Rack location is not on the server yet. Save the item, sync, '
                'then add the photo again.',
          );
        }
        return;
      }
      widget.onServerLocationIdResolved?.call(ensured.id);

      final stamped = await _stampBytes(picked.bytes);
      final prepared = await prepareMediaUploadBytes(
        bytes: stamped.bytes,
        mimeType: stamped.mimeType,
        maxBytes: _rackPhotoMaxBytes,
      );

      if (prepared.bytes.length > _rackPhotoMaxBytes) {
        if (mounted) {
          showOverlaySnackBar(
            context,
            message: 'Image must be 2 MB or smaller after compression.',
          );
        }
        return;
      }

      if (!mounted) return;
      widget.onPendingPhotoChanged?.call(prepared.bytes);
      setState(() {});

      final previousUrl = _photoUrl;
      final employee = widget.employeeController.text.trim();
      final upload = await service.uploadRackPhoto(
        locationId: ensured.id,
        bytes: prepared.bytes,
        mimeType: prepared.mimeType,
        employeeLabel: employee.isEmpty ? null : employee,
      );
      if (!mounted) return;
      final takenAt = upload.takenAt ?? DateTime.now();
      widget.onPendingPhotoChanged?.call(null);
      setState(() {
        _photoUrl = upload.url;
        _previewStampedAt = takenAt;
      });
      widget.onPhotoChanged?.call(upload.url, takenAt);
      widget.onRackPhotoUploaded?.call();
      unawaited(widget.onHistoryRefresh?.call());
      unawaited(
        ref
            .read(imageServiceProvider)
            .replaceImage(
              oldUrl: previousUrl,
              newUrl: upload.url,
              oldCacheKey: buildImageCacheKey(fallbackUrl: previousUrl),
              newCacheKey: buildImageCacheKey(fallbackUrl: upload.url),
            ),
      );
    } on Object catch (error) {
      if (mounted) {
        widget.onPendingPhotoChanged?.call(null);
        showOverlaySnackBar(
          context,
          message: 'Upload failed: ${InventoryErrorMapper.messageFor(error)}',
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _onCameraPressed() async {
    _activateSection();
    await _upload();
  }

  _RackUploadSnapshot _resolveLatestUploadSnapshot() {
    final pending = _pendingUploadPreview();
    if (pending != null) {
      return _RackUploadSnapshot(photo: pending);
    }

    final fromHistory = _readonlyHistoryPhotos();
    if (fromHistory.isNotEmpty) {
      return _RackUploadSnapshot(photo: fromHistory.first);
    }

    final url = (_photoUrl ?? widget.photoUrl)?.trim();
    if (url != null && url.isNotEmpty) {
      final sortedHistory = [...widget.history]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      ItemLocationHistoryModel? match;
      for (final entry in sortedHistory) {
        final entryUrl = entry.photoUrl?.trim();
        if (entryUrl == null || entryUrl.isEmpty) continue;
        final entryKey = _rackPhotoIdentity(
          url: entryUrl,
          mediaAssetId: coalesceStorageMediaAssetId(
            storedMediaAssetId: entry.photoMediaAssetId,
            imageUrl: entryUrl,
          ),
        );
        final urlKey = _rackPhotoIdentity(
          url: url,
          mediaAssetId: coalesceStorageMediaAssetId(imageUrl: url),
        );
        if (entryKey != null && entryKey == urlKey) {
          match = entry;
          break;
        }
      }
      final employee = match?.employeeLabel?.trim();
      return _RackUploadSnapshot(
        photo: _RackGalleryPhoto(
          url: url,
          mediaAssetId: coalesceStorageMediaAssetId(
            storedMediaAssetId: match?.photoMediaAssetId,
            imageUrl: url,
          ),
          createdAt:
              widget.photoTakenAt ?? widget.lastUpdatedAt ?? match?.createdAt,
          rackLabel: widget.locationController.text.trim().isEmpty
              ? match?.rack
              : widget.locationController.text.trim(),
          employeeLabel: (employee == null || employee.isEmpty)
              ? (widget.employeeController.text.trim().isEmpty
                    ? null
                    : widget.employeeController.text.trim())
              : employee,
        ),
      );
    }

    if (widget.locationId == null) {
      return const _RackUploadSnapshot(
        emptyMessage: 'Save the item to upload rack photos.',
      );
    }
    return const _RackUploadSnapshot(
      emptyMessage: 'No rack photo uploaded yet.',
    );
  }

  Widget _compactSuffixIcon({
    required String tooltip,
    required Widget icon,
    VoidCallback? onPressed,
    Color? iconColor,
  }) {
    final color = onPressed == null
        ? AppColors.textSecondary.withValues(alpha: 0.45)
        : (iconColor ?? AppColors.textSecondary);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: color,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: icon,
      constraints: const BoxConstraints(
        minWidth: _rackSuffixIconSize,
        minHeight: _rackSuffixIconSize,
        maxWidth: _rackSuffixIconSize,
        maxHeight: _rackSuffixIconSize,
      ),
    );
  }

  Widget _rackSuffixActions() {
    final infoIconColor = _isUploading
        ? AppColors.textSecondary.withValues(alpha: 0.45)
        : AppColors.textSecondary.withValues(alpha: 0.85);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _compactSuffixIcon(
          tooltip: _isUploading ? 'Uploading…' : 'Upload rack photo',
          icon: Icon(
            LucideIcons.camera,
            size: 18,
            color: _isUploading
                ? AppColors.textSecondary.withValues(alpha: 0.45)
                : saleFieldFocusColor,
          ),
          iconColor: saleFieldFocusColor,
          onPressed: _isUploading ? null : () => unawaited(_onCameraPressed()),
        ),
        if (_canViewRackPhotoDetails()) ...[
          const SizedBox(width: AppSpacing.sm),
          _compactSuffixIcon(
            tooltip: 'View rack photo details',
            icon: Icon(Icons.info_outline, size: 16, color: infoIconColor),
            onPressed: _isUploading
                ? null
                : () => unawaited(_openLatestRackPhotoDetails()),
          ),
        ],
      ],
    );
  }

  bool _canStartPhotoUpload() {
    return widget.locationController.text.trim().isNotEmpty &&
        widget.employeeController.text.trim().isNotEmpty;
  }

  void _setEmployeeLabel(String label) {
    if (widget.employeeController.text == label) return;
    widget.employeeController.text = label;
    if (label.trim().isNotEmpty) {
      _logEmployee = true;
      _sectionExpanded = true;
    }
    widget.onEmployeeChanged?.call();
    _scheduleStampPreviewRefresh();
    setState(() {});
  }

  Widget _buildEmployeeTextField({required bool readOnly}) {
    return AppFormField(
      label: 'Employee name or ID *',
      floatingLabel: true,
      child: TextField(
        controller: widget.employeeController,
        readOnly: readOnly,
        enableInteractiveSelection: true,
        style: saleFieldTextStyle,
        decoration: buildFormControlDecoration(
          labelText: 'Employee name or ID *',
          hasError: widget.employeeError != null,
        ),
        onTap: _activateSection,
        onChanged: readOnly
            ? null
            : (_) {
                widget.onEmployeeChanged?.call();
                _scheduleStampPreviewRefresh();
                setState(() {});
              },
      ),
    );
  }

  Widget _buildEmployeeStaffDropdown(List<String> options) {
    final current = widget.employeeController.text.trim();
    final dropdownValue = options.contains(current)
        ? current
        : (options.isNotEmpty ? options.first : '');

    return AppFormField(
      label: 'Employee name or ID *',
      floatingLabel: true,
      child: SaleGenericSelectDropdown(
        value: dropdownValue,
        hintText: 'Select employee',
        options: options,
        hasError: widget.employeeError != null,
        useRootOverlay: false,
        onSelected: (selected) {
          _activateSection();
          _setEmployeeLabel(selected);
        },
      ),
    );
  }

  Widget _buildEmployeeField() {
    final canPickStaff = ref.watch(rackShelfCanPickStaffProvider);

    Widget field;
    if (canPickStaff) {
      final optionsAsync = ref.watch(rackShelfStaffEmployeeLabelsProvider);
      field = optionsAsync.when(
        loading: () => _buildEmployeeTextField(readOnly: true),
        error: (error, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildEmployeeTextField(readOnly: false),
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => ref.invalidate(membersProvider),
                child: const Text('Retry loading staff'),
              ),
            ),
          ],
        ),
        data: (options) {
          if (options.length > 1) {
            return _buildEmployeeStaffDropdown(options);
          }
          return _buildEmployeeTextField(readOnly: false);
        },
      );
    } else {
      field = _buildEmployeeTextField(readOnly: true);
    }

    return _stockTabInput(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          field,
          if (widget.employeeError != null) ...[
            const SizedBox(height: 4),
            Text(
              widget.employeeError!,
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget? _buildRackCapacityField() {
    final controller = widget.rackCapacityController;
    final onChanged = widget.onRackCapacityChanged;
    if (controller == null || onChanged == null) return null;

    final formatter =
        widget.rackCapacityInputFormatter ??
        const IndianDecimalInputFormatter(
          maxDecimalDigits: 0,
          maxWholeDigitCount: ItemQuantityLimits.maxWholeDigits,
          maxAmount: ItemQuantityLimits.maxQuantity,
        );

    return _stockTabInput(
      AppFormField(
        label: 'Rack Capacity',
        floatingLabel: true,
        child: TextField(
          controller: controller,
          style: saleFieldTextStyle,
          decoration: buildFormControlDecoration(
            labelText: 'Rack Capacity',
            suffix: ItemQtyUnitSuffix(
              unitOptions: widget.rackCapacityUnitOptions,
              selectedUnitId: widget.rackCapacityUnitId,
              fallbackBaseUnitId: widget.baseUnitId,
              onUnitSelected: (unitId) =>
                  widget.onRackCapacityUnitSelected?.call(unitId),
            ),
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [formatter],
          onChanged: (value) => widget.onRackCapacityDisplayChanged?.call(
            value,
            widget.rackCapacityUnitId,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(rackShelfDefaultEmployeeLabelProvider, (previous, next) {
      if (next == null || next.isEmpty) return;
      if (widget.employeeController.text.trim().isNotEmpty) return;
      _setEmployeeLabel(next);
    });

    final showEmployee =
        widget.locationId != null ||
        _sectionExpanded ||
        _hasActiveRackPhoto() ||
        widget.history.isNotEmpty;

    final columnAlign = widget.stockTabInputWidth != null
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.stretch;

    return Column(
      crossAxisAlignment: columnAlign,
      mainAxisSize: MainAxisSize.min,
      children: [
        _stockTabInput(
          AppFormField(
            label: 'Rack *',
            floatingLabel: true,
            child: DefaultTextHeightBehavior(
              textHeightBehavior: _rackFormTextHeightBehavior,
              child: TextField(
                controller: widget.locationController,
                focusNode: _focusNode,
                style: saleFieldTextStyle,
                textAlignVertical: TextAlignVertical.center,
                cursorHeight: saleFieldTextStyle.fontSize,
                strutStyle: StrutStyle(
                  fontSize: saleFieldTextStyle.fontSize ?? 14,
                  height: 1,
                  forceStrutHeight: true,
                  leading: 0,
                ),
                decoration: buildFormControlDecoration(
                  labelText: 'Rack *',
                  suffix: _rackSuffixActions(),
                  contentPadding: const EdgeInsets.fromLTRB(
                    12,
                    10,
                    8,
                    14,
                  ),
                ),
                onTap: _activateSection,
                onChanged: (value) {
                  if (value.trim() != widget.initialRackLocation) {
                    setState(() {
                      _logEmployee = true;
                      _sectionExpanded = true;
                    });
                  }
                  widget.onLocationChanged(value);
                  _scheduleStampPreviewRefresh();
                  setState(() {});
                },
              ),
            ),
          ),
        ),
        if (showEmployee) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildEmployeeField(),
        ],
        if (_buildRackCapacityField() case final capacityField?) ...[
          const SizedBox(height: AppSpacing.sm),
          capacityField,
        ],
        if (_primaryPreviewPhoto() case final previewPhoto?) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildRackPhotoPreviewStrip(previewPhoto),
        ],
        if (widget.locationId != null) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildRackAuditGallery(),
        ],
      ],
    );
  }
}

class _RackUploadSnapshot {
  const _RackUploadSnapshot({this.photo, this.emptyMessage});

  final _RackGalleryPhoto? photo;
  final String? emptyMessage;
}

class _RackPhotoDetailRow extends StatelessWidget {
  const _RackPhotoDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 88,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Fast list thumb — uses source/staging URL (rack uploads have no variants).
class _RackShelfThumbImage extends StatelessWidget {
  const _RackShelfThumbImage({required this.photo});

  final _RackGalleryPhoto photo;
  static const double size = _rackListThumbSize;

  @override
  Widget build(BuildContext context) {
    if (photo.bytes != null) {
      return Image.memory(
        photo.bytes!,
        key: ValueKey(photo.bytes.hashCode),
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    }
    final url = photo.url?.trim();
    if (url == null || url.isEmpty) {
      return const ColoredBox(
        color: Color(0xFFF0F0F0),
        child: Icon(LucideIcons.imageOff, color: AppColors.textSecondary),
      );
    }
    return AppNetworkImage(
      imageUrl: url,
      sourceMediaAssetId: photo.mediaAssetId,
      width: _RackShelfThumbImage.size,
      height: _RackShelfThumbImage.size,
      memCacheWidth: 200,
      loadWhenVisible: false,
      borderRadius: BorderRadius.circular(AppRadius.sm),
    );
  }
}

class _RackUploadTile extends StatelessWidget {
  const _RackUploadTile({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _rackListThumbSize + 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: AppColors.background,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              side: BorderSide(
                color: AppColors.textSecondary.withValues(alpha: 0.35),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                width: _rackListThumbSize + 8,
                height: _rackListThumbSize + 8,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.camera,
                      size: 28,
                      color: onTap == null
                          ? AppColors.textSecondary.withValues(alpha: 0.4)
                          : AppColors.primary,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'New',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: onTap == null
                            ? AppColors.textSecondary.withValues(alpha: 0.4)
                            : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Upload update',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _RackAuditTile extends StatelessWidget {
  const _RackAuditTile({
    required this.photo,
    required this.showLatestBadge,
    required this.dateFormat,
    required this.onTap,
    this.showUploading = false,
    this.captionPrefix,
  });

  final _RackGalleryPhoto photo;
  final bool showLatestBadge;
  final bool showUploading;
  final DateFormat dateFormat;
  final VoidCallback? onTap;
  final String? captionPrefix;

  @override
  Widget build(BuildContext context) {
    final when = photo.createdAt != null
        ? dateFormat.format(photo.createdAt!.toLocal())
        : '—';
    final who = photo.employeeLabel?.trim();
    final where = photo.rackLabel?.trim();

    return SizedBox(
      width: _rackListThumbSize + 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  SizedBox(
                    width: _rackListThumbSize + 8,
                    height: _rackListThumbSize + 8,
                    child: Center(
                      child: _RackShelfThumbImage(photo: photo),
                    ),
                  ),
                  if (showLatestBadge && !showUploading)
                    Positioned(
                      top: 4,
                      left: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            'Latest',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (showUploading)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.35),
                        child: const Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          if (captionPrefix != null)
            Text(
              captionPrefix!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          Text(
            when,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
          if (where != null && where.isNotEmpty)
            Text(
              where,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
          if (who != null && who.isNotEmpty)
            Text(
              who,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
