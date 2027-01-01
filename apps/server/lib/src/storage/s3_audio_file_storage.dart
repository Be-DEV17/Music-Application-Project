import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'audio_file_storage.dart';

/// Pure-Dart AWS Signature Version 4 signer compatible with Cloudflare R2, AWS S3, and MinIO.
class AwsSigV4Signer {
  AwsSigV4Signer({
    required this.accessKeyId,
    required this.secretAccessKey,
    required this.region,
    this.service = 's3',
  });

  final String accessKeyId;
  final String secretAccessKey;
  final String region;
  final String service;

  /// Signs a standard S3 REST request and returns headers to attach.
  Map<String, String> signRequest({
    required String method,
    required Uri uri,
    required List<int> payloadBytes,
    Map<String, String> extraHeaders = const {},
    DateTime? timestamp,
  }) {
    final now = (timestamp ?? DateTime.now()).toUtc();
    final amzDate = _formatAmzDate(now);
    final dateStamp = amzDate.substring(0, 8);
    final payloadHash = sha256.convert(payloadBytes).toString();

    final headers = <String, String>{
      'host': _hostHeader(uri),
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': amzDate,
      for (final e in extraHeaders.entries) e.key.toLowerCase(): e.value.trim(),
    };

    final sortedKeys = headers.keys.toList()..sort();
    final canonicalHeaders =
        sortedKeys.map((k) => '$k:${headers[k]!.trim()}\n').join();
    final signedHeaders = sortedKeys.join(';');

    final canonicalRequest = [
      method.toUpperCase(),
      _canonicalUri(uri.path),
      _canonicalQuery(uri.queryParametersAll),
      canonicalHeaders,
      signedHeaders,
      payloadHash,
    ].join('\n');

    final credentialScope = '$dateStamp/$region/$service/aws4_request';
    final stringToSign = [
      'AWS4-HMAC-SHA256',
      amzDate,
      credentialScope,
      sha256.convert(utf8.encode(canonicalRequest)).toString(),
    ].join('\n');

    final signingKey = _deriveSigningKey(dateStamp);
    final signature = Hmac(sha256, signingKey)
        .convert(utf8.encode(stringToSign))
        .toString();

    return {
      ...headers,
      'authorization':
          'AWS4-HMAC-SHA256 Credential=$accessKeyId/$credentialScope, '
          'SignedHeaders=$signedHeaders, Signature=$signature',
    };
  }

  /// Generates a time-limited AWS SigV4 Presigned GET URL for direct CDN/R2/S3 streaming.
  Uri presignGetUrl({
    required Uri objectUri,
    Duration expiresIn = const Duration(minutes: 15),
    DateTime? timestamp,
  }) {
    final now = (timestamp ?? DateTime.now()).toUtc();
    final amzDate = _formatAmzDate(now);
    final dateStamp = amzDate.substring(0, 8);
    final expiresSec = expiresIn.inSeconds.clamp(1, 7 * 24 * 3600);
    final credentialScope = '$dateStamp/$region/$service/aws4_request';

    final queryParams = <String, String>{
      ...objectUri.queryParameters,
      'X-Amz-Algorithm': 'AWS4-HMAC-SHA256',
      'X-Amz-Credential': '$accessKeyId/$credentialScope',
      'X-Amz-Date': amzDate,
      'X-Amz-Expires': '$expiresSec',
      'X-Amz-SignedHeaders': 'host',
    };

    final canonicalQuery = _canonicalQuery(
      queryParams.map((k, v) => MapEntry(k, [v])),
    );
    final hostHeader = _hostHeader(objectUri);
    final canonicalRequest = [
      'GET',
      _canonicalUri(objectUri.path),
      canonicalQuery,
      'host:$hostHeader\n',
      'host',
      'UNSIGNED-PAYLOAD',
    ].join('\n');

    final stringToSign = [
      'AWS4-HMAC-SHA256',
      amzDate,
      credentialScope,
      sha256.convert(utf8.encode(canonicalRequest)).toString(),
    ].join('\n');

    final signingKey = _deriveSigningKey(dateStamp);
    final signature = Hmac(sha256, signingKey)
        .convert(utf8.encode(stringToSign))
        .toString();

    return objectUri.replace(
      queryParameters: {
        ...queryParams,
        'X-Amz-Signature': signature,
      },
    );
  }

  List<int> _deriveSigningKey(String dateStamp) {
    final kDate = Hmac(sha256, utf8.encode('AWS4$secretAccessKey'))
        .convert(utf8.encode(dateStamp))
        .bytes;
    final kRegion = Hmac(sha256, kDate).convert(utf8.encode(region)).bytes;
    final kService = Hmac(sha256, kRegion).convert(utf8.encode(service)).bytes;
    return Hmac(sha256, kService).convert(utf8.encode('aws4_request')).bytes;
  }

  String _hostHeader(Uri uri) {
    final isDefaultPort =
        (uri.scheme == 'https' && (!uri.hasPort || uri.port == 443)) ||
            (uri.scheme == 'http' && (!uri.hasPort || uri.port == 80));
    return isDefaultPort ? uri.host : '${uri.host}:${uri.port}';
  }

  String _canonicalUri(String path) {
    if (path.isEmpty) return '/';
    return path
        .split('/')
        .map((seg) => Uri.encodeComponent(Uri.decodeComponent(seg)))
        .join('/');
  }

  String _canonicalQuery(Map<String, List<String>> params) {
    if (params.isEmpty) return '';
    final pairs = <String>[];
    final sortedKeys = params.keys.toList()..sort();
    for (final k in sortedKeys) {
      final values = [...params[k]!]..sort();
      for (final v in values) {
        pairs.add('${_awsEncode(k)}=${_awsEncode(v)}');
      }
    }
    return pairs.join('&');
  }

  String _awsEncode(String input) {
    return Uri.encodeComponent(input).replaceAll('+', '%20');
  }

  String _formatAmzDate(DateTime utc) {
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${utc.year}${p2(utc.month)}${p2(utc.day)}T'
        '${p2(utc.hour)}${p2(utc.minute)}${p2(utc.second)}Z';
  }
}

/// S3-compatible Cloud Object Storage adapter (Cloudflare R2 / AWS S3 / MinIO)
/// selected via `STORAGE_DRIVER=s3` in `.env`.
class S3AudioFileStorage implements AudioFileStorage {
  S3AudioFileStorage({
    required String endpoint,
    required this.bucket,
    required String accessKeyId,
    required String secretAccessKey,
    this.region = 'auto',
    this.publicBaseUrl = '',
    this.usePresignedStream = true,
    http.Client? httpClient,
  })  : endpointUri = Uri.parse(endpoint.trim().replaceAll(RegExp(r'/+$'), '')),
        signer = AwsSigV4Signer(
          accessKeyId: accessKeyId.trim(),
          secretAccessKey: secretAccessKey.trim(),
          region: region.trim().isEmpty ? 'auto' : region.trim(),
        ),
        _client = httpClient ?? http.Client();

  final Uri endpointUri;
  final String bucket;
  final String region;
  final String publicBaseUrl;
  final bool usePresignedStream;
  final AwsSigV4Signer signer;
  final http.Client _client;

  Uri objectUri(String relativePath) {
    final cleanRel = relativePath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
    final basePath = endpointUri.path.replaceAll(RegExp(r'/+$'), '');
    return endpointUri.replace(path: '$basePath/$bucket/$cleanRel');
  }

  /// Generates a direct CDN or SigV4 Presigned GET URL for offloading audio/media bandwidth.
  String buildDirectStreamUrl(
    String relativePath, {
    Duration expiresIn = const Duration(minutes: 15),
  }) {
    final cleanRel = relativePath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
    if (publicBaseUrl.trim().isNotEmpty && !usePresignedStream) {
      final cleanBase = publicBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      return '$cleanBase/$cleanRel';
    }
    return signer
        .presignGetUrl(objectUri: objectUri(cleanRel), expiresIn: expiresIn)
        .toString();
  }

  String _sanitize(String raw) => raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  Future<void> _putObject(
    String relativePath,
    List<int> bytes,
    String contentType,
  ) async {
    final uri = objectUri(relativePath);
    final headers = signer.signRequest(
      method: 'PUT',
      uri: uri,
      payloadBytes: bytes,
      extraHeaders: {'content-type': contentType},
    );
    final res = await _client.put(uri, headers: headers, body: bytes);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException(
        'S3 PUT failed (${res.statusCode}) for $relativePath: ${res.body}',
      );
    }
  }

  @override
  Future<SavedAudioFile> saveAudioBytes({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final rel = '${_sanitize(userId)}/${_sanitize(trackId)}.${_sanitize(extension)}';
    await _putObject(rel, bytes, mimeType);
    return SavedAudioFile(
      relativePath: rel,
      sizeBytes: bytes.length,
      mimeType: mimeType,
    );
  }

  @override
  Future<SavedAudioFile> saveAudioStream({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required Stream<List<int>> stream,
    required int maxBytes,
  }) async {
    final collected = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in stream) {
      total += chunk.length;
      if (total > maxBytes) {
        throw AudioFileTooLargeException(maxBytes);
      }
      collected.add(chunk);
    }
    return saveAudioBytes(
      userId: userId,
      trackId: trackId,
      extension: extension,
      mimeType: mimeType,
      bytes: collected.takeBytes(),
    );
  }

  @override
  Future<int?> getFileLength(String relativePath) async {
    if (relativePath.trim().isEmpty) return null;
    final uri = objectUri(relativePath);
    final headers = signer.signRequest(
      method: 'HEAD',
      uri: uri,
      payloadBytes: const [],
    );
    final res = await _client.head(uri, headers: headers);
    if (res.statusCode != 200) return null;
    return int.tryParse(res.headers['content-length'] ?? '');
  }

  @override
  Future<Uint8List> readRange(String relativePath, int start, int endInclusive) async {
    final uri = objectUri(relativePath);
    final headers = signer.signRequest(
      method: 'GET',
      uri: uri,
      payloadBytes: const [],
      extraHeaders: {'range': 'bytes=$start-$endInclusive'},
    );
    final res = await _client.get(uri, headers: headers);
    if (res.statusCode != 200 && res.statusCode != 206) {
      throw HttpException('S3 GET range failed (${res.statusCode}) for $relativePath');
    }
    return res.bodyBytes;
  }

  @override
  Stream<List<int>> openReadRange(String relativePath, int start, int endInclusive) async* {
    yield await readRange(relativePath, start, endInclusive);
  }

  @override
  Future<void> deleteFile(String relativePath) async {
    if (relativePath.trim().isEmpty) return;
    final uri = objectUri(relativePath);
    final headers = signer.signRequest(
      method: 'DELETE',
      uri: uri,
      payloadBytes: const [],
    );
    await _client.delete(uri, headers: headers);
  }

  @override
  Future<SavedAudioFile> saveCoverBytes({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final rel = '_covers/${_sanitize(trackId)}.${_sanitize(extension)}';
    await _putObject(rel, bytes, mimeType);
    return SavedAudioFile(
      relativePath: rel,
      sizeBytes: bytes.length,
      mimeType: mimeType,
    );
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> readCoverFile(String trackId) async {
    final safeTrack = _sanitize(trackId);
    for (final ext in const ['jpg', 'png', 'webp']) {
      final rel = '_covers/$safeTrack.$ext';
      final uri = objectUri(rel);
      final headers = signer.signRequest(method: 'GET', uri: uri, payloadBytes: const []);
      final res = await _client.get(uri, headers: headers);
      if (res.statusCode == 200) {
        return (
          bytes: res.bodyBytes,
          mimeType: LocalAudioFileStorage.allowedCoverExtensions[ext] ?? 'image/jpeg',
        );
      }
    }
    return null;
  }

  @override
  Future<SavedAudioFile> saveWallpaperStream({
    required String userId,
    required String wallpaperId,
    required String extension,
    required String mimeType,
    required Stream<List<int>> stream,
    required int maxBytes,
  }) async {
    final collected = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in stream) {
      total += chunk.length;
      if (total > maxBytes) {
        throw AudioFileTooLargeException(maxBytes);
      }
      collected.add(chunk);
    }
    final bytes = collected.takeBytes();
    final rel = '_wallpapers/${_sanitize(userId)}/${_sanitize(wallpaperId)}.${_sanitize(extension)}';
    await _putObject(rel, bytes, mimeType);
    return SavedAudioFile(
      relativePath: rel,
      sizeBytes: bytes.length,
      mimeType: mimeType,
    );
  }

  @override
  Future<SavedAudioFile> saveMomoQrBytes({
    required String extension,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final rel = '_billing/momo_qr.${_sanitize(extension)}';
    await _putObject(rel, bytes, mimeType);
    return SavedAudioFile(relativePath: rel, sizeBytes: bytes.length, mimeType: mimeType);
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> readMomoQrFile() async {
    for (final ext in const ['png', 'jpg', 'webp']) {
      final uri = objectUri('_billing/momo_qr.$ext');
      final headers = signer.signRequest(method: 'GET', uri: uri, payloadBytes: const []);
      final res = await _client.get(uri, headers: headers);
      if (res.statusCode == 200) {
        return (
          bytes: res.bodyBytes,
          mimeType: LocalAudioFileStorage.allowedCoverExtensions[ext] ?? 'image/png',
        );
      }
    }
    return null;
  }

  @override
  Future<void> deleteMomoQrFile() async {
    for (final ext in const ['png', 'jpg', 'webp']) {
      await deleteFile('_billing/momo_qr.$ext');
    }
  }

  @override
  Future<SavedAudioFile> savePaymentProofBytes({
    required String orderId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final rel = '_billing/proof_${_sanitize(orderId)}.${_sanitize(extension)}';
    await _putObject(rel, bytes, mimeType);
    return SavedAudioFile(relativePath: rel, sizeBytes: bytes.length, mimeType: mimeType);
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> readPaymentProofFile(String orderId) async {
    final safeOrder = _sanitize(orderId);
    for (final ext in const ['jpg', 'png', 'webp']) {
      final uri = objectUri('_billing/proof_$safeOrder.$ext');
      final headers = signer.signRequest(method: 'GET', uri: uri, payloadBytes: const []);
      final res = await _client.get(uri, headers: headers);
      if (res.statusCode == 200) {
        return (
          bytes: res.bodyBytes,
          mimeType: LocalAudioFileStorage.allowedCoverExtensions[ext] ?? 'image/jpeg',
        );
      }
    }
    return null;
  }

  @override
  Future<void> deletePaymentProofFile(String orderId) async {
    final safeOrder = _sanitize(orderId);
    for (final ext in const ['jpg', 'png', 'webp']) {
      await deleteFile('_billing/proof_$safeOrder.$ext');
    }
  }

  @override
  File? resolveLocalFile(String relativePath) => null;
}
