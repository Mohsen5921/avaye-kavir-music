import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

// Secure mobile login and direct MP3 publishing API client.
class AccountService {
  AccountService({http.Client? client, FlutterSecureStorage? storage})
      : _client = client ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();

  static const String _base =
      'https://avakv.ir/wp-json/avaye-kavir/v1/mobile';
  static const String _tokenKey = 'avk_mobile_token';

  final http.Client _client;
  final FlutterSecureStorage _storage;

  Future<String?> readToken() => _storage.read(key: _tokenKey);

  Future<Map<String, dynamic>> login(String username, String password) async {
    final data = await _post('/login', {
      'username': username,
      'password': password,
    });
    final token = data['token']?.toString();
    if (token == null || token.isEmpty) {
      throw const AccountException('پاسخ ورود از سرور معتبر نیست.');
    }
    await _storage.write(key: _tokenKey, value: token);
    return Map<String, dynamic>.from(data['user'] as Map);
  }

  Future<Map<String, dynamic>> me() async {
    final data = await _get('/me');
    return Map<String, dynamic>.from(data['user'] as Map);
  }

  Future<List<Map<String, dynamic>>> listUsers() async {
    final data = await _get('/users');
    return (data['users'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> createUser({
    required String name,
    required String username,
    required String password,
    String email = '',
  }) async {
    final data = await _post('/users', {
      'name': name,
      'username': username,
      'password': password,
      'email': email,
    });
    return Map<String, dynamic>.from(data['user'] as Map);
  }

  Future<void> setPermission(int userId, bool enabled) async {
    await _post('/users/$userId/permission', {'enabled': enabled});
  }

  Future<void> uploadSong({
    required String title,
    required String artist,
    required String album,
    required String duration,
    required String filePath,
  }) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const AccountException('برای افزودن آهنگ ابتدا وارد حساب شوید.');
    }
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$_base/songs'),
    );
    request.headers['Authorization'] = 'Bearer $token';
    request.fields.addAll({
      'title': title,
      'artist': artist,
      'album': album,
      'duration': duration,
    });
    request.files.add(await http.MultipartFile.fromPath('audio', filePath));
    final streamed = await _client.send(request).timeout(
      const Duration(minutes: 3),
    );
    final response = await http.Response.fromStream(streamed);
    _decode(response);
  }

  Future<void> logout() async {
    try {
      await _post('/logout', const {});
    } finally {
      await _storage.delete(key: _tokenKey);
    }
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final token = await readToken();
    if (token == null || token.isEmpty) {
      throw const AccountException('برای ادامه وارد حساب کاربری شوید.');
    }
    final response = await _client.get(
      Uri.parse('$_base$path'),
      headers: {'Accept': 'application/json', 'Authorization': 'Bearer $token'},
    ).timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  Future<Map<String, dynamic>> _post(
      String path, Map<String, dynamic> body) async {
    final token = await readToken();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    final response = await _client
        .post(Uri.parse('$_base$path'), headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 30));
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      data = decoded is Map<String, dynamic>
          ? decoded
          : <String, dynamic>{};
    } catch (_) {
      throw const AccountException('پاسخ سرور قابل خواندن نیست.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = data['message']?.toString() ??
          'ارتباط با سرور ناموفق بود (${response.statusCode}).';
      throw AccountException(message);
    }
    return data;
  }

  void close() => _client.close();
}

class AccountException implements Exception {
  final String message;
  const AccountException(this.message);

  @override
  String toString() => message;
}
