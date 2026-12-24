import 'dream_file_downloader_io.dart'
    if (dart.library.js_interop) 'dream_file_downloader_web.dart' as impl;

/// Saves downloaded audio bytes to the user's device (Browser download on Web,
/// local storage on Mobile/Desktop). Returns a human-readable saved destination.
Future<String> saveDownloadedAudioFile({
  required List<int> bytes,
  required String filename,
  required String mimeType,
}) {
  return impl.saveDownloadedAudioFile(
    bytes: bytes,
    filename: filename,
    mimeType: mimeType,
  );
}

/// Triggers a direct browser download for a remote URL (e.g. Android APK OTA).
Future<bool> openExternalDownloadUrl(String url, {String? filename}) {
  return impl.openExternalDownloadUrl(url, filename: filename);
}
