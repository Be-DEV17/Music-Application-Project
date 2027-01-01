import 'dart:io';

Future<String> saveDownloadedAudioFile({
  required List<int> bytes,
  required String filename,
  required String mimeType,
}) async {
  final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}dream_downloads');
  await dir.create(recursive: true);
  final file = File('${dir.path}${Platform.pathSeparator}$safeName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<bool> openExternalDownloadUrl(String url, {String? filename}) async {
  return false;
}
