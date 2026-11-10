import 'package:billing_baba/features/backup/application/auto_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

void main() {
  group('AutoBackupStatus.caption', () {
    test('formats last success', () {
      final status = AutoBackupStatus(
        lastSuccess: DateTime.utc(2026, 11, 10, 5, 0),
        lastError: null,
      );
      final caption = status.caption(
        formatter: DateFormat('dd MMM, hh:mm a'),
      );
      expect(caption, startsWith('Last backup:'));
    });

    test('shows error over last success', () {
      const status = AutoBackupStatus(
        lastSuccess: null,
        lastError: 'Disk full',
      );
      expect(status.caption(), 'Disk full');
    });
  });
}
