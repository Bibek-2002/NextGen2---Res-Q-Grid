import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config.dart';

class RealtimeService {
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  bool _disposed = false;

  final ValueNotifier<bool> connectedNotifier = ValueNotifier<bool>(false);
  void Function(String event, dynamic data)? onEvent;

  String _wsUrl() {
    final uri = Uri.parse(AppConfig.baseUrl);
    final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
    final hostPort = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    return '$scheme://$hostPort/ws';
  }

  void connect() {
    if (_disposed) return;
    _cleanup();
    try {
      _channel = WebSocketChannel.connect(Uri.parse(_wsUrl()));
      connectedNotifier.value = true;
      _sub = _channel!.stream.listen(
        (msg) {
          try {
            final parsed = jsonDecode(msg.toString());
            if (parsed is Map && parsed['event'] != null) {
              onEvent?.call(parsed['event'].toString(), parsed['data']);
            }
          } catch (_) {}
        },
        onError: (_) => _scheduleReconnect(),
        onDone: () => _scheduleReconnect(),
      );
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _channel?.sink.add('ping');
        } catch (_) {}
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    connectedNotifier.value = false;
    _cleanup();
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), connect);
  }

  void _cleanup() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _cleanup();
  }
}
