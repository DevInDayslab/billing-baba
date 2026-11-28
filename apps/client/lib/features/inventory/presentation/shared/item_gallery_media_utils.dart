/// MIME helpers for item gallery (images + videos).
bool isItemGalleryVideoMime(String mimeType) =>
    mimeType.toLowerCase().startsWith('video/');

String? inferItemGalleryMimeFromUrl(String url) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  if (path.endsWith('.mp4')) return 'video/mp4';
  if (path.endsWith('.webm')) return 'video/webm';
  if (path.endsWith('.mov')) return 'video/quicktime';
  if (path.endsWith('.png')) return 'image/png';
  if (path.endsWith('.webp')) return 'image/webp';
  if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return 'image/jpeg';
  return null;
}

bool itemGalleryModelIsVideo({
  String? mimeType,
  required String imageUrl,
}) {
  if (mimeType != null && mimeType.isNotEmpty) {
    return isItemGalleryVideoMime(mimeType);
  }
  final inferred = inferItemGalleryMimeFromUrl(imageUrl);
  return inferred != null && isItemGalleryVideoMime(inferred);
}
