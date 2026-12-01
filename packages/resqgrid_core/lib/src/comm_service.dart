import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import 'local_queue_service.dart';
import 'relay_service.dart';

enum SosDeliveryMode {
  direct,
  relayed,
  queued,
}

class SosSendResult {
  final SosDeliveryMode mode;
  final String message;
  final String clientId;

  const SosSendResult({
    required this.mode,
    required this.message,
    required this.clientId,
  });
}

typedef ConnectivityChecker = Future<bool> Function();
typedef SosUploader = Future<void> Function(Map<String, dynamic> payload);
typedef PeerSender = Future<bool> Function(Map<String, dynamic> message);

class CommService {
  static final RelayService _relay = RelayService();
  static bool _initialized = false;
  static const _uuid = Uuid();
  static StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  static String _baseUrl = '';
  static String? _currentUserId;
  static String? _currentToken;

  static final ValueNotifier<bool> isOnlineNotifier = ValueNotifier<bool>(true);
  static ValueNotifier<int> get peerCountNotifier => _relay.peerCountNotifier;
  static ValueNotifier<bool> get searchingNotifier => _relay.searchingNotifier;
  static ValueNotifier<int> get queueLengthNotifier => LocalQueueService.queueLengthNotifier;

  // Test hooks (overridable in unit tests)
  static ConnectivityChecker? testConnectivityChecker;
  static SosUploader? testUploader;
  static PeerSender? testPeerSender;

  static void configure({
    required String baseUrl,
    String? userId,
    String? token,
  }) {
    _baseUrl = baseUrl;
    _currentUserId = userId;
    _currentToken = token;
  }

  static Future<void> init(
    String deviceName, {
    required String baseUrl,
    String? userId,
    String? token,
  }) async {
    configure(baseUrl: baseUrl, userId: userId, token: token);
    if (_initialized) return;
    _initialized = true;

    _relay.onMessageReceived = (data) async {
      if (data['type'] == 'sos_ack' && data['clientId'] != null) {
        await LocalQueueService.removeFromQueue(data['clientId'].toString());
        return;
      }
      if (data['type'] == 'sos_relay' && data['payload'] is Map) {
        final payload = Map<String, dynamic>.from(data['payload'] as Map);
        payload['localStatus'] = 'Relayed';
        if (_currentUserId != null) {
          payload['relayedBy'] = _currentUserId;
        }
        if (_currentToken != null && (payload['token'] == null || (payload['token'] as String).isEmpty)) {
          payload['token'] = _currentToken;
        }
        await LocalQueueService.addToQueue(payload);
        await flushQueue();
      }
    };

    await _relay.start(deviceName);

    try {
      final results = await Connectivity().checkConnectivity();
      isOnlineNotifier.value = results.any((r) => r != ConnectivityResult.none);
      _connectivitySub = Connectivity().onConnectivityChanged.listen((results) async {
        final hasInternet = results.any((r) => r != ConnectivityResult.none);
        isOnlineNotifier.value = hasInternet;
        if (hasInternet) {
          await flushQueue();
        }
      });
    } catch (_) {
      // Ignore in test environments without platform channel
    }

    await LocalQueueService.getQueue();
    await flushQueue();
  }

  static Future<void> dispose() async {
    await _connectivitySub?.cancel();
    _connectivitySub = null;
    await _relay.stop();
    _initialized = false;
  }

  static Future<bool> _hasInternet() async {
    if (testConnectivityChecker != null) {
      return testConnectivityChecker!();
    }
    try {
      final results = await Connectivity().checkConnectivity();
      final online = results.any((r) => r != ConnectivityResult.none);
      isOnlineNotifier.value = online;
      return online;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _uploadPayload(Map<String, dynamic> payload) async {
    if (testUploader != null) {
      await testUploader!(payload);
      return;
    }
    final token = (payload['token'] as String?) ?? _currentToken;
    if (token == null || token.isEmpty) {
      throw Exception('Missing auth token for SOS upload');
    }
    if (_baseUrl.isEmpty) {
      throw Exception('Base URL not configured');
    }

    final body = <String, dynamic>{
      'location': {
        'lat': payload['lat'],
        'lng': payload['lng'],
      },
      'evidenceType': payload['evidenceType'],
      'description': payload['description'] ?? '',
      'clientId': payload['clientId'] ?? payload['id'],
      'capturedAt': payload['capturedAt'] ?? payload['createdAt'],
      if (payload['victimCount'] != null) 'victimCount': payload['victimCount'],
      if (payload['mediaURL'] != null) 'mediaURL': payload['mediaURL'],
      if (payload['relayedBy'] != null) 'relayedBy': payload['relayedBy'],
    };

    final res = await http.post(
      Uri.parse('$_baseUrl/sos'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Upload failed (${res.statusCode}): ${res.body}');
    }
  }

  static Future<SosSendResult> submitSOS({
    required String token,
    required double lat,
    required double lng,
    required String evidenceType,
    required String description,
    int? victimCount,
    String? mediaURL,
    String? clientId,
  }) async {
    final id = clientId ?? _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();
    final payload = <String, dynamic>{
      'id': id,
      'clientId': id,
      'token': token,
      'lat': lat,
      'lng': lng,
      'evidenceType': evidenceType,
      'description': description,
      if (victimCount != null) 'victimCount': victimCount,
      if (mediaURL != null) 'mediaURL': mediaURL,
      'localStatus': 'Queued',
      'createdAt': nowIso,
      'capturedAt': nowIso,
    };

    final online = await _hasInternet();
    if (online) {
      try {
        await _uploadPayload(payload);
        return SosSendResult(
          mode: SosDeliveryMode.direct,
          message: 'Sent directly',
          clientId: id,
        );
      } catch (_) {
        // Fall through to relay/queue
      }
    }

    await LocalQueueService.addToQueue(payload);

    bool relayed = false;
    if (testPeerSender != null) {
      relayed = await testPeerSender!({'type': 'sos_relay', 'payload': payload});
    } else if (_relay.hasConnectedPeers) {
      await _relay.sendToAllConnected({'type': 'sos_relay', 'payload': payload});
      relayed = true;
    }

    if (relayed) {
      await LocalQueueService.updateLocalStatus(id, 'Relayed');
      return SosSendResult(
        mode: SosDeliveryMode.relayed,
        message: 'Relayed via nearby device',
        clientId: id,
      );
    }

    return SosSendResult(
      mode: SosDeliveryMode.queued,
      message: 'Saved, will send automatically',
      clientId: id,
    );
  }

  static Future<int> flushQueue([void Function(int remaining)? onProgress]) async {
    final online = await _hasInternet();
    if (!online) return 0;

    final queue = await LocalQueueService.getQueue();
    int sentCount = 0;
    int remaining = queue.length;

    for (final item in queue) {
      final id = (item['clientId'] ?? item['id']) as String?;
      try {
        await _uploadPayload(item);
        if (id != null) {
          await LocalQueueService.removeFromQueue(id);
          if (_relay.hasConnectedPeers) {
            try {
              await _relay.sendToAllConnected({'type': 'sos_ack', 'clientId': id});
            } catch (_) {
              // Best-effort ACK back to nearby sender
            }
          }
        }
        sentCount++;
        remaining--;
        onProgress?.call(remaining);
      } catch (_) {
        // Keep in queue for next retry
      }
    }
    return sentCount;
  }

  static Future<bool> retryItem(String id) async {
    final queue = await LocalQueueService.getQueue();
    final idx = queue.indexWhere((item) => (item['clientId'] ?? item['id']) == id);
    if (idx == -1) return false;
    try {
      await _uploadPayload(queue[idx]);
      await LocalQueueService.removeFromQueue(id);
      return true;
    } catch (_) {
      return false;
    }
  }
}
