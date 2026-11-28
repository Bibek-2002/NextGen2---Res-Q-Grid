import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:resqgrid_core/resqgrid_core.dart';

class SosFormScreen extends StatefulWidget {
  final String token;
  final String evidenceType;

  const SosFormScreen({super.key, required this.token, required this.evidenceType});

  @override
  State<SosFormScreen> createState() => _SosFormScreenState();
}

class _SosFormScreenState extends State<SosFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descController = TextEditingController();
  final _victimsController = TextEditingController();
  final _picker = ImagePicker();

  late String _selectedType;
  File? _photo;
  Position? _position;
  String _gpsStatus = 'Capturing GPS...';
  bool _gpsLoading = true;
  bool _submitting = false;
  SosSendResult? _sendResult;
  String? _error;

  static const _types = ['Rescue', 'Food', 'Water', 'Medicine', 'Medical'];

  @override
  void initState() {
    super.initState();
    _selectedType = _types.contains(widget.evidenceType) ? widget.evidenceType : 'Rescue';
    _captureGps();
  }

  Future<void> _captureGps() async {
    setState(() {
      _gpsLoading = true;
      _gpsStatus = 'Capturing GPS...';
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) throw Exception('Location services are disabled.');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) throw Exception('Location permission denied.');
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (mounted) {
        setState(() {
          _position = pos;
          _gpsStatus = 'GPS: ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)} (±${pos.accuracy.round()}m)';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _gpsStatus = 'GPS error: ${e.toString().replaceFirst("Exception: ", "")}');
      }
    } finally {
      if (mounted) setState(() => _gpsLoading = false);
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      imageQuality: 65,
    );
    if (picked != null && mounted) {
      setState(() => _photo = File(picked.path));
    }
  }

  Future<String?> _photoAsDataUrl() async {
    if (_photo == null) return null;
    final bytes = await _photo!.readAsBytes();
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_position == null) {
      setState(() => _error = 'Waiting for GPS location. Tap Retry GPS.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
      _sendResult = null;
    });

    try {
      final mediaURL = await _photoAsDataUrl();
      final victimText = _victimsController.text.trim();
      final victimCount = victimText.isEmpty ? null : int.tryParse(victimText);

      final result = await CommService.submitSOS(
        token: widget.token,
        lat: _position!.latitude,
        lng: _position!.longitude,
        evidenceType: _selectedType,
        description: _descController.text.trim(),
        victimCount: victimCount,
        mediaURL: mediaURL,
      );

      if (mounted) {
        setState(() {
          _sendResult = result;
          _descController.clear();
          _victimsController.clear();
          _photo = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Failed to submit: $e');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _descController.dispose();
    _victimsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('$_selectedType — Send SOS')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _selectedType,
                decoration: const InputDecoration(labelText: 'Need Category', border: OutlineInputBorder()),
                items: _types.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedType = v);
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Describe your situation',
                  hintText: 'e.g. 20 people stuck on rooftop near school',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Please describe the situation' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _victimsController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Number of people affected (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: ListTile(
                  leading: Icon(
                    _position != null ? Icons.gps_fixed : Icons.gps_not_fixed,
                    color: _position != null ? Colors.green : Colors.orange,
                  ),
                  title: Text(_gpsStatus, style: const TextStyle(fontSize: 13)),
                  trailing: _gpsLoading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : TextButton(onPressed: _captureGps, child: const Text('Retry')),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('Camera'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Gallery'),
                    ),
                  ),
                ],
              ),
              if (_photo != null) ...[
                const SizedBox(height: 10),
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(_photo!, height: 150, width: double.infinity, fit: BoxFit.cover),
                    ),
                    Positioned(
                      right: 4,
                      top: 4,
                      child: CircleAvatar(
                        backgroundColor: Colors.black54,
                        child: IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => setState(() => _photo = null),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              if (_sendResult != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    border: Border.all(color: Colors.green),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle, color: Colors.green),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _sendResult!.message,
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                        ),
                      ),
                    ],
                  ),
                ),
              _submitting
                  ? const Center(child: CircularProgressIndicator())
                  : ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE63946),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _submit,
                      icon: const Icon(Icons.send),
                      label: const Text('Submit SOS', style: TextStyle(fontSize: 16)),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
