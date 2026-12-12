import 'dart:async';
import 'dart:io';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/application/drive_actions.dart';
import 'package:billing_baba/features/drive/application/drive_providers.dart';
import 'package:billing_baba/features/drive/application/drive_upload_queue.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/data/drive_zip.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:billing_baba/features/drive/domain/drive_selection.dart';
import 'package:billing_baba/features/drive/presentation/drive_access_sheet.dart';
import 'package:billing_baba/features/drive/presentation/drive_dialogs.dart';
import 'package:billing_baba/features/drive/presentation/drive_drop_zone.dart';
import 'package:billing_baba/features/drive/presentation/drive_item_menu.dart';
import 'package:billing_baba/features/drive/presentation/drive_items_view.dart';
import 'package:billing_baba/features/drive/presentation/drive_preview.dart';
import 'package:billing_baba/features/drive/presentation/drive_rail.dart';
import 'package:billing_baba/features/drive/presentation/drive_upload_panel.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_dialog.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const _gridKey = 'drive_grid_view';
const _railKey = 'drive_sidebar_hidden';

enum _Since {
  any('Modified', null),
  today('Today', 0),
  week('Last 7 days', 7),
  month('Last 30 days', 30),
  year('This year', -1);

  const _Since(this.label, this.days);

  final String label;
  final int? days;

  DateTime? from(DateTime now) => switch (days) {
    null => null,
    -1 => DateTime(now.year),
    final d => DateTime(now.year, now.month, now.day - d),
  };
}

enum _NewAction { folder, files, uploadFolder }

/// The file manager: views, folders, selection and every action on them.
class DriveBrowser extends ConsumerStatefulWidget {
  const DriveBrowser({required this.me, super.key});

  final DriveMe me;

  @override
  ConsumerState<DriveBrowser> createState() => _DriveBrowserState();
}

class _DriveBrowserState extends ConsumerState<DriveBrowser> {
  final _search = TextEditingController();
  final _focus = FocusNode(debugLabel: 'drive-items');
  Timer? _debounce;
  String _query = '';
  DriveView _view = DriveView.myDrive;
  String? _folderId;
  DriveSort _sort = DriveSort.name;
  bool _ascending = true;
  DriveType? _type;
  _Since _since = _Since.any;
  bool _grid = false;
  bool _details = false;
  bool _railHidden = false;
  DriveSelection _selection = const DriveSelection();
  String? _lastTapId;

  /// Running while a second click still counts as a double click. A timer, not
  /// the wall clock, so a slow frame between the clicks does not break it.
  Timer? _doubleTap;

  /// Set on every build; what the person can currently see.
  DriveLibrary _library = DriveLibrary(const [], const []);
  List<DriveItem> _items = const [];
  bool _touch = false;

  /// Replaced when the business changes, so [build] keeps it current.
  late DriveUploadQueue _queue = ref.read(driveUploadQueueProvider);
  int _finishedUploads = 0;

  bool get _canWrite => widget.me.canWrite;
  bool get _inTrash => _view == DriveView.trash;

  /// Where new folders and uploads go.
  String? get _target => _view == DriveView.myDrive ? _folderId : null;

  List<DriveItem> get _selected => [
    for (final i in _items)
      if (_selection.ids.contains(i.id)) i,
  ];

  @override
  void initState() {
    super.initState();
    _queue.addListener(_onUploads);
    _finishedUploads = _countFinished();
    unawaited(
      SharedPreferences.getInstance().then((prefs) {
        if (!mounted) return;
        setState(() {
          _grid = prefs.getBool(_gridKey) ?? false;
          _railHidden = prefs.getBool(_railKey) ?? false;
        });
      }),
    );
  }

  @override
  void dispose() {
    _queue.removeListener(_onUploads);
    _debounce?.cancel();
    _doubleTap?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  int _countFinished() => _queue.jobs
      .where(
        (j) => j.status == UploadStatus.done || j.status == UploadStatus.failed,
      )
      .length;

  void _onUploads() {
    final finished = _countFinished();
    final more = finished > _finishedUploads;
    _finishedUploads = finished;
    if (!more || !mounted) return;
    final lapsed = _queue.jobs.any((j) => j.errorCode == 'LICENSE_REQUIRED');
    refreshDrive(ref);
    if (lapsed && !_queue.busy) {
      unawaited(showSubscriptionRequiredDialog(context, ref: ref));
    }
  }

  void _toast(String message, {VoidCallback? onUndo}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          persist: false,
          action: onUndo == null
              ? null
              : SnackBarAction(label: 'Undo', onPressed: onUndo),
        ),
      );
  }

  /// Shows the upgrade pop-up for a lapsed plan, otherwise the message.
  Future<void> _fail(Object error) async {
    if (!mounted) return;
    if (error is DriveException && error.isLicenseRequired) {
      await showSubscriptionRequiredDialog(context, ref: ref);
      return;
    }
    _toast(error is DriveException ? error.message : 'Something went wrong.');
    _reloadIfGone(error);
  }

  /// Something removed elsewhere should leave the screen too.
  void _reloadIfGone(Object error) {
    if (error is DriveException && error.code == 'NOT_FOUND' && mounted) {
      refreshDrive(ref);
    }
  }

  /// Runs a change, then reloads so the screen matches the server.
  Future<bool> _change(Future<void> Function(DriveActions actions) work) async {
    var ok = true;
    try {
      final api = await ref.read(driveApiProvider.future);
      await work(DriveActions(api));
    } on Object catch (error) {
      ok = false;
      await _fail(error);
    }
    if (mounted) refreshDrive(ref);
    return ok;
  }

  // ----- Navigation and selection -----

  void _go(DriveView view, [String? folderId]) {
    setState(() {
      _view = view;
      _folderId = folderId;
      _selection = const DriveSelection();
      _query = '';
      _search.clear();
    });
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() {
        _query = text.trim();
        _selection = const DriveSelection();
      });
    });
  }

  List<String> get _visibleIds => [for (final i in _items) i.id];

  void _select(DriveItem item, {bool ctrl = false, bool shift = false}) {
    setState(() {
      _selection = _selection.tap(
        item.id,
        _visibleIds,
        ctrl: ctrl,
        shift: shift,
      );
    });
    _focus.requestFocus();
  }

  void _onTap(DriveItem item) {
    if (_touch) {
      if (_selection.ids.isEmpty) {
        _activate(item);
      } else {
        _select(item, ctrl: true);
      }
      return;
    }
    final keys = HardwareKeyboard.instance;
    final ctrl = keys.isControlPressed || keys.isMetaPressed;
    final shift = keys.isShiftPressed;
    final again =
        !ctrl &&
        !shift &&
        _lastTapId == item.id &&
        (_doubleTap?.isActive ?? false);
    _lastTapId = again ? null : item.id;
    _doubleTap?.cancel();
    _doubleTap = again ? null : Timer(kDoubleTapTimeout, () {});
    if (again) {
      _activate(item);
    } else {
      _select(item, ctrl: ctrl, shift: shift);
    }
  }

  void _activate(DriveItem item) {
    if (_inTrash) {
      _toast('Restore this to open it.');
      return;
    }
    switch (item) {
      case DriveFolderItem():
        _go(DriveView.myDrive, item.id);
      case DriveFileItem(:final file):
        if (file.isPdf || file.isImage) {
          unawaited(_preview(file));
        } else {
          unawaited(_openOutside(file));
        }
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keys = HardwareKeyboard.instance;
    final selected = _selected;
    if (key == LogicalKeyboardKey.keyA &&
        (keys.isControlPressed || keys.isMetaPressed)) {
      setState(() => _selection = _selection.all(_visibleIds));
    } else if (key == LogicalKeyboardKey.escape) {
      setState(() => _selection = const DriveSelection());
    } else if (key == LogicalKeyboardKey.enter && selected.length == 1) {
      _activate(selected.single);
    } else if (key == LogicalKeyboardKey.f2 &&
        selected.length == 1 &&
        _canWrite &&
        !_inTrash) {
      unawaited(_perform(DriveAction.rename, selected));
    } else if (key == LogicalKeyboardKey.delete &&
        selected.isNotEmpty &&
        _canWrite) {
      unawaited(
        _perform(
          _inTrash ? DriveAction.deleteForever : DriveAction.trash,
          selected,
        ),
      );
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _menu(DriveItem item, Offset? position) async {
    if (!_selection.ids.contains(item.id)) _select(item);
    final selected = _selected;
    final action = await showDriveMenu(
      context,
      actions: driveActionsFor(
        selected,
        canWrite: _canWrite,
        inTrash: _inTrash,
      ),
      starred: allStarred(selected),
      touch: _touch,
      position: position,
    );
    if (action != null && mounted) await _perform(action, selected);
  }

  // ----- Actions -----

  Future<void> _perform(DriveAction action, List<DriveItem> items) async {
    if (items.isEmpty) return;
    final first = items.first;
    final what = items.length == 1
        ? '"${first.name}"'
        : '${items.length} items';
    switch (action) {
      case DriveAction.open:
        if (first case DriveFileItem(:final file)) {
          await _openOutside(file);
        } else {
          _activate(first);
        }
      case DriveAction.preview:
        if (first case DriveFileItem(:final file)) await _preview(file);
      case DriveAction.rename:
        final name = await askDriveName(
          context,
          title: 'Rename',
          initial: first.name,
          confirm: 'Save',
        );
        if (name == null || name == first.name) break;
        await _change((a) => a.rename(first, name));
      case DriveAction.move:
        final to = await pickDriveFolder(
          context,
          library: _library,
          moving: items,
        );
        if (to != null) await _move(items, to.folderId);
      case DriveAction.copy:
        await _change((a) => a.copy(items));
      case DriveAction.star:
        final starred = !allStarred(items);
        await _change((a) => a.setStarred(items, starred: starred));
      case DriveAction.colour:
        if (first case DriveFolderItem(:final folder)) {
          final picked = await pickDriveColour(context);
          if (picked == null) break;
          await _change((a) => a.setColour(folder, picked.color));
        }
      case DriveAction.download:
        await _download(items);
      case DriveAction.share:
        if (first case DriveFileItem(:final file)) await _share(file);
      case DriveAction.details:
        await _showDetails(first);
      case DriveAction.trash:
        _selection = const DriveSelection();
        if (await _change((a) => a.trash(items))) {
          _toast(
            'Moved $what to Trash',
            onUndo: () => unawaited(_change((a) => a.restore(items))),
          );
        }
      case DriveAction.restore:
        _selection = const DriveSelection();
        if (await _change((a) => a.restore(items))) _toast('Restored $what');
      case DriveAction.deleteForever:
        final yes = await confirmDrive(
          context,
          title: 'Delete forever?',
          message: '$what will be deleted for good. This cannot be undone.',
          action: 'Delete forever',
        );
        if (!yes) break;
        _selection = const DriveSelection();
        await _change((a) => a.deleteForever(items));
    }
    if (mounted && !_touch) _focus.requestFocus();
  }

  Future<void> _move(List<DriveItem> items, String? folderId) async {
    final moving = [
      for (final i in items)
        if (i.parentId != folderId && i.id != folderId) i,
    ];
    if (moving.isEmpty) return;
    final allowed = {for (final f in _library.moveTargets(moving)) f.id};
    if (folderId != null && !allowed.contains(folderId)) {
      _toast('A folder cannot be moved into itself.');
      return;
    }
    _selection = const DriveSelection();
    if (await _change((a) => a.move(moving, folderId))) {
      _toast(
        moving.length == 1
            ? 'Moved "${moving.single.name}"'
            : 'Moved ${moving.length} items',
      );
    }
  }

  /// A dragged item takes the rest of the selection with it.
  List<DriveItem> _dragged(DriveItem item) =>
      _selection.ids.contains(item.id) ? _selected : [item];

  Future<void> _emptyTrash() async {
    final yes = await confirmDrive(
      context,
      title: 'Empty Trash?',
      message:
          'Everything in Trash will be deleted for good. This cannot be undone.',
      action: 'Empty Trash',
    );
    if (yes) await _change((a) => a.emptyTrash());
  }

  Future<void> _showDetails(DriveItem item) async {
    if (!_touch) {
      setState(() => _details = true);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: DriveDetails(item: item, library: _library),
      ),
    );
  }

  // ----- Opening, downloading and sharing -----

  Future<String> _url(DriveFile file) async =>
      (await ref.read(driveApiProvider.future)).downloadUrl(file.id);

  Future<String> _previewUrl(DriveFile file) async {
    try {
      return await _url(file);
    } on Object catch (error) {
      _reloadIfGone(error);
      rethrow;
    }
  }

  Future<void> _openOutside(DriveFile file) async {
    try {
      final ok = await launchUrl(
        Uri.parse(await _url(file)),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) _toast('Could not open the file.');
    } on Object catch (error) {
      await _fail(error);
    }
  }

  Future<void> _preview(DriveFile file) => showDrivePreview(
    context,
    files: [
      for (final item in _items)
        if (item is DriveFileItem && (item.file.isPdf || item.file.isImage))
          item.file,
    ],
    start: file,
    urlOf: _previewUrl,
    onDownload: (f) => unawaited(_download([DriveFileItem(f)])),
    onOpenOutside: (f) => unawaited(_openOutside(f)),
  );

  Future<void> _fetch(DriveFile file, String path) async {
    await Dio().download(await _url(file), path);
  }

  /// Desktop saves to Downloads as Google Drive does; phones use the share
  /// sheet. Folders arrive as a zip.
  Future<void> _download(List<DriveItem> items) async {
    final desktop = AppPlatform.current.isDesktop;
    try {
      final directory = desktop
          ? await getDownloadsDirectory() ??
                await getApplicationDocumentsDirectory()
          : await getTemporaryDirectory();
      final taken = {
        await for (final entry in directory.list())
          entry.uri.pathSegments
              .lastWhere((s) => s.isNotEmpty, orElse: () => '')
              .toLowerCase(),
      };
      _toast('Downloading…');
      final saved = <XFile>[];
      for (final item in items) {
        final wanted = switch (item) {
          DriveFolderItem() => '${safeDriveName(item.name)}.zip',
          DriveFileItem(:final file) => driveFileName(file),
        };
        final path =
            '${directory.path}${Platform.pathSeparator}'
            '${uniqueName(wanted, taken)}';
        switch (item) {
          case DriveFolderItem(:final folder):
            await buildZip(
              zipEntries(_library, folder),
              _fetch,
              target: path,
            );
            saved.add(XFile(path, mimeType: 'application/zip'));
          case DriveFileItem(:final file):
            await _fetch(file, path);
            saved.add(XFile(path, mimeType: file.mimeType));
        }
      }
      if (!desktop) {
        await SharePlus.instance.share(ShareParams(files: saved));
      } else {
        _toast(
          saved.length == 1
              ? 'Saved to Downloads'
              : 'Saved ${saved.length} files to Downloads',
        );
      }
    } on Object catch (error) {
      await _fail(error);
    }
  }

  Future<void> _share(DriveFile file) async {
    try {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}${Platform.pathSeparator}${driveFileName(file)}';
      await _fetch(file, path);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path, mimeType: file.mimeType)]),
      );
    } on Object catch (error) {
      await _fail(error);
    }
  }

  // ----- New folders and uploads -----

  Future<void> _upload(List<String> paths) async {
    final folderId = _target;
    final plan = await planUploads(paths);
    if (plan.isEmpty) {
      _toast('There are no files to upload.');
      return;
    }
    await _queue.add(plan, folderId: folderId);
  }

  Future<void> _new(_NewAction action) async {
    switch (action) {
      case _NewAction.folder:
        final parent = _target;
        final name = await askDriveName(
          context,
          title: 'New folder',
          initial: 'Untitled folder',
          confirm: 'Create',
        );
        if (name != null) await _change((a) => a.createFolder(name, parent));
      case _NewAction.files:
        final picked = await FilePicker.pickFiles();
        final paths = [for (final f in picked) ?f.path];
        if (paths.isNotEmpty) await _upload(paths);
      case _NewAction.uploadFolder:
        final path = await FilePicker.getDirectoryPath();
        if (path != null) await _upload([path]);
    }
  }

  static const _newEntries = [
    (
      action: _NewAction.folder,
      label: 'New folder',
      icon: LucideIcons.folderPlus,
    ),
    (
      action: _NewAction.files,
      label: 'Upload files',
      icon: LucideIcons.fileUp,
    ),
    (
      action: _NewAction.uploadFolder,
      label: 'Upload folder',
      icon: LucideIcons.folderUp,
    ),
  ];

  Widget _newButton({bool compact = false}) => PopupMenuButton<_NewAction>(
    tooltip: 'New',
    onSelected: (a) => unawaited(_new(a)),
    itemBuilder: (_) => [
      for (final e in _newEntries)
        PopupMenuItem(
          value: e.action,
          child: Row(
            children: [
              Icon(e.icon, size: 18),
              const SizedBox(width: AppSpacing.md),
              Text(e.label),
            ],
          ),
        ),
    ],
    child: Material(
      color: AppColors.primary,
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? AppSpacing.md : AppSpacing.xl,
          vertical: AppSpacing.md,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.plus, size: 18, color: Colors.white),
            if (!compact) ...const [
              SizedBox(width: AppSpacing.sm),
              Text(
                'New',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Future<void> _newSheet() async {
    final action = await showModalBottomSheet<_NewAction>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in _newEntries)
              // Phones do not give apps direct access to folders.
              if (e.action != _NewAction.uploadFolder)
                ListTile(
                  leading: Icon(e.icon),
                  title: Text(e.label),
                  onTap: () => Navigator.pop(ctx, e.action),
                ),
          ],
        ),
      ),
    );
    if (action != null) await _new(action);
  }

  // ----- Layout -----

  List<DriveItem> _viewItems(DriveLibrary library, List<DriveFile>? found) {
    final List<DriveItem> raw;
    if (_query.isNotEmpty) {
      final needle = _query.toLowerCase();
      raw = [
        for (final f in library.folders)
          if (f.trashedAt == null && f.name.toLowerCase().contains(needle))
            library.item(f),
        for (final f in found ?? const <DriveFile>[]) DriveFileItem(f),
      ];
    } else {
      raw = switch (_view) {
        DriveView.myDrive => library.children(_folderId),
        DriveView.recent => library.recent(),
        DriveView.starred => library.starred(),
        DriveView.trash => library.trash(),
      };
    }
    final recent = _view == DriveView.recent && _query.isEmpty;
    return arrange(
      raw,
      sort: recent ? DriveSort.modified : _sort,
      ascending: !recent && _ascending,
      type: _type,
      since: _since.from(DateTime.now()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(driveUploadQueueProvider);
    if (!identical(queue, _queue)) {
      _queue.removeListener(_onUploads);
      _queue = queue..addListener(_onUploads);
      _finishedUploads = _countFinished();
    }
    final tree = ref.watch(driveTreeProvider);
    final usage = ref.watch(driveUsageProvider).value;
    final search = _query.isEmpty
        ? null
        : ref.watch(driveFilesProvider(_query));

    return LayoutBuilder(
      builder: (context, constraints) {
        _touch = !AppPlatform.current.isDesktop || constraints.maxWidth < 800;
        final library = tree.value;
        if (library == null) {
          return tree.hasError
              ? DriveMessage(
                  icon: LucideIcons.cloudOff,
                  title: tree.error is DriveException
                      ? (tree.error! as DriveException).message
                      : 'Could not load files.',
                  action: OutlinedButton(
                    onPressed: () => refreshDrive(ref),
                    child: const Text('Try again'),
                  ),
                )
              : const Center(child: CircularProgressIndicator());
        }
        _library = library;
        // The open folder may have been deleted on another device.
        final open = library.folder(_folderId);
        if (_folderId != null && (open == null || open.trashedAt != null)) {
          _folderId = null;
        }
        _items = _viewItems(library, search?.value);
        return _touch
            ? _mobile(usage, search)
            : _desktop(usage, search, constraints.maxWidth);
      },
    );
  }

  Widget _desktop(
    DriveUsage? usage,
    AsyncValue<List<DriveFile>>? search,
    double width,
  ) {
    final selected = _selected;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DriveRail(
          view: _view,
          onView: _go,
          collapsed: _railHidden,
          onToggle: () {
            setState(() => _railHidden = !_railHidden);
            _remember(_railKey, _railHidden);
          },
          newButton: _canWrite ? _newButton(compact: _railHidden) : null,
          usage: usage,
          onDropToRoot: _canWrite
              ? (item) => unawaited(_move(_dragged(item), null))
              : null,
        ),
        Expanded(
          child: DriveDropZone(
            enabled: _canWrite && !_inTrash,
            onPaths: (paths) => unawaited(_upload(paths)),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _toolbar(),
                      _breadcrumbs(),
                      ..._banners(),
                      Expanded(child: _content(search)),
                    ],
                  ),
                ),
                Positioned(
                  right: AppSpacing.lg,
                  bottom: AppSpacing.lg,
                  child: DriveUploadPanel(queue: _queue),
                ),
              ],
            ),
          ),
        ),
        if (_details && width >= 1000)
          Container(
            width: 300,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(left: BorderSide(color: AppColors.divider)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: 'Close details',
                    icon: const Icon(LucideIcons.chevronRight),
                    onPressed: () => setState(() => _details = false),
                  ),
                ),
                Expanded(
                  child: selected.length == 1
                      ? DriveDetails(item: selected.single, library: _library)
                      : const DriveMessage(
                          icon: LucideIcons.info,
                          title: 'Select one item to see its details',
                        ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _mobile(DriveUsage? usage, AsyncValue<List<DriveFile>>? search) {
    final inFolder = _view == DriveView.myDrive && _folderId != null;
    return PopScope(
      canPop: _selection.ids.isEmpty && !inFolder,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selection.ids.isNotEmpty) {
          setState(() => _selection = const DriveSelection());
        } else {
          _go(DriveView.myDrive, _library.folder(_folderId)?.parentId);
        }
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: _searchField(),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      for (final entry in driveViews)
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: ChoiceChip(
                            key: ValueKey('drive-view-${entry.view.name}'),
                            label: Text(entry.label),
                            selected: _view == entry.view,
                            onSelected: (_) => _go(entry.view),
                          ),
                        ),
                    ],
                  ),
                ),
                _breadcrumbs(),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Row(children: _filters()),
                ),
                ..._banners(),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      refreshDrive(ref);
                      await ref.read(driveTreeProvider.future);
                    },
                    child: _content(search),
                  ),
                ),
                if (usage != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs,
                      96,
                      AppSpacing.md,
                    ),
                    child: DriveUsageBar(usage: usage),
                  ),
              ],
            ),
          ),
          if (_canWrite && !_inTrash)
            Positioned(
              right: AppSpacing.lg,
              bottom: AppSpacing.lg,
              child: FloatingActionButton(
                tooltip: 'New',
                onPressed: () => unawaited(_newSheet()),
                child: const Icon(LucideIcons.plus),
              ),
            ),
          Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: 88,
            child: DriveUploadPanel(queue: _queue),
          ),
        ],
      ),
    );
  }

  Widget _searchField() => TextField(
    controller: _search,
    onChanged: _onSearch,
    decoration: const InputDecoration(
      prefixIcon: Icon(LucideIcons.search, size: 18),
      hintText: 'Search by name or by what is inside',
      border: OutlineInputBorder(),
      isDense: true,
    ),
  );

  Widget _filter<T>({
    required Key key,
    required String label,
    required bool active,
    required List<PopupMenuEntry<T>> entries,
    required ValueChanged<T> onSelected,
  }) => Padding(
    padding: const EdgeInsets.only(right: AppSpacing.sm),
    child: PopupMenuButton<T>(
      key: key,
      tooltip: label,
      onSelected: onSelected,
      itemBuilder: (_) => entries,
      child: Chip(
        backgroundColor: active ? AppColors.tabActiveTint : AppColors.surface,
        // The app's chip style names no colour, which leaves text invisible.
        labelStyle: const TextStyle(color: AppColors.textPrimary),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            const SizedBox(width: AppSpacing.xs),
            const Icon(LucideIcons.chevronDown, size: 14),
          ],
        ),
      ),
    ),
  );

  List<Widget> _filters() => [
    // `other` stands for "any" because a menu cannot return null.
    _filter<Object>(
      key: const ValueKey('drive-type-filter'),
      label: _type?.label ?? 'Type',
      active: _type != null,
      entries: [
        const PopupMenuItem(value: 'any', child: Text('Any type')),
        for (final t in DriveType.values)
          PopupMenuItem(value: t, child: Text(t.label)),
      ],
      onSelected: (v) => setState(() {
        _type = v is DriveType ? v : null;
        _selection = const DriveSelection();
      }),
    ),
    _filter<_Since>(
      key: const ValueKey('drive-date-filter'),
      label: _since.label,
      active: _since != _Since.any,
      entries: [
        for (final s in _Since.values)
          PopupMenuItem(
            value: s,
            child: Text(s == _Since.any ? 'Any time' : s.label),
          ),
      ],
      onSelected: (s) => setState(() {
        _since = s;
        _selection = const DriveSelection();
      }),
    ),
  ];

  void _remember(String key, bool value) => unawaited(
    SharedPreferences.getInstance().then((p) => p.setBool(key, value)),
  );

  Widget _toolbar() {
    final selected = _selected;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            Expanded(
              child: selected.isEmpty
                  ? _searchField()
                  : _selectionBar(selected),
            ),
            const SizedBox(width: AppSpacing.md),
            // The selection bar takes their place, as in Google Drive.
            if (selected.isEmpty) ..._filters(),
            IconButton(
              tooltip: _grid ? 'List view' : 'Grid view',
              icon: Icon(_grid ? LucideIcons.list : LucideIcons.layoutGrid),
              onPressed: () {
                setState(() => _grid = !_grid);
                _remember(_gridKey, _grid);
              },
            ),
            IconButton(
              tooltip: 'Details',
              isSelected: _details,
              icon: const Icon(LucideIcons.info),
              onPressed: () => setState(() => _details = !_details),
            ),
            if (widget.me.isOwner && _canWrite) ...[
              const SizedBox(width: AppSpacing.sm),
              if (constraints.maxWidth < 700)
                IconButton(
                  tooltip: 'Manage access',
                  icon: const Icon(LucideIcons.users),
                  onPressed: () => showDriveAccessSheet(context),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => showDriveAccessSheet(context),
                  icon: const Icon(LucideIcons.users, size: 18),
                  label: const Text('Manage access'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _selectionBar(List<DriveItem> selected) {
    final actions = driveActionsFor(
      selected,
      canWrite: _canWrite,
      inTrash: _inTrash,
    ).where((a) => a != DriveAction.open && a != DriveAction.details).toList();
    final starred = allStarred(selected);
    const button = 40.0;
    const label = 100.0;
    return Material(
      color: AppColors.tabActiveTint,
      borderRadius: BorderRadius.circular(24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Room after "clear" and the count; what is left over goes in a menu.
          final slots =
              ((constraints.maxWidth - button - label - AppSpacing.sm) / button)
                  .floor();
          final shown = slots >= actions.length
              ? actions.length
              : (slots - 1).clamp(0, actions.length);
          Widget sized(Widget child) => SizedBox(width: button, child: child);
          return Row(
            children: [
              sized(
                IconButton(
                  tooltip: 'Clear selection',
                  icon: const Icon(LucideIcons.x, size: 18),
                  onPressed: () =>
                      setState(() => _selection = const DriveSelection()),
                ),
              ),
              Flexible(
                child: Text(
                  '${selected.length} selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              for (final action in actions.take(shown))
                sized(
                  IconButton(
                    tooltip: driveActionInfo(action, starred: starred).label,
                    icon: Icon(
                      driveActionInfo(action, starred: starred).icon,
                      size: 18,
                    ),
                    onPressed: () => unawaited(_perform(action, selected)),
                  ),
                ),
              if (shown < actions.length)
                sized(
                  PopupMenuButton<DriveAction>(
                    tooltip: 'More actions',
                    icon: const Icon(LucideIcons.ellipsis, size: 18),
                    onSelected: (a) => unawaited(_perform(a, selected)),
                    itemBuilder: (_) => [
                      for (final action in actions.skip(shown))
                        PopupMenuItem(
                          value: action,
                          child: Row(
                            children: [
                              Icon(
                                driveActionInfo(action, starred: starred).icon,
                                size: 18,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Text(
                                driveActionInfo(action, starred: starred).label,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _breadcrumbs() {
    const bold = TextStyle(fontSize: 18, fontWeight: FontWeight.w600);
    if (_query.isNotEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Text('Search results', style: bold),
      );
    }
    if (_view != DriveView.myDrive) {
      final label = driveViews.firstWhere((v) => v.view == _view).label;
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Text(label, style: bold),
      );
    }
    Widget crumb(String label, String? id) => DriveDropTarget(
      accepts: (_) => true,
      onDrop: _canWrite && !_touch
          ? (item) => unawaited(_move(_dragged(item), id))
          : null,
      child: TextButton(
        onPressed: () => _go(DriveView.myDrive, id),
        child: Text(label, style: bold),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        children: [
          crumb('My Drive', null),
          for (final f in _library.path(_folderId)) ...[
            const Icon(LucideIcons.chevronRight, size: 16),
            crumb(f.name, f.id),
          ],
        ],
      ),
    );
  }

  List<Widget> _banners() => [
    if (!_canWrite) _ReadOnlyBanner(until: widget.me.readOnlyUntil),
    if (_inTrash)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Items in Trash are deleted for good after 30 days.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            if (_canWrite && _items.isNotEmpty)
              TextButton(
                onPressed: () => unawaited(_emptyTrash()),
                child: const Text('Empty Trash'),
              ),
          ],
        ),
      ),
    if (_touch && _selection.ids.isNotEmpty)
      Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: _selectionBar(_selected),
      ),
  ];

  Widget _content(AsyncValue<List<DriveFile>>? search) {
    final searching = _query.isNotEmpty;
    Widget message(IconData icon, String title, [String? subtitle]) =>
        // Scrollable so pull-to-refresh works on an empty view.
        LayoutBuilder(
          builder: (_, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: c.maxHeight,
              child: DriveMessage(
                icon: icon,
                title: title,
                subtitle: subtitle,
              ),
            ),
          ),
        );
    if (searching && search != null && search.isLoading && !search.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }
    if (searching && search != null && search.hasError) {
      final error = search.error;
      return message(
        LucideIcons.cloudOff,
        error is DriveException ? error.message : 'Could not search.',
      );
    }
    if (_items.isEmpty) {
      if (_type != null || _since != _Since.any) {
        return message(LucideIcons.filterX, 'Nothing matches these filters');
      }
      if (searching) {
        return message(LucideIcons.searchX, 'No files match your search');
      }
      return switch (_view) {
        DriveView.trash => message(LucideIcons.trash2, 'Trash is empty'),
        DriveView.starred => message(LucideIcons.star, 'No starred items'),
        DriveView.recent => message(LucideIcons.clock, 'No recent files'),
        DriveView.myDrive =>
          _folderId == null
              ? message(
                  LucideIcons.folderOpen,
                  'Your Drive is empty',
                  'Upload a file here, or send a document to Billing Baba on '
                      'WhatsApp.',
                )
              : message(LucideIcons.folderOpen, 'This folder is empty'),
      };
    }
    final sortable = _view != DriveView.recent || searching;
    final dragging = _canWrite && !_touch && !_inTrash;
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: DriveItemsView(
        items: _items,
        grid: _grid && !_touch,
        touch: _touch,
        selected: _selection.ids,
        sort: _sort,
        ascending: _ascending,
        onSort: sortable
            ? (s) => setState(() {
                _ascending = s != _sort || !_ascending;
                _sort = s;
              })
            : null,
        onTap: _onTap,
        onLongPress: _touch ? (item) => _select(item, ctrl: true) : null,
        onMenu: (item, position) => unawaited(_menu(item, position)),
        onDrop: dragging
            ? (target, item) => unawaited(_move(_dragged(item), target.id))
            : null,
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
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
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
