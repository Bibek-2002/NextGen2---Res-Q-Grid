import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key});

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _flushing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final q = await LocalQueueService.getQueue();
    if (mounted) {
      setState(() {
        _items = q;
        _loading = false;
      });
    }
  }

  Future<void> _flushAll() async {
    setState(() => _flushing = true);
    final sent = await CommService.flushQueue();
    await _load();
    if (mounted) {
      setState(() => _flushing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(sent > 0 ? 'Uploaded $sent queued SOS reports' : 'Still offline or upload failed')),
      );
    }
  }

  Future<void> _retryOne(String id) async {
    final ok = await CommService.retryItem(id);
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? 'Report uploaded!' : 'Upload failed — kept in queue')),
      );
    }
  }

  Future<void> _deleteOne(String id) async {
    await LocalQueueService.removeFromQueue(id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pending Offline Queue'),
        actions: [
          if (_items.isNotEmpty)
            _flushing
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : IconButton(
                    icon: const Icon(Icons.cloud_upload),
                    tooltip: 'Flush All',
                    onPressed: _flushAll,
                  ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_outline, size: 56, color: Colors.green),
                      SizedBox(height: 12),
                      Text('No pending offline SOS reports'),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    itemCount: _items.length,
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final id = (item['clientId'] ?? item['id'] ?? '').toString();
                      final status = item['localStatus']?.toString() ?? 'Queued';
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: ListTile(
                          leading: Icon(
                            status == 'Relayed' ? Icons.bluetooth_connected : Icons.schedule,
                            color: status == 'Relayed' ? Colors.purple : Colors.orange,
                          ),
                          title: Text('${item['evidenceType']} — ${item['description'] ?? ''}'),
                          subtitle: Text('Status: $status\nCaptured: ${item['capturedAt'] ?? item['createdAt'] ?? ''}'),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.refresh, color: Colors.blue),
                                tooltip: 'Retry now',
                                onPressed: () => _retryOne(id),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                tooltip: 'Delete',
                                onPressed: () => _deleteOne(id),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
