import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'login_screen.dart';

class PermissionGateScreen extends StatefulWidget {
  const PermissionGateScreen({super.key});

  @override
  State<PermissionGateScreen> createState() => _PermissionGateScreenState();
}

class _PermissionGateScreenState extends State<PermissionGateScreen>
    with WidgetsBindingObserver {
  bool _checking = true;
  bool _permanentlyDenied = false;
  String _statusMessage = 'Checking permissions...';

  static const requiredPermissions = [
    Permission.locationWhenInUse,
    Permission.bluetoothScan,
    Permission.bluetoothAdvertise,
    Permission.bluetoothConnect,
    Permission.nearbyWifiDevices,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAndRequestPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _permanentlyDenied) {
      _checkAndRequestPermissions();
    }
  }

  Future<void> _checkAndRequestPermissions() async {
    setState(() {
      _checking = true;
      _statusMessage = 'Requesting permissions...';
    });

    final statuses = await requiredPermissions.request();
    final allGranted = statuses.values.every((status) => status.isGranted);
    final anyPermanentlyDenied =
        statuses.values.any((status) => status.isPermanentlyDenied);
    final locationServiceEnabled =
        await Geolocator.isLocationServiceEnabled();

    if (allGranted && locationServiceEnabled) {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _checking = false;
      _permanentlyDenied = anyPermanentlyDenied;
      if (!locationServiceEnabled) {
        _statusMessage = 'Please turn ON Location (GPS) to continue.';
      } else if (anyPermanentlyDenied) {
        _statusMessage =
            'Some permissions were permanently denied.\n'
            'Please enable them from Settings to continue.';
      } else {
        _statusMessage =
            'This app needs Location and Nearby-Device permissions to work '
            '\u2014 for SOS location and offline relay.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.privacy_tip_outlined,
                size: 64,
                color: Colors.red,
              ),
              const SizedBox(height: 24),
              Text(
                _statusMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 32),
              if (_checking)
                const CircularProgressIndicator()
              else if (_permanentlyDenied)
                ElevatedButton(
                  onPressed: openAppSettings,
                  child: const Text('Open Settings'),
                )
              else
                ElevatedButton(
                  onPressed: _checkAndRequestPermissions,
                  child: const Text('Grant Permissions'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
