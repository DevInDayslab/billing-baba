import 'package:billing_baba/shared/media/safe_pick_image.dart';
import 'dart:typed_data';

import 'package:billing_baba/shared/media/media_upload_client.dart';
import 'package:billing_baba/shared/media/pick_media_image.dart';
import 'package:billing_baba/shared/media/prepare_media_upload_bytes.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_option_sheet.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

const int _partyPhotoPickMaxSide = 1024;
const int _partyPhotoPickQuality = 80;

enum _PartyProfilePickSource { camera, gallery, file }

/// Camera, gallery, or file pick + compress for party profile (Add / Edit Party on mobile).
Future<({Uint8List bytes, String mimeType, Uint8List previewBytes})?>
pickPartyProfileImageForUpload({
  required BuildContext context,
  Set<String> allowedMimes = kDefaultMediaImageMimes,
  int maxBytes = kDefaultMediaImageMaxBytes,
}) async {
  final source = await showMobileOptionSheet<_PartyProfilePickSource>(
    context: context,
    title: 'Party photo',
    options: const [
      MobileOption(
        value: _PartyProfilePickSource.camera,
        label: 'Camera',
        subtitle: 'Take a new photo',
      ),
      MobileOption(
        value: _PartyProfilePickSource.gallery,
        label: 'Gallery',
        subtitle: 'Choose from your library',
      ),
      MobileOption(
        value: _PartyProfilePickSource.file,
        label: 'File',
        subtitle: 'Choose a file from your device',
      ),
    ],
  );
  if (source == null) return null;

  final raw = await _pickRawPartyImage(
    source: source,
    allowedMimes: allowedMimes,
    context: context,
  );
  if (raw == null) return null;

  return _compressPartyProfileImage(
    context: context,
    rawBytes: raw.bytes,
    mime: raw.mimeType,
    allowedMimes: allowedMimes,
    maxBytes: maxBytes,
  );
}

Future<({Uint8List bytes, String mimeType})?> _pickRawPartyImage({
  required _PartyProfilePickSource source,
  required Set<String> allowedMimes,
  required BuildContext context,
}) async {
  switch (source) {
    case _PartyProfilePickSource.camera:
    case _PartyProfilePickSource.gallery:
      final imageSource = source == _PartyProfilePickSource.camera
          ? ImageSource.camera
          : ImageSource.gallery;
      final picked = await pickImageSafely(
        context,
        source: imageSource,
        maxWidth: _partyPhotoPickMaxSide.toDouble(),
        maxHeight: _partyPhotoPickMaxSide.toDouble(),
        imageQuality: _partyPhotoPickQuality,
      );
      if (picked == null) return null;

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return null;

      final mime = _mimeForPickedImage(picked.name, picked.path);
      if (!isAllowedMime(mime, allowedMimes)) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please choose a PNG, JPEG, or WebP image'),
            ),
          );
        }
        return null;
      }
      return (bytes: bytes, mimeType: mime);

    case _PartyProfilePickSource.file:
      final picked = await FilePicker.pickFiles(
        type: FileType.image,
      );
      if (picked.isEmpty) return null;
      final file = picked.single;

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;

      final mime = mimeTypeFromFilename(file.name);
      if (!isAllowedMime(mime, allowedMimes)) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Unsupported file type: ${file.name}')),
          );
        }
        return null;
      }
      return (bytes: bytes, mimeType: mime);
  }
}

Future<({Uint8List bytes, String mimeType, Uint8List previewBytes})?>
_compressPartyProfileImage({
  required BuildContext context,
  required Uint8List rawBytes,
  required String mime,
  required Set<String> allowedMimes,
  required int maxBytes,
}) async {
  var prepared = await prepareMediaUploadBytes(
    bytes: rawBytes,
    mimeType: mime,
    maxSide: _partyPhotoPickMaxSide,
    skipBelowBytes: 0,
    jpegQuality: _partyPhotoPickQuality,
    maxBytes: maxBytes,
  );

  if (prepared.bytes.lengthInBytes > maxBytes) {
    prepared = await prepareMediaUploadBytes(
      bytes: prepared.bytes,
      mimeType: 'image/jpeg',
      maxSide: 768,
      skipBelowBytes: 0,
      jpegQuality: 60,
      maxBytes: maxBytes,
    );
  }

  if (prepared.bytes.lengthInBytes > maxBytes) {
    prepared = await prepareMediaUploadBytes(
      bytes: prepared.bytes,
      mimeType: 'image/jpeg',
      maxSide: 512,
      skipBelowBytes: 0,
      jpegQuality: 48,
      maxBytes: maxBytes,
    );
  }

  if (prepared.bytes.lengthInBytes > maxBytes) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This photo is still too large to upload (max 2 MB). '
            'Try a smaller image or take a new photo.',
          ),
        ),
      );
    }
    return null;
  }

  final outMime = prepared.mimeType;
  if (!isAllowedMime(outMime, allowedMimes)) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please choose a PNG, JPEG, or WebP image'),
        ),
      );
    }
    return null;
  }

  return (
    bytes: prepared.bytes,
    mimeType: outMime,
    previewBytes: prepared.bytes,
  );
}

String _mimeForPickedImage(String name, String path) {
  final fromName = mimeTypeFromFilename(name);
  if (fromName != 'application/octet-stream') return fromName;
  final fromPath = mimeTypeFromFilename(path);
  if (fromPath != 'application/octet-stream') return fromPath;
  return 'image/jpeg';
}
