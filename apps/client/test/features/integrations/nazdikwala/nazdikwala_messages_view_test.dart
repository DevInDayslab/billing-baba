import 'dart:typed_data';

import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_chat_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_vendor_notification_watcher.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_messaging_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_chat_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_messages_view.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Connected extends NazdikwalaIntegrationNotifier {
  @override
  NazdikwalaIntegrationState build() => const NazdikwalaIntegrationState(
        phase: NazdikwalaIntegrationUiPhase.connected,
      );
}

const _customer = NazdikwalaChatCustomer(
  name: 'Gloxal',
  initials: 'GL',
  orderNumber: 'NW-1',
);

class _FakeRepository extends NazdikwalaMessagingRepository {
  _FakeRepository() : super(Dio());

  int unread = 2;
  bool failSend = false;
  final read = <String>[];
  final messages = <NazdikwalaChatMessage>[
    NazdikwalaChatMessage(
      id: 'm1',
      isFromShop: false,
      body: 'Is the milk fresh?',
      createdAt: DateTime.now(),
      timeLabel: '4:05 pm',
    ),
  ];

  @override
  Future<List<NazdikwalaConversation>> listConversations() async => [
        NazdikwalaConversation(
          id: 'c1',
          customer: _customer,
          lastMessagePreview: 'Is the milk fresh?',
          timeLabel: '2m',
          unreadCount: unread,
        ),
      ];

  @override
  Future<(NazdikwalaChatCustomer, List<NazdikwalaChatMessage>)> getThread(
    String conversationId,
  ) async =>
      (_customer, List.of(messages));

  @override
  Future<NazdikwalaChatMessage> sendMessage(
    String conversationId, {
    String? body,
    Uint8List? image,
  }) async {
    if (failSend) throw Exception('Could not reach Nazdik Wala.');
    final sent = NazdikwalaChatMessage(
      id: 'm${messages.length + 1}',
      isFromShop: true,
      body: body ?? '',
      createdAt: DateTime.now(),
      timeLabel: '4:06 pm',
    );
    messages.add(sent);
    return sent;
  }

  @override
  Future<void> markRead(String conversationId) async {
    read.add(conversationId);
    unread = 0;
    messages[0] = NazdikwalaChatMessage(
      id: 'm1',
      isFromShop: false,
      body: messages[0].body,
      createdAt: messages[0].createdAt,
      timeLabel: messages[0].timeLabel,
      isRead: true,
    );
  }
}

Future<_FakeRepository> _pump(WidgetTester tester, Size size) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _FakeRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        nazdikwalaIntegrationProvider.overrideWith(_Connected.new),
        nazdikwalaMessagingRepositoryProvider.overrideWith((_) async => repo),
      ],
      child: const MaterialApp(home: Scaffold(body: NazdikwalaMessagesView())),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

/// Removes the screen so its refresh timer stops.
Future<void> _close(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

void main() {
  testWidgets('opens a chat, marks it read and sends a reply', (tester) async {
    final repo = await _pump(tester, const Size(1200, 800));

    expect(find.text('Chats'), findsOneWidget);
    expect(find.text('Customer messages'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.text('Gloxal'));
    await tester.pumpAndSettle();
    expect(find.text('Order NW-1'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(repo.read, ['c1']);
    expect(find.text('2'), findsNothing);

    await tester.enterText(find.byType(TextField).last, 'Yes, from today');
    await tester.pump();
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();

    expect(repo.messages.last.body, 'Yes, from today');
    expect(find.text('4:06 pm'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      isEmpty,
    );
    await _close(tester);
  });

  testWidgets('a message that fails to send is given back', (tester) async {
    final repo = await _pump(tester, const Size(1200, 800));
    repo.failSend = true;
    await tester.tap(find.text('Gloxal'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'Hello');
    await tester.pump();
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();

    expect(find.text('Could not reach Nazdik Wala.'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'Hello',
    );
    await _close(tester);
  });

  testWidgets('new messages appear while the chat is open', (tester) async {
    final repo = await _pump(tester, const Size(1200, 800));
    await tester.tap(find.text('Gloxal'));
    await tester.pumpAndSettle();

    repo.messages.add(
      NazdikwalaChatMessage(
        id: 'm9',
        isFromShop: false,
        body: 'On my way',
        createdAt: DateTime.now(),
        timeLabel: '4:10 pm',
      ),
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.text('4:10 pm'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a narrow screen shows the list or the chat', (tester) async {
    await _pump(tester, const Size(420, 800));
    expect(find.text('Customer messages'), findsNothing);

    await tester.tap(find.text('Gloxal'));
    await tester.pumpAndSettle();
    expect(find.text('Chats'), findsNothing);

    await tester.tap(find.byTooltip('Back to chats'));
    await tester.pumpAndSettle();
    expect(find.text('Chats'), findsOneWidget);
    await _close(tester);
  });

  test('chat days follow India time', () {
    final now = DateTime.utc(2026, 3, 5, 20);
    // 20:00 UTC on the 5th is already the 6th in India.
    expect(nazdikwalaChatDayLabel(now, now: now), 'Today');
    expect(
      nazdikwalaChatDayLabel(DateTime.utc(2026, 3, 5, 10), now: now),
      'Yesterday',
    );
    expect(
      nazdikwalaChatDayLabel(DateTime.utc(2026, 2, 1), now: now),
      '1 February',
    );
    expect(nazdikwalaChatTimeLabel(DateTime.utc(2026, 3, 5, 6, 35)), '12:05 pm');
  });

  test('only images the chat accepts are recognised', () {
    expect(
      nazdikwalaChatImageType(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])),
      'image/png',
    );
    expect(
      nazdikwalaChatImageType(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])),
      'image/jpeg',
    );
    expect(
      nazdikwalaChatImageType(
        Uint8List.fromList('RIFF0000WEBP'.codeUnits),
      ),
      'image/webp',
    );
    expect(nazdikwalaChatImageType(Uint8List.fromList('GIF8'.codeUnits)), null);
  });

  test('only unseen notifications are announced, oldest first', () {
    NazdikwalaVendorNotification entry(String id, int hour) =>
        NazdikwalaVendorNotification(
          id: id,
          title: id,
          body: '',
          createdAt: DateTime(2026, 1, 1, hour),
        );
    final inbox = [entry('c', 12), entry('b', 11), entry('a', 10)];
    expect(
      unseenNazdikwalaNotifications(inbox, {'b'}).map((n) => n.id),
      ['a', 'c'],
    );
  });

  test('notification data decides where it leads', () {
    final message = NazdikwalaVendorNotification.fromJson({
      'id': '1',
      'title': 'Message from Gloxal',
      'body': 'Hi',
      'created_at': '2026-01-01T10:00:00Z',
      'data': {'type': 'vendor_message', 'conversationId': 'c1'},
    });
    final request = NazdikwalaVendorNotification.fromJson({
      'id': '2',
      'data': {'type': 'new_order', 'orderId': 'o1'},
    });
    expect(message.conversationId, 'c1');
    expect(message.isNewOrderRequest, isFalse);
    expect(request.isNewOrderRequest, isTrue);
    expect(request.orderId, 'o1');
  });
}
