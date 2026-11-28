import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('collaboration UI does not auto-call shareViaWhatsApp', () {
    final repoRoot = Directory.current.path;
    final clientLib = p.join(repoRoot, 'lib', 'features', 'collaboration');
    final files = [
      p.join(
        clientLib,
        'presentation',
        'desktop',
        'widgets',
        'member_form_dialog.dart',
      ),
      p.join(
        clientLib,
        'presentation',
        'desktop',
        'widgets',
        'collaboration_members_section.dart',
      ),
    ];

    for (final file in files) {
      final content = File(file).readAsStringSync();
      expect(
        content.contains('shareViaWhatsApp'),
        isFalse,
        reason: '$file must not auto-invoke shareViaWhatsApp',
      );
    }
  });

  test('CollaborationSimulator source has no shareWhatsApp', () {
    final file = File(
      p.join(
        Directory.current.path,
        'lib',
        'features',
        'collaboration',
        'application',
        'collaboration_simulator.dart',
      ),
    );
    expect(file.readAsStringSync().contains('shareWhatsApp'), isFalse);
  });

  test('CollaborationService source has no shareViaWhatsApp', () {
    final file = File(
      p.join(
        Directory.current.path,
        'lib',
        'features',
        'collaboration',
        'application',
        'collaboration_service.dart',
      ),
    );
    expect(file.readAsStringSync().contains('shareViaWhatsApp'), isFalse);
  });
}
