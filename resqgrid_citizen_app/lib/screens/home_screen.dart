import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../config.dart';
import 'facilities_screen.dart';
import 'knowledge_screen.dart';
import 'profile_screen.dart';
import 'queue_screen.dart';
import 'sos_form_screen.dart';
import 'status_screen.dart';

class HomeScreen extends StatefulWidget {
  final SessionData session;

  const HomeScreen({super.key, required this.session});

  static const needs = [
    {'label': 'Rescue', 'icon': Icons.directions_boat, 'color': Color(0xFFE63946)},
    {'label': 'Food', 'icon': Icons.restaurant, 'color': Color(0xFFF4A261)},
    {'label': 'Water', 'icon': Icons.water_drop, 'color': Color(0xFF457B9D)},
    {'label': 'Medicine', 'icon': Icons.medication, 'color': Color(0xFF2A9D8F)},
    {'label': 'Medical', 'icon': Icons.local_hospital, 'color': Color(0xFFC1121F)},
  ];

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    CommService.init(
      'Citizen-${widget.session.userName}',
      baseUrl: AppConfig.baseUrl,
      userId: widget.session.userId,
      token: widget.session.token,
    );
  }

  Widget _buildStatusBanner() {
    return ValueListenableBuilder<bool>(
      valueListenable: CommService.isOnlineNotifier,
      builder: (_, isOnline, _) {
        return ValueListenableBuilder<int>(
          valueListenable: CommService.peerCountNotifier,
          builder: (_, peers, _) {
            return ValueListenableBuilder<int>(
              valueListenable: CommService.queueLengthNotifier,
              builder: (_, queueLen, _) {
                final String chipText;
                final Color chipColor;
                if (isOnline) {
                  chipText = 'Online';
                  chipColor = const Color(0xFF2A9D8F);
                } else if (peers > 0) {
                  chipText = 'Offline + $peers peers connected';
                  chipColor = const Color(0xFFF4A261);
                } else {
                  chipText = 'Offline (searching for peers)';
                  chipColor = const Color(0xFFE63946);
                }

                return Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: chipColor.withValues(alpha: 0.12),
                    border: Border.all(color: chipColor),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(isOnline ? Icons.cloud_done : Icons.wifi_off, color: chipColor, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              chipText,
                              style: TextStyle(fontWeight: FontWeight.bold, color: chipColor),
                            ),
                          ),
                          if (queueLen > 0)
                            GestureDetector(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const QueueScreen()),
                              ),
                              child: Chip(
                                label: Text('$queueLen queued'),
                                backgroundColor: Colors.orange.shade100,
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ValueListenableBuilder<bool>(
                        valueListenable: CommService.loraConnectedNotifier,
                        builder: (_, loraOk, _) {
                          final loraName = CommService.loraNodeNameNotifier.value ?? 'Node';
                          final loraPart = loraOk ? ' | LoRa: $loraName' : '';
                          return Text(
                            'Nearby: ${peers > 0 ? "connected $peers peers" : "searching"} | Queue: $queueLen$loraPart',
                            style: TextStyle(fontSize: 12, color: loraOk ? Colors.teal.shade800 : Colors.grey.shade700),
                          );
                        },
                      ),
                    ],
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
        title: Text('Hi, ${widget.session.userName}'),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: CommService.queueLengthNotifier,
            builder: (_, count, _) {
              return IconButton(
                tooltip: 'Pending Queue',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const QueueScreen()),
                ),
                icon: Badge(
                  isLabelVisible: count > 0,
                  label: Text('$count'),
                  child: const Icon(Icons.outbox),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.list_alt),
            tooltip: 'My Reports',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => StatusScreen(token: widget.session.token)),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.local_hospital),
            tooltip: 'Camps & Hospitals',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => FacilitiesScreen(token: widget.session.token)),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.menu_book),
            tooltip: 'Local Knowledge',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => KnowledgeScreen(token: widget.session.token)),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.person),
            tooltip: 'Profile',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ProfileScreen(session: widget.session)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildStatusBanner(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              width: double.infinity,
              height: 64,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE63946),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.sos, size: 32),
                label: const Text('ONE-TAP EMERGENCY SOS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SosFormScreen(token: widget.session.token, evidenceType: 'Rescue'),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GridView.count(
              padding: const EdgeInsets.all(16),
              crossAxisCount: 2,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              children: HomeScreen.needs.map((need) {
                final color = need['color'] as Color;
                return Card(
                  elevation: 2,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SosFormScreen(
                          token: widget.session.token,
                          evidenceType: need['label'] as String,
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: color.withValues(alpha: 0.14),
                          child: Icon(need['icon'] as IconData, size: 32, color: color),
                        ),
                        const SizedBox(height: 10),
                        Text(need['label'] as String, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
