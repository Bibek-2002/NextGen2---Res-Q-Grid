import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqgrid_core/resqgrid_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import 'login_screen.dart';

class FacilitiesScreen extends StatefulWidget {
  final String token;

  const FacilitiesScreen({super.key, required this.token});

  @override
  State<FacilitiesScreen> createState() => _FacilitiesScreenState();
}

class _FacilitiesScreenState extends State<FacilitiesScreen> {
  List<Map<String, dynamic>> _facilities = [];
  Position? _userPos;
  bool _loading = true;
  bool _showMap = false;
  bool _nearbyOnly = true;
  String _roleFilter = 'All';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      try {
        _userPos = await Geolocator.getLastKnownPosition();
      } catch (_) {}

      final data = await ApiService.getCampsHospitals(widget.token);
      final list = data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (_userPos != null) {
        list.sort((a, b) => _distanceMeters(a).compareTo(_distanceMeters(b)));
      }
      final hasNearby = _userPos != null && list.any((f) => _distanceMeters(f) <= 50000);
      if (mounted) {
        setState(() {
          _facilities = list;
          _nearbyOnly = hasNearby;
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
      if (mounted) setState(() => _error = 'Could not load nearby camps & hospitals');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double _distanceMeters(Map<String, dynamic> f) {
    final loc = f['location'] as Map?;
    if (_userPos == null || loc == null || loc['lat'] == null || loc['lng'] == null) {
      return double.infinity;
    }
    return Geolocator.distanceBetween(
      _userPos!.latitude,
      _userPos!.longitude,
      (loc['lat'] as num).toDouble(),
      (loc['lng'] as num).toDouble(),
    );
  }

  String _formatDistance(Map<String, dynamic> f) {
    final d = _distanceMeters(f);
    if (!d.isFinite) return '';
    if (d < 1000) return '${d.round()} m away';
    return '${(d / 1000).toStringAsFixed(1)} km away';
  }

  Future<void> _callPhone(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  IconData _iconFor(String? role) {
    switch (role) {
      case 'Hospital':
        return Icons.local_hospital;
      case 'Camp':
        return Icons.holiday_village;
      case 'NGO':
        return Icons.volunteer_activism;
      default:
        return Icons.place;
    }
  }

  Color _colorFor(String? role) {
    switch (role) {
      case 'Hospital':
        return const Color(0xFFC1121F);
      case 'Camp':
        return const Color(0xFF457B9D);
      default:
        return const Color(0xFF2A9D8F);
    }
  }

  List<Map<String, dynamic>> get _visibleFacilities {
    return _facilities.where((f) {
      if (_roleFilter != 'All' && f['role'] != _roleFilter) return false;
      if (_nearbyOnly && _userPos != null && _distanceMeters(f) > 50000) return false;
      return true;
    }).toList();
  }

  Widget _buildMap() {
    final markers = <Marker>[];
    LatLng center = const LatLng(22.9868, 87.8550);
    if (_userPos != null) {
      center = LatLng(_userPos!.latitude, _userPos!.longitude);
      markers.add(
        Marker(
          point: center,
          width: 36,
          height: 36,
          child: const Icon(Icons.my_location, color: Colors.blue, size: 28),
        ),
      );
    }
    for (final f in _visibleFacilities) {
      final loc = f['location'] as Map?;
      if (loc == null || loc['lat'] == null || loc['lng'] == null) continue;
      final pt = LatLng((loc['lat'] as num).toDouble(), (loc['lng'] as num).toDouble());
      markers.add(
        Marker(
          point: pt,
          width: 40,
          height: 40,
          child: Tooltip(
            message: '${f['name']} (${f['role']})',
            child: Icon(_iconFor(f['role']?.toString()), color: _colorFor(f['role']?.toString()), size: 30),
          ),
        ),
      );
    }

    return FlutterMap(
      options: MapOptions(initialCenter: center, initialZoom: 11.5),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'org.resqgrid.citizen',
        ),
        MarkerLayer(markers: markers),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Camps & Hospitals'),
        actions: [
          IconButton(
            icon: Icon(_showMap ? Icons.list : Icons.map),
            tooltip: _showMap ? 'List View' : 'Map View',
            onPressed: () => setState(() => _showMap = !_showMap),
          ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _facilities.isEmpty
                  ? const Center(child: Text('No camps or hospitals found'))
                  : Column(
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Row(
                            children: [
                              if (_userPos != null)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: FilterChip(
                                    label: Text(_nearbyOnly ? 'Nearby (≤50 km)' : 'All Regions'),
                                    selected: _nearbyOnly,
                                    onSelected: (v) => setState(() => _nearbyOnly = v),
                                  ),
                                ),
                              ...['All', 'Hospital', 'Camp', 'NGO'].map((r) => Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text(r),
                                      selected: _roleFilter == r,
                                      onSelected: (_) => setState(() => _roleFilter = r),
                                    ),
                                  )),
                            ],
                          ),
                        ),
                        Expanded(
                          child: _visibleFacilities.isEmpty
                              ? const Center(child: Text('No matching facilities nearby. Tap "Nearby" chip to view all regions.'))
                              : _showMap
                                  ? _buildMap()
                                  : RefreshIndicator(
                                      onRefresh: _load,
                                      child: ListView.builder(
                                        itemCount: _visibleFacilities.length,
                                        itemBuilder: (context, index) {
                                          final f = _visibleFacilities[index];
                              final resources = (f['resources'] as List?) ?? [];
                              final dist = _formatDistance(f);
                              final phone = f['phone']?.toString() ?? '';
                              return Card(
                                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(_iconFor(f['role']?.toString()), color: _colorFor(f['role']?.toString())),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(f['name']?.toString() ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                                Text('${f['role'] ?? ''}${dist.isNotEmpty ? ' • $dist' : ''}'),
                                              ],
                                            ),
                                          ),
                                          if (phone.isNotEmpty)
                                            IconButton(
                                              icon: const Icon(Icons.call, color: Colors.green),
                                              tooltip: 'Call $phone',
                                              onPressed: () => _callPhone(phone),
                                            ),
                                        ],
                                      ),
                                      if (resources.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: resources.map((r) {
                                            final m = r as Map;
                                            return Chip(
                                              visualDensity: VisualDensity.compact,
                                              label: Text('${m['resourceType']}: ${m['quantity']} ${m['unit'] ?? ''}'.trim()),
                                            );
                                          }).toList(),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
    );
  }
}
