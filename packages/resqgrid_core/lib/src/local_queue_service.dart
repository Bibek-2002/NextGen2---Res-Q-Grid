import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalQueueService {
  static const _key = 'pending_sos_queue';
  static final ValueNotifier<int> queueLengthNotifier = ValueNotifier<int>(0);

  static Future<List<Map<String, dynamic>>> getQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) {
      queueLengthNotifier.value = 0;
      return [];
    }
    final decoded = List<Map<String, dynamic>>.from(jsonDecode(raw));
    queueLengthNotifier.value = decoded.length;
    return decoded;
  }

  static Future<void> addToQueue(Map<String, dynamic> item) async {
    final queue = await getQueue();
    final id = item['clientId'] ?? item['id'];
    if (id != null && queue.any((e) => (e['clientId'] ?? e['id']) == id)) {
      return;
    }
    queue.add(item);
    await _save(queue);
  }

  static Future<void> removeFromQueue(String id) async {
    final queue = await getQueue();
    queue.removeWhere((item) => (item['clientId'] ?? item['id']) == id);
    await _save(queue);
  }

  static Future<void> updateLocalStatus(String id, String status) async {
    final queue = await getQueue();
    for (final item in queue) {
      if ((item['clientId'] ?? item['id']) == id) {
        item['localStatus'] = status;
      }
    }
    await _save(queue);
  }

  static Future<void> clearQueue() async {
    await _save([]);
  }

  static Future<void> _save(List<Map<String, dynamic>> queue) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(queue));
    queueLengthNotifier.value = queue.length;
  }
}
