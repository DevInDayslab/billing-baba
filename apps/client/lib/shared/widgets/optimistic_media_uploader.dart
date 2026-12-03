import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/shared/widgets/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum OptimisticMediaShape { circle, roundedRect }

/// Reusable media preview with optimistic local bytes and edit menu.
class OptimisticMediaUploader extends ConsumerStatefulWidget {
  const OptimisticMediaUploader({
    required this.label,
    required this.onReplace,
    this.onAdjustCrop,
    this.isUploading = false,
    this.width,
    this.height,
    this.size = 120,
    this.imageUrl,
    this.sourceMediaAssetId,
    this.displayContext,
    this.optimisticBytes,
    this.onRemove,
    this.placeholder,
    this.shape = OptimisticMediaShape.circle,
    this.replaceLabel = 'Replace',
    this.removeLabel = 'Remove',
    this.emptyLabel,
    this.fit = BoxFit.contain,
    super.key,
  });

  final String label;

  /// Square size used when [width]/[height] are omitted.
  final double size;
  final double? width;
  final double? height;

  /// Kept for API compatibility; progress UI is intentionally not shown.
  final bool isUploading;
  final VoidCallback onReplace;
  final VoidCallback? onAdjustCrop;
  final VoidCallback? onRemove;
  final String? imageUrl;
  final String? sourceMediaAssetId;

  /// Optional variant context; lets callers reuse an already-cached variant.
  final ImageDisplayContext? displayContext;
  final Uint8List? optimisticBytes;
  final Widget? placeholder;
  final OptimisticMediaShape shape;
  final String replaceLabel;
  final String removeLabel;
  final String? emptyLabel;
  final BoxFit fit;

  @override
  ConsumerState<OptimisticMediaUploader> createState() =>
      _OptimisticMediaUploaderState();
}

class _OptimisticMediaUploaderState
    extends ConsumerState<OptimisticMediaUploader> {
  bool _hoveringEmpty = false;

  double get _w => widget.width ?? widget.size;
  double get _h => widget.height ?? widget.size;

  bool get _hasOptimistic =>
      widget.optimisticBytes != null && widget.optimisticBytes!.isNotEmpty;

  bool get _hasRemote {
    final url = widget.imageUrl?.trim();
    final mediaId = widget.sourceMediaAssetId?.trim();
    return (url != null && url.isNotEmpty) ||
        (mediaId != null && mediaId.isNotEmpty);
  }

  bool get _hasImage => _hasOptimistic || _hasRemote;

  String get _addActionLabel {
    final trimmed = widget.label.trim();
    if (trimmed.isEmpty) return 'Add photo';
    return 'Add $trimmed';
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius = widget.shape == OptimisticMediaShape.circle
        ? BorderRadius.circular(_w / 2)
        : AppRadius.smBorder;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheW = (_w * dpr).round();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label.trim().isNotEmpty) ...[
          Text(
            widget.label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        if (_hasImage)
          _buildWithImageMenu(borderRadius, cacheW)
        else
          _buildEmptyPicker(borderRadius),
      ],
    );
  }

  Widget _buildEmptyPicker(BorderRadius borderRadius) {
    return Semantics(
      button: true,
      label: _addActionLabel,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hoveringEmpty = true),
        onExit: (_) => setState(() => _hoveringEmpty = false),
        cursor: SystemMouseCursors.click,
        child: Tooltip(
          message: _addActionLabel,
          child: GestureDetector(
            onTap: widget.onReplace,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: _w,
              height: _h,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: borderRadius,
                border: Border.all(
                  color: _hoveringEmpty
                      ? AppColors.primary
                      : const Color(0xFFCCCCCC),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 120),
                child: _hoveringEmpty
                    ? _buildAddPhotoHoverContent(key: const ValueKey('add'))
                    : KeyedSubtree(
                        key: const ValueKey('placeholder'),
                        child: widget.placeholder ?? _emptyState(),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAddPhotoHoverContent({required Key key}) {
    final iconSize = (_w * 0.34).clamp(22.0, 40.0);
    return ColoredBox(
      key: key,
      color: AppColors.primary.withValues(alpha: 0.06),
      child: Center(
        child: Icon(
          LucideIcons.camera,
          size: iconSize,
          color: AppColors.primary,
        ),
      ),
    );
  }

  Widget _buildWithImageMenu(BorderRadius borderRadius, int cacheW) {
    return SizedBox(
      width: _w + 8,
      height: _h + 8,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 4,
            top: 4,
            child: Container(
              width: _w,
              height: _h,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: borderRadius,
                border: Border.all(color: const Color(0xFFCCCCCC)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Center(
                child: _buildPreview(
                  borderRadius,
                  cacheWidth: cacheW,
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: PopupMenuButton<_MediaMenuAction>(
              tooltip: 'Edit ${widget.label}',
              offset: const Offset(0, 8),
              onSelected: (action) {
                switch (action) {
                  case _MediaMenuAction.replace:
                    widget.onReplace();
                  case _MediaMenuAction.adjust:
                    widget.onAdjustCrop?.call();
                  case _MediaMenuAction.remove:
                    widget.onRemove?.call();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: _MediaMenuAction.replace,
                  child: Text(widget.replaceLabel),
                ),
                if (_hasOptimistic && widget.onAdjustCrop != null)
                  const PopupMenuItem(
                    value: _MediaMenuAction.adjust,
                    child: Text('Adjust crop'),
                  ),
                if (_hasImage && widget.onRemove != null)
                  PopupMenuItem(
                    value: _MediaMenuAction.remove,
                    child: Text(widget.removeLabel),
                  ),
              ],
              child: const Material(
                color: Colors.white,
                shape: CircleBorder(
                  side: BorderSide(color: Color(0xFFCCCCCC)),
                ),
                elevation: 1,
                child: SizedBox(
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
    );
  }

  Widget _buildPreview(
    BorderRadius borderRadius, {
    required int cacheWidth,
  }) {
    // Prefer local bytes so the preview never flashes back to a network load.
    if (_hasOptimistic) {
      return SizedBox(
        width: _w,
        height: _h,
        child: Image.memory(
          widget.optimisticBytes!,
          width: _w,
          height: _h,
          fit: widget.fit,
          gaplessPlayback: true,
          cacheWidth: cacheWidth,
        ),
      );
    }

    if (_hasRemote) {
      return AppNetworkImage(
        imageUrl: widget.imageUrl?.trim() ?? '',
        sourceMediaAssetId: widget.sourceMediaAssetId?.trim(),
        displayContext: widget.displayContext,
        width: _w,
        height: _h,
        fit: widget.fit,
        borderRadius: borderRadius,
        memCacheWidth: cacheWidth,
        // Dialogs/overlays often never report visibility; load immediately.
        loadWhenVisible: false,
        placeholder: widget.placeholder ?? _emptyState(),
        errorWidget: widget.placeholder ?? _emptyState(),
      );
    }

    return widget.placeholder ?? _emptyState();
  }

  Widget _emptyState() {
    return SizedBox(
      width: _w,
      height: _h,
      child: ColoredBox(
        color: const Color(0xFFF7F7F7),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.shape == OptimisticMediaShape.circle
                    ? Icons.storefront_outlined
                    : Icons.draw_outlined,
                size: 22,
                color: AppColors.textSecondary,
              ),
              if (widget.emptyLabel != null) ...[
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  widget.emptyLabel!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _MediaMenuAction { replace, adjust, remove }
