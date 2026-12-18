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

  static Future<Map<String, dynamic>> register({
    required String name,
    required String phone,
    required String password,
  }) async {
    final res = await http
        .post(
          Uri.parse('${AppConfig.baseUrl}/auth/register'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'name': name,
            'phone': phone,
            'password': password,
            'role': 'Citizen',
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeMap(res);
  }

  static Future<List<dynamic>> getMyReports(String token) async {
    final res = await http
        .get(
          Uri.parse('${AppConfig.baseUrl}/sos/my-reports'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 15));
    return _decodeList(res);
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
    final res = await http
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    return _decodeList(res);
  }

  static Future<List<dynamic>> getCampsHospitals(String token) async {
    final res = await http
        .get(
          Uri.parse('${AppConfig.baseUrl}/camps-hospitals'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 15));
    return _decodeList(res);
  }
}
