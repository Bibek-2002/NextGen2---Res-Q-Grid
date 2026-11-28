import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config.dart';

class UnauthorizedException implements Exception {
  final String message;
  UnauthorizedException([this.message = 'Session expired. Please login again.']);
  @override
  String toString() => message;
}

class ApiService {
  static Map<String, dynamic> _decodeMap(http.Response res) {
    if (res.statusCode == 401) throw UnauthorizedException();
    final data = jsonDecode(res.body);
    if (res.statusCode >= 400) {
      throw Exception((data is Map ? data['message'] : null) ?? 'Request failed (${res.statusCode})');
    }
    return Map<String, dynamic>.from(data as Map);
  }

  static List<dynamic> _decodeList(http.Response res) {
    if (res.statusCode == 401) throw UnauthorizedException();
    final data = jsonDecode(res.body);
    if (res.statusCode >= 400) {
      throw Exception((data is Map ? data['message'] : null) ?? 'Request failed (${res.statusCode})');
    }
    return List<dynamic>.from(data as List);
  }

  static Future<Map<String, dynamic>> login(String phone, String password) async {
    final res = await http
        .post(
          Uri.parse('${AppConfig.baseUrl}/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'phone': phone, 'password': password}),
        )
        .timeout(const Duration(seconds: 15));
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<List<dynamic>> getIncidents(
    String token, {
    String? status,
    String? priority,
    String? need,
    String? village,
  }) async {
    final params = <String, String>{};
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (priority != null && priority.isNotEmpty) params['priority'] = priority;
    if (need != null && need.isNotEmpty) params['need'] = need;
    if (village != null && village.isNotEmpty) params['village'] = village;
    final uri = Uri.parse('${AppConfig.baseUrl}/incidents').replace(
      queryParameters: params.isEmpty ? null : params,
    );
    final res = await http.get(uri, headers: {'Authorization': 'Bearer $token'}).timeout(const Duration(seconds: 15));
    return _decodeList(res);
  }

  static Future<Map<String, dynamic>> updateIncidentStatus(
    String token,
    String id,
    String status, {
    String? note,
  }) async {
    final res = await http
        .patch(
          Uri.parse('${AppConfig.baseUrl}/incidents/$id/status'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
          body: jsonEncode({'status': status, if (note != null && note.isNotEmpty) 'note': note}),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeMap(res);
  }

  static Future<Map<String, dynamic>> assignIncident(String token, String id, {String? team}) async {
    final res = await http
        .post(
          Uri.parse('${AppConfig.baseUrl}/incidents/$id/assign'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
          body: jsonEncode({if (team != null) 'assignedTeam': team}),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeMap(res);
  }

  static Future<List<dynamic>> getKnowledge(
    String token, {
    String? village,
    String? category,
    String? search,
  }) async {
    final params = <String, String>{};
    if (village != null && village.isNotEmpty) params['village'] = village;
    if (category != null && category.isNotEmpty) params['category'] = category;
    if (search != null && search.isNotEmpty) params['search'] = search;
    final uri = Uri.parse('${AppConfig.baseUrl}/knowledge').replace(
      queryParameters: params.isEmpty ? null : params,
    );
    final res = await http.get(uri, headers: {'Authorization': 'Bearer $token'}).timeout(const Duration(seconds: 15));
    return _decodeList(res);
  }

  static Future<Map<String, dynamic>> addKnowledge(
    String token, {
    required String category,
    required String description,
    String? village,
    double? lat,
    double? lng,
    String? mediaURL,
  }) async {
    final res = await http
        .post(
          Uri.parse('${AppConfig.baseUrl}/knowledge'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
          body: jsonEncode({
            'category': category,
            'description': description,
            if (village != null && village.isNotEmpty) 'village': village,
            if (lat != null && lng != null) 'location': {'lat': lat, 'lng': lng},
            if (mediaURL != null) 'mediaURL': mediaURL,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeMap(res);
  }

  static Future<List<dynamic>> getCampsHospitals(String token) async {
    final res = await http
        .get(Uri.parse('${AppConfig.baseUrl}/camps-hospitals'), headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    return _decodeList(res);
  }

  static Future<List<dynamic>> getMyResources(String token) async {
    final res = await http
        .get(Uri.parse('${AppConfig.baseUrl}/resources/me'), headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    return _decodeList(res);
  }

  static Future<Map<String, dynamic>> updateMyResources(
    String token,
    List<Map<String, dynamic>> resources,
  ) async {
    final res = await http
        .put(
          Uri.parse('${AppConfig.baseUrl}/resources/me'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
          body: jsonEncode({'resources': resources}),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeMap(res);
  }

  static Future<Map<String, dynamic>> updateVehicleLocation(
    String token, {
    required double lat,
    required double lng,
    String vehicleType = 'Boat',
    bool active = true,
  }) async {
    final res = await http
        .post(
          Uri.parse('${AppConfig.baseUrl}/vehicles/location'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
          body: jsonEncode({
            'location': {'lat': lat, 'lng': lng},
            'vehicleType': vehicleType,
            'active': active,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeMap(res);
  }

  static Future<List<dynamic>> getMyReports(String token) async {
    final res = await http
        .get(Uri.parse('${AppConfig.baseUrl}/sos/my-reports'), headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    return _decodeList(res);
  }

  static Future<List<Map<String, dynamic>>> fetchEsp32Queue({String host = 'http://192.168.4.1'}) async {
    final res = await http.get(Uri.parse('$host/queue')).timeout(const Duration(seconds: 8));
    if (res.statusCode >= 400) {
      throw Exception('ESP32 returned ${res.statusCode}');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }
}
