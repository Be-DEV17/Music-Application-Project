import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

Future<String> saveDownloadedAudioFile({
  required List<int> bytes,
  required String filename,
  required String mimeType,
}) async {
  final uint8 = Uint8List.fromList(bytes);
  final blob = web.Blob(
    [uint8.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = filename;
  anchor.click();
  web.URL.revokeObjectURL(url);
  return filename;
}

Future<bool> openExternalDownloadUrl(String url, {String? filename}) async {
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..rel = 'noopener';
  if (filename != null && filename.isNotEmpty) {
    anchor.download = filename;
  }
  anchor.click();
  return true;
}
