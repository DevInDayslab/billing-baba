import 'dart:async';
import 'dart:io';

import 'package:billing_baba/features/drive/application/drive_upload_queue.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temp;
  final folders = <String>[];
  final uploads = <String>[];

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('drive_q');
    folders.clear();
    uploads.clear();
  });
  tearDown(() => temp.delete(recursive: true));

  Future<String> write(String path, [int bytes = 3]) async {
    final file = File('${temp.path}/$path');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(List.filled(bytes, 1));
    return file.path;
  }

  DriveUploadQueue queue({UploadFile? upload, int parallel = 3}) =>
      DriveUploadQueue(
        parallel: parallel,
        retryDelays: const [Duration.zero, Duration.zero],
        createFolder: (name, parentId, id) async {
          folders.add('$parentId/$name');
          return 'id-$name';
        },
        upload:
            upload ??
            (path, name, folderId, onProgress, cancel, id) async {
              uploads.add('$folderId/$name');
            },
      );

  test('a dropped folder keeps its structure', () async {
    await write('GST/2026/a.pdf');
    final plan = await planUploads(['${temp.path}/GST']);
    expect(plan.single.name, 'a.pdf');
    expect(plan.single.folders, ['GST', '2026']);
  });

  test('an empty folder makes no job', () async {
    await Directory('${temp.path}/empty').create();
    expect(await planUploads(['${temp.path}/empty']), isEmpty);
  });

  test('files in one folder create it once', () async {
    await write('GST/a.pdf');
    await write('GST/b.pdf');
    final q = queue();
    await q.add(await planUploads(['${temp.path}/GST']), folderId: 'root1');
    expect(folders, ['root1/GST']);
    expect(uploads..sort(), ['id-GST/a.pdf', 'id-GST/b.pdf']);
    expect(q.jobs.map((j) => j.status).toSet(), {UploadStatus.done});
  });

  test('a failed or empty file is listed and the rest still upload', () async {
    final bad = await write('bad.pdf');
    final empty = await write('empty.pdf', 0);
    final good = await write('good.pdf');
    final q = queue(
      upload: (path, name, folderId, onProgress, cancel, id) async {
        if (name == 'bad.pdf') {
          throw DriveException('Programs and installers cannot be stored.');
        }
        uploads.add(name);
      },
    );
    await q.add(await planUploads([bad, empty, good]), folderId: null);
    expect(uploads, ['good.pdf']);
    expect(q.jobs[0].error, 'Programs and installers cannot be stored.');
    expect(q.jobs[1].error, 'This file is empty.');
    expect(q.jobs[2].status, UploadStatus.done);
  });

  test('a full Drive fails everything still waiting', () async {
    final a = await write('a.pdf');
    final b = await write('b.pdf');
    var tries = 0;
    final q = queue(
      parallel: 1,
      upload: (path, name, folderId, onProgress, cancel, id) async {
        tries++;
        throw DriveException('Your Drive is full', code: 'DRIVE_FULL');
      },
    );
    await q.add(await planUploads([a, b]), folderId: null);
    expect(tries, 1);
    expect(q.jobs.map((j) => j.error).toSet(), {'Your Drive is full'});
  });

  test('cancel stops one upload and the next one runs', () async {
    final a = await write('a.pdf');
    final b = await write('b.pdf');
    final started = Completer<void>();
    final q = queue(
      parallel: 1,
      upload: (path, name, folderId, onProgress, cancel, id) async {
        if (name == 'a.pdf') {
          started.complete();
          await cancel.whenCancel;
          throw DriveException('Cancelled', code: 'CANCELLED');
        }
        uploads.add(name);
      },
    );
    final done = q.add(await planUploads([a, b]), folderId: null);
    await started.future;
    q.cancel(q.jobs.first);
    await done;
    expect(q.jobs.first.status, UploadStatus.cancelled);
    expect(uploads, ['b.pdf']);
  });

  test(
    'if the target folder is gone, the structure goes to My Drive',
    () async {
      await write('GST/a.pdf');
      await write('GST/b.pdf');
      final q = DriveUploadQueue(
        createFolder: (name, parentId, id) async {
          if (parentId == 'trashed') {
            throw DriveException('Folder not found', code: 'NOT_FOUND');
          }
          folders.add('$parentId/$name');
          return 'id-$name';
        },
        upload: (path, name, folderId, onProgress, cancel, id) async {
          uploads.add('$folderId/$name');
        },
      );
      await q.add(await planUploads(['${temp.path}/GST']), folderId: 'trashed');
      expect(folders, ['null/GST']);
      expect(uploads..sort(), ['id-GST/a.pdf', 'id-GST/b.pdf']);
    },
  );

  test('three files upload at the same time', () async {
    final paths = [for (var i = 0; i < 5; i++) await write('f$i.pdf')];
    final gate = Completer<void>();
    var running = 0;
    var most = 0;
    final q = queue(
      upload: (path, name, folderId, onProgress, cancel, id) async {
        running++;
        if (running > most) most = running;
        await gate.future;
        running--;
      },
    );
    final done = q.add(await planUploads(paths), folderId: null);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(most, 3);
    gate.complete();
    await done;
    expect(q.jobs.map((j) => j.status).toSet(), {UploadStatus.done});
    expect(q.busy, isFalse);
  });

  test('a dropped connection is tried again as the same file', () async {
    final a = await write('a.pdf');
    final ids = <String>[];
    final q = queue(
      upload: (path, name, folderId, onProgress, cancel, id) async {
        ids.add(id);
        if (ids.length < 3) {
          throw DriveException('You are offline.', retryable: true);
        }
      },
    );
    await q.add(await planUploads([a]), folderId: null);
    expect(ids.length, 3);
    expect(ids.toSet().length, 1);
    expect(q.jobs.single.status, UploadStatus.done);
  });

  test('retries stop, and a refused file is not retried', () async {
    final a = await write('a.pdf');
    final b = await write('b.pdf');
    final tries = <String>[];
    final q = queue(
      upload: (path, name, folderId, onProgress, cancel, id) async {
        tries.add(name);
        throw DriveException(name, retryable: name == 'a.pdf');
      },
    );
    await q.add(await planUploads([a, b]), folderId: null);
    expect(tries.where((n) => n == 'a.pdf').length, 3);
    expect(tries.where((n) => n == 'b.pdf').length, 1);
    expect(q.jobs.map((j) => j.status).toSet(), {UploadStatus.failed});
  });
}
