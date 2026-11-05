import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/gst_reference/application/hsn_sac_catalog_provider.dart';
import 'package:billing_baba/features/gst_reference/data/hsn_sac_catalog_loader.dart';
import 'package:billing_baba/features/gst_reference/models/hsn_sac_entry.dart';
import 'package:billing_baba/features/gst_reference/presentation/hsn_sac_highlighted_text.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/forms/form_dialog_shell.dart';
import 'package:billing_baba/shared/widgets/forms/form_spacing.dart';
import 'package:billing_baba/shared/widgets/mobile/forms/mobile_select_spinner_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Opens the Vyapar-style HSN/SAC search modal and returns the selected code.
Future<String?> showSelectHsnSacDialog(
  BuildContext context, {
  HsnSacPickerScope scope = HsnSacPickerScope.all,
  String? initialQuery,
}) {
  if (defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android) {
    return showMobileSelectSpinnerDialog<String>(
      context: context,
      maxWidth: 560,
      maxHeightFraction: 0.82,
      builder: (dialogContext) => SelectHsnSacDialog(
        scope: scope,
        initialQuery: initialQuery,
      ),
    );
  }

  return showFormDialog<String>(
    context: context,
    maxWidth: 720,
    maxHeightFactor: 0.82,
    child: SelectHsnSacDialog(
      scope: scope,
      initialQuery: initialQuery,
    ),
  );
}

class SelectHsnSacDialog extends ConsumerStatefulWidget {
  const SelectHsnSacDialog({
    this.scope = HsnSacPickerScope.all,
    this.initialQuery,
    super.key,
  });

  final HsnSacPickerScope scope;
  final String? initialQuery;

  @override
  ConsumerState<SelectHsnSacDialog> createState() => _SelectHsnSacDialogState();
}

class _SelectHsnSacDialogState extends ConsumerState<SelectHsnSacDialog> {
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery ?? '');
    _query = _searchController.text;
    _searchFocusNode = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
  }

  void _select(HsnSacEntry entry) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(entry.code);
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(hsnSacCatalogProvider);

    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.lgBorder,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            searchController: _searchController,
            searchFocusNode: _searchFocusNode,
            onSearchChanged: _onSearchChanged,
            onClose: () => Navigator.of(context).pop(),
          ),
          const _ColumnHeader(),
          Expanded(
            child: catalogAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _CatalogError(
                message: 'Could not load HSN/SAC list.',
                onRetry: () => ref.invalidate(hsnSacCatalogProvider),
              ),
              data: (allEntries) {
                final scoped = HsnSacCatalogLoader.filterByScope(
                  allEntries,
                  widget.scope,
                );
                final results = HsnSacCatalogLoader.search(scoped, _query);
                if (results.isEmpty) {
                  return Center(
                    child: Text(
                      _query.trim().isEmpty
                          ? 'No codes in catalog'
                          : 'No codes match your search',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.divider,
                  ),
                  itemBuilder: (context, index) {
                    final entry = results[index];
                    return _HsnSacRow(
                      entry: entry,
                      highlightQuery: _query,
                      onTap: () => _select(entry),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchChanged,
    required this.onClose,
  });

  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: FormSpacing.headerHeight,
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.sm, 0),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              'Select HSN/SAC Code',
              style: AppTypography.inter(
                fontSize: AppTypography.titleSize,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: SizedBox(
              height: FormSpacing.inputHeight - 4,
              child: TextField(
                controller: searchController,
                focusNode: searchFocusNode,
                style: saleFieldTextStyle.copyWith(fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search Name',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                  ),
                  prefixIcon: Icon(
                    LucideIcons.search,
                    size: 16,
                    color: AppColors.textSecondary.withValues(alpha: 0.85),
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppColors.divider),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppColors.divider),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.45),
                    ),
                  ),
                  filled: true,
                  fillColor: AppColors.surface,
                ),
                onChanged: onSearchChanged,
              ),
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(LucideIcons.x),
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }
}

class _ColumnHeader extends StatelessWidget {
  const _ColumnHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.6),
        border: const Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              'CODE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.textSecondary.withValues(alpha: 0.95),
              ),
            ),
          ),
          Expanded(
            child: Text(
              'DESCRIPTION',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.textSecondary.withValues(alpha: 0.95),
              ),
            ),
          ),
          const SizedBox(width: 28),
        ],
      ),
    );
  }
}

class _HsnSacRow extends StatelessWidget {
  const _HsnSacRow({
    required this.entry,
    required this.highlightQuery,
    required this.onTap,
  });

  final HsnSacEntry entry;
  final String highlightQuery;
  final VoidCallback onTap;

  static const _codeStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const _descriptionStyle = TextStyle(
    fontSize: 13,
    height: 1.25,
    color: AppColors.textPrimary,
  );

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: 12,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 120,
                child: HsnSacHighlightedText(
                  text: entry.code,
                  query: highlightQuery,
                  style: _codeStyle,
                ),
              ),
              Expanded(
                child: HsnSacHighlightedText(
                  text: entry.description,
                  query: highlightQuery,
                  style: _descriptionStyle,
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: 18,
                color: AppColors.textSecondary.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatalogError extends StatelessWidget {
  const _CatalogError({
    required this.message,
    required this.onRetry,
  });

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
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
