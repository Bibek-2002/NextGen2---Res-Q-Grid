import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import 'screens/login_screen.dart';
import 'screens/permission_gate_screen.dart';

void main() {
  runApp(const ResQGridVolunteerApp());
}

class ResQGridVolunteerApp extends StatelessWidget {
  const ResQGridVolunteerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ResQGrid Volunteer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        useMaterial3: true,
      ),
      home: const SplashGate(),
    );
  }
}

class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  @override
  void initState() {
    super.initState();
    _route();
  }

  Future<void> _route() async {
    final session = await SessionService.loadSession();
    if (!mounted) return;
    if (session != null) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => routeForSession(session)));
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PermissionGateScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.volunteer_activism, size: 72, color: Colors.blue),
            SizedBox(height: 16),
            Text('ResQGrid Volunteer', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            SizedBox(height: 16),
            CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
