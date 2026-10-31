import 'package:billing_baba/features/pos/application/pos_cart_clipboard.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool copyPosCartBillItems({
  required WidgetRef ref,
  required String sessionKey,
}) {
  final cart = ref.read(posCartProvider(sessionKey: sessionKey));
  if (cart.items.isEmpty) return false;
  ref.read(posCartClipboardProvider.notifier).copyFromCart(cart.items);
  return true;
}

PosCartPasteResult? pastePosCartBillItems({
  required WidgetRef ref,
  required String sessionKey,
}) {
  final lines = ref.read(posCartClipboardProvider);
  if (lines.isEmpty) return null;
  return ref
      .read(posCartProvider(sessionKey: sessionKey).notifier)
      .pasteCartLines(lines);
}

void showPosCartCopySnackBar(BuildContext context, int lineCount) {
  final label = lineCount == 1 ? '1 item copied' : '$lineCount items copied';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(label)),
  );
}

void showPosCartPasteSnackBar(
  BuildContext context,
  PosCartPasteResult result,
) {
  if (!result.anyPasted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not paste items (stock limits).'),
      ),
    );
    return;
  }

  final skipped = result.skippedLineCount;
  final pasted = result.pastedLineCount;
  final message = skipped > 0
      ? 'Pasted $pasted line(s); $skipped skipped due to stock.'
      : 'Pasted $pasted line(s).';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}
