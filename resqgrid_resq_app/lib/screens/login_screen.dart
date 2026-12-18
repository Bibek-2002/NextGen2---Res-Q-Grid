import 'package:flutter/material.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

import '../services/api_service.dart';
import 'camp_dashboard.dart';
import 'hospital_dashboard.dart';
import 'ngo_dashboard.dart';
import 'rescue_dashboard.dart';
import 'volunteer_dashboard.dart';

Widget routeForSession(SessionData session) {
  switch (session.role) {
    case 'Volunteer':
      return VolunteerDashboard(session: session);
    case 'Hospital':
      return HospitalDashboard(session: session);
    case 'NGO':
      return NgoDashboard(session: session);
    case 'Camp':
      return CampDashboard(session: session);
    case 'RescueTeam':
      return RescueDashboard(session: session);
    default:
      return VolunteerDashboard(session: session);
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final phone = _phoneController.text.trim();
      final result = await ApiService.login(phone, _passwordController.text);
      if (!mounted) return;
      if (result['token'] != null && result['user'] != null) {
        final user = result['user'] as Map<String, dynamic>;
        final role = user['role'].toString();
        if (!['Volunteer', 'Hospital', 'NGO', 'Camp', 'RescueTeam'].contains(role)) {
          setState(() => _error = 'Role "$role" should use the Citizen App or Dashboard.');
          return;
        }
        final session = SessionData(
          token: result['token'] as String,
          userId: user['id'].toString(),
          userName: user['name'].toString(),
          role: role,
          phone: phone,
        );
        await SessionService.saveSession(session);
        if (!mounted) return;
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => routeForSession(session)));
      } else {
        setState(() => _error = result['message']?.toString() ?? 'Login failed');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not connect to server. Check API URL.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ResQGrid Volunteer — Login')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.volunteer_activism, size: 64, color: Colors.blue),
              const SizedBox(height: 20),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder()),
                keyboardType: TextInputType.phone,
                validator: (v) => (v == null || v.trim().length < 8) ? 'Enter a valid phone number' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                obscureText: true,
                validator: (v) => (v == null || v.length < 6) ? 'Enter your password' : null,
              ),
              const SizedBox(height: 20),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ElevatedButton(
                      onPressed: _login,
                      style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                      child: const Text('Login'),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
