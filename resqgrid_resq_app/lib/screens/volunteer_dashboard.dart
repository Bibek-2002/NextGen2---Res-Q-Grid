import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../config.dart';
import '../services/api_service.dart';
import '../services/realtime_service.dart';
import 'login_screen.dart';

class VolunteerDashboard extends StatefulWidget {
  final SessionData session;

  const VolunteerDashboard({super.key, required this.session});

  @override
  State<VolunteerDashboard> createState() => _VolunteerDashboardState();
}

class _VolunteerDashboardState extends State<VolunteerDashboard> with SingleTickerProviderStateMixin {
  late TabController _tabs;
  final RealtimeService _realtime = RealtimeService();
  Timer? _fallbackTimer;
  Timer? _gpsTimer;

  List<Map<String, dynamic>> _incidents = [];
  List<Map<String, dynamic>> _knowledge = [];
  List<Map<String, dynamic>> _facilities = [];
  List<Map<String, dynamic>> _mySubmissions = [];
  List<Map<String, dynamic>> _queue = [];
  Position? _userPos;

  bool _loading = true;
  bool _showIncidentMap = false;
  bool _sharingBoatGps = false;
  String? _highPriorityAlert;
  String? _error;

  // Knowledge form
  final _kDesc = TextEditingController();
  final _kVillage = TextEditingController();
  final _kSearch = TextEditingController();
  String _kCategory = 'Road';
  File? _kPhoto;
  bool _kSaving = false;
  String? _kStatus;

  // Field evidence form
  final _evDesc = TextEditingController();
  final _evVictims = TextEditingController();
  String _evType = 'Rescue';

  static const _categories = [
    'Road', 'Bridge', 'Shelter', 'BoatLaunchPoint', 'WaterDepth',
    'VillageContact', 'LocalLanguage', 'MedicalResource', 'LivestockArea', 'DangerZone',
  ];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    CommService.init(
      'Volunteer-${widget.session.userName}',
      baseUrl: AppConfig.baseUrl,
      userId: widget.session.userId,
      token: widget.session.token,
    );
    _realtime.onEvent = (event, data) {
      if (event == 'incident-updated') {
        if (data is Map && data['priority'] == 'High' && data['status'] == 'Open') {
          if (mounted) {
            setState(() {
              _highPriorityAlert = 'High-priority incident at ${data['village'] ?? 'nearby'}!';
            });
          }
        }
        _loadAll();
      }
    };
    _realtime.connect();
    _fallbackTimer = Timer.periodic(const Duration(seconds: 20), (_) => _loadAll());
    _loadAll();
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _gpsTimer?.cancel();
    _realtime.dispose();
    _tabs.dispose();
    _kDesc.dispose();
    _kVillage.dispose();
    _kSearch.dispose();
    _evDesc.dispose();
    _evVictims.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      try {
        _userPos = await Geolocator.getLastKnownPosition();
      } catch (_) {}

      final results = await Future.wait([
        ApiService.getIncidents(widget.session.token),
        ApiService.getKnowledge(widget.session.token, search: _kSearch.text.trim()),
        ApiService.getCampsHospitals(widget.session.token),
        ApiService.getMyReports(widget.session.token),
      ]);
      final q = await LocalQueueService.getQueue();

      final incs = (results[0]).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (_userPos != null) {
        incs.sort((a, b) {
          final pA = a['priority'] == 'High' ? 0 : (a['priority'] == 'Medium' ? 1 : 2);
          final pB = b['priority'] == 'High' ? 0 : (b['priority'] == 'Medium' ? 1 : 2);
          if (pA != pB) return pA.compareTo(pB);
          return _distMeters(a['location']).compareTo(_distMeters(b['location']));
        });
      }

      if (mounted) {
        setState(() {
          _incidents = incs;
          _knowledge = (results[1]).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _facilities = (results[2]).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _mySubmissions = (results[3]).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _queue = q;
        });
      }
    } on UnauthorizedException {
      await SessionService.clearSession();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    } catch (_) {
      final q = await LocalQueueService.getQueue();
      if (mounted) {
        setState(() {
          _error = 'Offline or server unreachable — relay & queue active';
          _queue = q;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double _distMeters(dynamic loc) {
    if (_userPos == null || loc is! Map || loc['lat'] == null || loc['lng'] == null) {
      return double.infinity;
    }
    return Geolocator.distanceBetween(
      _userPos!.latitude,
      _userPos!.longitude,
      (loc['lat'] as num).toDouble(),
      (loc['lng'] as num).toDouble(),
    );
  }

  Future<void> _updateIncidentAction(String id, String status, String note) async {
    try {
      await ApiService.updateIncidentStatus(widget.session.token, id, status, note: note);
      await _loadAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Updated: $note')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Update failed: $e')));
      }
    }
  }

  void _showIncidentDetail(Map<String, dynamic> inc) {
    final timeline = (inc['timeline'] as List?) ?? [];
    final reports = (inc['relatedReports'] as List?) ?? [];
    final conf = ((inc['confidenceScore'] ?? 0) as num).toDouble();
    final hasConflict = reports.any((r) => (r as Map)['status'] == 'Conflicting');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(inc['village']?.toString() ?? 'Unknown location', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('Priority: ${inc['priority']} • Status: ${inc['status']} • Victims: ${inc['estimatedVictims'] ?? '?'}'),
            Text('Needs: ${((inc['needs'] as List?) ?? []).join(', ')}'),
            const SizedBox(height: 8),
            Text('Confidence: ${(conf * 100).round()}%'),
            LinearProgressIndicator(value: conf.clamp(0.0, 1.0), color: conf > 0.6 ? Colors.green : Colors.orange),
            if (hasConflict)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                color: Colors.red.shade50,
                child: const Text('CONFLICTING REPORTS — Verify victim count on site', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              ),
            const SizedBox(height: 12),
            Builder(builder: (_) {
              final currentStatus = inc['status']?.toString() ?? 'Open';
              final isInProgress = currentStatus == 'InProgress';
              final isResolved = currentStatus == 'Resolved';
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton(
                    style: isInProgress
                        ? ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white)
                        : ElevatedButton.styleFrom(backgroundColor: Colors.grey.shade200, foregroundColor: Colors.black87),
                    onPressed: () {
                      Navigator.pop(context);
                      _updateIncidentAction(inc['_id'].toString(), 'InProgress', 'Volunteer reached location');
                    },
                    child: Text(isInProgress ? 'Reached ✓' : 'Reached'),
                  ),
                  ElevatedButton(
                    style: isResolved
                        ? ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white)
                        : ElevatedButton.styleFrom(backgroundColor: Colors.grey.shade200, foregroundColor: Colors.black87),
                    onPressed: () {
                      Navigator.pop(context);
                      _updateIncidentAction(inc['_id'].toString(), 'Resolved', 'Victims rescued safely');
                    },
                    child: Text(isResolved ? 'Rescued ✓' : 'Rescued'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _updateIncidentAction(inc['_id'].toString(), 'Open', 'Needs more help / boat support');
                    },
                    child: const Text('Needs more help'),
                  ),
                ],
              );
            }),
            const Divider(height: 24),
            Text('Related Reports (${reports.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
            ...reports.map((r) {
              final m = r as Map;
              return ListTile(
                dense: true,
                title: Text('${m['source']} • ${m['status']}'),
                subtitle: Text(m['description']?.toString() ?? ''),
              );
            }),
            const Divider(height: 24),
            const Text('Timeline', style: TextStyle(fontWeight: FontWeight.bold)),
            ...timeline.map((t) {
              final m = t as Map;
              return ListTile(dense: true, title: Text(m['action']?.toString() ?? ''), subtitle: Text('${m['actor']} • ${m['timestamp'] ?? ''}'));
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _submitFieldEvidence() async {
    _evDesc.clear();
    _evVictims.clear();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Submit Field Evidence'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _evType,
              items: ['Rescue', 'Food', 'Water', 'Medicine', 'Medical']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) {
                if (v != null) _evType = v;
              },
              decoration: const InputDecoration(labelText: 'Need Type'),
            ),
            TextField(controller: _evDesc, decoration: const InputDecoration(labelText: 'Description')),
            TextField(
              controller: _evVictims,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Victim count (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
                final res = await CommService.submitSOS(
                  token: widget.session.token,
                  lat: pos.latitude,
                  lng: pos.longitude,
                  evidenceType: _evType,
                  description: _evDesc.text.trim(),
                  victimCount: int.tryParse(_evVictims.text.trim()),
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Evidence: ${res.message}')));
                  _loadAll();
                }
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitKnowledge() async {
    if (_kDesc.text.trim().isEmpty) {
      setState(() => _kStatus = 'Description is required');
      return;
    }
    setState(() {
      _kSaving = true;
      _kStatus = null;
    });
    try {
      double? lat;
      double? lng;
      try {
        final pos = await Geolocator.getCurrentPosition();
        lat = pos.latitude;
        lng = pos.longitude;
      } catch (_) {}
      String? mediaUrl;
      if (_kPhoto != null) {
        final bytes = await _kPhoto!.readAsBytes();
        mediaUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      }
      final res = await ApiService.addKnowledge(
        widget.session.token,
        category: _kCategory,
        description: _kDesc.text.trim(),
        village: _kVillage.text.trim(),
        lat: lat,
        lng: lng,
        mediaURL: mediaUrl,
      );
      _kDesc.clear();
      _kPhoto = null;
      await _loadAll();
      if (mounted) setState(() => _kStatus = res['message']?.toString() ?? 'Saved');
    } catch (e) {
      if (mounted) setState(() => _kStatus = 'Error: $e');
    } finally {
      if (mounted) setState(() => _kSaving = false);
    }
  }

  Future<void> _pullFromEsp32() async {
    try {
      final items = await ApiService.fetchEsp32Queue();
      int uploaded = 0;
      for (final item in items) {
        final loc = item['location'] as Map?;
        await CommService.submitSOS(
          token: widget.session.token,
          lat: ((loc?['lat'] ?? 22.9868) as num).toDouble(),
          lng: ((loc?['lng'] ?? 87.8550) as num).toDouble(),
          evidenceType: item['evidenceType']?.toString() ?? 'Rescue',
          description: item['description']?.toString() ?? 'ESP32 offline node SOS',
          clientId: item['clientId']?.toString(),
        );
        uploaded++;
      }
      await _loadAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pulled & processed $uploaded SOS from ESP32 node')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Connect phone WiFi to "ResQGrid-SOS" first ($e)')),
        );
      }
    }
  }

  Future<void> _toggleBoatGps() async {
    if (_sharingBoatGps) {
      _gpsTimer?.cancel();
      _gpsTimer = null;
      setState(() => _sharingBoatGps = false);
      return;
    }
    setState(() => _sharingBoatGps = true);
    Future<void> send() async {
      try {
        final pos = await Geolocator.getCurrentPosition();
        await ApiService.updateVehicleLocation(widget.session.token, lat: pos.latitude, lng: pos.longitude, vehicleType: 'VolunteerBoat', active: true);
      } catch (_) {}
    }

    await send();
    _gpsTimer = Timer.periodic(const Duration(seconds: 15), (_) => send());
  }

  Future<void> _logout() async {
    await CommService.dispose();
    await SessionService.clearSession();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  Widget _buildRelayBar() {
    return ValueListenableBuilder<int>(
      valueListenable: CommService.peerCountNotifier,
      builder: (_, peers, _) {
        return ValueListenableBuilder<int>(
          valueListenable: CommService.queueLengthNotifier,
          builder: (_, qLen, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: CommService.loraConnectedNotifier,
              builder: (_, loraOk, _) {
                final loraName = CommService.loraNodeNameNotifier.value ?? 'Node';
                final loraPart = loraOk ? ' | LoRa: $loraName' : '';
                return Container(
                  width: double.infinity,
                  color: loraOk ? Colors.teal.shade50 : Colors.blue.shade50,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    'Nearby: ${peers > 0 ? "connected $peers peers" : "searching"} | Queue: $qLen$loraPart',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Volunteer — ${widget.session.userName}'),
        actions: [
          IconButton(icon: const Icon(Icons.add_alert), tooltip: 'Submit Field Evidence', onPressed: _submitFieldEvidence),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Incidents'),
            Tab(text: 'Knowledge'),
            Tab(text: 'Camps & Map'),
            Tab(text: 'Relay & ESP32'),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildRelayBar(),
          if (_highPriorityAlert != null)
            MaterialBanner(
              content: Text(_highPriorityAlert!),
              backgroundColor: Colors.red.shade50,
              actions: [
                TextButton(onPressed: () => setState(() => _highPriorityAlert = null), child: const Text('Dismiss')),
              ],
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_error!, style: const TextStyle(color: Colors.orange)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabs,
                    children: [
                      // Tab 1: Incidents
                      Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('${_incidents.length} incidents nearby'),
                                TextButton.icon(
                                  onPressed: () => setState(() => _showIncidentMap = !_showIncidentMap),
                                  icon: Icon(_showIncidentMap ? Icons.list : Icons.map),
                                  label: Text(_showIncidentMap ? 'List' : 'Map'),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _showIncidentMap
                                ? FlutterMap(
                                    options: const MapOptions(initialCenter: LatLng(22.9868, 87.8550), initialZoom: 11),
                                    children: [
                                      TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'org.resqgrid.volunteer'),
                                      MarkerLayer(
                                        markers: _incidents.where((i) => i['location']?['lat'] != null).map((inc) {
                                          final loc = inc['location'] as Map;
                                          return Marker(
                                            point: LatLng((loc['lat'] as num).toDouble(), (loc['lng'] as num).toDouble()),
                                            width: 36,
                                            height: 36,
                                            child: GestureDetector(
                                              onTap: () => _showIncidentDetail(inc),
                                              child: Icon(Icons.location_on, color: priorityColor(inc['priority']?.toString()), size: 32),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  )
                                : RefreshIndicator(
                                    onRefresh: _loadAll,
                                    child: ListView.builder(
                                      itemCount: _incidents.length,
                                      itemBuilder: (_, index) {
                                        final inc = _incidents[index];
                                        return Card(
                                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                          child: ListTile(
                                            onTap: () => _showIncidentDetail(inc),
                                            leading: CircleAvatar(backgroundColor: priorityColor(inc['priority']?.toString()), radius: 10),
                                            title: Text('${inc['village'] ?? 'Unknown'} • ${inc['priority']}'),
                                            subtitle: Text('Victims: ${inc['estimatedVictims'] ?? '?'} • ${inc['status']} • ${((inc['needs'] as List?) ?? []).join(', ')}'),
                                            trailing: const Icon(Icons.chevron_right),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                          ),
                        ],
                      ),

                      // Tab 2: Local Knowledge
                      ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          const Text('Add / Update Local Knowledge', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            initialValue: _kCategory,
                            items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _kCategory = v);
                            },
                            decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
                          ),
                          const SizedBox(height: 10),
                          TextField(controller: _kVillage, decoration: const InputDecoration(labelText: 'Village', border: OutlineInputBorder())),
                          const SizedBox(height: 10),
                          TextField(controller: _kDesc, maxLines: 2, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1024, imageQuality: 65);
                                  if (picked != null) setState(() => _kPhoto = File(picked.path));
                                },
                                icon: const Icon(Icons.camera_alt),
                                label: Text(_kPhoto == null ? 'Attach Photo' : 'Photo Attached'),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _kSaving ? null : _submitKnowledge,
                                  child: Text(_kSaving ? 'Saving...' : 'Submit Knowledge'),
                                ),
                              ),
                            ],
                          ),
                          if (_kStatus != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_kStatus!)),
                          const Divider(height: 28),
                          TextField(
                            controller: _kSearch,
                            decoration: const InputDecoration(labelText: 'Search Village Knowledge', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
                            onSubmitted: (_) => _loadAll(),
                          ),
                          const SizedBox(height: 10),
                          ..._knowledge.map((k) => Card(
                            child: ListTile(
                              title: Text('${k['category']} (${k['village'] ?? 'General'})'),
                              subtitle: Text(k['description']?.toString() ?? ''),
                            ),
                          )),
                        ],
                      ),

                      // Tab 3: Camps & Map + Boat GPS
                      Column(
                        children: [
                          SwitchListTile(
                            title: const Text('Share My Boat / Vehicle GPS'),
                            subtitle: const Text('Updates live every 15 seconds on Dashboard'),
                            value: _sharingBoatGps,
                            onChanged: (_) => _toggleBoatGps(),
                          ),
                          Expanded(
                            child: ListView.builder(
                              itemCount: _facilities.length,
                              itemBuilder: (_, index) {
                                final f = _facilities[index];
                                final resources = (f['resources'] as List?) ?? [];
                                return Card(
                                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  child: ListTile(
                                    leading: Icon(f['role'] == 'Hospital' ? Icons.local_hospital : Icons.holiday_village, color: Colors.blue),
                                    title: Text('${f['name']} (${f['role']})'),
                                    subtitle: Text(resources.map((r) => '${r['resourceType']}: ${r['quantity']}').join(' • ')),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),

                      // Tab 4: Relay Queue, ESP32 Pull, My Submissions
                      ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          ElevatedButton.icon(
                            onPressed: _pullFromEsp32,
                            icon: const Icon(Icons.router),
                            label: const Text('Pull SOS from ESP32 Node (192.168.4.1)'),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final sent = await CommService.flushQueue();
                              await _loadAll();
                              if (mounted) {
                                messenger.showSnackBar(SnackBar(content: Text('Flushed $sent queued SOS')));
                              }
                            },
                            icon: const Icon(Icons.cloud_upload),
                            label: Text('Flush Relay Queue (${_queue.length})'),
                          ),
                          const Divider(height: 28),
                          const Text('My Field Submissions', style: TextStyle(fontWeight: FontWeight.bold)),
                          ..._mySubmissions.map((s) => Card(
                            child: ListTile(
                              title: Text('${s['evidenceType']} — ${s['status']}'),
                              subtitle: Text(s['description']?.toString() ?? ''),
                            ),
                          )),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
