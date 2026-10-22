import 'package:flutter/material.dart';

/// Root [BillingScaffoldMessenger] for app-wide feedback (desktop → top-right toasts).
final rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>(
  debugLabel: 'rootScaffoldMessenger',
);
