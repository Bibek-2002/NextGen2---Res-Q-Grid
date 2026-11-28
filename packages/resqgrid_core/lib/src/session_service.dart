import 'package:shared_preferences/shared_preferences.dart';

class SessionData {
  final String token;
  final String userId;
  final String userName;
  final String role;
  final String phone;

  const SessionData({
    required this.token,
    required this.userId,
    required this.userName,
    required this.role,
    required this.phone,
  });
}

class SessionService {
  static const _kToken = 'auth_token';
  static const _kUserId = 'auth_user_id';
  static const _kUserName = 'auth_user_name';
  static const _kRole = 'auth_user_role';
  static const _kPhone = 'auth_user_phone';

  static Future<void> saveSession(SessionData session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kToken, session.token);
    await prefs.setString(_kUserId, session.userId);
    await prefs.setString(_kUserName, session.userName);
    await prefs.setString(_kRole, session.role);
    await prefs.setString(_kPhone, session.phone);
  }

  static Future<SessionData?> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_kToken);
    final userId = prefs.getString(_kUserId);
    final userName = prefs.getString(_kUserName);
    final role = prefs.getString(_kRole);
    final phone = prefs.getString(_kPhone) ?? '';
    if (token == null || token.isEmpty || userId == null || userName == null || role == null) {
      return null;
    }
    return SessionData(
      token: token,
      userId: userId,
      userName: userName,
      role: role,
      phone: phone,
    );
  }

  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove(_kUserId);
    await prefs.remove(_kUserName);
    await prefs.remove(_kRole);
    await prefs.remove(_kPhone);
  }
}
