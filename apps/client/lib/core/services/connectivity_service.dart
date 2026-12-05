import 'dart:io';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Network connectivity monitoring.
class ConnectivityService {
  ConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      _connectivity.onConnectivityChanged;

  /// Whether the app can reach the network. The system's own status can
  /// briefly say "none" while the network works (macOS after sleep or a
  /// network switch), so a "none" is checked against a real lookup of the
  /// API host before the app calls itself offline.
  Future<bool> get isConnected async {
    final result = await _connectivity.checkConnectivity();
    if (!result.contains(ConnectivityResult.none)) return true;
    return canReachApi();
  }

  /// True when the API host's name resolves, which needs a working network.
  static Future<bool> canReachApi() async {
    if (kIsWeb) return false;
    try {
      final host = Uri.parse(AppConfig.apiBaseUrl).host;
      if (host.isEmpty) return false;
      final found = await InternetAddress.lookup(
        host,
      ).timeout(const Duration(seconds: 3));
      return found.isNotEmpty && found.first.rawAddress.isNotEmpty;
    } on Object {
      return false;
    }
  }
}
