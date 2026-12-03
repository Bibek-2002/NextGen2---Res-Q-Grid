import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../services/api_service.dart';
import '../widgets/role_alerts_section.dart';
import 'login_screen.dart';

class NgoDashboard extends StatefulWidget {
  final SessionData session;

  const NgoDashboard({super.key, required this.session});

  @override
  State<NgoDashboard> createState() => _NgoDashboardState();
}

class _NgoDashboardState extends State<NgoDashboard> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String> _units = {
    'Food': 'packets',
    'Water': 'liters',
    'Blankets': 'units',
    'Generators': 'units',
    'Medicine': 'kits',
  };
  final _customName = TextEditingController();
  final _customUnit = TextEditingController();
  final _customQty = TextEditingController();

  List<dynamic> _alerts = [];
  bool _loading = true;
  bool _saving = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    for (final k in _units.keys) {
      _controllers[k] = TextEditingController(text: '0');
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
        if (type == null) continue;
        _units[type] = m['unit']?.toString() ?? _units[type] ?? 'units';
        _controllers.putIfAbsent(type, () => TextEditingController());
        _controllers[type]!.text = (m['quantity'] ?? 0).toString();
      }
      if (mounted) setState(() => _alerts = incidents);
    } on UnauthorizedException {
      await SessionService.clearSession();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not load NGO inventory');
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
      final payload = _controllers.entries.map((e) {
        final qty = int.tryParse(e.value.text.trim()) ?? 0;
        return {'resourceType': e.key, 'quantity': qty, 'unit': _units[e.key] ?? 'units'};
      }).toList();
      await ApiService.updateMyResources(widget.session.token, payload);
      if (mounted) setState(() => _message = 'NGO inventory saved');
    } catch (e) {
      if (mounted) setState(() => _message = 'Error: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _addCustom() {
    final name = _customName.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _units[name] = _customUnit.text.trim().isEmpty ? 'units' : _customUnit.text.trim();
      _controllers[name] = TextEditingController(text: _customQty.text.trim().isEmpty ? '0' : _customQty.text.trim());
      _customName.clear();
      _customUnit.clear();
      _customQty.clear();
    });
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
    _customName.dispose();
    _customUnit.dispose();
    _customQty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('NGO — ${widget.session.userName}'),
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
                ..._controllers.entries.map((e) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: e.value,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: '${e.key} (${_units[e.key] ?? 'units'})',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  );
                }),
                const Divider(height: 28),
                const Text('Add Custom Resource', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _customName, decoration: const InputDecoration(labelText: 'Name'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _customUnit, decoration: const InputDecoration(labelText: 'Unit'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _customQty,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Qty'),
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.add_circle, color: Colors.blue), onPressed: _addCustom),
                  ],
                ),
                const SizedBox(height: 16),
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
                        label: const Text('Save Inventory'),
                      ),
                RoleAlertsSection(
                  title: 'Nearby Supply Requests',
                  incidents: _alerts,
                  relevantNeeds: const {'Food', 'Water', 'Medicine'},
                ),
              ],
            ),
    );
  }
}
