import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqgrid_core/resqgrid_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CommService.testConnectivityChecker = null;
    CommService.testUploader = null;
    CommService.testPeerSender = null;
  });

  group('LocalQueueService', () {
    test('adds, deduplicates by clientId, updates status, and removes items', () async {
      await LocalQueueService.clearQueue();
      expect(LocalQueueService.queueLengthNotifier.value, 0);

      await LocalQueueService.addToQueue({
        'clientId': 'cid-1',
        'evidenceType': 'Rescue',
        'description': 'Need boat',
      });
      await LocalQueueService.addToQueue({
        'clientId': 'cid-1',
        'evidenceType': 'Rescue',
        'description': 'Duplicate',
      });

      final q = await LocalQueueService.getQueue();
      expect(q.length, 1);
      expect(LocalQueueService.queueLengthNotifier.value, 1);

      await LocalQueueService.updateLocalStatus('cid-1', 'Relayed');
      final updated = await LocalQueueService.getQueue();
      expect(updated.first['localStatus'], 'Relayed');

      await LocalQueueService.removeFromQueue('cid-1');
      expect((await LocalQueueService.getQueue()).isEmpty, isTrue);
      expect(LocalQueueService.queueLengthNotifier.value, 0);
    });
  });

  group('CommService', () {
    test('submits directly when online', () async {
      bool uploaded = false;
      CommService.configure(baseUrl: 'https://example.invalid/api', userId: '1', token: 'tok');
      CommService.testConnectivityChecker = () async => true;
      CommService.testUploader = (payload) async {
        uploaded = true;
      };

      final res = await CommService.submitSOS(
        token: 'tok',
        lat: 22.98,
        lng: 87.85,
        evidenceType: 'Medical',
        description: 'Need ambulance',
      );

      expect(uploaded, isTrue);
      expect(res.mode, SosDeliveryMode.direct);
      expect((await LocalQueueService.getQueue()).isEmpty, isTrue);
    });

    test('relays via peer when offline and peer is available', () async {
      CommService.configure(baseUrl: 'https://example.invalid/api', userId: '1', token: 'tok');
      CommService.testConnectivityChecker = () async => false;
      CommService.testPeerSender = (msg) async => true;

      final res = await CommService.submitSOS(
        token: 'tok',
        lat: 22.98,
        lng: 87.85,
        evidenceType: 'Water',
        description: 'Need drinking water',
      );

      expect(res.mode, SosDeliveryMode.relayed);
      // Queued locally as Relayed for tracking until ACK
      final q = await LocalQueueService.getQueue();
      expect(q.length, 1);
    });

    test('queues locally when offline and no peer is available, then flushes when online', () async {
      CommService.configure(baseUrl: 'https://example.invalid/api', userId: '1', token: 'tok');
      CommService.testConnectivityChecker = () async => false;
      CommService.testPeerSender = (msg) async => false;

      final res = await CommService.submitSOS(
        token: 'tok',
        lat: 22.98,
        lng: 87.85,
        evidenceType: 'Food',
        description: 'Need food packets',
      );

      expect(res.mode, SosDeliveryMode.queued);
      expect((await LocalQueueService.getQueue()).length, 1);

      int uploads = 0;
      CommService.testConnectivityChecker = () async => true;
      CommService.testUploader = (_) async {
        uploads++;
      };

      final flushed = await CommService.flushQueue();
      expect(flushed, 1);
      expect(uploads, 1);
      expect((await LocalQueueService.getQueue()).isEmpty, isTrue);
    });
  });

  group('Priority & Status Theme', () {
    test('returns expected colors', () {
      expect(priorityColor('High'), const Color(0xFFE63946));
      expect(priorityColor('Medium'), const Color(0xFFF4A261));
      expect(priorityColor('Low'), const Color(0xFF2A9D8F));
      expect(statusColor('Open'), const Color(0xFFE63946));
      expect(statusColor('InProgress'), const Color(0xFFF4A261));
      expect(statusColor('Resolved'), const Color(0xFF2A9D8F));
    });
  });
}
