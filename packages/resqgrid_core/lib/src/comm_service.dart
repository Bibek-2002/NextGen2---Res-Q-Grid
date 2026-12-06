import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import 'local_queue_service.dart';
import 'relay_service.dart';

enum SosDeliveryMode {
  direct,
  relayed,
  lora,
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
typedef LoraHealthChecker = Future<String?> Function();
typedef LoraSosSender = Future<bool> Function(Map<String, dynamic> payload);
typedef LoraInboxFetcher = Future<List<Map<String, dynamic>>> Function();

class CommService {
  static final RelayService _relay = RelayService();
  static bool _initialized = false;
  static const _uuid = Uuid();
  static const int maxHops = 5;
  static const String loraBaseUrl = 'http://192.168.4.1';
  static const MethodChannel _loraWifiChannel = MethodChannel('org.resqgrid/lora_wifi');
  static StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  static Timer? _loraProbeTimer;

  static String _baseUrl = '';
  static String? _currentUserId;
  static String? _currentToken;
  static final Set<String> _seenClientIds = <String>{};

  static final ValueNotifier<bool> isOnlineNotifier = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> loraConnectedNotifier = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> loraNodeNameNotifier = ValueNotifier<String?>(null);
  static ValueNotifier<int> get peerCountNotifier => _relay.peerCountNotifier;
  static ValueNotifier<bool> get searchingNotifier => _relay.searchingNotifier;
  static ValueNotifier<int> get queueLengthNotifier => LocalQueueService.queueLengthNotifier;

  // Test hooks (overridable in unit tests)
  static ConnectivityChecker? testConnectivityChecker;
  static SosUploader? testUploader;
  static PeerSender? testPeerSender;
  static LoraHealthChecker? testLoraHealthChecker;
  static LoraSosSender? testLoraSosSender;
  static LoraInboxFetcher? testLoraInboxFetcher;

  static void resetForTest() {
    _seenClientIds.clear();
    loraConnectedNotifier.value = false;
    loraNodeNameNotifier.value = null;
    testConnectivityChecker = null;
    testUploader = null;
    testPeerSender = null;
    testLoraHealthChecker = null;
    testLoraSosSender = null;
    testLoraInboxFetcher = null;
  }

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

    _relay.onMessageReceived = (data, fromEndpointId) async {
      await handleRelayMessage(data, fromEndpointId: fromEndpointId);
    };

    _relay.onPeerConnected = (endpointId) async {
      await _forwardQueueToPeer(endpointId);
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

    _loraProbeTimer?.cancel();
    _loraProbeTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      syncWithLoraNode();
    });

    await LocalQueueService.getQueue();
    await flushQueue();
    await syncWithLoraNode();
  }

  /// Handles an incoming P2P message (supports multi-hop A -> B -> C and ACK back-propagation).
  static Future<void> handleRelayMessage(
    Map<String, dynamic> data, {
    String? fromEndpointId,
  }) async {
    final type = data['type'];
    if (type == 'sos_ack' && data['clientId'] != null) {
      final cid = data['clientId'].toString();
      await LocalQueueService.removeFromQueue(cid);
      // Forward ACK to other peers so upstream nodes (e.g., A via B) also clear their queue
      if (testPeerSender != null) {
        await testPeerSender!({'type': 'sos_ack', 'clientId': cid});
      } else if (_relay.hasConnectedPeers) {
        await _relay.sendToAllConnected({'type': 'sos_ack', 'clientId': cid}, excludeEndpointId: fromEndpointId);
      }
      return;
    }

    if (type == 'sos_relay' && data['payload'] is Map) {
      final payload = Map<String, dynamic>.from(data['payload'] as Map);
      final cid = (payload['clientId'] ?? payload['id'])?.toString();
      if (cid == null || cid.isEmpty) return;

      // Loop prevention: ignore if already seen or already queued
      final existingQueue = await LocalQueueService.getQueue();
      if (_seenClientIds.contains(cid) || existingQueue.any((e) => (e['clientId'] ?? e['id']) == cid)) {
        return;
      }
      _seenClientIds.add(cid);

      final currentHops = (payload['hopCount'] as num?)?.toInt() ?? 0;
      payload['hopCount'] = currentHops + 1;
      payload['localStatus'] = 'Relayed';
      if (_currentUserId != null) {
        payload['relayedBy'] = _currentUserId;
      }
      if (_currentToken != null && (payload['token'] == null || (payload['token'] as String).isEmpty)) {
        payload['token'] = _currentToken;
      }

      await LocalQueueService.addToQueue(payload);

      // 1) If this phone has internet, upload immediately and send ACK back
      final sent = await flushQueue();
      if (sent > 0) return;

      // 2) No internet here: multi-hop forward to OTHER connected peers (B -> C)
      if ((payload['hopCount'] as int) < maxHops) {
        if (testPeerSender != null) {
          await testPeerSender!({'type': 'sos_relay', 'payload': payload});
        } else if (_relay.hasConnectedPeers) {
          await _relay.sendToAllConnected(
            {'type': 'sos_relay', 'payload': payload},
            excludeEndpointId: fromEndpointId,
          );
        }
      }

      // 3) Also try LoRa node if this phone is in range of ResQGrid-A/B
      await syncWithLoraNode();
    }
  }

  static Future<void> _forwardQueueToPeer(String endpointId) async {
    final online = await _hasInternet();
    if (online) {
      await flushQueue();
      return;
    }
    final queue = await LocalQueueService.getQueue();
    for (final item in queue) {
      final hops = (item['hopCount'] as num?)?.toInt() ?? 0;
      if (hops >= maxHops) continue;
      await _relay.sendToEndpoint(endpointId, {'type': 'sos_relay', 'payload': item});
    }
  }

  static Future<void> dispose() async {
    await _connectivitySub?.cancel();
    _connectivitySub = null;
    _loraProbeTimer?.cancel();
    _loraProbeTimer = null;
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

  static Future<String?> _checkLoraNode() async {
    if (testLoraHealthChecker != null) {
      return testLoraHealthChecker!();
    }
    try {
      final res = await http.get(Uri.parse('$loraBaseUrl/health')).timeout(const Duration(milliseconds: 800));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && data['node'] != null) {
          return data['node'].toString();
        }
        return 'ResQGrid-LoRa';
      }
    } catch (_) {}
    return null;
  }

  static Future<bool> _sendToLoraNode(Map<String, dynamic> payload) async {
    if (testLoraSosSender != null) {
      return testLoraSosSender!(payload);
    }
    try {
      final body = {
        'clientId': payload['clientId'] ?? payload['id'],
        'evidenceType': payload['evidenceType'] ?? 'Rescue',
        'victimCount': payload['victimCount'] ?? 1,
        'description': payload['description'] ?? 'SOS',
        'lat': payload['lat'] ?? 0.0,
        'lng': payload['lng'] ?? 0.0,
      };
      final res = await http
          .post(
            Uri.parse('$loraBaseUrl/api/sos'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 2));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> _fetchLoraInbox() async {
    if (testLoraInboxFetcher != null) {
      return testLoraInboxFetcher!();
    }
    try {
      final res = await http.get(Uri.parse('$loraBaseUrl/api/inbox')).timeout(const Duration(seconds: 2));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (_) {}
    return [];
  }

  /// Automatically detects if a LoRa node (192.168.4.1) is in range:
  /// - Pushes queued SOS reports to LoRa TX if offline
  /// - Pulls received LoRa SOS reports from LoRa RX and uploads them if online
  static Future<void> syncWithLoraNode() async {
    final nodeName = await _checkLoraNode();
    final connected = nodeName != null;
    loraConnectedNotifier.value = connected;
    loraNodeNameNotifier.value = nodeName;
    if (!connected) {
      final online = await _hasInternet();
      if (!online && testLoraHealthChecker == null) {
        try {
          await _loraWifiChannel.invokeMethod('connectLoraIfInRange');
        } catch (_) {}
      }
      return;
    }

    // 1. Pull any LoRa-received SOS messages from Node B inbox
    final inboxItems = await _fetchLoraInbox();
    for (final item in inboxItems) {
      final cid = item['clientId']?.toString();
      if (cid == null || cid.isEmpty || _seenClientIds.contains(cid)) continue;
      _seenClientIds.add(cid);
      await LocalQueueService.addToQueue({
        'id': cid,
        'clientId': cid,
        'token': _currentToken,
        'lat': item['lat'] ?? 0.0,
        'lng': item['lng'] ?? 0.0,
        'evidenceType': item['evidenceType'] ?? 'Rescue',
        'description': item['description'] ?? 'LoRa SOS',
        if (item['victimCount'] != null) 'victimCount': item['victimCount'],
        'localStatus': 'FromLoRa',
        'createdAt': DateTime.now().toIso8601String(),
        'capturedAt': DateTime.now().toIso8601String(),
      });
    }

    // 2. If internet is available, upload everything (including pulled LoRa items)
    final online = await _hasInternet();
    if (online) {
      await flushQueue();
      return;
    }

    // 3. Offline + connected to LoRa node: transmit locally queued SOS over LoRa
    final queue = await LocalQueueService.getQueue();
    for (final item in queue) {
      if (item['localStatus'] == 'FromLoRa') continue; // Don't re-transmit what came from LoRa
      final id = (item['clientId'] ?? item['id'])?.toString();
      final ok = await _sendToLoraNode(item);
      if (ok && id != null) {
        await LocalQueueService.removeFromQueue(id);
      }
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
    _seenClientIds.add(id);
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
      'hopCount': 0,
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
        // Fall through to LoRa / relay / queue
      }
    }

    // Check if LoRa node (192.168.4.1) is connected right now
    final loraNode = await _checkLoraNode();
    if (loraNode != null) {
      loraConnectedNotifier.value = true;
      loraNodeNameNotifier.value = loraNode;
      final sentViaLora = await _sendToLoraNode(payload);
      if (sentViaLora) {
        return SosSendResult(
          mode: SosDeliveryMode.lora,
          message: 'Sent via LoRa ($loraNode)',
          clientId: id,
        );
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
          if (testPeerSender != null) {
            await testPeerSender!({'type': 'sos_ack', 'clientId': id});
          } else if (_relay.hasConnectedPeers) {
            try {
              await _relay.sendToAllConnected({'type': 'sos_ack', 'clientId': id});
            } catch (_) {}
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
