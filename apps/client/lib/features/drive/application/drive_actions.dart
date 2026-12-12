import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';

enum DriveAction {
  open,
  preview,
  rename,
  move,
  copy,
  star,
  colour,
  download,
  share,
  details,
  trash,
  restore,
  deleteForever,
}

/// What the menu and the selection bar offer for [selection].
List<DriveAction> driveActionsFor(
  List<DriveItem> selection, {
  required bool canWrite,
  required bool inTrash,
}) {
  if (selection.isEmpty) return const [];
  final single = selection.length == 1 ? selection.single : null;
  if (inTrash) {
    return [
      if (canWrite) ...[DriveAction.restore, DriveAction.deleteForever],
      if (single != null) DriveAction.details,
    ];
  }
  final file = single is DriveFileItem ? single.file : null;
  final folder = single is DriveFolderItem ? single.folder : null;
  return [
    if (single != null) DriveAction.open,
    if (file != null && (file.isPdf || file.isImage)) DriveAction.preview,
    if (canWrite) ...[
      if (single != null) DriveAction.rename,
      DriveAction.move,
      if (file != null) DriveAction.copy,
      DriveAction.star,
      if (folder != null) DriveAction.colour,
    ],
    DriveAction.download,
    if (canWrite && file != null) DriveAction.share,
    if (single != null) DriveAction.details,
    if (canWrite) DriveAction.trash,
  ];
}

/// The changes a person can make, as server calls.
class DriveActions {
  DriveActions(this.api);

  final DriveApi api;

  static List<String> _files(List<DriveItem> items) => [
    for (final i in items)
      if (i is DriveFileItem) i.id,
  ];

  static List<String> _folders(List<DriveItem> items) => [
    for (final i in items)
      if (i is DriveFolderItem) i.id,
  ];

  Future<void> createFolder(String name, String? parentId) async {
    await api.createFolder(name, parentId);
  }

  Future<void> _update(DriveItem item, Map<String, Object?> changes) =>
      switch (item) {
        DriveFolderItem() => api.updateFolder(item.id, changes),
        DriveFileItem() => api.updateFile(item.id, changes),
      };

  Future<void> rename(DriveItem item, String name) => _update(item, {
    if (item is DriveFolderItem) 'name': name else 'title': name,
  });

  Future<void> move(List<DriveItem> items, String? folderId) async {
    for (final item in items) {
      await _update(item, {
        if (item is DriveFolderItem)
          'parent_id': folderId
        else
          'folder_id': folderId,
      });
    }
  }

  Future<void> copy(List<DriveItem> files) async {
    for (final id in _files(files)) {
      await api.copyFile(id);
    }
  }

  Future<void> setStarred(
    List<DriveItem> items, {
    required bool starred,
  }) async {
    for (final item in items) {
      await _update(item, {'starred': starred});
    }
  }

  Future<void> setColour(DriveFolder folder, String? colour) =>
      api.updateFolder(folder.id, {'color': colour});

  Future<void> trash(List<DriveItem> items) =>
      api.trash(_files(items), _folders(items));

  Future<void> restore(List<DriveItem> items) =>
      api.restore(_files(items), _folders(items));

  Future<void> deleteForever(List<DriveItem> items) =>
      api.deleteForever(_files(items), _folders(items));

  Future<void> emptyTrash() => api.emptyTrash();
}
