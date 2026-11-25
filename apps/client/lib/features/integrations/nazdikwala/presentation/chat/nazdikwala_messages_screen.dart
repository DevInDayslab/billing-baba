import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_messages_view.dart';
import 'package:flutter/material.dart';

/// Full-screen messages for phones.
class NazdikwalaMessagesScreen extends StatelessWidget {
  const NazdikwalaMessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Customer messages')),
      body: const SafeArea(child: NazdikwalaMessagesView()),
    );
  }
}
