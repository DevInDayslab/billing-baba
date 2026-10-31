import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/pos/application/pos_catalog.dart';
import 'package:billing_baba/features/pos/application/return_quantity_calculator.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:collection/collection.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_item_thumbnail.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/item_card.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_category_style.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_panel.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_styles.dart';
import 'package:billing_baba/features/pos/pos_constants.dart';
import 'package:billing_baba/features/sale_screen/application/return_source_invoices_provider.dart';
import 'package:billing_baba/features/sale_screen/application/sale_return_party_resolver.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_ui_state_provider.dart';
import 'package:billing_baba/features/sale_screen/models/return_source_invoice.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_single_date_picker.dart';
import 'package:billing_baba/shared/widgets/desktop_scrollbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

final _dateFormat = DateFormat('dd MMM yyyy');
final _money = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// Left pane for sale return mode: browse invoices and pick return quantities.
class SaleReturnSourcePane extends ConsumerStatefulWidget {
  const SaleReturnSourcePane({
    required this.cartSessionKey,
    super.key,
  });

  final String cartSessionKey;

  @override
  ConsumerState<SaleReturnSourcePane> createState() =>
      _SaleReturnSourcePaneState();
}

class _SaleReturnSourcePaneState extends ConsumerState<SaleReturnSourcePane> {
  final _searchController = TextEditingController();
  final _datePickerKey = GlobalKey<SaleSingleDatePickerAnchorState>();
  final _invoiceListController = ScrollController();
  Timer? _searchDebounce;

  static const _gridSpacing = AppSpacing.sm;

  double _maxCrossAxisExtent(double panelWidth) {
    if (panelWidth >= 560) return 178;
    if (panelWidth >= 380) return 165;
    return panelWidth - _gridSpacing;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _invoiceListController.dispose();
    super.dispose();
  }

  void _patchUi(SaleScreenTabUiState Function(SaleScreenTabUiState) update) {
    ref
        .read(saleScreenUiStateProvider.notifier)
        .patch(widget.cartSessionKey, update);
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _patchUi((ui) => ui.copyWith(returnInvoiceSearch: value));
    });
  }

  Map<String, InventoryItem> _inventoryById() {
    return {
      for (final item in ref.read(inventoryItemListProvider)) item.id: item,
    };
  }

  PosItem? _posItemForLine(
    SalesDocumentLineDto line, {
    Map<String, InventoryItem>? inventoryById,
  }) {
    final inventory = (inventoryById ?? _inventoryById())[line.itemId];
    if (inventory == null) return null;
    final base = mapInventoryItemToPosItem(inventory);
    final unitPrice = double.tryParse(line.unitPrice);
    if (unitPrice == null) return base;
    return PosItem(
      id: base.id,
      name: base.name,
      sku: base.sku,
      categoryId: base.categoryId,
      categoryName: base.categoryName,
      price: unitPrice,
      purchasePrice: base.purchasePrice,
      mrp: base.mrp,
      stock: base.stock,
      unit: line.unit,
      imageUrl: base.imageUrl,
      imageMediaAssetId: base.imageMediaAssetId,
      hsnCode: base.hsnCode,
      brandName: base.brandName,
    );
  }

  PosItem? _posItemForPreview(ReturnSourceInvoiceLinePreview line) {
    final inventory = _inventoryById()[line.itemId];
    if (inventory == null) return null;
    final base = mapInventoryItemToPosItem(inventory);
    return PosItem(
      id: base.id,
      name: line.name,
      sku: base.sku,
      categoryId: base.categoryId,
      categoryName: base.categoryName,
      price: line.unitPrice,
      purchasePrice: base.purchasePrice,
      mrp: base.mrp,
      stock: base.stock,
      unit: base.unit,
      imageUrl: base.imageUrl,
      imageMediaAssetId: base.imageMediaAssetId,
      hsnCode: base.hsnCode,
      brandName: base.brandName,
    );
  }

  Future<void> _selectInvoice(ReturnSourceInvoice invoice) async {
    _patchUi(
      (state) => state.copyWith(selectedReturnInvoiceId: invoice.id),
    );
    ref
        .read(posCartProvider(sessionKey: widget.cartSessionKey).notifier)
        .clearReturnContext();
    final doc = await ref.read(
      returnSourceDocumentProvider(documentId: invoice.id).future,
    );
    if (doc == null || !mounted) return;
    ref
        .read(posCartProvider(sessionKey: widget.cartSessionKey).notifier)
        .selectReturnSourceDocument(doc);
  }

  Future<void> _incrementReturnLine(
    ReturnSourceInvoice invoice,
    ReturnSourceInvoiceLinePreview line,
  ) async {
    final activeSourceId =
        ref.read(posCartProvider(sessionKey: widget.cartSessionKey))
            .returnSourceDocumentId;
    if (activeSourceId != invoice.id) {
      await _selectInvoice(invoice);
    }

    final doc = await ref.read(
      returnSourceDocumentProvider(documentId: invoice.id).future,
    );
    if (doc == null || !mounted) return;

    final priorReturns = await ref.read(
      returnSourcePriorReturnsProvider(sourceDocumentId: invoice.id).future,
    );
    final sourceLine = doc.lines
        .where((docLine) => docLine.id == line.sourceLineId)
        .firstOrNull;
    if (sourceLine == null) return;

    final maxQty = ReturnQuantityCalculator.maxReturnableQuantity(
      sourceLine: sourceLine,
      priorReturns: priorReturns,
    );
    final currentCart =
        ref.read(posCartProvider(sessionKey: widget.cartSessionKey));
    final current = currentCart.returnQtyBySourceLineId[line.sourceLineId] ?? 0;
    if (current >= maxQty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Maximum returnable quantity is $maxQty'),
        ),
      );
      return;
    }

    final inventoryById = _inventoryById();
    final posItemsById = {
      for (final docLine in doc.lines)
        docLine.itemId: _posItemForLine(
          docLine,
          inventoryById: inventoryById,
        ),
    };

    ref
        .read(posCartProvider(sessionKey: widget.cartSessionKey).notifier)
        .updateReturnLineQuantity(
          sourceDocument: doc,
          sourceLineId: line.sourceLineId,
          quantity: current + 1,
          itemsById: {
            for (final entry in posItemsById.entries)
              if (entry.value != null) entry.key: entry.value!,
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(posCartProvider(sessionKey: widget.cartSessionKey));
    final ui =
        ref.watch(saleScreenUiStateProvider)[widget.cartSessionKey] ??
        const SaleScreenTabUiState();
    final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
    final partyId = businessId.isEmpty
        ? null
        : returnSourcePartyId(businessId: businessId, cart: cart);

    if (partyId == null || partyId.isEmpty) {
      return PosPanel(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: Text(
            'Select a customer on the right to view their invoices.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final isWalkIn =
        isWalkInReturnSourceParty(businessId: businessId, partyId: partyId);

    final invoicesAsync = ref.watch(
      returnSourceInvoicesProvider(
        partyId: partyId,
        browseDate: ui.returnBrowseDate,
        invoiceSearch: ui.returnInvoiceSearch,
      ),
    );

    final selectedId =
        ui.selectedReturnInvoiceId ?? cart.returnSourceDocumentId;

    final textTheme = Theme.of(context).textTheme;

    return PosPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.rotateCcw,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Return against invoice',
                      style: PosStyles.sectionTitleStyle,
                    ),
                    if (isWalkIn)
                      Text(
                        PosConstants.walkInCustomerLabel,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _searchController,
            decoration: buildSaleFieldDecoration(
              hint: 'Search invoice number',
            ).copyWith(
              prefixIcon: const Icon(
                Icons.search,
                color: AppColors.textSecondary,
                size: 20,
              ),
            ),
            onChanged: _onSearchChanged,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              SaleSingleDatePickerAnchor(
                key: _datePickerKey,
                selectedDate: ui.returnBrowseDate ?? DateTime.now(),
                onDateSelected: (date) {
                  _patchUi(
                    (state) => state.copyWith(
                      returnBrowseDate: DateTime(
                        date.year,
                        date.month,
                        date.day,
                      ),
                    ),
                  );
                },
                child: Material(
                  color: AppColors.surface,
                  borderRadius: AppRadius.mdBorder,
                  child: InkWell(
                    onTap: () => _datePickerKey.currentState?.toggle(),
                    borderRadius: AppRadius.mdBorder,
                    child: Container(
                      height: saleFieldControlHeight(compact: false),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: AppRadius.mdBorder,
                        border: Border.all(color: saleFieldBorderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.calendarDays,
                            size: 20,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            ui.returnBrowseDate == null
                                ? 'Filter by date'
                                : _dateFormat.format(ui.returnBrowseDate!),
                            style: saleFieldTextStyle.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (ui.returnBrowseDate != null) ...[
                const SizedBox(width: AppSpacing.sm),
                IconButton(
                  tooltip: 'Clear date filter',
                  onPressed: () {
                    _patchUi(
                      (state) => state.copyWith(clearReturnBrowseDate: true),
                    );
                  },
                  icon: const Icon(LucideIcons.x, size: 18),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _SectionLabel(
            icon: LucideIcons.fileText,
            label: ui.returnInvoiceSearch.trim().isNotEmpty ||
                    ui.returnBrowseDate != null
                ? 'Matching invoices'
                : 'Last 5 invoices',
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: invoicesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(child: Text('$error')),
              data: (invoices) {
                if (invoices.isEmpty) {
                  return _EmptyHint(
                    icon: LucideIcons.fileX,
                    message:
                        'No invoices found. Try another date or search.',
                  );
                }
                return DesktopScrollbar(
                  controller: _invoiceListController,
                  child: ListView.separated(
                    controller: _invoiceListController,
                    itemCount: invoices.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (context, index) {
                      final invoice = invoices[index];
                      return _ReturnInvoiceCard(
                        invoice: invoice,
                        selected: invoice.id == selectedId,
                        cartSessionKey: widget.cartSessionKey,
                        maxCrossAxisExtent: _maxCrossAxisExtent,
                        posItemForLine: _posItemForPreview,
                        onSelectInvoice: () => _selectInvoice(invoice),
                        onLineTap: (line) =>
                            _incrementReturnLine(invoice, line),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: AppColors.textSecondary),
          const SizedBox(height: AppSpacing.sm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReturnInvoiceCard extends ConsumerWidget {
  const _ReturnInvoiceCard({
    required this.invoice,
    required this.selected,
    required this.cartSessionKey,
    required this.maxCrossAxisExtent,
    required this.posItemForLine,
    required this.onSelectInvoice,
    required this.onLineTap,
  });

  final ReturnSourceInvoice invoice;
  final bool selected;
  final String cartSessionKey;
  final double Function(double panelWidth) maxCrossAxisExtent;
  final PosItem? Function(ReturnSourceInvoiceLinePreview line) posItemForLine;
  final VoidCallback onSelectInvoice;
  final ValueChanged<ReturnSourceInvoiceLinePreview> onLineTap;

  static const _gridSpacing = AppSpacing.sm;
  static const _catalogCardHeight = 228.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final returnQtys =
        ref.watch(posCartProvider(sessionKey: cartSessionKey))
            .returnQtyBySourceLineId;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.mdBorder,
        border: Border.all(
          color: selected ? AppColors.primary : posCardBorder,
          width: selected ? 2 : 1,
        ),
        color: selected ? posSelectedBackground : AppColors.surface,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onSelectInvoice,
                borderRadius: AppRadius.smBorder,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.xs,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        LucideIcons.receipt,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              invoice.documentNumber,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${invoice.typeLabel} · ${invoice.totalLineCount} item${invoice.totalLineCount == 1 ? '' : 's'}',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.iconBackground,
                          borderRadius: AppRadius.smBorder,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.calendar,
                              size: 12,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _dateFormat.format(invoice.documentDate),
                              style: textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (invoice.lines.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              LayoutBuilder(
                builder: (context, constraints) {
                  final extent = maxCrossAxisExtent(constraints.maxWidth);
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: extent,
                      mainAxisExtent: _catalogCardHeight,
                      mainAxisSpacing: _gridSpacing,
                      crossAxisSpacing: _gridSpacing,
                    ),
                    itemCount: invoice.lines.length,
                    itemBuilder: (context, index) {
                      final line = invoice.lines[index];
                      final posItem = posItemForLine(line);
                      if (posItem == null) return const SizedBox.shrink();
                      final returnQty =
                          returnQtys[line.sourceLineId] ?? 0;
                      return _ReturnSourceItemCard(
                        item: posItem,
                        soldQty: line.quantity,
                        returnQty: returnQty,
                        onTap: () => onLineTap(line),
                      );
                    },
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReturnSourceItemCard extends StatelessWidget {
  const _ReturnSourceItemCard({
    required this.item,
    required this.soldQty,
    required this.returnQty,
    required this.onTap,
  });

  final PosItem item;
  final double soldQty;
  final int returnQty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final soldLabel = soldQty == soldQty.roundToDouble()
        ? '${soldQty.toInt()}'
        : soldQty.toStringAsFixed(1);

    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.mdBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdBorder,
        hoverColor: posSelectedBackground.withValues(alpha: 0.5),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            borderRadius: AppRadius.mdBorder,
            border: Border.all(
              color: returnQty > 0
                  ? AppColors.primary.withValues(alpha: 0.55)
                  : posCardBorder,
              width: returnQty > 0 ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: ItemCard.imageHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: PosCategoryStyle.backgroundColor(
                          item.categoryStyleKey,
                        ),
                        borderRadius: AppRadius.smBorder,
                      ),
                      child: ClipRRect(
                        borderRadius: AppRadius.smBorder,
                        child: PosItemThumbnail(item: item),
                      ),
                    ),
                    if (returnQty > 0)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: AppRadius.smBorder,
                          ),
                          child: Text(
                            '$returnQty',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: PosStyles.itemNameStyle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.sku,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PosStyles.metadataStyle.copyWith(fontSize: 10),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _money.format(item.price),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: PosStyles.priceStyle,
                          ),
                        ),
                        Text(
                          'Sold: $soldLabel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PosStyles.metadataStyle.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
