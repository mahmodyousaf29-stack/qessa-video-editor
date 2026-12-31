import 'package:shared_preferences/shared_preferences.dart';

/// Small settings the app remembers between launches.
class AppSettings {
  static const _groqKey = 'groq_api_key';

  static Future<String?> groqKey() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_groqKey);
    return (value == null || value.trim().isEmpty) ? null : value.trim();
  }

  static Future<void> setGroqKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_groqKey, key.trim());
  }
}
