import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';

/// Looks at images and PDFs without leaving the app. Left and right arrows move
/// through [files].
Future<void> showDrivePreview(
  BuildContext context, {
  required List<DriveFile> files,
  required DriveFile start,
  required Future<String> Function(DriveFile file) urlOf,
  required void Function(DriveFile file) onDownload,
  required void Function(DriveFile file) onOpenOutside,
}) {
  final index = files.indexWhere((f) => f.id == start.id);
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog.fullscreen(
      child: _Preview(
        files: index < 0 ? [start] : files,
        start: index < 0 ? 0 : index,
        urlOf: urlOf,
        onDownload: onDownload,
        onOpenOutside: onOpenOutside,
      ),
    ),
  );
}

class _Preview extends StatefulWidget {
  const _Preview({
    required this.files,
    required this.start,
    required this.urlOf,
    required this.onDownload,
    required this.onOpenOutside,
  });

  final List<DriveFile> files;
  final int start;
  final Future<String> Function(DriveFile file) urlOf;
  final void Function(DriveFile file) onDownload;
  final void Function(DriveFile file) onOpenOutside;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  late int _index = widget.start;
  late Future<Object> _content = _load();

  DriveFile get _file => widget.files[_index];

  /// The signed link for an image, or the bytes of a PDF.
  Future<Object> _load() async {
    final file = _file;
    final url = await widget.urlOf(file);
    if (!file.isPdf) return url;
    final response = await Dio().get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data!);
  }

  void _step(int by) {
    final next = _index + by;
    if (next < 0 || next >= widget.files.length) return;
    setState(() {
      _index = next;
      _content = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    const failed = Center(child: Text('Could not show this file.'));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Close',
              icon: const Icon(LucideIcons.x),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(_file.title),
            actions: [
              IconButton(
                tooltip: 'Previous',
                icon: const Icon(LucideIcons.chevronLeft),
                onPressed: _index > 0 ? () => _step(-1) : null,
              ),
              IconButton(
                tooltip: 'Next',
                icon: const Icon(LucideIcons.chevronRight),
                onPressed: _index < widget.files.length - 1
                    ? () => _step(1)
                    : null,
              ),
              IconButton(
                tooltip: 'Open in another app',
                icon: const Icon(LucideIcons.externalLink),
                onPressed: () => widget.onOpenOutside(_file),
              ),
              IconButton(
                tooltip: 'Download',
                icon: const Icon(LucideIcons.download),
                onPressed: () => widget.onDownload(_file),
              ),
            ],
          ),
          body: FutureBuilder<Object>(
            key: ValueKey(_file.id),
            future: _content,
            builder: (context, snapshot) {
              if (snapshot.hasError) return failed;
              final content = snapshot.data;
              if (content == null) {
                return const Center(child: CircularProgressIndicator());
              }
              if (content is Uint8List) {
                return PdfPreview(
                  build: (_) => content,
                  allowPrinting: false,
                  allowSharing: false,
                  canChangeOrientation: false,
                  canChangePageFormat: false,
                  canDebug: false,
                );
              }
              return InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: Image.network(
                    content as String,
                    errorBuilder: (_, _, _) => failed,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
