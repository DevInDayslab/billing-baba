import 'dart:async';

import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/out_of_stock_dialog.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_gst_selling_rate_guard.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_screen_gst_selling_rate_dialog.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/sale_screen/application/pos_cart_clipboard_handlers.dart';
import 'package:billing_baba/features/sale_screen/application/pos_cart_clipboard_shortcuts.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_checkout_service.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/pos_sale_completed_dialog.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:billing_baba/features/pos/application/pos_items_provider.dart';
import 'package:billing_baba/features/pos/application/pos_receipt_printer.dart';
import 'package:billing_baba/features/pos/application/pos_sales_list_provider.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:billing_baba/features/pos/pos_exceptions.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_panel.dart';
import 'package:billing_baba/features/pos/presentation/widgets/pos_stock_limit_dialog.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_minimized_provider.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_tabs_provider.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/utils/sale_low_stock_confirm_flow.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_ui_state_provider.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_invoice_panel.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_product_pane.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_return_source_pane.dart';
import 'package:billing_baba/features/sale_screen/presentation/widgets/sale_screen_tabs_bar.dart';
import 'package:billing_baba/shared/navigation/transaction_detail_navigation.dart';
import 'package:billing_baba/shared/utils/output_error_mapper.dart';
import 'package:billing_baba/shared/widgets/close_form_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _cardBorder = Color(0xFFE0E0E0);

/// Keyboard-first counter: type a product, press Enter, keep typing.
class SaleScreenPage extends ConsumerStatefulWidget {
  const SaleScreenPage({super.key});

  @override
  ConsumerState<SaleScreenPage> createState() => _SaleScreenPageState();
}

class _SaleScreenPageState extends ConsumerState<SaleScreenPage> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';
  String? _categoryId;
  int _highlightIndex = 0;
  bool _isCompleting = false;

  bool _onSaleScreenClipboardKey(KeyEvent event) {
    if (!mounted) return false;
    return handlePosCartClipboardKeyEvent(
      event,
      onCopyBillItems: _copyBillItemsShortcut,
      onPasteBillItems: _pasteBillItemsShortcut,
    );
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onSaleScreenClipboardKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(saleScreenMinimizedProvider.notifier).clear();
      _restoreUiStateForSession(_cartSessionKey);
      _searchFocus.requestFocus();
    });
  }

  void _persistUiStateForSession(String sessionKey) {
    ref
        .read(saleScreenUiStateProvider.notifier)
        .save(
          sessionKey,
          SaleScreenTabUiState(
            searchText: _searchController.text,
            categoryId: _categoryId,
            highlightIndex: _highlightIndex,
          ),
        );
  }

  void _restoreUiStateForSession(String sessionKey) {
    final ui = ref.read(saleScreenUiStateProvider.notifier).uiFor(sessionKey);
    _searchController.text = ui.searchText;
    setState(() {
      _query = ui.searchText;
      _categoryId = ui.categoryId;
      _highlightIndex = ui.highlightIndex;
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onSaleScreenClipboardKey);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String get _cartSessionKey =>
      ref.read(saleScreenTabsProvider).activeTab.sessionKey;

  List<PosItem> get _results => ref.read(
    posFilteredCatalogProvider(
      searchQuery: _query,
      categoryId: _categoryId,
    ),
  );

  void _onQueryChanged(String value) {
    setState(() {
      _query = value;
      _highlightIndex = 0;
    });
    _persistUiStateForSession(_cartSessionKey);
  }

  void _clearQuery({bool refocusSearch = true}) {
    _searchController.clear();
    setState(() {
      _query = '';
      _highlightIndex = 0;
    });
    _persistUiStateForSession(_cartSessionKey);
    if (refocusSearch) {
      _searchFocus.requestFocus();
    }
  }

  void _moveHighlight(int delta) {
    final count = _results.length;
    if (count == 0) return;
    setState(() {
      _highlightIndex = (_highlightIndex + delta) % count;
      if (_highlightIndex < 0) _highlightIndex += count;
    });
  }

  void _addHighlighted() {
    final items = _results;
    if (_query.trim().isEmpty || items.isEmpty) return;
    final index = _highlightIndex.clamp(0, items.length - 1);
    _addItem(items[index]);
  }

  void _addItemToCart(
    PosItem item, {
    bool allowInsufficientStock = false,
    String? sessionKey,
  }) {
    final cartKey = sessionKey ?? _cartSessionKey;
    ref
        .read(posCartProvider(sessionKey: cartKey).notifier)
        .addItem(item, allowInsufficientStock: allowInsufficientStock);
  }

  void _refocusSearchAfterAdd() {
    _clearQuery();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _searchFocus.requestFocus();
    });
  }

  void _addItem(PosItem item) {
    final live = ref
        .read(posCartProvider(sessionKey: _cartSessionKey).notifier)
        .resolveLiveItem(item);
    if (live.isOutOfStock) {
      showDialog<void>(
        context: context,
        builder: (dialogContext) => OutOfStockDialog(
          itemId: live.id,
          itemName: live.name,
          onSelectAlternative: (alternative) async {
            _addItemToCart(
              PosItem(
                id: alternative.id,
                name: alternative.name,
                sku: alternative.barcode ?? '',
                categoryName: alternative.categoryName ?? item.categoryName,
                price: alternative.salePrice,
                stock: alternative.stockQuantity.toInt(),
                unit: item.unit,
                brandName: item.brandName,
              ),
            );
            _refocusSearchAfterAdd();
          },
          onContinueAnyway: () async {
            _addItemToCart(item, allowInsufficientStock: true);
            _refocusSearchAfterAdd();
          },
        ),
      );
      return;
    }

    unawaited(
      tryAddPosCartItem(
        context: context,
        ref: ref,
        sessionKey: _cartSessionKey,
        item: live,
        onAdded: _refocusSearchAfterAdd,
      ),
    );
  }

  Future<void> _holdBill(String sessionKey) async {
    final cart = ref.read(posCartProvider(sessionKey: sessionKey));
    if (cart.items.isEmpty) {
      _showMessage('Add an item before holding the bill');
      return;
    }
    await ref.read(posCartProvider(sessionKey: sessionKey).notifier).holdBill();
    if (!mounted) return;
    _showMessage('Bill held');
    _searchFocus.requestFocus();
  }

  void _clearBill(String sessionKey) {
    final notifier = ref.read(posCartProvider(sessionKey: sessionKey).notifier);
    notifier.clearCart();
    notifier.clearReturnContext();
    notifier.setCustomerName(null);
    ref
        .read(saleScreenUiStateProvider.notifier)
        .patch(
          sessionKey,
          (ui) => ui.copyWith(clearSelectedReturnInvoiceId: true),
        );
    _searchFocus.requestFocus();
  }

  void _copyBillItemsShortcut() {
    final sessionKey = _cartSessionKey;
    final cart = ref.read(posCartProvider(sessionKey: sessionKey));
    if (!copyPosCartBillItems(ref: ref, sessionKey: sessionKey)) return;
    showPosCartCopySnackBar(context, cart.items.length);
  }

  void _pasteBillItemsShortcut() {
    final sessionKey = _cartSessionKey;
    final result = pastePosCartBillItems(ref: ref, sessionKey: sessionKey);
    if (result == null) return;
    showPosCartPasteSnackBar(context, result);
  }

  Future<void> _printBill(String sessionKey) async {
    final cart = ref.read(posCartProvider(sessionKey: sessionKey));
    if (cart.items.isEmpty) {
      _showMessage('Add items before printing');
      return;
    }

    final preview = posPreviewSaleFromCart(cart);

    try {
      await ref
          .read(posReceiptPrinterProvider)
          .preview(
            context: context,
            sale: preview,
            ref: ref,
          );
    } catch (error) {
      if (!mounted) return;
      _showMessage(OutputErrorMapper.printMessage(error));
    } finally {
      _searchFocus.requestFocus();
    }
  }

  Future<bool> _confirmGstSellingRatesIfNeeded(String sessionKey) async {
    final cart = ref.read(posCartProvider(sessionKey: sessionKey));
    if (cart.orderType == SaleScreenOrderType.saleReturn) {
      return true;
    }
    while (mounted) {
      final cart = ref.read(posCartProvider(sessionKey: sessionKey));
      final inventory = ref.read(inventoryItemListProvider);
      final missing =
          SaleScreenGstSellingRateGuard.cartLinesMissingGstSellingRate(
            cart: cart,
            inventoryItems: inventory,
          );
      if (missing.isEmpty) return true;

      final result = await SaleScreenGstSellingRateDialog.show(
        context,
        lines: missing,
      );
      switch (result) {
        case SaleScreenGstSellingRateDialogResult.cancelled:
          return false;
        case SaleScreenGstSellingRateDialogResult.proceedWithout:
          return true;
        case SaleScreenGstSellingRateDialogResult.saved:
          continue;
      }
    }
    return true;
  }

  Future<void> _payAndComplete(String sessionKey) async {
    if (_isCompleting) return;
    final cart = ref.read(posCartProvider(sessionKey: sessionKey));
    if (cart.items.isEmpty) {
      _showMessage('Add at least one item');
      _searchFocus.requestFocus();
      return;
    }

    final businessId = ref.read(currentBusinessProvider)?.id;
    if (businessId == null || businessId.isEmpty) {
      _showMessage('No active business selected. Open a business first.');
      _searchFocus.requestFocus();
      return;
    }

    setState(() => _isCompleting = true);
    try {
      if (!await _confirmGstSellingRatesIfNeeded(sessionKey)) {
        return;
      }

      final cartForCheckout = ref.read(posCartProvider(sessionKey: sessionKey));
      if (cartForCheckout.orderType != SaleScreenOrderType.saleReturn) {
        final saleLines = [
          for (final line in cartForCheckout.items)
            SaleLineItem(
              id: line.item.id,
              itemId: line.item.id,
              itemName: line.item.name,
              qty: line.quantity.toDouble(),
            ),
        ];
        if (!await confirmSaleLowStockBeforeFinalize(
          context,
          ref,
          saleLines,
        )) {
          return;
        }
        if (!mounted) return;
      }

      final checkout = await ref.read(saleScreenCheckoutServiceProvider.future);
      final result = await checkout.complete(
        cart: cartForCheckout,
        businessId: businessId,
      );
      if (!mounted) return;
      final cartNotifier = ref.read(
        posCartProvider(sessionKey: sessionKey).notifier,
      );
      if (result.posSale != null) {
        ref.read(posSalesListProvider.notifier).addSale(result.posSale!);
      }
      cartNotifier.clearCart();
      cartNotifier.setCustomerName(null);
      ref
          .read(saleScreenUiStateProvider.notifier)
          .patch(
            sessionKey,
            (ui) => ui.copyWith(clearSelectedReturnInvoiceId: true),
          );
      _showMessage(result.successMessage);
      await _handleAfterSale(result);
    } on SaleScreenCheckoutException catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
    } on SalesException catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
    } on PosRepositoryException catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
    } catch (error) {
      if (!mounted) return;
      _showMessage(OfflineUiMessages.messageFor(error));
    } finally {
      if (mounted) {
        setState(() => _isCompleting = false);
        _searchFocus.requestFocus();
      }
    }
  }

  /// Applies the "After completing a POS sale" setting to a finished sale.
  Future<void> _handleAfterSale(SaleScreenCheckoutResult result) async {
    final sale = result.posSale;
    if (sale == null || result.orderType != SaleScreenOrderType.pos) return;

    final action = ref.read(posAfterSaleActionProvider);
    if (action.showsPreview) {
      await PosSaleCompletedDialog.show(context, sale);
    } else if (action.printsAutomatically) {
      try {
        await ref
            .read(posReceiptPrinterProvider)
            .print(context: context, sale: sale, ref: ref);
      } catch (error) {
        if (!mounted) return;
        _showMessage(OutputErrorMapper.printMessage(error));
      }
    }
  }

  void _resetAllTabCarts() {
    final tabs = ref.read(saleScreenTabsProvider).tabs;
    for (final tab in tabs) {
      ref.invalidate(posCartProvider(sessionKey: tab.sessionKey));
    }
    ref.invalidate(saleScreenTabsProvider);
    ref.read(saleScreenUiStateProvider.notifier).clearAll();
    ref.read(saleScreenMinimizedProvider.notifier).clear();
  }

  void _handleMinimize() {
    _persistUiStateForSession(_cartSessionKey);
    ref.read(saleScreenMinimizedProvider.notifier).markMinimized();
    returnToTransactionList(context, AppRoutes.home);
  }

  Future<void> _handleClose() async {
    final confirmed = await showCloseFormDialog(
      context,
      title: 'Close sale screen',
    );
    if (!confirmed || !mounted) return;
    _resetAllTabCarts();
    returnToTransactionList(context, AppRoutes.home);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final tabsState = ref.watch(saleScreenTabsProvider);
    final sessionKey = tabsState.activeTab.sessionKey;

    ref.listen(saleScreenTabsProvider, (previous, next) {
      if (previous == null) return;
      if (previous.activeIndex == next.activeIndex) return;
      _persistUiStateForSession(previous.activeTab.sessionKey);
      _restoreUiStateForSession(next.activeTab.sessionKey);
    });

    ref.listen(posCartProvider(sessionKey: sessionKey), (previous, next) {
      if (previous?.customerName == next.customerName) return;
      ref
          .read(saleScreenTabsProvider.notifier)
          .updateTabLabel(
            tabsState.activeIndex,
            saleScreenTabLabelForCart(
              posNumber: tabsState.activeTab.posNumber,
              customerName: next.customerName,
            ),
          );
    });

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _handleClose();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.f2): () {
            unawaited(_payAndComplete(sessionKey));
          },
          ...buildPosCartClipboardShortcutBindings(
            onCopyBillItems: _copyBillItemsShortcut,
            onPasteBillItems: _pasteBillItemsShortcut,
          ),
        },
        child: Focus(
          autofocus: true,
          child: ColoredBox(
            color: AppColors.background,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SaleScreenTabsBar(
                  onMinimize: _handleMinimize,
                  onFormClose: () => unawaited(_handleClose()),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: AppRadius.lgBorder,
                        border: Border.all(color: _cardBorder),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0A000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final contentWidth = constraints.maxWidth;
                          final contentHeight = constraints.maxHeight;
                          final stackInvoice =
                              contentWidth < PosBreakpoints.tablet;
                          final cart = ref.watch(
                            posCartProvider(sessionKey: sessionKey),
                          );
                          final isReturnMode =
                              cart.orderType == SaleScreenOrderType.saleReturn;
                          final catalog = isReturnMode
                              ? SaleReturnSourcePane(
                                  cartSessionKey: sessionKey,
                                )
                              : SaleProductPane(
                                  query: _query,
                                  categoryId: _categoryId,
                                  highlightIndex: _highlightIndex,
                                  searchController: _searchController,
                                  searchFocus: _searchFocus,
                                  cartSessionKey: sessionKey,
                                  onQueryChanged: _onQueryChanged,
                                  onMoveHighlight: _moveHighlight,
                                  onSubmitSearch: _addHighlighted,
                                  onClearQuery: _clearQuery,
                                  onCategoryChanged: (categoryId) {
                                    setState(() {
                                      _categoryId = categoryId;
                                      _highlightIndex = 0;
                                    });
                                    _persistUiStateForSession(sessionKey);
                                  },
                                  onItemSelected: _addItem,
                                  onAddedToCart: _refocusSearchAfterAdd,
                                  onCopyBillItems: _copyBillItemsShortcut,
                                  onPasteBillItems: _pasteBillItemsShortcut,
                                );
                          final invoice = SaleInvoicePanel(
                            cartSessionKey: sessionKey,
                            isCompleting: _isCompleting,
                            onHold: () => unawaited(_holdBill(sessionKey)),
                            onClear: () => _clearBill(sessionKey),
                            onPrint: () => unawaited(_printBill(sessionKey)),
                            onPay: () => unawaited(_payAndComplete(sessionKey)),
                          );

                          if (stackInvoice) {
                            return SizedBox(
                              width: contentWidth,
                              height: contentHeight,
                              child: Column(
                                children: [
                                  Expanded(flex: 3, child: catalog),
                                  Expanded(flex: 2, child: invoice),
                                ],
                              ),
                            );
                          }

                          return SizedBox(
                            width: contentWidth,
                            height: contentHeight,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(flex: 3, child: catalog),
                                Expanded(flex: 2, child: invoice),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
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
