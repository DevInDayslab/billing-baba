import 'dart:async';
import 'dart:io';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/application/drive_providers.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:billing_baba/features/drive/presentation/drive_access_sheet.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_dialog.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:billing_baba/shared/widgets/offline_required_notice.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Billing Baba Drive: the business's documents (from WhatsApp or uploaded here).
class DrivePage extends ConsumerWidget {
  const DrivePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDesktop = AppPlatform.current.isDesktop;
    final me = ref.watch(driveMeProvider);

    final body = me.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _Message(
        icon: LucideIcons.cloudOff,
        title: error is DriveException
            ? error.message
            : 'Could not open Drive. Check your connection.',
        action: OutlinedButton(
          onPressed: () => ref.invalidate(driveMeProvider),
          child: const Text('Try again'),
        ),
      ),
      data: (me) {
        if (!me.licensed && !me.readOnly) {
          return _Message(
            icon: LucideIcons.lock,
            title: 'Billing Baba Drive is available on paid plans',
            subtitle:
                'Keep bills, certificates and documents safe in one place, '
                'with 2 GB for your business. Files you send on WhatsApp appear here too.',
            action: FilledButton(
              onPressed: () =>
                  showSubscriptionRequiredDialog(context, ref: ref),
              child: const Text('Upgrade'),
            ),
          );
        }
        if (!me.hasAccess) {
          return const _Message(
            icon: LucideIcons.shieldOff,
            title: 'Ask the business owner for Drive access',
            subtitle:
                'The owner can turn on Drive for you from the Drive screen (Manage access).',
          );
        }
        return _DriveContent(me: me, isDesktop: isDesktop);
      },
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isDesktop
          ? null
          : const MobileAppBar(
              title: 'Drive',
              showBackButton: true,
              showBusinessHeader: false,
              showNotification: false,
              showSettings: false,
            ),
      body: OfflineRequiredNotice(feature: 'Drive', child: body),
    );
  }
}

class _DriveContent extends ConsumerStatefulWidget {
  const _DriveContent({required this.me, required this.isDesktop});

  final DriveMe me;
  final bool isDesktop;

  @override
  ConsumerState<_DriveContent> createState() => _DriveContentState();
}

class _DriveContentState extends ConsumerState<_DriveContent> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  String? _category;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _query = text.trim());
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Shows the upgrade pop-up for a lapsed plan, otherwise the message.
  Future<void> _fail(Object error) async {
    if (error is DriveException && error.isLicenseRequired) {
      await showSubscriptionRequiredDialog(context, ref: ref);
      refreshDrive(ref);
      return;
    }
    if (error is DriveException && error.isAccessDenied) refreshDrive(ref);
    _toast(error is DriveException ? error.message : 'Something went wrong.');
  }

  Future<void> _upload() async {
    final picked = await FilePicker.pickFiles();
    final file = picked.singleOrNull;
    if (file?.path == null || !mounted) return;
    final progress = ValueNotifier<double>(0);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _UploadDialog(name: file!.name, progress: progress),
      ),
    );
    try {
      final api = await ref.read(driveApiProvider.future);
      final saved = await api.upload(
        path: file!.path!,
        name: file.name,
        mimeType: driveMimeType(file.name),
        onProgress: (sent, total) {
          if (total > 0) progress.value = sent / total;
        },
      );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      _toast('Saved to Drive: ${saved.title}');
      refreshDrive(ref);
    } on Object catch (error) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await _fail(error);
    } finally {
      progress.dispose();
    }
  }

  Future<void> _open(DriveFile file) async {
    try {
      final api = await ref.read(driveApiProvider.future);
      final url = await api.downloadUrl(file.id);
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) _toast('Could not open the file.');
    } on Object catch (error) {
      await _fail(error);
    }
  }

  Future<void> _share(DriveFile file) async {
    try {
      final api = await ref.read(driveApiProvider.future);
      final url = await api.downloadUrl(file.id);
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}${Platform.pathSeparator}${driveFileName(file)}';
      await Dio().download(url, path);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path, mimeType: file.mimeType)]),
      );
    } on Object catch (error) {
      await _fail(error);
    }
  }

  Future<void> _delete(DriveFile file) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this file?'),
        content: Text(
          '"${file.title}" will be removed from Drive for everyone in the business.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      final api = await ref.read(driveApiProvider.future);
      await api.delete(file.id);
      _toast('Deleted ${file.title}');
      refreshDrive(ref);
    } on Object catch (error) {
      await _fail(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usage = ref.watch(driveUsageProvider);
    final files = ref.watch(driveFilesProvider(_query));
    final pad = widget.isDesktop ? AppSpacing.xxl : AppSpacing.lg;

    return RefreshIndicator(
      onRefresh: () async {
        refreshDrive(ref);
        await ref.read(driveFilesProvider(_query).future);
      },
      child: ListView(
        padding: EdgeInsets.all(pad),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.isDesktop) ...[
                    const Text(
                      'Drive',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (widget.me.isOwner && widget.me.canWrite)
                        OutlinedButton.icon(
                          onPressed: () => showDriveAccessSheet(context),
                          icon: const Icon(LucideIcons.users, size: 18),
                          label: const Text('Manage access'),
                        ),
                      if (widget.me.canWrite)
                        FilledButton.icon(
                          onPressed: _upload,
                          icon: const Icon(LucideIcons.upload, size: 18),
                          label: const Text('Upload'),
                        ),
                    ],
                  ),
                  if (!widget.me.canWrite) ...[
                    const SizedBox(height: AppSpacing.md),
                    _ReadOnlyBanner(until: widget.me.readOnlyUntil),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  usage.maybeWhen(
                    data: (u) => _UsageBar(usage: u),
                    orElse: () => const SizedBox(height: 40),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: _search,
                    onChanged: _onSearch,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(LucideIcons.search, size: 18),
                      hintText: 'Search by name or by what is inside',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  files.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(AppSpacing.xxl),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, _) => _Message(
                      icon: LucideIcons.cloudOff,
                      title: error is DriveException
                          ? error.message
                          : 'Could not load files.',
                    ),
                    data: (list) => _FileList(
                      files: list,
                      category: _category,
                      searching: _query.isNotEmpty,
                      onCategory: (c) => setState(() => _category = c),
                      onOpen: _open,
                      onShare: widget.me.canWrite ? _share : null,
                      onDelete: widget.me.canWrite ? _delete : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown while the plan has ended but files can still be viewed.
class _ReadOnlyBanner extends ConsumerWidget {
  const _ReadOnlyBanner({required this.until});

  final DateTime? until;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final date = until == null ? null : DateFormat('d MMM yyyy').format(until!);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.eye, color: AppColors.warning, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              date == null
                  ? 'Your plan has ended. Drive is view-only. '
                        'Renew to upload, share or delete files.'
                  : 'Your plan has ended. Drive is view-only until $date. '
                        'Renew to upload, share or delete files.',
              style: const TextStyle(color: AppColors.textPrimary),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton(
            onPressed: () => showSubscriptionRequiredDialog(context, ref: ref),
            child: const Text('Renew'),
          ),
        ],
      ),
    );
  }
}

class _UsageBar extends StatelessWidget {
  const _UsageBar({required this.usage});

  final DriveUsage usage;

  @override
  Widget build(BuildContext context) {
    final color = usage.nearLimit ? AppColors.warning : AppColors.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                usage.label,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Text(
              '${usage.files} ${usage.files == 1 ? 'file' : 'files'}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: usage.fraction,
            minHeight: 8,
            color: color,
            backgroundColor: AppColors.divider,
          ),
        ),
        if (usage.nearLimit)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'Your Drive is almost full. Delete files you no longer need.',
              style: TextStyle(color: AppColors.warning, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

class _FileList extends StatelessWidget {
  const _FileList({
    required this.files,
    required this.category,
    required this.searching,
    required this.onCategory,
    required this.onOpen,
    required this.onShare,
    required this.onDelete,
  });

  final List<DriveFile> files;
  final String? category;
  final bool searching;
  final ValueChanged<String?> onCategory;
  final ValueChanged<DriveFile> onOpen;

  /// Null hides the action (view-only Drive).
  final ValueChanged<DriveFile>? onShare;
  final ValueChanged<DriveFile>? onDelete;

  @override
  Widget build(BuildContext context) {
    if (files.isEmpty) {
      return _Message(
        icon: LucideIcons.folderOpen,
        title: searching ? 'No files match your search' : 'Your Drive is empty',
        subtitle: searching
            ? null
            : 'Upload a file here, or send a document to Billing Baba on WhatsApp.',
      );
    }
    final categories = {for (final f in files) f.category}.toList()..sort();
    final visible = category == null
        ? files
        : files.where((f) => f.category == category).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (categories.length > 1)
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: category == null,
                onSelected: (_) => onCategory(null),
              ),
              for (final c in categories)
                ChoiceChip(
                  label: Text(_label(c)),
                  selected: category == c,
                  onSelected: (on) => onCategory(on ? c : null),
                ),
            ],
          ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          margin: EdgeInsets.zero,
          color: AppColors.surface,
          child: Column(
            children: [
              for (final f in visible)
                _FileTile(
                  file: f,
                  onOpen: () => onOpen(f),
                  onShare: onShare == null ? null : () => onShare!(f),
                  onDelete: onDelete == null ? null : () => onDelete!(f),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String _label(String c) => c.isEmpty
      ? c
      : '${c[0].toUpperCase()}${c.substring(1).replaceAll('_', ' ')}';
}

class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.file,
    required this.onOpen,
    this.onShare,
    this.onDelete,
  });

  final DriveFile file;
  final VoidCallback onOpen;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat(
      'd MMM yyyy',
    ).format(file.docDate ?? file.createdAt);
    final icon = file.isPdf
        ? LucideIcons.fileText
        : file.isImage
        ? LucideIcons.image
        : file.isVideo
        ? LucideIcons.video
        : LucideIcons.file;
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(file.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${_FileList._label(file.category)} · ${formatDriveBytes(file.fileSize)} · $date',
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
      ),
      onTap: onOpen,
      trailing: PopupMenuButton<String>(
        tooltip: 'File actions',
        onSelected: (v) {
          switch (v) {
            case 'open':
              onOpen();
            case 'share':
              onShare?.call();
            case 'delete':
              onDelete?.call();
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'open', child: Text('Open')),
          if (onShare != null)
            const PopupMenuItem(value: 'share', child: Text('Share')),
          if (onDelete != null)
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    );
  }
}

class _UploadDialog extends StatelessWidget {
  const _UploadDialog({required this.name, required this.progress});

  final String name;
  final ValueNotifier<double> progress;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Uploading'),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (_, value, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: AppSpacing.md),
            LinearProgressIndicator(value: value > 0 ? value : null),
            const SizedBox(height: AppSpacing.xs),
            Text('${(value * 100).round()}%'),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: AppColors.textSecondary),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: AppSpacing.lg),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A file name for sharing: the title plus the right extension.
String driveFileName(DriveFile file) {
  final safe = file.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
  final ext = _extensions.entries
      .firstWhere(
        (e) => e.value == file.mimeType,
        orElse: () => const MapEntry('', ''),
      )
      .key;
  final base = safe.isEmpty ? 'file' : safe;
  return ext.isEmpty || base.toLowerCase().endsWith('.$ext')
      ? base
      : '$base.$ext';
}

/// MIME type from a file name (the server reads PDFs and images; others are stored as they are).
String driveMimeType(String name) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  return _extensions[ext] ?? 'application/octet-stream';
}

const _extensions = <String, String>{
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'heic': 'image/heic',
  'gif': 'image/gif',
  'txt': 'text/plain',
  'csv': 'text/csv',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx':
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'zip': 'application/zip',
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
  'mp3': 'audio/mpeg',
  'ogg': 'audio/ogg',
};
