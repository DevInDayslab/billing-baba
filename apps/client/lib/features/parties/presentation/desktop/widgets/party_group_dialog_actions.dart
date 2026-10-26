import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/create_party_group_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> openDesktopAddGroupDialog(
  BuildContext context,
  WidgetRef ref, {
  String? underParentName,
  bool asSubgroup = false,
}) async {
  final createdName = await createPartyGroupFromDialog(
    context,
    ref,
    initialParentName: underParentName,
    initialAsSubgroup: asSubgroup,
  );
  if (createdName == null || !context.mounted) return;

  ref.read(selectedPartyGroupProvider.notifier).selected = createdName;
}

Future<void> openDesktopAddSubgroupDialog(
  BuildContext context,
  WidgetRef ref,
  String parentName,
) {
  return openDesktopAddGroupDialog(
    context,
    ref,
    underParentName: parentName,
    asSubgroup: true,
  );
}
