import 'package:billing_baba/features/licensing/domain/licence_public_keys.dart';
import 'package:flutter_test/flutter_test.dart';

/// Run before every release:
///   flutter test test/features/licensing/licence_public_keys_release_test.dart --dart-define=LICENCE_RELEASE_CHECK=true
/// Without a bundled public key, every updated device is read-only whenever it
/// is offline.
const _releaseCheck = bool.fromEnvironment('LICENCE_RELEASE_CHECK');

void main() {
  test('every bundled licence public key is a raw 32-byte Ed25519 key', () {
    for (final entry in kLicencePublicKeys.entries) {
      expect(entry.key, isNotEmpty);
      expect(entry.value, hasLength(32), reason: 'key ${entry.key}');
    }
  });

  test(
    'release build bundles at least one licence public key',
    () => expect(
      kLicencePublicKeys,
      isNotEmpty,
      reason:
          'Add the production public key to licence_public_keys.dart '
          '(apps/api: bun run scripts/generate-licence-key.ts).',
    ),
    skip: _releaseCheck
        ? false
        : 'Release check: pass --dart-define=LICENCE_RELEASE_CHECK=true',
  );
}
