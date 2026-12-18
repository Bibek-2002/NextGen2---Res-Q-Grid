import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../services/api_service.dart';
import 'login_screen.dart';

class KnowledgeScreen extends StatefulWidget {
  final String token;

  const KnowledgeScreen({super.key, required this.token});

  @override
  State<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends State<KnowledgeScreen> {
  final _searchController = TextEditingController();
  List<dynamic> _entries = [];
  String? _selectedCategory;
  bool _loading = true;
  String? _error;

  static const categoryIcons = {
    'Road': Icons.route,
    'Bridge': Icons.compare_arrows,
    'Shelter': Icons.home,
    'BoatLaunchPoint': Icons.directions_boat,
    'WaterDepth': Icons.waves,
    'VillageContact': Icons.contact_phone,
    'LocalLanguage': Icons.translate,
    'MedicalResource': Icons.medical_services,
    'LivestockArea': Icons.pets,
    'DangerZone': Icons.warning,
  };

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
      final entries = await ApiService.getKnowledge(
        widget.token,
        category: _selectedCategory,
        search: _searchController.text.trim(),
      );
      if (mounted) setState(() => _entries = entries);
    } on UnauthorizedException {
      await SessionService.clearSession();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load local knowledge');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Local Knowledge'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search village or details...',
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      isDense: true,
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                _load();
                              },
                            )
                          : null,
                    ),
                    onSubmitted: (_) => _load(),
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String?>(
                  value: _selectedCategory,
                  hint: const Text('All'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('All')),
                    ...categoryIcons.keys.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                  ],
                  onChanged: (v) {
                    setState(() => _selectedCategory = v);
                    _load();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : _entries.isEmpty
                        ? const Center(child: Text('No local knowledge entries found'))
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              itemCount: _entries.length,
                              itemBuilder: (context, index) {
                                final entry = _entries[index] as Map<String, dynamic>;
                                return Card(
                                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  child: ListTile(
                                    leading: Icon(categoryIcons[entry['category']] ?? Icons.info),
                                    title: Text(entry['category']?.toString() ?? ''),
                                    subtitle: Text(entry['description']?.toString() ?? ''),
                                    trailing: entry['village'] != null
                                        ? Chip(label: Text(entry['village'].toString()), visualDensity: VisualDensity.compact)
                                        : null,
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
