import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Asks for a name. Null when cancelled or left empty.
Future<String?> askDriveName(
  BuildContext context, {
  required String title,
  required String initial,
  required String confirm,
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) =>
        _NameDialog(title: title, initial: initial, confirm: confirm),
  );
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initial,
    required this.confirm,
  });

  final String title;
  final String initial;
  final String confirm;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, _text.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: TextField(
          key: const ValueKey('drive-name'),
          controller: _text,
          autofocus: true,
          maxLength: 120,
          onSubmitted: (_) => _done(),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            counterText: '',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _done, child: Text(widget.confirm)),
      ],
    );
  }
}

/// A yes/no question before something that cannot be undone.
Future<bool> confirmDrive(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return yes ?? false;
}

/// Where to move [moving]. The record's `folderId` is null for My Drive; the
/// whole result is null when cancelled.
Future<({String? folderId})?> pickDriveFolder(
  BuildContext context, {
  required DriveLibrary library,
  required List<DriveItem> moving,
}) {
  final targets = {for (final f in library.moveTargets(moving)) f.id};
  final rows = <({DriveFolder folder, int depth})>[];
  void walk(String? parentId, int depth) {
    final folders = [
      for (final item in library.children(parentId))
        if (item is DriveFolderItem && targets.contains(item.id)) item.folder,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    for (final folder in folders) {
      rows.add((folder: folder, depth: depth));
      walk(folder.id, depth + 1);
    }
  }

  walk(null, 1);
  return showDialog<({String? folderId})>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        moving.length == 1
            ? 'Move "${moving.single.name}"'
            : 'Move ${moving.length} items',
      ),
      content: SizedBox(
        width: 360,
        height: 320,
        child: ListView(
          children: [
            ListTile(
              dense: true,
              leading: const Icon(LucideIcons.hardDrive, size: 18),
              title: const Text('My Drive'),
              onTap: () => Navigator.pop(ctx, (folderId: null)),
            ),
            for (final row in rows)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.only(
                  left: AppSpacing.lg * (row.depth + 1),
                  right: AppSpacing.lg,
                ),
                leading: Icon(
                  Icons.folder_rounded,
                  size: 20,
                  color: driveFolderColour(row.folder.color),
                ),
                title: Text(row.folder.name),
                onTap: () => Navigator.pop(ctx, (folderId: row.folder.id)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
}

const _folderColours = [
  '#D32F2F',
  '#EF6C00',
  '#F9A825',
  '#2E7D32',
  '#00838F',
  '#1565C0',
  '#6338E0',
  '#AD1457',
];

Color driveFolderColour(String? hex) {
  final value = hex == null
      ? null
      : int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return value == null ? AppColors.textSecondary : Color(0xFF000000 | value);
}

/// The record's `color` is null for the default; the result is null when
/// cancelled.
Future<({String? color})?> pickDriveColour(BuildContext context) {
  return showDialog<({String? color})>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Folder colour'),
      content: SizedBox(
        width: 300,
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final hex in _folderColours)
              IconButton(
                tooltip: hex,
                onPressed: () => Navigator.pop(ctx, (color: hex)),
                icon: Icon(
                  Icons.folder_rounded,
                  size: 32,
                  color: driveFolderColour(hex),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, (color: null)),
          child: const Text('Default'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
}

String _category(String c) => c.isEmpty
    ? c
    : '${c[0].toUpperCase()}${c.substring(1).replaceAll('_', ' ')}';

/// Everything known about one file or folder.
class DriveDetails extends StatelessWidget {
  const DriveDetails({required this.item, required this.library, super.key});

  final DriveItem item;
  final DriveLibrary library;

  @override
  Widget build(BuildContext context) {
    final when = DateFormat('d MMM yyyy, h:mm a');
    final location = [
      'My Drive',
      for (final f in library.path(item.parentId)) f.name,
    ].join(' / ');
    final rows = <(String, String)>[
      switch (item) {
        DriveFolderItem() => ('Type', 'Folder'),
        DriveFileItem(:final file) => ('Type', file.mimeType),
      },
      if (item case DriveFileItem(:final file))
        ('Category', _category(file.category)),
      ('Size', formatDriveBytes(item.size)),
      ('Location', location),
      switch (item) {
        DriveFolderItem(:final folder) => (
          'Created',
          when.format(folder.createdAt),
        ),
        DriveFileItem(:final file) => ('Created', when.format(file.createdAt)),
      },
      ('Modified', when.format(item.updatedAt)),
      if (item case DriveFileItem(:final file) when file.summary.isNotEmpty)
        ('Summary', file.summary),
    ];
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(
          item.name,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        for (final (label, value) in rows) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          Text(value),
        ],
      ],
    );
  }
}
