/// Billing Baba Drive: files kept for the business (see the server's
/// `/api/v1/drive` endpoints). Sizes are bytes.
library;

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

DateTime? _date(Object? v) {
  if (v is! String || v.isEmpty) return null;
  final d = DateTime.tryParse(v);
  if (d == null) return null;
  // A plain calendar date ("2026-11-02") stays a local date.
  return v.length == 10 ? DateTime(d.year, d.month, d.day) : d.toLocal();
}

/// Same wording as the server and WhatsApp (`formatBytes`).
String formatDriveBytes(int bytes) {
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  if (bytes < kb) return '$bytes B';
  if (bytes < mb) return '${(bytes / kb).toStringAsFixed(1)} KB';
  if (bytes < gb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  return '${(bytes / gb).toStringAsFixed(2)} GB';
}

class DriveFile {
  const DriveFile({
    required this.id,
    required this.title,
    required this.category,
    required this.summary,
    required this.mimeType,
    required this.fileSize,
    required this.docDate,
    required this.createdAt,
  });

  factory DriveFile.fromJson(Map<String, dynamic> json) => DriveFile(
    id: '${json['id']}',
    title: (json['title'] as String?)?.trim().isNotEmpty == true
        ? (json['title'] as String).trim()
        : 'Untitled file',
    category: (json['category'] as String?)?.trim().isNotEmpty == true
        ? (json['category'] as String).trim()
        : 'other',
    summary: (json['summary'] as String?) ?? '',
    mimeType: (json['mime_type'] as String?) ?? 'application/octet-stream',
    fileSize: _int(json['file_size']),
    docDate: _date(json['doc_date']),
    createdAt: _date(json['created_at']) ?? DateTime.now(),
  );

  final String id;
  final String title;
  final String category;
  final String summary;
  final String mimeType;
  final int fileSize;
  final DateTime? docDate;
  final DateTime createdAt;

  bool get isPdf => mimeType == 'application/pdf';
  bool get isImage => mimeType.startsWith('image/');
  bool get isVideo => mimeType.startsWith('video/');
}

class DriveUsage {
  const DriveUsage({
    required this.usedBytes,
    required this.quotaBytes,
    required this.freeBytes,
    required this.files,
    required this.percent,
    required this.nearLimit,
  });

  factory DriveUsage.fromJson(Map<String, dynamic> json) => DriveUsage(
    usedBytes: _int(json['used_bytes']),
    quotaBytes: _int(json['quota_bytes']),
    freeBytes: _int(json['free_bytes']),
    files: _int(json['file_count']),
    percent: _int(json['percent']),
    nearLimit: json['near_limit'] == true,
  );

  final int usedBytes;
  final int quotaBytes;
  final int freeBytes;
  final int files;
  final int percent;
  final bool nearLimit;

  String get label =>
      '${formatDriveBytes(usedBytes)} of ${formatDriveBytes(quotaBytes)} used';

  double get fraction =>
      quotaBytes <= 0 ? 0 : (usedBytes / quotaBytes).clamp(0, 1).toDouble();
}

/// What this person may do with the business's Drive.
class DriveMe {
  const DriveMe({
    required this.licensed,
    required this.hasAccess,
    required this.isOwner,
    this.readOnly = false,
    this.readOnlyUntil,
  });

  factory DriveMe.fromJson(Map<String, dynamic> json) => DriveMe(
    licensed: json['licensed'] == true,
    hasAccess: json['has_access'] == true,
    isOwner: json['is_owner'] == true,
    readOnly: json['read_only'] == true,
    readOnlyUntil: DateTime.tryParse(
      json['read_only_until'] as String? ?? '',
    )?.toLocal(),
  );

  final bool licensed;
  final bool hasAccess;
  final bool isOwner;

  /// The plan has ended: files can be viewed until [readOnlyUntil], nothing more.
  final bool readOnly;
  final DateTime? readOnlyUntil;

  /// Upload, share, delete and managing access need an active plan.
  bool get canWrite => licensed;
}

/// A member of the business, as the owner sees it when managing access.
class DriveMember {
  const DriveMember({
    required this.accountId,
    required this.name,
    required this.phone,
    required this.role,
    required this.hasAccess,
  });

  factory DriveMember.fromJson(Map<String, dynamic> json) => DriveMember(
    accountId: '${json['account_id']}',
    name: (json['name'] as String?) ?? '',
    phone: (json['phone'] as String?) ?? '',
    role: (json['role'] as String?) ?? 'staff',
    hasAccess: json['has_access'] == true,
  );

  final String accountId;
  final String name;
  final String phone;
  final String role;
  final bool hasAccess;

  String get displayName => name.trim().isNotEmpty ? name.trim() : phone;

  DriveMember copyWith({bool? hasAccess}) => DriveMember(
    accountId: accountId,
    name: name,
    phone: phone,
    role: role,
    hasAccess: hasAccess ?? this.hasAccess,
  );
}
