import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

class RoleAlertsSection extends StatelessWidget {
  final String title;
  final List<dynamic> incidents;
  final Set<String> relevantNeeds;

  const RoleAlertsSection({
    super.key,
    required this.title,
    required this.incidents,
    required this.relevantNeeds,
  });

  @override
  Widget build(BuildContext context) {
    final filtered = incidents.where((raw) {
      final m = raw as Map;
      if (m['status'] == 'Resolved') return false;
      final needs = ((m['needs'] as List?) ?? []).map((e) => e.toString()).toSet();
      return needs.intersection(relevantNeeds).isNotEmpty;
    }).take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Row(
          children: [
            const Icon(Icons.notifications_active, size: 18, color: Colors.red),
            const SizedBox(width: 6),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          ],
        ),
        const SizedBox(height: 8),
        if (filtered.isEmpty)
          const Text('No active matching emergencies right now.', style: TextStyle(color: Colors.grey))
        else
          ...filtered.map((raw) {
            final inc = raw as Map;
            final needs = ((inc['needs'] as List?) ?? []).join(', ');
            final p = inc['priority']?.toString() ?? 'Medium';
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(radius: 10, backgroundColor: priorityColor(p)),
                title: Text('${inc['village'] ?? 'Unknown'} • $p'),
                subtitle: Text('Needs: $needs • Victims: ${inc['estimatedVictims'] ?? '?'} • ${inc['status']}'),
              ),
            );
          }),
      ],
    );
  }
}
