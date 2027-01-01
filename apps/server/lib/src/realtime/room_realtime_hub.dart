import 'dart:async';
import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _RoomSocketClient {
  _RoomSocketClient({
    required this.userId,
    required this.channel,
  });

  final String userId;
  final WebSocketChannel channel;
}

/// Real-time WebSocket hub synchronizing Listen Together rooms (< 150ms latency)
/// with server timestamps for clock-drift compensation and heartbeat keepalives.
class RoomRealtimeHub {
  final Map<String, Set<_RoomSocketClient>> _rooms = <String, Set<_RoomSocketClient>>{};

  int get activeConnectionCount {
    var total = 0;
    for (final clients in _rooms.values) {
      total += clients.length;
    }
    return total;
  }

  int connectionCountForRoom(String roomId) => _rooms[roomId]?.length ?? 0;

  /// Upgrades an authenticated HTTP request into a room-scoped WebSocket connection.
  FutureOr<Response> handleConnection(
    Request request, {
    required String roomId,
    required String userId,
    required Map<String, dynamic> initialRoomJson,
  }) {
    final handler = webSocketHandler(
      (WebSocketChannel channel, String? protocol) {
        final client = _RoomSocketClient(userId: userId, channel: channel);
        final bucket = _rooms.putIfAbsent(roomId, () => <_RoomSocketClient>{});
        bucket.add(client);

        _sendSafe(client, {
          'type': 'room.snapshot',
          'roomId': roomId,
          'serverTimestampMs': DateTime.now().toUtc().millisecondsSinceEpoch,
          'room': initialRoomJson,
        });

        channel.stream.listen(
          (dynamic raw) {
            if (raw is! String) return;
            try {
              final decoded = jsonDecode(raw);
              if (decoded is Map<String, dynamic> && decoded['type'] == 'ping') {
                _sendSafe(client, {
                  'type': 'pong',
                  'serverTimestampMs': DateTime.now().toUtc().millisecondsSinceEpoch,
                });
              }
            } catch (_) {}
          },
          onDone: () => _removeClient(roomId, client),
          onError: (_) => _removeClient(roomId, client),
          cancelOnError: true,
        );
      },
      pingInterval: const Duration(seconds: 25),
    );
    return handler(request);
  }

  void broadcastRoomEvent({
    required String roomId,
    required String type,
    Map<String, dynamic>? roomJson,
    Map<String, dynamic>? payload,
  }) {
    final clients = _rooms[roomId];
    if (clients == null || clients.isEmpty) return;
    final event = <String, dynamic>{
      'type': type,
      'roomId': roomId,
      'serverTimestampMs': DateTime.now().toUtc().millisecondsSinceEpoch,
      if (roomJson != null) 'room': roomJson,
      if (payload != null) ...payload,
    };
    final dead = <_RoomSocketClient>[];
    for (final client in clients.toList()) {
      if (!_sendSafe(client, event)) {
        dead.add(client);
      }
    }
    for (final d in dead) {
      _removeClient(roomId, d);
    }
  }

  void closeRoom(String roomId, {String reason = 'Chủ phòng đã đóng phòng nghe chung.'}) {
    final clients = _rooms.remove(roomId);
    if (clients == null) return;
    final event = {
      'type': 'room.closed',
      'roomId': roomId,
      'reason': reason,
      'serverTimestampMs': DateTime.now().toUtc().millisecondsSinceEpoch,
    };
    for (final client in clients) {
      _sendSafe(client, event);
      try {
        client.channel.sink.close();
      } catch (_) {}
    }
  }

  bool _sendSafe(_RoomSocketClient client, Map<String, dynamic> event) {
    try {
      client.channel.sink.add(jsonEncode(event));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _removeClient(String roomId, _RoomSocketClient client) {
    final clients = _rooms[roomId];
    if (clients == null) return;
    clients.remove(client);
    if (clients.isEmpty) {
      _rooms.remove(roomId);
    }
  }
}
