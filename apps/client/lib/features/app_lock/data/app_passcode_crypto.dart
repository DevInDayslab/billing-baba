import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Per-device passcode hashing — never store or log the plain PIN.
abstract final class AppPasscodeCrypto {
  static const _pinPattern = r'^\d{4}$';

  static bool isValidPin(String pin) => RegExp(_pinPattern).hasMatch(pin);

  static String generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64UrlEncode(bytes);
  }

  static String hashPin({required String pin, required String salt}) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }

  static bool verifyPin({
    required String pin,
    required String salt,
    required String expectedHash,
  }) {
    if (!isValidPin(pin)) return false;
    final actual = hashPin(pin: pin, salt: salt);
    return _secureCompare(actual, expectedHash);
  }

  static bool _secureCompare(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
