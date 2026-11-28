import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/features/collaboration/application/collaboration_invite_share_actions.dart';
import 'package:billing_baba/features/collaboration/domain/models/invitation.dart';
import 'package:billing_baba/features/collaboration/domain/models/role.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

Invitation _invitation({
  String phoneOrEmail = '+91 9876543210',
  InvitationStatus status = InvitationStatus.pending,
  DateTime? expiresAt,
}) {
  final expiry = expiresAt ?? DateTime.now().add(const Duration(days: 7));
  return Invitation(
    id: 'inv-1',
    inviteCode: 'token-abc',
    memberId: 'mem-1',
    fullName: 'Alex',
    phoneOrEmail: phoneOrEmail,
    role: Role.biller,
    channel: InvitationChannel.sms,
    sentAt: DateTime.now(),
    expiresAt: expiry,
    status: status,
  );
}

void main() {
  String? clipboardText;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    dotenv.loadFromString(envString: 'WEBSITE_URL=https://billingbaba.com\n');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          switch (call.method) {
            case 'Clipboard.setData':
              clipboardText = call.arguments['text'] as String?;
              return null;
            case 'Clipboard.getData':
              return <String, dynamic>{'text': clipboardText};
            default:
              return null;
          }
        });
  });

  setUp(() {
    clipboardText = null;
    CollaborationInviteShareActions.resetShareInProgressForTest();
  });

  group('CollaborationInviteShareActions', () {
    test('waMeDigitsForContact returns digits for valid phone', () {
      expect(
        CollaborationInviteShareActions.waMeDigitsForContact('+91 9876543210'),
        '919876543210',
      );
    });

    test('waMeDigitsForContact returns null for email', () {
      expect(
        CollaborationInviteShareActions.waMeDigitsForContact(
          'user@example.com',
        ),
        isNull,
      );
    });

    test('waMeDigitsForContact returns null for invalid phone', () {
      expect(
        CollaborationInviteShareActions.waMeDigitsForContact('123'),
        isNull,
      );
    });

    test('canShareInvitation blocks expired pending invite', () {
      final invite = _invitation(
        expiresAt: DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(
        CollaborationInviteShareActions.canShareInvitation(invite),
        isFalse,
      );
    });

    test('canShareInvitation blocks accepted invite', () {
      final invite = _invitation(status: InvitationStatus.accepted);
      expect(
        CollaborationInviteShareActions.canShareInvitation(invite),
        isFalse,
      );
    });

    test('buildInviteMessage contains invite link', () {
      final invite = _invitation();
      final link = AppConfig.inviteLinkForWebsite(
        'https://billingbaba.com',
        invite.inviteCode,
      );
      final message = CollaborationInviteShareActions.buildInviteMessage(
        businessName: 'Sharma Traders',
        invitation: invite,
      );
      expect(message, contains(link));
      expect(message, contains('Sharma Traders'));
      expect(message, contains(invite.role.displayLabel));
    });

    test('hasShareablePhone is true for phone contact', () {
      expect(
        CollaborationInviteShareActions.hasShareablePhone('+91 9876543210'),
        isTrue,
      );
    });

    testWidgets('finishShareAttempt copies link when launcher fails', (
      tester,
    ) async {
      final invite = _invitation();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    CollaborationInviteShareActions.finishShareAttempt(
                      context,
                      invitation: invite,
                      opened: false,
                    ),
                child: const Text('fail'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('fail'));
      await tester.pump();

      expect(clipboardText, invite.inviteLink);
      expect(find.text('Link copied'), findsOneWidget);
    });

    testWidgets('copyInviteLink copies URL and shows snackbar', (tester) async {
      final invite = _invitation();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => CollaborationInviteShareActions.copyInviteLink(
                  context,
                  invitation: invite,
                ),
                child: const Text('copy'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('copy'));
      await tester.pump();

      expect(clipboardText, invite.inviteLink);
      expect(find.text('Link copied'), findsOneWidget);
    });
  });
}
