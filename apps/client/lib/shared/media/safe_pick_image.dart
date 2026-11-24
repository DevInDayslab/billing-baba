import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

/// Picks an image and turns a denied camera/photo permission into an
/// explanation with an "Open Settings" action instead of a silent failure.
Future<XFile?> pickImageSafely(
  BuildContext context, {
  required ImageSource source,
  double? maxWidth,
  double? maxHeight,
  int? imageQuality,
}) async {
  try {
    return await ImagePicker().pickImage(
      source: source,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );
  } on PlatformException catch (e) {
    final denied =
        e.code == 'camera_access_denied' ||
        e.code == 'photo_access_denied' ||
        e.code == 'camera_access_restricted' ||
        e.code == 'photo_access_restricted';
    if (!denied || !context.mounted) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't open the picker. Try again.")),
        );
      }
      return null;
    }
    final camera = source == ImageSource.camera;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(camera ? 'Camera access is off' : 'Photo access is off'),
        content: Text(
          camera
              ? 'Allow camera access in Settings to take photos. You can '
                    'still choose a photo from your library.'
              : 'Allow photo access in Settings to choose a picture. You can '
                    'continue without adding one.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    return null;
  }
}
