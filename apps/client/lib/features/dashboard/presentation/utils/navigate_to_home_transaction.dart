import 'dart:async';

import 'package:billing_baba/features/dashboard/presentation/mobile/application/mobile_home_models.dart';
import 'package:billing_baba/features/parties/presentation/utils/party_transaction_navigation.dart';
import 'package:billing_baba/shared/security/require_transaction_passcode.dart';
import 'package:billing_baba/shared/widgets/mobile/transaction/mobile_transaction_mapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

Future<void> navigateToHomeTransaction(
  BuildContext context,
  WidgetRef ref,
  MobileHomeTransactionItem item,
) async {
  final ledger = item.ledgerTransaction;
  if (ledger != null) {
    if (!await requireTransactionPasscode(context, ref)) return;
    if (!context.mounted) return;
    navigateToPartyLedgerTransaction(context, ledger);
    return;
  }

  final route = MobileTransactionMapper.homeDetailRouteFor(item);
  if (route != null) {
    if (!await requireTransactionPasscode(context, ref)) return;
    if (!context.mounted) return;
    await context.push(route);
  }
}
