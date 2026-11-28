import 'package:billing_baba/core/session/session_scope_host.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuth extends Auth {
  _FakeAuth(this._initial);

  final AuthStatus _initial;

  @override
  AuthState build() => AuthState(status: _initial);

  void emit(AuthStatus status) => state = AuthState(status: status);
}

/// Stands in for a business-scoped list such as the item catalog.
final _itemsProvider = FutureProvider<String>((ref) async {
  final owner = ref.watch(_ownerProvider);
  if (owner == null) throw StateError('No business selected');
  return owner;
});

final _ownerProvider = Provider<String?>((ref) => null);

void main() {
  ProviderContainer container(AuthStatus status, {String? owner}) =>
      ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          authProvider.overrideWith(() => _FakeAuth(status)),
          _ownerProvider.overrideWithValue(owner),
        ],
      );

  Widget host(ProviderContainer initial, List<ProviderContainer> created) =>
      SessionScopeHost(
        initialContainer: initial,
        createContainer: () async {
          final next = container(AuthStatus.unauthenticated);
          created.add(next);
          return next;
        },
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Consumer(
            builder: (context, ref, _) => Text(
              ref.watch(_itemsProvider).value ?? 'nothing',
            ),
          ),
        ),
      );

  void emit(ProviderContainer target, AuthStatus status) =>
      (target.read(authProvider.notifier) as _FakeAuth).emit(status);

  testWidgets('signing out drops the previous account data', (tester) async {
    final first = container(AuthStatus.authenticated, owner: 'account A items');
    final created = <ProviderContainer>[];
    await tester.pumpWidget(host(first, created));
    await tester.pumpAndSettle();
    expect(find.text('account A items'), findsOneWidget);

    emit(first, AuthStatus.unauthenticated);
    await tester.pumpAndSettle();

    expect(created, hasLength(1));
    expect(find.text('account A items'), findsNothing);
    expect(find.text('nothing'), findsOneWidget);
  });

  testWidgets('switching company keeps the session', (tester) async {
    final first = container(AuthStatus.authenticated, owner: 'account A items');
    final created = <ProviderContainer>[];
    await tester.pumpWidget(host(first, created));
    await tester.pumpAndSettle();

    emit(first, AuthStatus.needsBusinessSelection);
    await tester.pumpAndSettle();

    expect(created, isEmpty);
    expect(find.text('account A items'), findsOneWidget);
  });

  testWidgets('a failed sign-in keeps the session', (tester) async {
    final first = container(AuthStatus.otpSent);
    final created = <ProviderContainer>[];
    await tester.pumpWidget(host(first, created));

    emit(first, AuthStatus.unauthenticated);
    await tester.pumpAndSettle();

    expect(created, isEmpty);
  });
}
