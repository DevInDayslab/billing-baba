import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Result of merging pasted lines into a cart.
class PosCartPasteResult {
  const PosCartPasteResult({
    required this.pastedLineCount,
    required this.skippedLineCount,
  });

  final int pastedLineCount;
  final int skippedLineCount;

  bool get anyPasted => pastedLineCount > 0;
}

typedef PosCartQuantityGuard =
    bool Function(
      PosItem item,
      int targetQty, {
      required bool allowInsufficientStock,
    });

typedef PosItemResolver = PosItem Function(PosItem item);

/// Merges [pasted] into [current], refreshing items via [resolveLive] and
/// respecting [canAddQuantity].
PosCartMergeResult mergePastedCartLines({
  required List<CartItem> current,
  required List<CartItem> pasted,
  required PosItemResolver resolveLive,
  required PosCartQuantityGuard canAddQuantity,
}) {
  if (pasted.isEmpty) {
    return PosCartMergeResult(
      items: current,
      result: const PosCartPasteResult(
        pastedLineCount: 0,
        skippedLineCount: 0,
      ),
    );
  }

  final items = List<CartItem>.from(current);
  var pastedLineCount = 0;
  var skippedLineCount = 0;

  for (final rawLine in pasted) {
    final live = resolveLive(rawLine.item);
    final line = rawLine.copyWith(item: live);
    final index = items.indexWhere((c) => c.item.id == live.id);
    if (index >= 0) {
      final existing = items[index];
      final allowStock =
          existing.allowInsufficientStock || line.allowInsufficientStock;
      final newQty = existing.quantity + line.quantity;
      if (!canAddQuantity(
        live,
        newQty,
        allowInsufficientStock: allowStock,
      )) {
        skippedLineCount++;
        continue;
      }
      pastedLineCount++;
      items[index] = line.copyWith(
        quantity: newQty,
        allowInsufficientStock: allowStock,
      );
    } else {
      if (!canAddQuantity(
        live,
        line.quantity,
        allowInsufficientStock: line.allowInsufficientStock,
      )) {
        skippedLineCount++;
        continue;
      }
      pastedLineCount++;
      items.add(line);
    }
  }

  return PosCartMergeResult(
    items: items,
    result: PosCartPasteResult(
      pastedLineCount: pastedLineCount,
      skippedLineCount: skippedLineCount,
    ),
  );
}

class PosCartMergeResult {
  const PosCartMergeResult({
    required this.items,
    required this.result,
  });

  final List<CartItem> items;
  final PosCartPasteResult result;
}

class PosCartClipboardNotifier extends Notifier<List<CartItem>> {
  @override
  List<CartItem> build() {
    ref.listen(currentBusinessProvider, (previous, next) {
      if (previous?.id != next?.id) {
        state = const [];
      }
    });
    return const [];
  }

  bool get hasContent => state.isNotEmpty;

  void copyFromCart(List<CartItem> items) {
    if (items.isEmpty) return;
    state = [
      for (final line in items) line.copyWith(item: line.item),
    ];
  }
}

final posCartClipboardProvider =
    NotifierProvider<PosCartClipboardNotifier, List<CartItem>>(
      PosCartClipboardNotifier.new,
    );
