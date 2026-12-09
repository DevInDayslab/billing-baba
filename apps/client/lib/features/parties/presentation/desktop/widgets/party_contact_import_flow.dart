import 'dart:async';

import 'package:billing_baba/features/parties/application/google_contacts_import_service.dart';
import 'package:billing_baba/features/parties/application/google_contacts_oauth.dart';
import 'package:billing_baba/features/parties/application/party_import_preview_mapper.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/models/contact_import_row.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_contact_import_preview_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> startDesktopPartyContactImport(
  BuildContext context,
  WidgetRef ref,
) async {
  if (!context.mounted) return;

  final cancelToken = GoogleSignInCancelToken();
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _GoogleContactsLoadingDialog(onCancel: cancelToken.cancel),
    ),
  );

  List<ContactImportRow> contacts;
  try {
    contacts = await ref
        .read(googleContactsImportServiceProvider)
        .fetchContactsAfterSignIn(cancelToken: cancelToken);
  } on GoogleContactsImportException catch (error) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      if (!error.cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    }
    return;
  } on Object catch (error) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not import contacts: $error')),
      );
    }
    return;
  }

  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();

  if (contacts.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No Google contacts found to import.')),
    );
    return;
  }

  final parties = ref.read(partyListProvider).asData?.value ?? const [];
  final rows = PartyImportPreviewMapper.fromContactRows(
    contacts: contacts,
    existingParties: parties,
  );

  if (!context.mounted) return;
  await showPartyContactImportPreviewDialog(context, ref, initialRows: rows);
}

class _GoogleContactsLoadingDialog extends StatelessWidget {
  const _GoogleContactsLoadingDialog({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sign in with Google'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              'Complete sign-in in your browser, then we\'ll load your '
              'Google contacts.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: onCancel, child: const Text('Cancel')),
      ],
    );
  }
}
