import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Salted SHA-256 for 4-digit device PINs (never store plain text).
abstract final class AppPasscodeCrypto {
  static const pinPattern = r'^\d{4}$';

  static String generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64Url.encode(bytes);
  }

  static String hashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }

  static bool verifyPin({
    required String pin,
    required String salt,
    required String storedHash,
  }) {
    if (!RegExp(pinPattern).hasMatch(pin)) return false;
    return hashPin(pin, salt) == storedHash;
  }
}
