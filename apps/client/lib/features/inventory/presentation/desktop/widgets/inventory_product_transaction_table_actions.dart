import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_transaction_table_service.dart';
import 'package:billing_baba/features/inventory/models/product_transaction_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_product_transaction_detail.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_stock_utils.dart';
import 'package:billing_baba/features/purchases/application/purchase_bills_provider.dart';
import 'package:billing_baba/features/purchases/application/purchase_error_mapper.dart';
import 'package:billing_baba/features/purchases/application/purchase_service.dart';
import 'package:billing_baba/features/purchases/models/dto/purchase_document_dto.dart';
import 'package:billing_baba/features/sales/application/sale_invoices_provider.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/shared/sales_action_menu_button.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';
import 'package:flutter/material.dart';
import 'package:billing_baba/shared/security/require_transaction_passcode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Row actions for the product transactions table (Vyapar-style ⋮ menu).
abstract final class InventoryProductTransactionTableActions {
  const InventoryProductTransactionTableActions._();

  static const _menuEntries = [
    _MenuEntry(action: 'view_edit', label: 'View/Edit'),
    _MenuEntry(action: 'delete', label: 'Delete'),
    _MenuEntry(
      action: 'view_history',
      label: 'View History',
      dividerBefore: true,
    ),
  ];

  static List<SalesActionMenuItem> buildMenuItems({
    required ProductTransaction transaction,
    required String unitLabel,
    required BuildContext context,
    required WidgetRef ref,
  }) {
    return [
      for (final entry in _menuEntries)
        SalesActionMenuItem(
          label: entry.label,
          dividerBefore: entry.dividerBefore,
          isDestructive: entry.action == 'delete',
          onSelected: () => handleAction(
            context: context,
            ref: ref,
            transaction: transaction,
            unitLabel: unitLabel,
            action: entry.action,
          ),
        ),
    ];
  }

  static Future<void> handleAction({
    required BuildContext context,
    required WidgetRef ref,
    required ProductTransaction transaction,
    required String unitLabel,
    required String action,
  }) async {
    if (transactionActionNeedsPasscode(action)) {
      if (!await requireTransactionPasscode(context, ref)) return;
    }

    switch (action) {
      case 'view_edit':
        await _handleViewEdit(context, transaction, unitLabel);
      case 'delete':
        await _handleDelete(context, ref, transaction);
      case 'view_history':
        await _handleViewHistory(context, ref, transaction, unitLabel);
    }
  }

  static Future<void> _handleViewEdit(
    BuildContext context,
    ProductTransaction transaction,
    String unitLabel,
  ) async {
    final documentRoute = productTransactionDocumentRoute(transaction);
    if (documentRoute != null) {
      await context.push(documentRoute);
      return;
    }

    await showInventoryProductTransactionDetail(
      context,
      transaction: transaction,
      unitLabel: unitLabel,
    );
  }

  static Future<void> _handleDelete(
    BuildContext context,
    WidgetRef ref,
    ProductTransaction transaction,
  ) async {
    if (isStockAdjustment(transaction)) {
      await _confirmDeleteAdjustment(context, ref, transaction);
      return;
    }

    final documentId = transaction.referenceDocumentId?.trim();
    if (documentId == null || documentId.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This transaction cannot be deleted from here.'),
        ),
      );
      return;
    }

    if (isPurchaseDocument(transaction)) {
      await _confirmDeletePurchaseDocument(
        context,
        ref,
        transaction,
        documentId,
      );
      return;
    }

    if (isSalesDocument(transaction)) {
      await _confirmDeleteSalesDocument(
        context,
        ref,
        transaction,
        documentId,
      );
      return;
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('This transaction cannot be deleted from here.'),
      ),
    );
  }

  static Future<void> _confirmDeleteAdjustment(
    BuildContext context,
    WidgetRef ref,
    ProductTransaction transaction,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete adjustment?'),
        content: const Text(
          'Remove this stock adjustment? Quantity will be recalculated.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      final service = await ref.read(inventoryServiceProvider.future);
      await service.deleteStockAdjustment(transaction.id);
      await ref
          .read(inventoryItemsProvider.notifier)
          .refreshAfterStockAdjustment(transaction.itemId);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stock adjustment deleted')),
      );
    } on InventoryException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(InventoryErrorMapper.messageFor(error))),
      );
    }
  }

  static Future<void> _confirmDeleteSalesDocument(
    BuildContext context,
    WidgetRef ref,
    ProductTransaction transaction,
    String documentId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete sale?'),
        content: const Text(
          'Delete or cancel this sale? Stock and party balance will be updated.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final error = await ref
        .read(saleInvoicesProvider.notifier)
        .deleteInvoice(documentId);
    if (!context.mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    await ref
        .read(inventoryItemsProvider.notifier)
        .refreshAfterStockAdjustment(transaction.itemId);
  }

  static Future<void> _confirmDeletePurchaseDocument(
    BuildContext context,
    WidgetRef ref,
    ProductTransaction transaction,
    String documentId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete purchase?'),
        content: const Text(
          'Delete or cancel this purchase? Stock and party balance will be updated.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final error = await ref
        .read(purchaseBillsProvider.notifier)
        .deleteBill(documentId);
    if (!context.mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    await ref
        .read(inventoryItemsProvider.notifier)
        .refreshAfterStockAdjustment(transaction.itemId);
  }

  static Future<void> _handleViewHistory(
    BuildContext context,
    WidgetRef ref,
    ProductTransaction transaction,
    String unitLabel,
  ) async {
    final documentId = transaction.referenceDocumentId?.trim();
    if (documentId != null &&
        documentId.isNotEmpty &&
        isPurchaseDocument(transaction)) {
      try {
        final service = await ref.read(purchaseServiceProvider.future);
        final events = await service.fetchBillHistory(documentId);
        if (!context.mounted) return;
        final label = _invoiceRefLabel(transaction);
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => _PurchaseDocumentHistoryDialog(
            title: 'View History — $label',
            events: events,
          ),
        );
        return;
      } on Object catch (error) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(PurchaseErrorMapper.messageFor(error))),
        );
        return;
      }
    }

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _ProductTransactionHistoryDialog(
        transaction: transaction,
        unitLabel: unitLabel,
      ),
    );
  }

  static bool isStockAdjustment(ProductTransaction transaction) {
    final movement = transaction.movementType.toLowerCase();
    if (movement == 'adjustment' || movement == 'manual_adjustment') {
      return true;
    }
    final referenceType = (transaction.referenceDocumentType ?? '')
        .toLowerCase();
    return referenceType == 'stock_adjustment';
  }

  static bool isPurchaseDocument(ProductTransaction transaction) {
    final referenceType = (transaction.referenceDocumentType ?? '')
        .toLowerCase();
    final movement = transaction.movementType.toLowerCase();
    return referenceType.contains('purchase') ||
        movement == 'purchase' ||
        movement == 'purchase_document' ||
        movement == 'purchase_return';
  }

  static bool isSalesDocument(ProductTransaction transaction) {
    final referenceType = (transaction.referenceDocumentType ?? '')
        .toLowerCase();
    final movement = transaction.movementType.toLowerCase();
    return referenceType.contains('sale') ||
        movement == 'sale' ||
        movement == 'sales_document' ||
        movement == 'sales_return';
  }

  static String _invoiceRefLabel(ProductTransaction transaction) {
    final ref = transaction.invoiceRefNo.trim();
    if (ref.isNotEmpty) return ref;
    final reference = transaction.referenceNo.trim();
    return reference.isNotEmpty ? reference : inventoryEmDash;
  }
}

class _MenuEntry {
  const _MenuEntry({
    required this.action,
    required this.label,
    this.dividerBefore = false,
  });

  final String action;
  final String label;
  final bool dividerBefore;
}

class _ProductTransactionHistoryDialog extends StatelessWidget {
  const _ProductTransactionHistoryDialog({
    required this.transaction,
    required this.unitLabel,
  });

  final ProductTransaction transaction;
  final String unitLabel;

  static final _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  @override
  Widget build(BuildContext context) {
    final signedPrefix = transaction.isInbound ? '+' : '-';
    final unit = transaction.unit ?? unitLabel;
    final quantityText =
        '$signedPrefix${formatQuantityValue(transaction.quantity)} $unit';
    final priceText = transaction.pricePerUnit > 0
        ? _currencyFormat.format(transaction.pricePerUnit)
        : inventoryEmDash;

    final events = <_HistoryEvent>[
      _HistoryEvent(
        timestamp: transaction.date,
        title:
            '${InventoryTransactionTableService.typeDisplayLabel(transaction)} recorded',
        subtitle: [
          'Qty $quantityText',
          'Price/unit $priceText',
          if (transaction.partyName.trim().isNotEmpty &&
              transaction.partyName != inventoryEmDash)
            'Party ${transaction.partyName}',
          if (transaction.notes != null && transaction.notes!.trim().isNotEmpty)
            transaction.notes!.trim(),
        ].join(' · '),
      ),
    ];

    return _TransactionHistoryDialogShell(
      title: 'View History — ${_referenceLabel(transaction)}',
      events: events,
    );
  }

  static String _referenceLabel(ProductTransaction transaction) {
    final invoice = transaction.invoiceRefNo.trim();
    if (invoice.isNotEmpty) return invoice;
    return InventoryTransactionTableService.typeDisplayLabel(transaction);
  }
}

class _PurchaseDocumentHistoryDialog extends StatelessWidget {
  const _PurchaseDocumentHistoryDialog({
    required this.title,
    required this.events,
  });

  final String title;
  final List<PurchaseBillHistoryEvent> events;

  @override
  Widget build(BuildContext context) {
    return _TransactionHistoryDialogShell(
      title: title,
      events: [
        for (final event in events)
          _HistoryEvent(
            timestamp: event.timestamp,
            title: event.title,
            subtitle: event.subtitle,
          ),
      ],
    );
  }
}

class _HistoryEvent {
  const _HistoryEvent({
    required this.timestamp,
    required this.title,
    this.subtitle,
  });

  final DateTime timestamp;
  final String title;
  final String? subtitle;
}

class _TransactionHistoryDialogShell extends StatelessWidget {
  const _TransactionHistoryDialogShell({
    required this.title,
    required this.events,
  });

  final String title;
  final List<_HistoryEvent> events;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: events.isEmpty
            ? const Text(
                'No history available.',
                style: TextStyle(color: AppColors.textSecondary),
              )
            : SingleChildScrollView(
                child: Column(
                  children: [
                    for (var i = 0; i < events.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.history,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        title: Text(events[i].title),
                        subtitle: Text(
                          [
                            DateTimeUtils.formatDisplayDateTime(
                              events[i].timestamp,
                            ),
                            if (events[i].subtitle != null) events[i].subtitle,
                          ].join('\n'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
