import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/add_party_dialog.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_relationship_status_selector.dart';
import 'package:billing_baba/features/parties/utils/walk_in_party.dart';
import 'dart:async';

import 'package:billing_baba/shared/widgets/gst_tax_rate_select_dropdown.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_search_engine.dart';
import 'package:billing_baba/features/inventory/application/inventory_search_provider.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/pos/application/pos_cart_state.dart';
import 'package:billing_baba/features/sales/utils/sale_price_input.dart';
import 'package:billing_baba/features/sale_screen/application/sale_invoice_focus_provider.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_screen_alternative_replace_dialog.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_screen_line_discount_dialog.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_screen_price_increment_dialog.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/pos_constants.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_item_thumbnail.dart';
import 'package:billing_baba/features/pos/presentation/widgets/pos_stock_limit_dialog.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/hold_bills_panel.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_styles.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_invoice_party_ledger_chips.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_screen_share_bill_dialog.dart';
import 'package:billing_baba/shared/widgets/desktop_scrollbar.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

final _money = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

final _dateFormat = DateFormat('dd-MM-yyyy');
final _timeFormat = DateFormat('hh:mm a');

const _lineSelectColumnWidth = 40.0;
const _lineMenuColumnWidth = 36.0;
const _invoiceItemColumnFlex = 5;
const _invoiceQtyColumnFlex = 2;
const _invoiceRateColumnFlex = 2;
const _invoiceAmountColumnFlex = 3;
const _invoiceRateFieldWidth = 72.0;

/// Sale panel invoice / order-type / date header row (uses top panel inset).
const _salePanelHeaderLabelHeight = 12.0;
const _salePanelHeaderValueHeight = 38.0;
const _salePanelHeaderLabelGap = 2.0;
const _salePanelHeaderOrderTypeBoxHeight = 44.0;
const _salePanelOrderTypeWidth = 108.0;
const _salePanelHeaderTopInset = 5.0;

const _salePanelHeaderLabelStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w500,
  height: 1.2,
  color: AppColors.textSecondary,
);

/// Reorders cart lines for in-bill search — matches move up; every line stays visible.
List<CartItem> filterCartLinesForItemSearch({
  required List<CartItem> lines,
  required String searchQuery,
  required InventorySearchEngine searchEngine,
  required Iterable<InventoryItem> inventoryItems,
}) {
  final query = searchQuery.trim();
  if (query.isEmpty) return List<CartItem>.from(lines);

  final lineIds = lines.map((line) => line.item.id).toSet();
  final productsInCart = inventoryItems.where(
    (item) => item.type == ItemType.product && lineIds.contains(item.id),
  );

  final rankById = <String, int>{};

  final barcodeMatch = findInventoryItemByExactBarcode(
    productsInCart,
    query: query,
  );
  if (barcodeMatch != null) {
    rankById[barcodeMatch.id] = 0;
  } else {
    final matched = searchInventoryItems(
      searchEngine,
      productsInCart,
      query: query,
    );
    for (var i = 0; i < matched.length; i++) {
      rankById[matched[i].id] = i;
    }
  }

  var nextRank = rankById.length;
  final q = query.toLowerCase();
  for (final line in lines) {
    if (rankById.containsKey(line.item.id)) continue;
    final item = line.item;
    final haystack = [
      item.name,
      item.sku,
      item.brandName,
      item.categoryName,
      item.hsnCode,
    ].whereType<String>().join(' ').toLowerCase();
    if (haystack.contains(q)) {
      rankById[line.item.id] = nextRank++;
    }
  }

  final indexed = lines.asMap().entries.toList();
  indexed.sort((a, b) {
    final rankA = rankById[a.value.item.id];
    final rankB = rankById[b.value.item.id];
    if (rankA != null && rankB != null) return rankA.compareTo(rankB);
    if (rankA != null) return -1;
    if (rankB != null) return 1;
    return a.key.compareTo(b.key);
  });

  return indexed.map((entry) => entry.value).toList();
}

enum _InvoiceLineSortKey { quantity, rate, amount }

List<CartItem> sortInvoiceCartLines(
  List<CartItem> lines, {
  _InvoiceLineSortKey? sortKey,
  required bool ascending,
}) {
  if (sortKey == null || lines.length < 2) return lines;

  final indexed = lines.asMap().entries.toList();
  indexed.sort((a, b) {
    final cmp = switch (sortKey) {
      _InvoiceLineSortKey.quantity =>
        a.value.quantity.compareTo(b.value.quantity),
      _InvoiceLineSortKey.rate => a.value.effectiveUnitPrice.compareTo(
        b.value.effectiveUnitPrice,
      ),
      _InvoiceLineSortKey.amount =>
        a.value.lineTotal.compareTo(b.value.lineTotal),
    };
    if (cmp != 0) return ascending ? cmp : -cmp;
    return a.key.compareTo(b.key);
  });
  return indexed.map((entry) => entry.value).toList();
}

/// Customer picker share of the header row; quick actions sit on the far right.
/// ~54% of the row (was 44:56); >10% wider for longer party names.
const _customerMenuHeaderFlex = 13;
const _customerMenuHeaderSpacerFlex = 11;

class SaleInvoicePanel extends ConsumerStatefulWidget {
  const SaleInvoicePanel({
    required this.cartSessionKey,
    required this.isCompleting,
    required this.onHold,
    required this.onClear,
    required this.onPrint,
    required this.onPay,
    super.key,
  });

  final String cartSessionKey;
  final bool isCompleting;
  final VoidCallback onHold;
  final VoidCallback onClear;
  final VoidCallback onPrint;
  final VoidCallback onPay;

  @override
  ConsumerState<SaleInvoicePanel> createState() => _SaleInvoicePanelState();
}

class _SaleInvoicePanelState extends ConsumerState<SaleInvoicePanel> {
  final GlobalKey<_SaleInvoiceItemsTableState> _itemsTableKey =
      GlobalKey<_SaleInvoiceItemsTableState>();

  void _openBillLineSearch() {
    _itemsTableKey.currentState?.openBillLineSearch();
  }

  Future<void> _copyBillItemsToClipboard(PosCartState cart) async {
    if (cart.items.isEmpty) return;

    final text = cart.items
        .map(
          (line) =>
              '${line.item.name}: ${_money.format(line.effectiveUnitPrice)}',
        )
        .join('\n');

    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Copied to clipboard'),
        content: const Text(
          'Item names and prices from this bill were copied to the clipboard.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cartSessionKey = widget.cartSessionKey;
    final cart = ref.watch(posCartProvider(sessionKey: cartSessionKey));
    final heldBills = cart.heldBills;
    final parties = ref.watch(partyPickerListProvider);
    final now = DateTime.now();
    final textTheme = Theme.of(context).textTheme;

    final orderType = cart.orderType;
    final orderTypeLabels = SaleScreenOrderType.dropdownOptions
        .map((type) => type.label)
        .toList();
    final orderTypeIcons = {
      for (final type in SaleScreenOrderType.dropdownOptions)
        type.label: type.menuIcon,
    };

    final invoiceHeader = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: _salePanelHeaderTopInset),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      orderType.documentNumberLabel,
                      style: _salePanelHeaderLabelStyle,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Auto',
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: _salePanelOrderTypeWidth,
                height: _salePanelHeaderOrderTypeBoxHeight,
                child: InputDecorator(
                  decoration:
                      buildSaleFieldDecoration(
                        fixedHeight: false,
                        compact: true,
                      ).copyWith(
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.fileText,
                              size: 12,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'Order Type',
                              style: _salePanelHeaderLabelStyle,
                            ),
                          ],
                        ),
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        isDense: true,
                        contentPadding: const EdgeInsets.fromLTRB(
                          10,
                          8,
                          8,
                          6,
                        ),
                        constraints: const BoxConstraints(
                          minHeight: _salePanelHeaderOrderTypeBoxHeight,
                          maxHeight: _salePanelHeaderOrderTypeBoxHeight,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: AppRadius.mdBorder,
                          borderSide: const BorderSide(color: posCardBorder),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.mdBorder,
                          borderSide: const BorderSide(color: posCardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: AppRadius.mdBorder,
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                            width: 1.5,
                          ),
                        ),
                      ),
                  child: SaleGenericSelectDropdown(
                    value: orderType.label,
                    options: orderTypeLabels,
                    optionIcons: orderTypeIcons,
                    hintText: 'Select',
                    highlight: SaleDropdownHighlight.blue,
                    textAlign: TextAlign.start,
                    compact: true,
                    borderless: true,
                    triggerHeight: 24,
                    maxMenuHeight: 360,
                    useRootOverlay: false,
                    onSelected: (label) {
                      final selected = SaleScreenOrderType.dropdownOptions
                          .firstWhere((type) => type.label == label);
                      final notifier = ref.read(
                        posCartProvider(sessionKey: cartSessionKey).notifier,
                      );
                      final applied = notifier.setOrderType(selected);
                      if (!applied && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              selected.partyRequiredMessage ??
                                  'Select a customer first',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
              Expanded(
                child: Align(
                alignment: Alignment.topRight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _dateFormat.format(now),
                      style: textTheme.labelLarge?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      _timeFormat.format(now),
                      style: textTheme.labelMedium?.copyWith(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          ),
        ),
        if (heldBills.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Align(
              alignment: Alignment.centerRight,
              child: _InvoiceHeldBillsChip(
                count: heldBills.length,
                onTap: () => HoldBillsPanel.show(
                  context,
                  cartSessionKey: cartSessionKey,
                ),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Customer',
          style: textTheme.labelMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              flex: _customerMenuHeaderFlex,
              child: _CustomerMenu(
                parties: parties,
                selectedName: cart.customerName,
                onSelected: (name, partyId) {
                  ref
                      .read(
                        posCartProvider(sessionKey: cartSessionKey).notifier,
                      )
                      .setCustomerName(name, partyId: partyId);
                },
              ),
            ),
            const Expanded(
              flex: _customerMenuHeaderSpacerFlex,
              child: SizedBox.shrink(),
            ),
            _InvoiceHeaderQuickActions(
              enabled: cart.items.isNotEmpty,
              onBillLineSearch: _openBillLineSearch,
              onCopyBillItems: () => unawaited(_copyBillItemsToClipboard(cart)),
              onHold: widget.onHold,
              onClear: widget.onClear,
              onShare: () => SaleScreenShareBillDialog.show(
                context,
                cartSessionKey: cartSessionKey,
              ),
              onPrint: widget.onPrint,
            ),
          ],
        ),
        parties.maybeWhen(
          data: (list) => SaleInvoicePartyLedgerChips(
            parties: list,
            customerName: cart.customerName,
          ),
          orElse: () => const SizedBox.shrink(),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
    );

    final invoiceLines = _SaleInvoiceItemsTable(
      key: _itemsTableKey,
      cartSessionKey: cartSessionKey,
      textTheme: textTheme,
    );

    final invoiceFooter = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpacing.sm),
        _InvoiceTotalsSummary(
          cartSessionKey: cartSessionKey,
          cart: cart,
          textTheme: textTheme,
        ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton.icon(
          onPressed: cart.items.isEmpty || widget.isCompleting ? null : widget.onPay,
          icon: widget.isCompleting
              ? const SizedBox(
                  width: AppSpacing.lg,
                  height: AppSpacing.lg,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.payments_outlined),
          label: Text(
            widget.isCompleting
                ? 'Completing…'
                : cart.orderType.primaryActionLabel,
          ),
        ),
      ],
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(left: BorderSide(color: posCardBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            invoiceHeader,
            Expanded(child: invoiceLines),
            invoiceFooter,
          ],
        ),
      ),
    );
  }
}

/// Shared label + value row height for invoice no / order type / date header.
class _SalePanelHeaderSlot extends StatelessWidget {
  const _SalePanelHeaderSlot({
    required this.label,
    required this.child,
    this.align = CrossAxisAlignment.start,
    this.labelAlign = TextAlign.start,
    this.valueHeight,
    this.compact = false,
  });

  final String label;
  final Widget child;
  final CrossAxisAlignment align;
  final TextAlign labelAlign;
  final double? valueHeight;
  final bool compact;

  static const _labelStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: AppColors.textSecondary,
  );

  static const _compactLabelStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: AppColors.textSecondary,
  );

  @override
  Widget build(BuildContext context) {
    final labelHeight =
        compact ? _salePanelHeaderLabelHeight : 14.4;
    final labelStyle = compact ? _compactLabelStyle : _labelStyle;
    final labelBlock = label.isEmpty
        ? SizedBox(height: labelHeight)
        : Text(
            label,
            style: labelStyle,
            textAlign: labelAlign,
          );

    final slotHeight = valueHeight ??
        (compact ? _salePanelHeaderValueHeight : saleCompactFieldHeight);
    final labelGap =
        compact ? _salePanelHeaderLabelGap : AppSpacing.xs;

    return Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: labelBlock,
        ),
        SizedBox(height: labelGap),
        SizedBox(
          width: double.infinity,
          height: slotHeight,
          child: child,
        ),
      ],
    );
  }
}

class _InvoiceHeaderQuickActions extends StatelessWidget {
  const _InvoiceHeaderQuickActions({
    required this.enabled,
    required this.onBillLineSearch,
    required this.onCopyBillItems,
    required this.onHold,
    required this.onClear,
    required this.onShare,
    required this.onPrint,
  });

  final bool enabled;
  final VoidCallback onBillLineSearch;
  final VoidCallback onCopyBillItems;
  final VoidCallback onHold;
  final VoidCallback onClear;
  final VoidCallback onShare;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _InvoiceHeaderIconAction(
          tooltip: 'Search items in bill',
          icon: Icons.search,
          onPressed: enabled ? onBillLineSearch : null,
        ),
        const SizedBox(width: AppSpacing.xs),
        _InvoiceHeaderIconAction(
          tooltip: 'Copy item names and prices',
          icon: Icons.content_copy_outlined,
          onPressed: enabled ? onCopyBillItems : null,
        ),
        const SizedBox(width: AppSpacing.xs),
        _InvoiceHeaderIconAction(
          tooltip: 'Hold',
          icon: Icons.pause_circle_outline,
          onPressed: enabled ? onHold : null,
        ),
        const SizedBox(width: AppSpacing.xs),
        _InvoiceHeaderIconAction(
          tooltip: 'Clear',
          icon: Icons.delete_outline,
          onPressed: enabled ? onClear : null,
        ),
        const SizedBox(width: AppSpacing.xs),
        _InvoiceHeaderIconAction(
          tooltip: 'Share bill',
          icon: Icons.share_outlined,
          onPressed: enabled ? onShare : null,
        ),
        const SizedBox(width: AppSpacing.xs),
        _InvoiceHeaderIconAction(
          tooltip: 'Print',
          icon: Icons.print_outlined,
          onPressed: enabled ? onPrint : null,
        ),
      ],
    );
  }
}

class _InvoiceHeaderIconAction extends StatelessWidget {
  const _InvoiceHeaderIconAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ).copyWith(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (!enabled) {
              return AppColors.textSecondary.withValues(alpha: 0.35);
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused) ||
                states.contains(WidgetState.pressed)) {
              return AppColors.primary;
            }
            return AppColors.textSecondary;
          }),
        ),
      ),
    );
  }
}

class _InvoiceHeldBillsChip extends StatelessWidget {
  const _InvoiceHeldBillsChip({
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = count == 1 ? '1 bill on hold' : '$count bills on hold';

    return Tooltip(
      message: 'View held bills',
      child: Material(
        color: AppColors.background,
        borderRadius: AppRadius.smBorder,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.smBorder,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              borderRadius: AppRadius.smBorder,
              border: Border.all(color: posCardBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.pause_circle_outline,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerMenu extends ConsumerStatefulWidget {
  const _CustomerMenu({
    required this.parties,
    required this.selectedName,
    required this.onSelected,
  });

  final AsyncValue<List<PartyModel>> parties;
  final String? selectedName;
  final void Function(String? name, String? partyId) onSelected;

  @override
  ConsumerState<_CustomerMenu> createState() => _CustomerMenuState();
}

class _CustomerMenuState extends ConsumerState<_CustomerMenu> {
  final _link = LayerLink();
  final _fieldKey = GlobalKey();
  OverlayEntry? _overlay;
  double? _trackedWidth;

  @override
  void dispose() {
    _overlay?.remove();
    _overlay = null;
    super.dispose();
  }

  void _close() {
    _overlay?.remove();
    _overlay = null;
    _trackedWidth = null;
    if (mounted) setState(() {});
  }

  void _open() {
    if (_overlay != null) return;
    _overlay = OverlayEntry(builder: (overlayContext) => _buildOverlay());
    Overlay.of(context).insert(_overlay!);
    setState(() {});
  }

  void _toggle() {
    if (_overlay != null) {
      _close();
    } else {
      _open();
    }
  }

  void _select(String? name, {String? partyId}) {
    if (name == null || isWalkInPartyName(name)) {
      widget.onSelected(null, null);
    } else {
      widget.onSelected(name, partyId);
    }
    _close();
  }

  Future<void> _openAddPartyDialog() async {
    _close();
    final result = await showAddPartyDialog(context);
    if (!mounted || result == null) return;

    ref.invalidate(partyPickerListProvider);
    ref.invalidate(partiesListProvider);
    final parties = await ref.read(partyPickerListProvider.future);
    final party = parties.firstWhereOrNull(
      (row) => row.name == result.partyName,
    );
    widget.onSelected(result.partyName, party?.id);
  }

  PartyModel? _resolveSelectedParty() {
    final name = widget.selectedName?.trim();
    if (name == null || name.isEmpty || isWalkInCartCustomerName(name)) {
      return null;
    }
    return widget.parties.maybeWhen(
      data: (list) => list.where((party) => party.name == name).firstOrNull,
      orElse: () => null,
    );
  }

  ({double width, double maxHeight, bool openAbove})? _panelMetrics() {
    final fieldContext = _fieldKey.currentContext;
    final box = fieldContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;

    final origin = box.localToGlobal(Offset.zero);
    final media = MediaQuery.of(fieldContext!);
    final spaceBelow =
        media.size.height - origin.dy - box.size.height - media.padding.bottom;
    final spaceAbove = origin.dy - media.padding.top;
    final openAbove = spaceBelow < spaceAbove;
    final available = (openAbove ? spaceAbove : spaceBelow) - AppSpacing.xs;

    return (
      width: box.size.width,
      maxHeight: available > 0 ? available : 0,
      openAbove: openAbove,
    );
  }

  Widget _buildOverlay() {
    final metrics = _panelMetrics();
    if (metrics == null || metrics.maxHeight <= 0) {
      return const SizedBox.shrink();
    }

    final businessId = ref.read(currentBusinessProvider)?.id;
    final customers = widget.parties.maybeWhen(
      data: (list) => customerPartiesExcludingWalkIn(
        list,
        businessId: businessId,
      ),
      orElse: () => const <PartyModel>[],
    );
    final selected = widget.selectedName?.trim();

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _close,
          ),
        ),
        CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: metrics.openAbove
              ? Alignment.topLeft
              : Alignment.bottomLeft,
          followerAnchor: metrics.openAbove
              ? Alignment.bottomLeft
              : Alignment.topLeft,
          child: SizedBox(
            width: metrics.width,
            child: _CustomerPanel(
              maxHeight: metrics.maxHeight,
              customers: customers,
              selectedName: selected,
              loading: widget.parties.isLoading,
              onSelected: (name, partyId) => _select(name, partyId: partyId),
              onAddParty: _openAddPartyDialog,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(partyPickerListProvider, (_, _) {
      _overlay?.markNeedsBuild();
    });

    final label = isWalkInCartCustomerName(widget.selectedName)
        ? PosConstants.walkInCustomerLabel
        : widget.selectedName!.trim();
    final isOpen = _overlay != null;
    final selectedParty = _resolveSelectedParty();

    return LayoutBuilder(
      builder: (context, constraints) {
        if (_overlay != null && _trackedWidth != constraints.maxWidth) {
          final width = constraints.maxWidth;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _overlay == null || _trackedWidth == width) return;
            _trackedWidth = width;
            _overlay?.markNeedsBuild();
          });
        }
        return CompositedTransformTarget(
          link: _link,
          child: InkWell(
            key: _fieldKey,
            onTap: _toggle,
            borderRadius: AppRadius.mdBorder,
            child: InputDecorator(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.person_outline),
                suffixIcon: isOpen
                    ? IconButton(
                        tooltip: 'Close',
                        onPressed: _close,
                        icon: const Icon(Icons.close),
                      )
                    : const Icon(Icons.expand_more),
                border: OutlineInputBorder(borderRadius: AppRadius.mdBorder),
                enabledBorder: OutlineInputBorder(
                  borderRadius: AppRadius.mdBorder,
                  borderSide: const BorderSide(color: posCardBorder),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (selectedParty != null)
                    PartyRelationshipStatusSelector(party: selectedParty),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CustomerPanel extends StatefulWidget {
  const _CustomerPanel({
    required this.maxHeight,
    required this.customers,
    required this.selectedName,
    required this.loading,
    required this.onSelected,
    required this.onAddParty,
  });

  final double maxHeight;
  final List<PartyModel> customers;
  final String? selectedName;
  final bool loading;
  final void Function(String? name, String? partyId) onSelected;
  final VoidCallback onAddParty;

  @override
  State<_CustomerPanel> createState() => _CustomerPanelState();
}

class _CustomerPanelState extends State<_CustomerPanel> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String get _searchQuery => _searchController.text.trim().toLowerCase();

  bool _walkInMatchesSearch() {
    if (_searchQuery.isEmpty) return true;
    return PosConstants.walkInCustomerLabel.toLowerCase().contains(_searchQuery);
  }

  List<PartyModel> _filteredCustomers() {
    if (_searchQuery.isEmpty) return widget.customers;
    return widget.customers
        .where(
          (party) =>
              party.name.toLowerCase().contains(_searchQuery) ||
              party.phone.toLowerCase().contains(_searchQuery),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final currentName = widget.selectedName?.trim();
    final walkInSelected = isWalkInCartCustomerName(widget.selectedName);
    final filteredCustomers = _filteredCustomers();
    final showWalkIn = _walkInMatchesSearch();
    final showEmptyState =
        !widget.loading && !showWalkIn && filteredCustomers.isEmpty;

    return Material(
      color: AppColors.surface,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: AppRadius.mdBorder,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AppRadius.mdBorder,
            border: Border.all(color: posCardBorder),
          ),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              _AddPartyTile(onTap: widget.onAddParty),
              const Divider(height: 1, color: posCardBorder),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  AppSpacing.sm,
                  AppSpacing.sm,
                  AppSpacing.xs,
                ),
                child: TextField(
                  controller: _searchController,
                  focusNode: _searchFocus,
                  decoration: InputDecoration(
                    hintText: 'Search parties',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.sm,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.smBorder,
                      borderSide: const BorderSide(color: posCardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppRadius.smBorder,
                      borderSide: const BorderSide(color: posCardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: AppRadius.smBorder,
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                    prefixIcon: const Icon(Icons.search, size: 18),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                  style: const TextStyle(fontSize: 13),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const Divider(height: 1, color: posCardBorder),
              if (widget.loading)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                if (showWalkIn)
                  _WalkInCustomerTile(
                    selected: walkInSelected,
                    onTap: () => widget.onSelected(null, null),
                  ),
                for (final party in filteredCustomers)
                  _CustomerTile(
                    party: party,
                    selected: currentName == party.name,
                    onTap: () => widget.onSelected(party.name, party.id),
                  ),
                if (showEmptyState)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      'No parties found',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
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

class _AddPartyTile extends StatelessWidget {
  const _AddPartyTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            const Icon(Icons.add, size: 18, color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'Add New Party',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalkInCustomerTile extends StatelessWidget {
  const _WalkInCustomerTile({
    required this.selected,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ColoredBox(
        color: selected ? AppColors.tabActiveTint : Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Text(
            PosConstants.walkInCustomerLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({
    required this.party,
    required this.selected,
    required this.onTap,
  });

  final PartyModel party;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ColoredBox(
        color: selected ? AppColors.tabActiveTint : Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  party.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              PartyRelationshipStatusSelector(party: party),
            ],
          ),
        ),
      ),
    );
  }
}

class _SaleInvoiceItemsTable extends ConsumerStatefulWidget {
  const _SaleInvoiceItemsTable({
    required this.cartSessionKey,
    required this.textTheme,
    super.key,
  });

  final String cartSessionKey;
  final TextTheme textTheme;

  @override
  ConsumerState<_SaleInvoiceItemsTable> createState() =>
      _SaleInvoiceItemsTableState();
}

class _SaleInvoiceItemsTableState
    extends ConsumerState<_SaleInvoiceItemsTable> {
  final Set<String> _selectedItemIds = {};
  final ScrollController _itemsScrollController = ScrollController();
  final TextEditingController _billLineSearchController =
      TextEditingController();
  final FocusNode _billLineSearchFocus = FocusNode();
  bool _billLineSearchOpen = false;
  String _billLineSearchQuery = '';
  _InvoiceLineSortKey? _lineSortKey;
  bool _lineSortAscending = true;

  void openBillLineSearch() {
    final hasItems =
        ref.read(posCartProvider(sessionKey: widget.cartSessionKey)).items.isNotEmpty;
    if (!hasItems) return;
    setState(() => _billLineSearchOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _billLineSearchFocus.requestFocus();
    });
  }

  void _closeBillLineSearch() {
    if (!_billLineSearchOpen && _billLineSearchQuery.isEmpty) return;
    setState(() {
      _billLineSearchOpen = false;
      _billLineSearchQuery = '';
      _billLineSearchController.clear();
    });
    _billLineSearchFocus.unfocus();
  }

  @override
  void initState() {
    super.initState();
    _billLineSearchFocus.addListener(_onBillLineSearchFocusChanged);
  }

  @override
  void dispose() {
    _billLineSearchFocus.removeListener(_onBillLineSearchFocusChanged);
    _itemsScrollController.dispose();
    _billLineSearchController.dispose();
    _billLineSearchFocus.dispose();
    super.dispose();
  }

  void _onBillLineSearchFocusChanged() {
    if (!_billLineSearchOpen || _billLineSearchFocus.hasFocus) return;
    _closeBillLineSearch();
  }

  void _onBillLineSearchQueryChanged(String value) {
    setState(() => _billLineSearchQuery = value);
  }

  void _onLineSortTap(_InvoiceLineSortKey key) {
    setState(() {
      if (_lineSortKey != key) {
        _lineSortKey = key;
        _lineSortAscending = true;
        return;
      }
      if (_lineSortAscending) {
        _lineSortAscending = false;
        return;
      }
      _lineSortKey = null;
      _lineSortAscending = true;
    });
  }

  @override
  void didUpdateWidget(covariant _SaleInvoiceItemsTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cartSessionKey != widget.cartSessionKey) {
      _selectedItemIds.clear();
    }
  }

  bool? _selectAllValue(List<CartItem> items) {
    if (items.isEmpty) return false;
    var selectedCount = 0;
    for (final line in items) {
      if (_selectedItemIds.contains(line.item.id)) {
        selectedCount += 1;
      }
    }
    if (selectedCount == 0) return false;
    if (selectedCount == items.length) return true;
    return null;
  }

  void _toggleSelectAll(List<CartItem> items) {
    final value = _selectAllValue(items);
    setState(() {
      if (value == true) {
        _selectedItemIds.clear();
      } else {
        _selectedItemIds
          ..clear()
          ..addAll(items.map((line) => line.item.id));
      }
    });
  }

  void _toggleLine(String itemId, bool? selected) {
    setState(() {
      if (selected == true) {
        _selectedItemIds.add(itemId);
      } else {
        _selectedItemIds.remove(itemId);
      }
    });
  }

  void _removeLine(String itemId) {
    ref
        .read(posCartProvider(sessionKey: widget.cartSessionKey).notifier)
        .removeItem(itemId);
    setState(() => _selectedItemIds.remove(itemId));
  }

  List<CartItem> _selectedLines(List<CartItem> items) =>
      items.where((line) => _selectedItemIds.contains(line.item.id)).toList();

  Future<void> _onColumnMenuSelected(
    BuildContext context,
    _InvoiceItemsColumnMenuAction action,
    List<CartItem> items,
  ) async {
    final selectedLines = _selectedLines(items);
    if (selectedLines.isEmpty) return;

    switch (action) {
      case _InvoiceItemsColumnMenuAction.alternativeItems:
        await SaleScreenAlternativeReplaceDialog.show(
          context,
          cartSessionKey: widget.cartSessionKey,
          lines: selectedLines,
        );
      case _InvoiceItemsColumnMenuAction.priceIncrement:
        await SaleScreenPriceIncrementDialog.show(
          context,
          cartSessionKey: widget.cartSessionKey,
          lines: selectedLines,
        );
      case _InvoiceItemsColumnMenuAction.lineDiscount:
        await SaleScreenLineDiscountDialog.show(
          context,
          cartSessionKey: widget.cartSessionKey,
          lines: selectedLines,
        );
    }

    if (!context.mounted) return;
    setState(_selectedItemIds.clear);
  }

  @override
  Widget build(BuildContext context) {
    final items = ref
        .watch(posCartProvider(sessionKey: widget.cartSessionKey))
        .items;
    final inventoryItems = ref.watch(inventoryItemListProvider);
    final searchEngine = ref.watch(inventorySearchEngineProvider);
    final hasItems = items.isNotEmpty;
    if (!hasItems && (_billLineSearchOpen || _billLineSearchQuery.isNotEmpty)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeBillLineSearch();
      });
    }
    final billSearchActive = hasItems && _billLineSearchOpen;
    final filteredLines = filterCartLinesForItemSearch(
      lines: items,
      searchQuery: billSearchActive ? _billLineSearchQuery : '',
      searchEngine: searchEngine,
      inventoryItems: inventoryItems,
    );
    final displayedLines = sortInvoiceCartLines(
      filteredLines,
      sortKey: _lineSortKey,
      ascending: _lineSortAscending,
    );
    final linesForSelection =
        billSearchActive && _billLineSearchQuery.trim().isNotEmpty
        ? displayedLines
        : items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1, color: posCardBorder),
        if (hasItems) ...[
          _LineHeader(
            textTheme: widget.textTheme,
            selectAllValue: _selectAllValue(linesForSelection),
            onSelectAllChanged: linesForSelection.isEmpty
                ? null
                : (_) => _toggleSelectAll(linesForSelection),
            hasSelectedLines: _selectedItemIds.isNotEmpty,
            onColumnMenuSelected: (action) =>
                _onColumnMenuSelected(context, action, items),
            billLineSearchOpen: billSearchActive,
            billLineSearchController: _billLineSearchController,
            billLineSearchFocus: _billLineSearchFocus,
            onBillLineSearchQueryChanged: _onBillLineSearchQueryChanged,
            onBillLineSearchClose: _closeBillLineSearch,
            lineSortKey: _lineSortKey,
            lineSortAscending: _lineSortAscending,
            onLineSortTap: _onLineSortTap,
          ),
          const Divider(height: 1, color: posCardBorder),
        ],
        Expanded(
          child: !hasItems
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.lg,
                    ),
                    child: Text(
                      'Add products from the catalog',
                      style: PosStyles.emptyStateStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : DesktopScrollbar(
                  controller: _itemsScrollController,
                  child: ListView.separated(
                    controller: _itemsScrollController,
                    padding: EdgeInsets.zero,
                    itemCount: displayedLines.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: posCardBorder),
                    itemBuilder: (context, index) {
                      final line = displayedLines[index];
                      return _InvoiceLine(
                        key: ValueKey(line.item.id),
                        cartSessionKey: widget.cartSessionKey,
                        line: line,
                        isSelected: _selectedItemIds.contains(line.item.id),
                        onSelectionChanged: (selected) =>
                            _toggleLine(line.item.id, selected),
                        onDelete: () => _removeLine(line.item.id),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

enum _InvoiceItemsColumnMenuAction {
  alternativeItems,
  priceIncrement,
  lineDiscount,
}

class _InvoiceLineSortableHeader extends StatelessWidget {
  const _InvoiceLineSortableHeader({
    required this.label,
    required this.sortKey,
    required this.activeKey,
    required this.ascending,
    required this.onTap,
    required this.alignment,
  });

  final String label;
  final _InvoiceLineSortKey sortKey;
  final _InvoiceLineSortKey? activeKey;
  final bool ascending;
  final ValueChanged<_InvoiceLineSortKey> onTap;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final isActive = activeKey == sortKey;
    final textTheme = Theme.of(context).textTheme;
    final labelStyle = textTheme.labelSmall?.copyWith(
      color: isActive ? AppColors.primary : AppColors.textSecondary,
      fontWeight: FontWeight.w700,
    );
    final icon = isActive
        ? (ascending ? Icons.arrow_upward : Icons.arrow_downward)
        : Icons.swap_vert;

    return Align(
      alignment: alignment,
      child: InkWell(
        onTap: () => onTap(sortKey),
        borderRadius: AppRadius.smBorder,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xxs,
            vertical: AppSpacing.xxs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: labelStyle),
              const SizedBox(width: 2),
              Icon(
                icon,
                size: 14,
                color: isActive ? AppColors.primary : AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InvoiceBillItemSearchField extends StatelessWidget {
  const _InvoiceBillItemSearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClose,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SizedBox(
      height: saleFieldHeight,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        style: textTheme.bodyMedium,
        decoration: InputDecoration(
          hintText: 'Search items in this bill',
          isDense: true,
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: IconButton(
            tooltip: 'Close',
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 18),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          border: OutlineInputBorder(
            borderRadius: AppRadius.mdBorder,
            borderSide: const BorderSide(color: posCardBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: AppRadius.mdBorder,
            borderSide: const BorderSide(color: posCardBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: AppRadius.mdBorder,
            borderSide: const BorderSide(
              color: AppColors.primary,
              width: 1.5,
            ),
          ),
        ),
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
      ),
    );
  }
}

class _LineHeader extends StatelessWidget {
  const _LineHeader({
    required this.textTheme,
    required this.selectAllValue,
    required this.hasSelectedLines,
    required this.onColumnMenuSelected,
    required this.billLineSearchOpen,
    required this.billLineSearchController,
    required this.billLineSearchFocus,
    required this.onBillLineSearchQueryChanged,
    required this.onBillLineSearchClose,
    required this.lineSortKey,
    required this.lineSortAscending,
    required this.onLineSortTap,
    this.onSelectAllChanged,
  });

  final TextTheme textTheme;
  final bool? selectAllValue;
  final bool hasSelectedLines;
  final ValueChanged<_InvoiceItemsColumnMenuAction> onColumnMenuSelected;
  final bool billLineSearchOpen;
  final TextEditingController billLineSearchController;
  final FocusNode billLineSearchFocus;
  final ValueChanged<String> onBillLineSearchQueryChanged;
  final VoidCallback onBillLineSearchClose;
  final _InvoiceLineSortKey? lineSortKey;
  final bool lineSortAscending;
  final ValueChanged<_InvoiceLineSortKey> onLineSortTap;
  final ValueChanged<bool?>? onSelectAllChanged;

  @override
  Widget build(BuildContext context) {
    if (billLineSearchOpen) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: _InvoiceBillItemSearchField(
          controller: billLineSearchController,
          focusNode: billLineSearchFocus,
          onChanged: onBillLineSearchQueryChanged,
          onClose: onBillLineSearchClose,
        ),
      );
    }

    final style = textTheme.labelSmall?.copyWith(
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w700,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: _lineSelectColumnWidth,
            child: Center(
              child: Tooltip(
                message: 'Select all',
                child: Checkbox(
                  tristate: true,
                  value: selectAllValue,
                  onChanged: onSelectAllChanged,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ),
          Expanded(
            flex: _invoiceItemColumnFlex,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Item', style: style),
            ),
          ),
          Expanded(
            flex: _invoiceQtyColumnFlex,
            child: _InvoiceLineSortableHeader(
              label: 'Qty',
              sortKey: _InvoiceLineSortKey.quantity,
              activeKey: lineSortKey,
              ascending: lineSortAscending,
              onTap: onLineSortTap,
              alignment: Alignment.center,
            ),
          ),
          Expanded(
            flex: _invoiceRateColumnFlex,
            child: _InvoiceLineSortableHeader(
              label: 'Rate',
              sortKey: _InvoiceLineSortKey.rate,
              activeKey: lineSortKey,
              ascending: lineSortAscending,
              onTap: onLineSortTap,
              alignment: Alignment.center,
            ),
          ),
          Expanded(
            flex: _invoiceAmountColumnFlex,
            child: _InvoiceLineSortableHeader(
              label: 'Amount',
              sortKey: _InvoiceLineSortKey.amount,
              activeKey: lineSortKey,
              ascending: lineSortAscending,
              onTap: onLineSortTap,
              alignment: Alignment.centerRight,
            ),
          ),
          SizedBox(
            width: _lineMenuColumnWidth,
            child: hasSelectedLines
                ? PopupMenuButton<_InvoiceItemsColumnMenuAction>(
                    tooltip: 'Column actions',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_vert,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: _lineMenuColumnWidth,
                      minHeight: 28,
                    ),
                    onSelected: onColumnMenuSelected,
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: _InvoiceItemsColumnMenuAction.alternativeItems,
                        child: Text('Alternative items'),
                      ),
                      const PopupMenuItem(
                        value: _InvoiceItemsColumnMenuAction.priceIncrement,
                        child: Text('Price increment'),
                      ),
                      const PopupMenuItem(
                        value: _InvoiceItemsColumnMenuAction.lineDiscount,
                        child: Text('Discount per item'),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

String _lineDiscountBreakdownLabel(CartItem line) {
  final mrp = line.item.mrp;
  final mrpPart =
      mrp != null && mrp > 0 ? 'MRP ${_money.format(mrp)}, ' : '';
  return '${line.item.name}: $mrpPart'
      'SP ${_money.format(line.catalogUnitPrice)} → '
      'Rate ${_money.format(line.effectiveUnitPrice)} '
      '(−${_money.format(line.lineDiscountSavings)})';
}

class _InvoiceLinePricingHint extends StatelessWidget {
  const _InvoiceLinePricingHint({required this.line});

  final CartItem line;

  @override
  Widget build(BuildContext context) {
    final mrp = line.item.mrp;
    final hasMrp = mrp != null && mrp > 0;
    final selling = line.catalogUnitPrice;
    final rate = line.effectiveUnitPrice;
    final showSellingStrike = selling > rate + 0.0001;
    if (!hasMrp && !showSellingStrike) {
      return const SizedBox.shrink();
    }

    final hintStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: AppColors.textSecondary,
      fontSize: 10,
    );
    final strikeStyle = hintStyle?.copyWith(
      decoration: TextDecoration.lineThrough,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text.rich(
        TextSpan(
          style: hintStyle,
          children: [
            if (hasMrp) ...[
              const TextSpan(text: 'MRP '),
              TextSpan(text: _money.format(mrp), style: strikeStyle),
              const TextSpan(text: '  '),
            ],
            const TextSpan(text: 'SP '),
            TextSpan(
              text: _money.format(selling),
              style: showSellingStrike ? strikeStyle : hintStyle,
            ),
            if (showSellingStrike) ...[
              const TextSpan(text: '  Rate '),
              TextSpan(
                text: _money.format(rate),
                style: hintStyle?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ],
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _InvoiceLine extends ConsumerWidget {
  const _InvoiceLine({
    required this.cartSessionKey,
    required this.line,
    required this.isSelected,
    required this.onSelectionChanged,
    required this.onDelete,
    super.key,
  });

  final String cartSessionKey;
  final CartItem line;
  final bool isSelected;
  final ValueChanged<bool?> onSelectionChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(
      posCartProvider(sessionKey: cartSessionKey).notifier,
    );
    final textTheme = Theme.of(context).textTheme;
    final brandName = line.item.brandName?.trim();
    final detail = brandName != null && brandName.isNotEmpty ? brandName : null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: _lineSelectColumnWidth,
            child: Checkbox(
              value: isSelected,
              onChanged: onSelectionChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          Expanded(
            flex: _invoiceItemColumnFlex,
            child: Row(
              children: [
                PosItemThumbnail(item: line.item, size: AppSpacing.xxxl),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (detail != null)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      _InvoiceLinePricingHint(line: line),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: _invoiceQtyColumnFlex,
            child: _InvoiceLineQuantityField(
              itemId: line.item.id,
              quantity: line.quantity,
              onDecrease: () => notifier.updateQuantity(
                line.item.id,
                line.quantity - 1,
              ),
              onIncrease: () {
                unawaited(
                  tryApplyPosCartQuantity(
                    context: context,
                    ref: ref,
                    sessionKey: cartSessionKey,
                    itemId: line.item.id,
                    targetQty: line.quantity + 1,
                  ),
                );
              },
              onCommit: (qty) {
                unawaited(
                  tryApplyPosCartQuantity(
                    context: context,
                    ref: ref,
                    sessionKey: cartSessionKey,
                    itemId: line.item.id,
                    targetQty: qty,
                  ),
                );
              },
            ),
          ),
          Expanded(
            flex: _invoiceRateColumnFlex,
            child: _InvoiceLineRateField(
              rate: line.effectiveUnitPrice,
              onCommit: (rate) => notifier.updateUnitPrice(line.item.id, rate),
            ),
          ),
          Expanded(
            flex: _invoiceAmountColumnFlex,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                _money.format(line.lineTotal),
                textAlign: TextAlign.end,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SizedBox(
            width: _lineMenuColumnWidth,
            child: IconButton(
              tooltip: 'Remove item',
              icon: const Icon(Icons.delete_outline, size: 18),
              color: posNegativeColor,
              onPressed: onDelete,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: _lineMenuColumnWidth,
                minHeight: 28,
              ),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceLineQuantityField extends ConsumerStatefulWidget {
  const _InvoiceLineQuantityField({
    required this.itemId,
    required this.quantity,
    required this.onDecrease,
    required this.onIncrease,
    required this.onCommit,
  });

  final String itemId;
  final int quantity;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final ValueChanged<int> onCommit;

  @override
  ConsumerState<_InvoiceLineQuantityField> createState() =>
      _InvoiceLineQuantityFieldState();
}

class _InvoiceLineQuantityFieldState
    extends ConsumerState<_InvoiceLineQuantityField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.quantity}');
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _applyFocusRequestIfNeeded();
    });
  }

  @override
  void didUpdateWidget(covariant _InvoiceLineQuantityField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.quantity != widget.quantity && !_focusNode.hasFocus) {
      _controller.text = '${widget.quantity}';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      _commit();
    }
  }

  void _commit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed <= 0) {
      _controller.text = '${widget.quantity}';
      return;
    }
    if (parsed != widget.quantity) {
      widget.onCommit(parsed);
    }
  }

  void _focusAndSelectAll() {
    if (!_focusNode.canRequestFocus) return;
    FocusScope.of(context).requestFocus(_focusNode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focusNode.hasFocus) return;
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  void _applyFocusRequestIfNeeded() {
    if (!mounted) return;
    final pending = ref.read(saleInvoiceQuantityFocusItemIdProvider);
    if (pending != widget.itemId) return;
    _controller.text = '${widget.quantity}';
    _focusAndSelectAll();
    ref.read(saleInvoiceQuantityFocusItemIdProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(saleInvoiceQuantityFocusItemIdProvider, (
      previous,
      next,
    ) {
      if (next != widget.itemId) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _applyFocusRequestIfNeeded();
      });
    });

    final textStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SaleInvoiceQtyButton(icon: Icons.remove, onTap: widget.onDecrease),
            SizedBox(
              width: 40,
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                style: textStyle,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.smBorder,
                    borderSide: const BorderSide(color: posCardBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: AppRadius.smBorder,
                    borderSide: const BorderSide(color: posCardBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AppRadius.smBorder,
                    borderSide: const BorderSide(color: AppColors.primary),
                  ),
                ),
                onSubmitted: (_) => _commit(),
              ),
            ),
            _SaleInvoiceQtyButton(icon: Icons.add, onTap: widget.onIncrease),
          ],
        ),
      ),
    );
  }
}

class _InvoiceLineRateField extends StatefulWidget {
  const _InvoiceLineRateField({
    required this.rate,
    required this.onCommit,
  });

  final double rate;
  final ValueChanged<double> onCommit;

  @override
  State<_InvoiceLineRateField> createState() => _InvoiceLineRateFieldState();
}

class _InvoiceLineRateFieldState extends State<_InvoiceLineRateField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  String _formatRate(double rate) =>
      SalePriceInput.format(rate, zeroValue: '0');

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: _formatRate(widget.rate),
    );
    _focusNode = FocusNode()..addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant _InvoiceLineRateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rate != widget.rate && !_focusNode.hasFocus) {
      _controller.text = _formatRate(widget.rate);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      _commit();
    }
  }

  void _commit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty && widget.rate != 0) {
      _controller.text = _formatRate(widget.rate);
      return;
    }
    final parsed = SalePriceInput.parse(trimmed);
    if (parsed < 0) {
      _controller.text = _formatRate(widget.rate);
      return;
    }
    if ((parsed - widget.rate).abs() > 0.0001) {
      widget.onCommit(parsed);
    } else {
      _controller.text = _formatRate(widget.rate);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    );

    return Center(
      child: SizedBox(
        width: _invoiceRateFieldWidth,
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          keyboardType: SalePriceInput.keyboardType,
          inputFormatters: SalePriceInput.formatters,
          textAlign: TextAlign.end,
          style: textStyle,
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 6,
              vertical: 6,
            ),
            prefixText: '₹',
            prefixStyle: textStyle,
            border: OutlineInputBorder(
              borderRadius: AppRadius.smBorder,
              borderSide: const BorderSide(color: posCardBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: AppRadius.smBorder,
              borderSide: const BorderSide(color: posCardBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: AppRadius.smBorder,
              borderSide: const BorderSide(color: AppColors.primary),
            ),
          ),
          onSubmitted: (_) => _commit(),
        ),
      ),
    );
  }
}

class _SaleInvoiceQtyButton extends StatelessWidget {
  const _SaleInvoiceQtyButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.smBorder,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          border: Border.all(color: posCardBorder),
          borderRadius: AppRadius.smBorder,
        ),
        child: Icon(icon, size: 14, color: AppColors.textSecondary),
      ),
    );
  }
}

class _InvoiceTotalsSummary extends ConsumerWidget {
  const _InvoiceTotalsSummary({
    required this.cartSessionKey,
    required this.cart,
    required this.textTheme,
  });

  final String cartSessionKey;
  final PosCartState cart;
  final TextTheme textTheme;

  double get _totalDiscount => cart.totalDiscount + cart.billDiscountAmount;

  bool get _canEditTotals => cart.items.isNotEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _SummaryMetricCell(
                label: 'Total Items',
                value: '${cart.totalQty}',
                textTheme: textTheme,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _SummaryMetricCell(
                label: 'Sub Total',
                value: _money.format(cart.subtotal),
                textTheme: textTheme,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: _SummaryMetricCell(
                label: 'Discount',
                value: _money.format(_totalDiscount),
                textTheme: textTheme,
                infoAnchor: _canEditTotals
                    ? _MetricInfoHoverAnchor(
                        cartSessionKey: cartSessionKey,
                        kind: _MetricInfoKind.discount,
                      )
                    : null,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _SummaryMetricCell(
                label: 'Tax',
                value: _money.format(cart.totalTax),
                textTheme: textTheme,
                infoAnchor: _canEditTotals
                    ? _MetricInfoHoverAnchor(
                        cartSessionKey: cartSessionKey,
                        kind: _MetricInfoKind.tax,
                      )
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                'Grand Total',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              _money.format(cart.totalPayable),
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SummaryMetricCell extends StatelessWidget {
  const _SummaryMetricCell({
    required this.label,
    required this.value,
    required this.textTheme,
    this.infoAnchor,
  });

  final String label;
  final String value;
  final TextTheme textTheme;
  final Widget? infoAnchor;

  @override
  Widget build(BuildContext context) {
    final labelStyle = textTheme.labelSmall?.copyWith(
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w500,
    );
    final valueStyle = textTheme.bodySmall?.copyWith(
      color: AppColors.textPrimary,
      fontWeight: FontWeight.w700,
    );

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: AppRadius.smBorder,
        border: Border.all(color: posCardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: label, style: labelStyle),
                  const TextSpan(text: ' '),
                  TextSpan(text: value, style: valueStyle),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (infoAnchor != null) infoAnchor!,
        ],
      ),
    );
  }
}

enum _MetricInfoKind { discount, tax }

class _MetricInfoHoverAnchor extends ConsumerStatefulWidget {
  const _MetricInfoHoverAnchor({
    required this.cartSessionKey,
    required this.kind,
  });

  final String cartSessionKey;
  final _MetricInfoKind kind;

  @override
  ConsumerState<_MetricInfoHoverAnchor> createState() =>
      _MetricInfoHoverAnchorState();
}

class _MetricInfoHoverAnchorState
    extends ConsumerState<_MetricInfoHoverAnchor> {
  static const _popoverWidth = 320.0;

  final OverlayPortalController _portalController = OverlayPortalController();
  Timer? _hideTimer;
  var _overAnchor = false;
  var _overPanel = false;
  var _stickyOpen = false;
  var _nestedMenuOpen = false;

  bool get _keepOpen =>
      _stickyOpen || _overAnchor || _overPanel || _nestedMenuOpen;

  @override
  void dispose() {
    _hideTimer?.cancel();
    if (_portalController.isShowing) {
      _portalController.hide();
    }
    super.dispose();
  }

  void _cancelHide() {
    _hideTimer?.cancel();
    _hideTimer = null;
  }

  void _scheduleHide() {
    _cancelHide();
    _hideTimer = Timer(const Duration(milliseconds: 200), () {
      if (!mounted || _keepOpen) return;
      _hidePortal();
    });
  }

  void _hidePortal() {
    if (_portalController.isShowing) {
      _portalController.hide();
    }
    _stickyOpen = false;
    _nestedMenuOpen = false;
    _overPanel = false;
    if (mounted) setState(() {});
  }

  void _showPortal() {
    if (!_portalController.isShowing) {
      _portalController.show();
    }
  }

  void _defer(VoidCallback action) {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      action();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) action();
    });
  }

  void _setNestedMenuOpen(bool open) {
    if (_nestedMenuOpen == open) return;
    _defer(() {
      if (!mounted || _nestedMenuOpen == open) return;
      setState(() => _nestedMenuOpen = open);
      if (open) {
        _cancelHide();
      } else {
        _scheduleHide();
      }
    });
  }

  void _dismiss() {
    _stickyOpen = false;
    _hidePortal();
  }

  void _toggleSticky() {
    if (_stickyOpen) {
      _dismiss();
      return;
    }
    _stickyOpen = true;
    _cancelHide();
    _showPortal();
    setState(() {});
  }

  Widget _popoverChild() {
    return widget.kind == _MetricInfoKind.discount
        ? _DiscountInfoPopoverBody(
            cartSessionKey: widget.cartSessionKey,
            onClose: _dismiss,
          )
        : _TaxInfoPopoverBody(
            cartSessionKey: widget.cartSessionKey,
            onClose: _dismiss,
            onTaxMenuVisibilityChanged: _setNestedMenuOpen,
          );
  }

  Widget _buildOverlay(
    BuildContext context,
    OverlayChildLayoutInfo layoutInfo,
  ) {
    if (layoutInfo.childPaintTransform.determinant() == 0.0) {
      return const SizedBox.shrink();
    }

    final anchorRect = MatrixUtils.transformRect(
      layoutInfo.childPaintTransform,
      Offset.zero & layoutInfo.childSize,
    );

    return Stack(
      children: [
        if (_stickyOpen)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _dismiss,
            ),
          ),
        Positioned(
          left: anchorRect.right - _popoverWidth,
          top: 0,
          bottom: layoutInfo.overlaySize.height - anchorRect.top + 4,
          width: _popoverWidth,
          child: Align(
            alignment: Alignment.bottomRight,
            child: _MetricInfoPopoverPanel(
              onPanelPointerDown: () {
                _overPanel = true;
                _cancelHide();
              },
              onPanelEnter: () {
                _overPanel = true;
                _cancelHide();
              },
              onPanelExit: () {
                _defer(() {
                  _overPanel = false;
                  _scheduleHide();
                });
              },
              child: _popoverChild(),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portalController,
      overlayChildBuilder: _buildOverlay,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleSticky,
        child: MouseRegion(
          onEnter: (_) {
            _overAnchor = true;
            _cancelHide();
            if (!_stickyOpen) {
              _defer(() {
                if (!mounted || !_overAnchor || _stickyOpen) return;
                _showPortal();
                setState(() {});
              });
            }
          },
          onExit: (_) {
            _overAnchor = false;
            _scheduleHide();
          },
          child: Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Icon(
              Icons.info_outline,
              size: 16,
              color: _stickyOpen ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricInfoPopoverPanel extends StatelessWidget {
  const _MetricInfoPopoverPanel({
    required this.child,
    required this.onPanelEnter,
    required this.onPanelExit,
    this.onPanelPointerDown,
  });

  final Widget child;
  final VoidCallback onPanelEnter;
  final VoidCallback onPanelExit;
  final VoidCallback? onPanelPointerDown;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => onPanelPointerDown?.call(),
      child: MouseRegion(
        onEnter: (_) => onPanelEnter(),
        onExit: (_) => onPanelExit(),
        child: Material(
          elevation: 8,
          shadowColor: Colors.black26,
          borderRadius: AppRadius.mdBorder,
          color: AppColors.surface,
          child: child,
        ),
      ),
    );
  }
}

enum _BillDiscountEntryMode { percent, amount }

class _BillDiscountModeSwitch extends StatelessWidget {
  const _BillDiscountModeSwitch({
    required this.mode,
    required this.onModeChanged,
  });

  final _BillDiscountEntryMode mode;
  final ValueChanged<_BillDiscountEntryMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.chipBorder),
        borderRadius: AppRadius.mdBorder,
      ),
      child: Row(
        children: [
          Expanded(
            child: _BillDiscountModeOption(
              label: '%',
              tooltip: 'Discount percentage',
              selected: mode == _BillDiscountEntryMode.percent,
              onTap: () => onModeChanged(_BillDiscountEntryMode.percent),
            ),
          ),
          Container(width: 1, height: 36, color: AppColors.chipBorder),
          Expanded(
            child: _BillDiscountModeOption(
              label: '₹',
              tooltip: 'Discount amount',
              selected: mode == _BillDiscountEntryMode.amount,
              onTap: () => onModeChanged(_BillDiscountEntryMode.amount),
            ),
          ),
        ],
      ),
    );
  }
}

class _BillDiscountModeOption extends StatelessWidget {
  const _BillDiscountModeOption({
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected
            ? AppColors.primary.withValues(alpha: 0.12)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 36,
            child: Center(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscountInfoPopoverBody extends ConsumerStatefulWidget {
  const _DiscountInfoPopoverBody({
    required this.cartSessionKey,
    required this.onClose,
  });

  final String cartSessionKey;
  final VoidCallback onClose;

  @override
  ConsumerState<_DiscountInfoPopoverBody> createState() =>
      _DiscountInfoPopoverBodyState();
}

class _DiscountInfoPopoverBodyState
    extends ConsumerState<_DiscountInfoPopoverBody> {
  late _BillDiscountEntryMode _mode;
  late final TextEditingController _percentController;
  late final TextEditingController _amountController;
  var _seededControllers = false;
  String? _billDiscountError;

  void _seedControllersOnce(PosCartState cart) {
    if (_seededControllers) return;
    _seededControllers = true;
    _mode = cart.usesBillDiscountFixed
        ? _BillDiscountEntryMode.amount
        : _BillDiscountEntryMode.percent;
    _percentController.text = cart.billDiscountPercent > 0
        ? cart.billDiscountPercent.toStringAsFixed(0)
        : '';
    _amountController.text = cart.usesBillDiscountFixed
        ? cart.billDiscountFixedAmount.toStringAsFixed(2)
        : '';
    if (mounted) setState(() {});
  }

  void _setMode(_BillDiscountEntryMode mode) {
    if (_mode == mode) return;
    _deferState(() {
      _mode = mode;
      _billDiscountError = null;
    });
  }

  void _onDiscountInputChanged() {
    if (_billDiscountError == null) return;
    setState(() => _billDiscountError = null);
  }

  void _deferState(VoidCallback update) {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      setState(update);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(update);
    });
  }

  @override
  void initState() {
    super.initState();
    _mode = _BillDiscountEntryMode.percent;
    _percentController = TextEditingController();
    _amountController = TextEditingController();
    _percentController.addListener(_onDiscountInputChanged);
    _amountController.addListener(_onDiscountInputChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cart = ref.read(posCartProvider(sessionKey: widget.cartSessionKey));
      _seedControllersOnce(cart);
    });
  }

  @override
  void dispose() {
    _percentController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _applyBillDiscount() {
    if (!mounted) return;
    final cart = ref.read(posCartProvider(sessionKey: widget.cartSessionKey));
    final notifier = ref.read(
      posCartProvider(sessionKey: widget.cartSessionKey).notifier,
    );

    if (_mode == _BillDiscountEntryMode.percent) {
      final raw = _percentController.text.trim();
      if (raw.isEmpty) {
        setState(() => _billDiscountError = 'Enter a discount percentage.');
        return;
      }
      final value = double.tryParse(raw);
      if (value == null || value < 0) {
        setState(
          () => _billDiscountError = 'Enter a valid discount percentage.',
        );
        return;
      }
      if (value > 100) {
        setState(
          () => _billDiscountError = 'Discount cannot be greater than 100%.',
        );
        return;
      }
      setState(() => _billDiscountError = null);
      notifier.updateBillDiscount(value);
      return;
    }

    final raw = _amountController.text.trim();
    if (raw.isEmpty) {
      setState(() => _billDiscountError = 'Enter a discount amount.');
      return;
    }
    final value = double.tryParse(raw);
    if (value == null || value < 0) {
      setState(() => _billDiscountError = 'Enter a valid discount amount.');
      return;
    }
    final maxAmount = cart.taxableAmount;
    if (maxAmount <= 0) {
      setState(
        () => _billDiscountError =
            'Add billable items before applying a discount.',
      );
      return;
    }
    if (value > maxAmount) {
      setState(
        () => _billDiscountError =
            'Discount must be ${_money.format(maxAmount)} or less.',
      );
      return;
    }

    setState(() => _billDiscountError = null);
    notifier.updateBillDiscountAmount(value);
  }

  void _clearBillDiscount() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(posCartProvider(sessionKey: widget.cartSessionKey).notifier)
          .updateBillDiscount(0);
      _percentController.clear();
      _amountController.clear();
      setState(() => _billDiscountError = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(posCartProvider(sessionKey: widget.cartSessionKey));

    final lineDiscounts = cart.items
        .where((line) => line.hasLineDiscount)
        .toList(growable: false);
    final totalDiscount = cart.totalDiscount + cart.billDiscountAmount;
    final maxBillDiscount = cart.taxableAmount;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Discount details',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (lineDiscounts.isEmpty && cart.billDiscountAmount <= 0)
            const _BreakdownDetailLine('No discounts on this bill yet.'),
          if (lineDiscounts.isNotEmpty) ...[
            const _BreakdownSectionTitle('Line discounts'),
            for (final line in lineDiscounts)
              _BreakdownDetailLine(
                _lineDiscountBreakdownLabel(line),
              ),
          ],
          if (cart.billDiscountAmount > 0) ...[
            if (lineDiscounts.isNotEmpty) const SizedBox(height: AppSpacing.xs),
            const _BreakdownSectionTitle('Bill discount'),
            _BreakdownDetailLine(
              cart.usesBillDiscountFixed
                  ? '${_money.format(cart.billDiscountAmount)} off bill'
                  : '${cart.billDiscountPercent.toStringAsFixed(0)}% on '
                        '${_money.format(cart.taxableAmount)} = '
                        '${_money.format(cart.billDiscountAmount)}',
            ),
          ],
          if (totalDiscount > 0) ...[
            const SizedBox(height: AppSpacing.xs),
            _BreakdownDetailLine(
              'Total: ${_money.format(totalDiscount)}',
              emphasized: true,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          const _BreakdownSectionTitle('Bill discount'),
          _BillDiscountModeSwitch(
            mode: _mode,
            onModeChanged: _setMode,
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 44,
            child: IndexedStack(
              index: _mode == _BillDiscountEntryMode.percent ? 0 : 1,
              sizing: StackFit.expand,
              children: [
                TextField(
                  controller: _percentController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: saleFieldTextStyle,
                  decoration:
                      buildSaleFieldDecoration(
                        hint: '0–100',
                        hasError:
                            _billDiscountError != null &&
                            _mode == _BillDiscountEntryMode.percent,
                      ).copyWith(
                        suffixText: '%',
                      ),
                  onSubmitted: (_) => _applyBillDiscount(),
                ),
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: saleFieldTextStyle,
                  decoration: buildSaleFieldDecoration(
                    hint: maxBillDiscount > 0
                        ? 'Max ${_money.format(maxBillDiscount)}'
                        : 'Amount',
                    hasError:
                        _billDiscountError != null &&
                        _mode == _BillDiscountEntryMode.amount,
                  ).copyWith(prefixText: '₹ '),
                  onSubmitted: (_) => _applyBillDiscount(),
                ),
              ],
            ),
          ),
          if (_billDiscountError != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              _billDiscountError!,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _clearBillDiscount,
                  style: PosButtonStyles.primaryOutlined,
                  child: const Text('Clear'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: FilledButton(
                  onPressed: _applyBillDiscount,
                  child: const Text('Apply'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TaxInfoPopoverBody extends ConsumerWidget {
  const _TaxInfoPopoverBody({
    required this.cartSessionKey,
    required this.onClose,
    this.onTaxMenuVisibilityChanged,
  });

  final String cartSessionKey;
  final VoidCallback onClose;
  final ValueChanged<bool>? onTaxMenuVisibilityChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(posCartProvider(sessionKey: cartSessionKey));
    final taxable = _money.format(cart.taxableAfterBillDiscount);
    final rateLabel = cart.taxOption;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Tax details',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          _BreakdownDetailLine('Taxable: $taxable'),
          if (cart.totalDiscount > 0)
            _BreakdownDetailLine(
              'After line discounts: −${_money.format(cart.totalDiscount)}',
            ),
          if (cart.billDiscountAmount > 0)
            _BreakdownDetailLine(
              'Bill discount: −${_money.format(cart.billDiscountAmount)}',
            ),
          if (cart.billGstPercent > 0) ...[
            const SizedBox(height: AppSpacing.xs),
            _BreakdownSectionTitle(rateLabel),
            if (cart.usesIgst)
              _BreakdownDetailLine(
                'IGST: $taxable × ${cart.billGstPercent}% = '
                '${_money.format(cart.igst)}',
              )
            else ...[
              _BreakdownDetailLine(
                'CGST: $taxable × ${cart.billGstPercent / 2}% = '
                '${_money.format(cart.cgst)}',
              ),
              _BreakdownDetailLine(
                'SGST: $taxable × ${cart.billGstPercent / 2}% = '
                '${_money.format(cart.sgst)}',
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.xs),
          _BreakdownDetailLine(
            'Total tax: ${_money.format(cart.totalTax)}',
            emphasized: true,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'GST rate',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          GstTaxRateSelectDropdown(
            value: cart.normalizedTaxOption,
            maxMenuHeight: 280,
            triggerHeight: 36,
            onMenuVisibilityChanged: onTaxMenuVisibilityChanged,
            onSelected: (value) {
              ref
                  .read(posCartProvider(sessionKey: cartSessionKey).notifier)
                  .updateTaxOption(value);
            },
          ),
        ],
      ),
    );
  }
}

class _BreakdownSectionTitle extends StatelessWidget {
  const _BreakdownSectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _BreakdownDetailLine extends StatelessWidget {
  const _BreakdownDetailLine(this.text, {this.emphasized = false});

  final String text;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.textPrimary,
          fontWeight: emphasized ? FontWeight.w600 : FontWeight.w400,
          height: 1.35,
        ),
      ),
    );
  }
}
