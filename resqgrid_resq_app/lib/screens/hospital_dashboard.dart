import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../services/api_service.dart';
import '../widgets/role_alerts_section.dart';
import 'login_screen.dart';

class HospitalDashboard extends StatefulWidget {
  final SessionData session;

  const HospitalDashboard({super.key, required this.session});

  @override
  State<HospitalDashboard> createState() => _HospitalDashboardState();
}

class _HospitalDashboardState extends State<HospitalDashboard> {
  static const _fields = [
    {'key': 'Beds', 'unit': 'beds'},
    {'key': 'Doctors', 'unit': 'doctors'},
    {'key': 'Blood', 'unit': 'units'},
    {'key': 'Medicine', 'unit': 'kits'},
    {'key': 'Oxygen', 'unit': 'cylinders'},
    {'key': 'IncomingPatients', 'unit': 'patients'},
  ];

  final Map<String, TextEditingController> _controllers = {};
  List<dynamic> _alerts = [];
  bool _loading = true;
  bool _saving = false;
  String? _lastUpdated;
  String? _message;

  @override
  void initState() {
    super.initState();
    for (final f in _fields) {
      _controllers[f['key']!] = TextEditingController(text: '0');
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final list = await ApiService.getMyResources(widget.session.token);
      List<dynamic> incidents = [];
      try {
        incidents = await ApiService.getIncidents(widget.session.token);
      } catch (_) {}
      String? latest;
      for (final raw in list) {
        final m = raw as Map;
        final type = m['resourceType']?.toString();
        if (type != null && _controllers.containsKey(type)) {
          _controllers[type]!.text = (m['quantity'] ?? 0).toString();
        }
        if (m['updatedAt'] != null) latest = m['updatedAt'].toString();
      }
      if (mounted) {
        setState(() {
          _lastUpdated = latest;
          _alerts = incidents;
        });
      }
    } on UnauthorizedException {
      await SessionService.clearSession();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not load current resources');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveAll() async {
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final payload = _fields.map((f) {
        final qty = int.tryParse(_controllers[f['key']!]!.text.trim()) ?? 0;
        return {'resourceType': f['key'], 'quantity': qty, 'unit': f['unit']};
      }).toList();
      await ApiService.updateMyResources(widget.session.token, payload);
      await _load();
      if (mounted) setState(() => _message = 'All hospital resources updated');
    } catch (e) {
      if (mounted) setState(() => _message = 'Error: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logout() async {
    await CommService.dispose();
    await SessionService.clearSession();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Hospital — ${widget.session.userName}'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (_lastUpdated != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text('Last updated: $_lastUpdated', style: const TextStyle(color: Colors.grey)),
                    ),
                  ..._fields.map((f) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: TextField(
                        controller: _controllers[f['key']!],
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: '${f['key']} (${f['unit']})',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    );
                  }),
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_message!, style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                    ),
                  _saving
                      ? const Center(child: CircularProgressIndicator())
                      : ElevatedButton.icon(
                          onPressed: _saveAll,
                          icon: const Icon(Icons.save),
                          label: const Text('Save All Resources'),
                        ),
                  RoleAlertsSection(
                    title: 'Nearby Medical & Rescue Alerts',
                    incidents: _alerts,
                    relevantNeeds: const {'Medical', 'Medicine', 'Rescue'},
                  ),
                ],
              ),
            ),
    );
  }
}
