import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DriveFile.fromJson', () {
    test('parses the server fields', () {
      final f = DriveFile.fromJson({
        'id': 'f1',
        'title': 'Sharma Traders GST certificate',
        'category': 'certificate',
        'summary': 'GST registration',
        'mime_type': 'application/pdf',
        'file_size': 245760,
        'doc_date': '2026-11-02',
        'created_at': '2026-12-01T10:00:00.000Z',
      });
      expect(f.id, 'f1');
      expect(f.fileSize, 245760);
      expect(f.isPdf, isTrue);
      expect(f.docDate, DateTime(2026, 11, 2));
      expect(f.createdAt.toUtc(), DateTime.utc(2026, 12, 1, 10));
    });

    test('tolerates missing optional fields', () {
      final f = DriveFile.fromJson({
        'id': 'f2',
        'title': 'File from WhatsApp',
        'mime_type': 'image/jpeg',
        'file_size': '12',
        'created_at': '2026-12-01T10:00:00.000Z',
      });
      expect(f.category, 'other');
      expect(f.summary, '');
      expect(f.docDate, isNull);
      expect(f.fileSize, 12);
      expect(f.isImage, isTrue);
    });
  });

  test('DriveUsage.fromJson and label', () {
    final u = DriveUsage.fromJson({
      'used_bytes': 524288000,
      'quota_bytes': 2147483648,
      'free_bytes': 1623195648,
      'file_count': 14,
      'percent': 24,
      'near_limit': false,
    });
    expect(u.files, 14);
    expect(u.label, '500.0 MB of 2.00 GB used');
    expect(u.fraction, closeTo(0.244, 0.001));
  });

  test('DriveMe and DriveMember parse', () {
    final me = DriveMe.fromJson({
      'licensed': true,
      'has_access': false,
      'is_owner': false,
    });
    expect(me.licensed, isTrue);
    expect(me.hasAccess, isFalse);
    expect(me.readOnly, isFalse);
    expect(me.readOnlyUntil, isNull);
    final ro = DriveMe.fromJson({
      'licensed': false,
      'has_access': true,
      'is_owner': true,
      'read_only': true,
      'read_only_until': '2027-01-18T00:00:00.000Z',
    });
    expect(ro.readOnly, isTrue);
    expect(ro.canWrite, isFalse);
    expect(ro.readOnlyUntil?.toUtc(), DateTime.utc(2027, 1, 18));
    final m = DriveMember.fromJson({
      'account_id': 'a1',
      'name': '',
      'phone': '+919800000001',
      'role': 'staff',
      'has_access': true,
    });
    expect(m.displayName, '+919800000001');
    expect(m.hasAccess, isTrue);
  });

  test('formatDriveBytes matches the server', () {
    expect(formatDriveBytes(512), '512 B');
    expect(formatDriveBytes(2048), '2.0 KB');
    expect(formatDriveBytes(5 * 1024 * 1024), '5.0 MB');
    expect(formatDriveBytes(2147483648), '2.00 GB');
  });
}
