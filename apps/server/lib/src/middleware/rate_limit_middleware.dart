import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';

class RateLimitPolicy {
  const RateLimitPolicy({
    required this.name,
    required this.maxRequests,
    required this.window,
  });

  final String name;
  final int maxRequests;
  final Duration window;
}

/// Sliding-window in-memory rate limiter protecting auth, upload, and general API routes.
class DreamRateLimiter {
  DreamRateLimiter({
    this.authPolicy = const RateLimitPolicy(
      name: 'auth',
      maxRequests: 10,
      window: Duration(minutes: 1),
    ),
    this.uploadPolicy = const RateLimitPolicy(
      name: 'upload',
      maxRequests: 20,
      window: Duration(minutes: 10),
    ),
    this.generalPolicy = const RateLimitPolicy(
      name: 'general',
      maxRequests: 240,
      window: Duration(minutes: 1),
    ),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final RateLimitPolicy authPolicy;
  final RateLimitPolicy uploadPolicy;
  final RateLimitPolicy generalPolicy;
  final DateTime Function() _clock;
  final Map<String, Queue<DateTime>> _hits = <String, Queue<DateTime>>{};

  static const Set<String> _authPaths = {
    'api/v1/auth/login',
    'api/v1/auth/register',
    'api/v1/auth/google',
    'api/v1/auth/forgot-password',
    'api/v1/auth/reset-password',
    'api/v1/auth/verify-email/request',
    'api/v1/auth/verify-email/confirm',
  };

  static const Set<String> _uploadPaths = {
    'api/v1/tracks/upload',
    'api/v1/users/me/wallpapers',
    'api/v1/admin/momo-qr',
  };

  RateLimitPolicy _policyFor(Request req) {
    final path = req.url.path;
    if (req.method == 'POST' && _authPaths.contains(path)) {
      return authPolicy;
    }
    if (req.method == 'POST' &&
        (_uploadPaths.contains(path) || path.endsWith('/submit-proof'))) {
      return uploadPolicy;
    }
    return generalPolicy;
  }

  String _extractClientIp(Request req) {
    final cfIp = req.headers['cf-connecting-ip']?.trim();
    if (cfIp != null && cfIp.isNotEmpty) return cfIp;
    final forwarded = req.headers['x-forwarded-for']?.split(',').first.trim();
    if (forwarded != null && forwarded.isNotEmpty) return forwarded;
    final connInfo = req.context['shelf.io.connection_info'];
    if (connInfo is HttpConnectionInfo) {
      return connInfo.remoteAddress.address;
    }
    return 'local';
  }

  void reset() => _hits.clear();

  Middleware get middleware {
    return (Handler innerHandler) {
      return (Request req) async {
        // Never rate-limit CORS preflight, WebSocket upgrades, or health probes.
        if (req.method == 'OPTIONS' ||
            req.url.path == 'health' ||
            (req.headers['upgrade'] ?? '').toLowerCase() == 'websocket') {
          return innerHandler(req);
        }

        final policy = _policyFor(req);
        final ip = _extractClientIp(req);
        final bucketKey = '${policy.name}|$ip';
        final now = _clock().toUtc();
        final cutoff = now.subtract(policy.window);

        final queue = _hits.putIfAbsent(bucketKey, Queue<DateTime>.new);
        while (queue.isNotEmpty && queue.first.isBefore(cutoff)) {
          queue.removeFirst();
        }

        if (queue.length >= policy.maxRequests) {
          final oldest = queue.first;
          final retryAfterSec = oldest
              .add(policy.window)
              .difference(now)
              .inSeconds
              .clamp(1, policy.window.inSeconds);
          return Response(
            429,
            body: jsonEncode({
              'success': false,
              'data': null,
              'error': {
                'code': 'RATE_LIMITED',
                'message':
                    'Bạn gửi quá nhiều yêu cầu. Vui lòng thử lại sau $retryAfterSec giây.',
              },
            }),
            headers: {
              'content-type': 'application/json; charset=utf-8',
              'retry-after': '$retryAfterSec',
              'x-ratelimit-limit': '${policy.maxRequests}',
              'x-ratelimit-remaining': '0',
            },
          );
        }

        queue.addLast(now);
        // Periodically prune stale buckets to prevent unbounded memory growth.
        if (_hits.length > 5000) {
          _hits.removeWhere((_, q) => q.isEmpty || q.last.isBefore(cutoff));
        }

        final remaining = (policy.maxRequests - queue.length).clamp(0, policy.maxRequests);
        final response = await innerHandler(req);
        return response.change(
          headers: {
            'x-ratelimit-limit': '${policy.maxRequests}',
            'x-ratelimit-remaining': '$remaining',
          },
        );
      };
    };
  }
}
