import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../services/api_service.dart';
import '../widgets/role_alerts_section.dart';
import 'login_screen.dart';

class CampDashboard extends StatefulWidget {
  final SessionData session;

  const CampDashboard({super.key, required this.session});

  @override
  State<CampDashboard> createState() => _CampDashboardState();
}

class _CampDashboardState extends State<CampDashboard> {
  static const _fields = [
    {'key': 'Capacity', 'unit': 'people'},
    {'key': 'Occupied', 'unit': 'people'},
    {'key': 'Food', 'unit': 'packets'},
    {'key': 'Water', 'unit': 'liters'},
    {'key': 'Medicine', 'unit': 'kits'},
  ];

  final Map<String, TextEditingController> _controllers = {};
  List<dynamic> _alerts = [];
  bool _loading = true;
  bool _saving = false;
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
      for (final raw in list) {
        final m = raw as Map;
        final type = m['resourceType']?.toString();
        if (type != null && _controllers.containsKey(type)) {
          _controllers[type]!.text = (m['quantity'] ?? 0).toString();
        }
      }
      if (mounted) setState(() => _alerts = incidents);
    } on UnauthorizedException {
      await SessionService.clearSession();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not load camp status');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _isFull {
    final cap = int.tryParse(_controllers['Capacity']!.text.trim()) ?? 0;
    final occ = int.tryParse(_controllers['Occupied']!.text.trim()) ?? 0;
    return cap > 0 && occ >= cap;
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
      if (mounted) setState(() => _message = 'Camp status updated');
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
        title: Text('Camp — ${widget.session.userName}'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (_isFull)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      border: Border.all(color: Colors.red),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.warning, color: Colors.red),
                        SizedBox(width: 8),
                        Text('CAMP FULL — Occupied >= Capacity', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ..._fields.map((f) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: TextField(
                      controller: _controllers[f['key']!],
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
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
                        label: const Text('Save Camp Status'),
                      ),
                RoleAlertsSection(
                  title: 'Nearby Food, Water & Shelter Needs',
                  incidents: _alerts,
                  relevantNeeds: const {'Food', 'Water', 'Rescue'},
                ),
              ],
            ),
    );
  }
}
