import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:nearby_connections/nearby_connections.dart';

class RelayService {
  static const String serviceId = 'com.resqgrid.relay';
  final Strategy strategy = Strategy.P2P_CLUSTER;

  final Map<String, String> _connectedEndpoints = {};
  final ValueNotifier<int> peerCountNotifier = ValueNotifier<int>(0);
  final ValueNotifier<bool> searchingNotifier = ValueNotifier<bool>(false);
  Function(Map<String, dynamic> data, String fromEndpointId)? onMessageReceived;
  Function(String endpointId)? onPeerConnected;

  Future<void> start(String deviceName) async {
    searchingNotifier.value = true;
    try {
      await Nearby().startAdvertising(
        deviceName,
        strategy,
        onConnectionInitiated: _onConnectionInitiated,
        onConnectionResult: (id, status) {
          if (status == Status.CONNECTED) {
            peerCountNotifier.value = _connectedEndpoints.length;
            onPeerConnected?.call(id);
          } else {
            _connectedEndpoints.remove(id);
            peerCountNotifier.value = _connectedEndpoints.length;
          }
        },
        onDisconnected: (id) {
          _connectedEndpoints.remove(id);
          peerCountNotifier.value = _connectedEndpoints.length;
        },
      );
    } catch (_) {
      // Ignore on unsupported platforms/tests
    }

    try {
      await Nearby().startDiscovery(
        deviceName,
        strategy,
        onEndpointFound: (id, name, foundServiceId) {
          Nearby().requestConnection(
            deviceName,
            id,
            onConnectionInitiated: _onConnectionInitiated,
            onConnectionResult: (connId, status) {
              if (status == Status.CONNECTED) {
                peerCountNotifier.value = _connectedEndpoints.length;
                onPeerConnected?.call(connId);
              } else {
                _connectedEndpoints.remove(connId);
                peerCountNotifier.value = _connectedEndpoints.length;
              }
            },
            onDisconnected: (connId) {
              _connectedEndpoints.remove(connId);
              peerCountNotifier.value = _connectedEndpoints.length;
            },
          );
        },
        onEndpointLost: (id) {},
      );
    } catch (_) {
      // Ignore on unsupported platforms/tests
    }
  }

  void _onConnectionInitiated(String id, ConnectionInfo info) {
    Nearby().acceptConnection(
      id,
      onPayLoadRecieved: (endpointId, payload) {
        if (payload.type == PayloadType.BYTES && payload.bytes != null) {
          try {
            final data = jsonDecode(utf8.decode(payload.bytes!));
            if (data is Map<String, dynamic>) {
              onMessageReceived?.call(data, endpointId);
            }
          } catch (_) {
            // Ignore malformed bytes
          }
        }
      },
    );
    _connectedEndpoints[id] = info.endpointName;
    peerCountNotifier.value = _connectedEndpoints.length;
  }

  Future<void> sendToAllConnected(Map<String, dynamic> data, {String? excludeEndpointId}) async {
    final bytes = utf8.encode(jsonEncode(data));
    for (final endpointId in List<String>.from(_connectedEndpoints.keys)) {
      if (excludeEndpointId != null && endpointId == excludeEndpointId) continue;
      await Nearby().sendBytesPayload(endpointId, bytes);
    }
  }

  Future<void> sendToEndpoint(String endpointId, Map<String, dynamic> data) async {
    if (!_connectedEndpoints.containsKey(endpointId)) return;
    final bytes = utf8.encode(jsonEncode(data));
    await Nearby().sendBytesPayload(endpointId, bytes);
  }

  bool get hasConnectedPeers => _connectedEndpoints.isNotEmpty;
  int get connectedPeerCount => _connectedEndpoints.length;

  Future<void> stop() async {
    searchingNotifier.value = false;
    try {
      await Nearby().stopAdvertising();
      await Nearby().stopDiscovery();
      await Nearby().stopAllEndpoints();
    } catch (_) {
      // Ignore on unsupported platforms/tests
    }
    _connectedEndpoints.clear();
    peerCountNotifier.value = 0;
  }
}
