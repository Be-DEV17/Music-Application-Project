import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

class DreamRoomSocketEvent {
  const DreamRoomSocketEvent({
    required this.type,
    required this.serverTimestampMs,
    this.roomJson,
    this.reason,
  });

  final String type;
  final int serverTimestampMs;
  final Map<String, dynamic>? roomJson;
  final String? reason;
}

/// Manages a real-time WebSocket connection to `/ws/rooms/<roomId>`
/// with automatic exponential-backoff reconnection and heartbeat pings.
class DreamRoomSocketClient {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  bool _disposed = false;
  bool _connected = false;
  int _reconnectAttempts = 0;

  String? _baseUrl;
  String? _roomId;
  String? _accessToken;
  void Function(DreamRoomSocketEvent event)? _onEvent;
  void Function(bool connected)? _onConnectionChanged;

  bool get isConnected => _connected;

  void connect({
    required String baseUrl,
    required String roomId,
    required String accessToken,
    required void Function(DreamRoomSocketEvent event) onEvent,
    void Function(bool connected)? onConnectionChanged,
  }) {
    disconnect();
    _disposed = false;
    _baseUrl = baseUrl;
    _roomId = roomId;
    _accessToken = accessToken;
    _onEvent = onEvent;
    _onConnectionChanged = onConnectionChanged;
    _reconnectAttempts = 0;
    _openSocket();
  }

  Uri? _buildWsUri() {
    final base = _baseUrl;
    final roomId = _roomId;
    final token = _accessToken;
    if (base == null || roomId == null || token == null || token.isEmpty) {
      return null;
    }
    final parsed = Uri.tryParse(base);
    if (parsed == null) return null;
    final wsScheme = parsed.scheme == 'https' ? 'wss' : 'ws';
    return parsed.replace(
      scheme: wsScheme,
      path: '/ws/rooms/$roomId',
      queryParameters: {'token': token},
    );
  }

  void _openSocket() {
    if (_disposed) return;
    final uri = _buildWsUri();
    if (uri == null) return;
    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      _setConnected(true);
      _reconnectAttempts = 0;

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _channel?.sink.add(jsonEncode({'type': 'ping'}));
        } catch (_) {}
      });

      _sub = channel.stream.listen(
        (dynamic raw) {
          if (raw is! String) return;
          try {
            final decoded = jsonDecode(raw);
            if (decoded is! Map<String, dynamic>) return;
            final type = decoded['type'] as String? ?? '';
            if (type == 'pong' || type.isEmpty) return;
            final serverTs = (decoded['serverTimestampMs'] as num?)?.toInt() ??
                DateTime.now().toUtc().millisecondsSinceEpoch;
            final roomRaw = decoded['room'];
            _onEvent?.call(
              DreamRoomSocketEvent(
                type: type,
                serverTimestampMs: serverTs,
                roomJson: roomRaw is Map<String, dynamic> ? roomRaw : null,
                reason: decoded['reason'] as String?,
              ),
            );
          } catch (_) {}
        },
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _setConnected(false);
    _pingTimer?.cancel();
    if (_disposed || _roomId == null) return;
    _reconnectAttempts++;
    final delaySec = _reconnectAttempts == 1
        ? 1
        : (_reconnectAttempts == 2 ? 2 : 5);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySec), _openSocket);
  }

  void _setConnected(bool value) {
    if (_connected == value) return;
    _connected = value;
    _onConnectionChanged?.call(value);
  }

  void disconnect() {
    _disposed = true;
    _pingTimer?.cancel();
    _pingTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _roomId = null;
    _setConnected(false);
  }
}
