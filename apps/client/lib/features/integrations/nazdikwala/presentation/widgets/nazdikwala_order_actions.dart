import 'dart:convert';
import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_action.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Screenshot the customer attached to a payment claim. Keyed by the claim time
/// so a new claim is fetched again.
final _paymentScreenshotProvider = FutureProvider.autoDispose
    .family<Uint8List, ({String orderId, String claimedAt})>((ref, key) async {
      final repo = await ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      return base64Decode(await repo.getPaymentScreenshotBase64(key.orderId));
    });

/// Asks for whatever [action] needs and returns the request to send, or null
/// when the shop backs out.
Future<Map<String, dynamic>?> collectNazdikwalaActionRequest(
  BuildContext context,
  WidgetRef ref,
  NazdikwalaOnlineOrder order,
  NazdikwalaOrderAction action,
) async {
  switch (action.type) {
    case NazdikwalaOrderActionType.accept:
    case NazdikwalaOrderActionType.setStatus:
    case NazdikwalaOrderActionType.assignDeliveryPartner:
      return action.request();
    case NazdikwalaOrderActionType.reject:
      final reason = await _askReason(
        context,
        title: 'Reject order ${order.displayOrderNumber}?',
        message: 'The customer will be told the shop rejected it.',
        confirmLabel: action.label,
      );
      return reason == null ? null : action.request(reason: reason);
    case NazdikwalaOrderActionType.denyPayment:
      final reason = await _askReason(
        context,
        title: 'Payment not received?',
        message:
            'The order will be marked disputed. It is cancelled if the '
            'dispute is not resolved in time.',
        confirmLabel: action.label,
      );
      return reason == null ? null : action.request(reason: reason);
    case NazdikwalaOrderActionType.confirmPayment:
      final confirmed = await _confirm(
        context,
        title: 'Confirm payment',
        message:
            'Confirm that ${order.displayTotalAmount} for order '
            '${order.displayOrderNumber} has reached your account.',
        confirmLabel: action.label,
      );
      return confirmed ? action.request() : null;
    case NazdikwalaOrderActionType.confirmRefund:
      final confirmed = await _confirm(
        context,
        title: 'Confirm refund',
        message:
            'Confirm that you have refunded the customer for order '
            '${order.displayOrderNumber}.',
        confirmLabel: action.label,
      );
      return confirmed ? action.request() : null;
    case NazdikwalaOrderActionType.assignRider:
      final rider = await showDialog<({String name, String phone})>(
        context: context,
        builder: (_) => _RiderDialog(order: order, title: action.label),
      );
      return rider == null
          ? null
          : action.request(riderName: rider.name, riderPhone: rider.phone);
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<String?> _askReason(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
    ),
  );
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.message),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              maxLength: 500,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Reason (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () => Navigator.of(context).pop(_reason.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _RiderDialog extends ConsumerStatefulWidget {
  const _RiderDialog({required this.order, required this.title});

  final NazdikwalaOnlineOrder order;
  final String title;

  @override
  ConsumerState<_RiderDialog> createState() => _RiderDialogState();
}

class _RiderDialogState extends ConsumerState<_RiderDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.order.riderName);
  late final _phone = TextEditingController(text: widget.order.riderPhone);
  late final Future<List<NazdikwalaDeliveryContact>> _contacts = _load();

  Future<List<NazdikwalaDeliveryContact>> _load() async {
    final repo = await ref.read(nazdikwalaIntegrationRepositoryProvider.future);
    return repo.listDeliveryContacts();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop((name: _name.text, phone: _phone.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Saved riders are a shortcut; typing one in always works.
                FutureBuilder<List<NazdikwalaDeliveryContact>>(
                  future: _contacts,
                  builder: (context, snapshot) {
                    final contacts = snapshot.data ?? const [];
                    if (contacts.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final contact in contacts.take(8))
                            ActionChip(
                              label: Text('${contact.name} · ${contact.phone}'),
                              onPressed: () {
                                _name.text = contact.name;
                                _phone.text = contact.phone;
                              },
                            ),
                        ],
                      ),
                    );
                  },
                ),
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'Rider name'),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Enter the rider name'
                      : null,
                ),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  maxLength: 20,
                  decoration: const InputDecoration(labelText: 'Rider phone'),
                  validator: (value) => (value ?? '').trim().length < 10
                      ? 'Enter a 10-digit phone number'
                      : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save rider')),
      ],
    );
  }
}

/// The customer's payment claim, shown while the shop has to verify it.
class NazdikwalaPaymentVerificationCard extends ConsumerWidget {
  const NazdikwalaPaymentVerificationCard({required this.order, super.key});

  final NazdikwalaOnlineOrder order;

  static bool isNeededFor(NazdikwalaOnlineOrder order) =>
      nazdikwalaOrderActions(order).any(
        (a) => a.type == NazdikwalaOrderActionType.confirmPayment,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final claimedAt = order.paymentClaimedAt;
    return _InfoCard(
      title: 'PAYMENT VERIFICATION',
      children: [
        _InfoRow(label: 'Amount', value: order.displayTotalAmount),
        _InfoRow(
          label: 'Status',
          value: nazdikwalaPaymentStatusLabel(order.paymentStatus),
        ),
        const SizedBox(height: 8),
        if (!order.hasPaymentScreenshot)
          Text(
            'No screenshot attached.',
            style: AppTypography.inter(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          )
        else
          ref
              .watch(
                _paymentScreenshotProvider(
                  (orderId: order.id, claimedAt: claimedAt),
                ),
              )
              .when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => TextButton.icon(
                  onPressed: () => ref.invalidate(
                    _paymentScreenshotProvider(
                      (orderId: order.id, claimedAt: claimedAt),
                    ),
                  ),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(nazdikwalaErrorMessage(error)),
                ),
                data: (bytes) => InkWell(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => Dialog(
                      child: InteractiveViewer(child: Image.memory(bytes)),
                    ),
                  ),
                  child: Image.memory(
                    bytes,
                    height: 180,
                    fit: BoxFit.contain,
                    semanticLabel: 'Customer payment screenshot',
                    errorBuilder: (_, _, _) => const Text(
                      'The screenshot cannot be displayed.',
                    ),
                  ),
                ),
              ),
      ],
    );
  }
}

/// Where the order goes and who is carrying it.
class NazdikwalaDeliveryCard extends StatelessWidget {
  const NazdikwalaDeliveryCard({required this.order, super.key});

  final NazdikwalaOnlineOrder order;

  static bool isNeededFor(NazdikwalaOnlineOrder order) =>
      order.customerAddress.isNotEmpty ||
      order.customerNotes.isNotEmpty ||
      order.riderName.isNotEmpty ||
      (order.platformDeliveryStatus ?? '').isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final platformStatus = order.platformDeliveryStatus ?? '';
    return _InfoCard(
      title: 'DELIVERY',
      children: [
        if (order.customerAddress.isNotEmpty)
          _InfoRow(label: 'Address', value: order.customerAddress),
        if (order.customerNotes.isNotEmpty)
          _InfoRow(label: 'Customer note', value: order.customerNotes),
        if (order.riderName.isNotEmpty)
          _InfoRow(
            label: 'Rider',
            value: [
              order.riderName,
              order.riderPhone,
            ].where((part) => part.isNotEmpty).join(' · '),
          ),
        if (platformStatus.isNotEmpty)
          _InfoRow(
            label: 'Delivery partner status',
            value: platformStatus.replaceAll('_', ' '),
          ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: AppTypography.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label · ',
              style: AppTypography.inter(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            TextSpan(text: value, style: AppTypography.inter(fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
