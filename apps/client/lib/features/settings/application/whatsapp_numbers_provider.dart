import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/settings/data/whatsapp_numbers_remote_data_source.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final whatsappNumbersRemoteProvider =
    FutureProvider<WhatsAppNumbersRemoteDataSource>((ref) async {
      final client = await ref.watch(apiClientProvider.future);
      return WhatsAppNumbersRemoteDataSource(client.dio);
    });

/// The WhatsApp numbers linked to this account (refresh with `ref.invalidate`).
final linkedWhatsAppNumbersProvider = FutureProvider<LinkedWhatsAppNumbers>((
  ref,
) async {
  final remote = await ref.watch(whatsappNumbersRemoteProvider.future);
  return remote.list();
});
