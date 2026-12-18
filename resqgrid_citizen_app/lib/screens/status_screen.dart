import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../services/api_service.dart';
import 'login_screen.dart';

class StatusScreen extends StatefulWidget {
  final String token;

  const StatusScreen({super.key, required this.token});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  List<dynamic> _reports = [];
  List<Map<String, dynamic>> _queued = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await CommService.flushQueue();
      final reports = await ApiService.getMyReports(widget.token);
      final queue = await LocalQueueService.getQueue();
      if (mounted) {
        setState(() {
          _reports = reports;
          _queued = queue;
        });
      }
    } on UnauthorizedException {
      await SessionService.clearSession();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    } catch (_) {
      final queue = await LocalQueueService.getQueue();
      if (mounted) {
        setState(() {
          _error = 'Could not reach server — showing local queue';
          _queued = queue;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _chainStepForReport(Map<String, dynamic> r) {
    final status = r['status']?.toString() ?? 'Pending';
    final incStatus = r['incidentStatus']?.toString();
    if (status == 'Reconciled' || status == 'Duplicate' || incStatus == 'InProgress' || incStatus == 'Resolved') {
      return 4; // Acknowledged
    }
    return 3; // Delivered
  }

  Widget _buildChain(int activeStep) {
    const steps = ['Sent', 'Relayed', 'Delivered', 'Acknowledged'];
    return Row(
      children: List.generate(steps.length, (i) {
        final done = (i + 1) <= activeStep;
        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: Divider(color: i == 0 ? Colors.transparent : (done ? Colors.green : Colors.grey.shade300), thickness: 2)),
                  Icon(
                    done ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 16,
                    color: done ? Colors.green : Colors.grey,
                  ),
                  Expanded(child: Divider(color: i == steps.length - 1 ? Colors.transparent : (done ? Colors.green : Colors.grey.shade300), thickness: 2)),
                ],
              ),
              const SizedBox(height: 2),
              Text(steps[i], style: TextStyle(fontSize: 10, color: done ? Colors.green.shade800 : Colors.grey)),
            ],
          ),
        );
      }),
    );
  }

  Uint8List? _decodeDataUrl(String? dataUrl) {
    if (dataUrl == null || !dataUrl.startsWith('data:image')) return null;
    final comma = dataUrl.indexOf(',');
    if (comma == -1) return null;
    try {
      return base64Decode(dataUrl.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  void _showDetail(Map<String, dynamic> report) {
    final timeline = (report['incidentTimeline'] as List?) ?? [];
    final bytes = _decodeDataUrl(report['mediaURL']?.toString());
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${report['evidenceType']} Report',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(report['description']?.toString() ?? 'No description'),
              const SizedBox(height: 8),
              if (report['incidentVillage'] != null)
                Text('Village: ${report['incidentVillage']} | Incident Status: ${report['incidentStatus'] ?? 'Open'}'),
              if (report['incidentConfidence'] != null)
                Text('Confidence: ${((report['incidentConfidence'] as num) * 100).round()}%'),
              if (bytes != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(bytes, height: 160, width: double.infinity, fit: BoxFit.cover),
                ),
              ],
              const SizedBox(height: 14),
              const Text('Incident Timeline', style: TextStyle(fontWeight: FontWeight.bold)),
              const Divider(),
              if (timeline.isEmpty)
                const Text('No timeline updates yet.')
              else
                ...timeline.map((item) {
                  final entry = item as Map;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.timeline, size: 18),
                    title: Text(entry['action']?.toString() ?? ''),
                    subtitle: Text('${entry['actor'] ?? ''} • ${entry['timestamp'] ?? ''}'),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My SOS Reports'),
        actions: [
          IconButton(onPressed: _loadReports, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadReports,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(_error!, style: const TextStyle(color: Colors.orange)),
                    ),
                  ..._queued.map((item) {
                    final step = item['localStatus'] == 'Relayed' ? 2 : 1;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${item['evidenceType']} (Offline ${item['localStatus'] ?? 'Queued'})',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(item['description']?.toString() ?? ''),
                            const SizedBox(height: 10),
                            _buildChain(step),
                          ],
                        ),
                      ),
                    );
                  }),
                  if (_reports.isEmpty && _queued.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('No SOS reports submitted yet.')),
                    ),
                  ..._reports.map((raw) {
                    final report = Map<String, dynamic>.from(raw as Map);
                    final step = _chainStepForReport(report);
                    final bytes = _decodeDataUrl(report['mediaURL']?.toString());
                    final isConflict = report['status'] == 'Conflicting';
                    return Card(
                      child: InkWell(
                        onTap: () => _showDetail(report),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (bytes != null) ...[
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Image.memory(bytes, width: 44, height: 44, fit: BoxFit.cover),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${report['evidenceType']} — ${report['status']}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: isConflict ? Colors.red : null,
                                          ),
                                        ),
                                        Text(report['description']?.toString() ?? ''),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                              const SizedBox(height: 10),
                              _buildChain(step),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}
