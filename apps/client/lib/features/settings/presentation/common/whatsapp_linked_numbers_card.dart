import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/settings/application/whatsapp_numbers_provider.dart';
import 'package:billing_baba/features/settings/data/whatsapp_numbers_remote_data_source.dart';
import 'package:billing_baba/shared/widgets/offline_required_notice.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lets the owner use Billing Baba AI from up to 3 WhatsApp numbers.
/// The registered mobile number is recognised automatically; any other number
/// is linked with a one-time code created here and sent from that number.
class WhatsAppLinkedNumbersCard extends ConsumerStatefulWidget {
  const WhatsAppLinkedNumbersCard({super.key});

  @override
  ConsumerState<WhatsAppLinkedNumbersCard> createState() =>
      _WhatsAppLinkedNumbersCardState();
}

class _WhatsAppLinkedNumbersCardState
    extends ConsumerState<WhatsAppLinkedNumbersCard> {
  bool _busy = false;

  String _errorText(Object error) {
    if (error is DioException) {
      return ApiErrorParser.errorMessage(error) ??
          'Something went wrong. Please try again.';
    }
    return 'Something went wrong. Please try again.';
  }

  Future<void> _createCode() async {
    setState(() => _busy = true);
    try {
      final remote = await ref.read(whatsappNumbersRemoteProvider.future);
      final code = await remote.createLinkCode();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => _LinkCodeDialog(code: code),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_errorText(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(LinkedWhatsAppNumber number) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this number?'),
        content: Text(
          '${number.phoneMasked} will no longer be able to use Billing Baba AI.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      final remote = await ref.read(whatsappNumbersRemoteProvider.future);
      await remote.remove(number.id);
      ref.invalidate(linkedWhatsAppNumbersProvider);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_errorText(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final numbersAsync = ref.watch(linkedWhatsAppNumbersProvider);

    return OfflineRequiredNotice(
      feature: 'Linking a WhatsApp number',
      child: _card(context, numbersAsync),
    );
  }

  Widget _card(
    BuildContext context,
    AsyncValue<LinkedWhatsAppNumbers> numbersAsync,
  ) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Billing Baba AI numbers',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Chat with Billing Baba AI on WhatsApp from up to 3 numbers. '
              'Your registered mobile number works automatically; link any '
              'other number with a one-time code.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            numbersAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              ),
              error: (error, _) => Row(
                children: [
                  Expanded(
                    child: Text(
                      _errorText(error),
                      style: TextStyle(color: Colors.red.shade700),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(linkedWhatsAppNumbersProvider),
                    child: const Text('Retry'),
                  ),
                ],
              ),
              data: (data) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (data.numbers.isEmpty)
                    const Text('No numbers linked yet.')
                  else
                    for (final number in data.numbers)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.phone_android_outlined),
                        title: Text(number.phoneMasked),
                        trailing: IconButton(
                          tooltip: 'Remove',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: _busy ? null : () => _remove(number),
                        ),
                      ),
                  const SizedBox(height: 8),
                  Text(
                    '${data.numbers.length} of ${data.max} numbers linked',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy || data.isFull ? null : _createCode,
                    icon: const Icon(Icons.link),
                    label: Text(
                      data.isFull ? 'Limit reached' : 'Link a number',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkCodeDialog extends StatelessWidget {
  const _LinkCodeDialog({required this.code});

  final WhatsAppLinkCode code;

  @override
  Widget build(BuildContext context) {
    final message = 'LINK ${code.code}';
    final sender = code.senderNumber;
    return AlertDialog(
      title: const Text('Link a WhatsApp number'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'From the WhatsApp number you want to link, send this message '
            'to the Billing Baba number:',
          ),
          const SizedBox(height: 12),
          Center(
            child: SelectableText(
              message,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ),
          if (sender != null) ...[
            const SizedBox(height: 12),
            Text('Send it to: $sender'),
          ],
          const SizedBox(height: 12),
          Text(
            'The code works once and expires in 10 minutes.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: message)),
          child: const Text('Copy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
