import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../config.dart';
import '../services/api_service.dart';
import '../services/realtime_service.dart';
import 'login_screen.dart';

class RescueDashboard extends StatefulWidget {
  final SessionData session;

  const RescueDashboard({super.key, required this.session});

  @override
  State<RescueDashboard> createState() => _RescueDashboardState();
}

class _RescueDashboardState extends State<RescueDashboard> with SingleTickerProviderStateMixin {
  late TabController _tabs;
  final RealtimeService _realtime = RealtimeService();
  Timer? _fallbackTimer;
  Timer? _gpsTimer;

  List<dynamic> _incidents = [];
  List<dynamic> _knowledge = [];
  List<dynamic> _facilities = [];
  String? _statusFilter;
  String? _priorityFilter;
  bool _loading = true;
  bool _sharingGps = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    CommService.init(
      'Rescue-${widget.session.userName}',
      baseUrl: AppConfig.baseUrl,
      userId: widget.session.userId,
      token: widget.session.token,
    );
    _realtime.onEvent = (event, data) {
      if (event == 'incident-updated') {
        _load();
      }
    };
    _realtime.connect();
    _fallbackTimer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
    _load();
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _gpsTimer?.cancel();
    _realtime.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getIncidents(widget.session.token, status: _statusFilter, priority: _priorityFilter),
        ApiService.getKnowledge(widget.session.token),
        ApiService.getCampsHospitals(widget.session.token),
      ]);
      if (mounted) {
        setState(() {
          _incidents = results[0];
          _knowledge = results[1];
          _facilities = results[2];
        });
      }
    } on UnauthorizedException {
      await SessionService.clearSession();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load rescue data');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await ApiService.updateIncidentStatus(widget.session.token, id, status);
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to update status')));
      }
    }
  }

  Future<void> _acceptAssignment(String id) async {
    try {
      await ApiService.assignIncident(widget.session.token, id, team: widget.session.userName);
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to assign')));
      }
    }
  }

  Future<void> _toggleVehicleGps() async {
    if (_sharingGps) {
      _gpsTimer?.cancel();
      _gpsTimer = null;
      setState(() => _sharingGps = false);
      try {
        final pos = await Geolocator.getCurrentPosition();
        await ApiService.updateVehicleLocation(widget.session.token, lat: pos.latitude, lng: pos.longitude, active: false);
      } catch (_) {}
      return;
    }

    setState(() => _sharingGps = true);
    Future<void> push() async {
      try {
        final pos = await Geolocator.getCurrentPosition();
        await ApiService.updateVehicleLocation(widget.session.token, lat: pos.latitude, lng: pos.longitude, vehicleType: 'RescueBoat', active: true);
      } catch (_) {}
    }

    await push();
    _gpsTimer = Timer.periodic(const Duration(seconds: 15), (_) => push());
  }

  void _showIncidentDetail(Map<String, dynamic> inc) {
    final timeline = (inc['timeline'] as List?) ?? [];
    final reports = (inc['relatedReports'] as List?) ?? [];
    final village = inc['village']?.toString();
    final villageKnowledge = _knowledge.where((k) => village != null && k['village']?.toString().toLowerCase() == village.toLowerCase()).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(inc['village']?.toString() ?? 'Unknown location', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('Priority: ${inc['priority']} • Status: ${inc['status']} • Victims: ${inc['estimatedVictims'] ?? '?'}'),
            Text('Needs: ${((inc['needs'] as List?) ?? []).join(', ')}'),
            Text('Confidence: ${(((inc['confidenceScore'] ?? 0) as num) * 100).round()}%'),
            if (reports.any((r) => (r as Map)['status'] == 'Conflicting'))
              Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.all(10),
                color: Colors.red.shade50,
                child: const Text('CONFLICTING EVIDENCE DETECTED — Verify victim count on site', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                ElevatedButton(onPressed: () { Navigator.pop(context); _acceptAssignment(inc['_id'].toString()); }, child: const Text('Accept Assignment')),
                OutlinedButton(onPressed: () { Navigator.pop(context); _setStatus(inc['_id'].toString(), 'InProgress'); }, child: const Text('In Progress')),
                OutlinedButton(onPressed: () { Navigator.pop(context); _setStatus(inc['_id'].toString(), 'Resolved'); }, child: const Text('Resolve')),
              ],
            ),
            const Divider(height: 24),
            const Text('Village Local Knowledge', style: TextStyle(fontWeight: FontWeight.bold)),
            if (villageKnowledge.isEmpty)
              const Text('No local knowledge recorded for this village.')
            else
              ...villageKnowledge.map((k) => ListTile(dense: true, title: Text(k['category'].toString()), subtitle: Text(k['description'].toString()))),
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

  Future<void> _logout() async {
    await CommService.dispose();
    await SessionService.clearSession();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  Widget _buildMap() {
    final markers = <Marker>[];
    for (final raw in _incidents) {
      final i = raw as Map;
      final loc = i['location'] as Map?;
      if (loc == null || loc['lat'] == null) continue;
      markers.add(
        Marker(
          point: LatLng((loc['lat'] as num).toDouble(), (loc['lng'] as num).toDouble()),
          width: 36,
          height: 36,
          child: GestureDetector(
            onTap: () => _showIncidentDetail(Map<String, dynamic>.from(i)),
            child: Icon(Icons.location_on, color: priorityColor(i['priority']?.toString()), size: 32),
          ),
        ),
      );
    }
    for (final raw in _facilities) {
      final f = raw as Map;
      final loc = f['location'] as Map?;
      if (loc == null || loc['lat'] == null) continue;
      markers.add(
        Marker(
          point: LatLng((loc['lat'] as num).toDouble(), (loc['lng'] as num).toDouble()),
          width: 32,
          height: 32,
          child: Icon(f['role'] == 'Hospital' ? Icons.local_hospital : Icons.holiday_village, color: Colors.blue, size: 24),
        ),
      );
    }

    return FlutterMap(
      options: const MapOptions(initialCenter: LatLng(22.9868, 87.8550), initialZoom: 11),
      children: [
        TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'org.resqgrid.volunteer'),
        MarkerLayer(markers: markers),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Rescue Team — ${widget.session.userName}'),
        actions: [
          IconButton(
            icon: Icon(_sharingGps ? Icons.directions_boat : Icons.directions_boat_outlined, color: _sharingGps ? Colors.green : null),
            tooltip: _sharingGps ? 'Stop Vehicle GPS' : 'Share Vehicle GPS',
            onPressed: _toggleVehicleGps,
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Incidents'),
            Tab(text: 'Map'),
            Tab(text: 'Knowledge'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : TabBarView(
                  controller: _tabs,
                  children: [
                    Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            children: [
                              Expanded(
                                child: DropdownButton<String?>(
                                  isExpanded: true,
                                  value: _statusFilter,
                                  hint: const Text('All Status'),
                                  items: [null, 'Open', 'InProgress', 'Resolved']
                                      .map((s) => DropdownMenuItem(value: s, child: Text(s ?? 'All Status')))
                                      .toList(),
                                  onChanged: (v) {
                                    setState(() => _statusFilter = v);
                                    _load();
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButton<String?>(
                                  isExpanded: true,
                                  value: _priorityFilter,
                                  hint: const Text('All Priority'),
                                  items: [null, 'High', 'Medium', 'Low']
                                      .map((p) => DropdownMenuItem(value: p, child: Text(p ?? 'All Priority')))
                                      .toList(),
                                  onChanged: (v) {
                                    setState(() => _priorityFilter = v);
                                    _load();
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              itemCount: _incidents.length,
                              itemBuilder: (_, index) {
                                final inc = Map<String, dynamic>.from(_incidents[index] as Map);
                                return Card(
                                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  child: ListTile(
                                    onTap: () => _showIncidentDetail(inc),
                                    leading: CircleAvatar(backgroundColor: priorityColor(inc['priority']?.toString()), radius: 10),
                                    title: Text('${inc['village'] ?? 'Unknown'} (${inc['priority']})'),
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
                    _buildMap(),
                    ListView.builder(
                      itemCount: _knowledge.length,
                      itemBuilder: (_, index) {
                        final k = _knowledge[index] as Map;
                        return Card(
                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: ListTile(
                            title: Text('${k['category']} (${k['village'] ?? 'General'})'),
                            subtitle: Text(k['description']?.toString() ?? ''),
                          ),
                        );
                      },
                    ),
                  ],
                ),
    );
  }
}
