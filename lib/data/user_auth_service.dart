import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class AvkUser {
  const AvkUser({required this.uid, required this.phone, this.name = 'کاربر آوای کویر'});
  final String uid;
  final String phone;
  final String name;
}

class UserAuthService {
  UserAuthService._();
  static final UserAuthService instance = UserAuthService._();
  static const _base = 'https://avakv.ir/wp-json/avaye-kavir/v1/auth/';
  static const _storage = FlutterSecureStorage();
  final _client = http.Client();
  final _changes = StreamController<AvkUser?>.broadcast();
  AvkUser? currentUser;
  String? sessionToken;
  bool _restored = false;
  Stream<AvkUser?> get authStateChanges => _changes.stream;

  Future<Map<String,dynamic>> _decode(http.Response response) async {
    dynamic data;
    try { data = jsonDecode(utf8.decode(response.bodyBytes)); } catch (_) { data = {}; }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(data is Map ? (data['message'] ?? 'درخواست انجام نشد.').toString() : 'درخواست انجام نشد.');
    }
    return data is Map<String,dynamic> ? data : <String,dynamic>{};
  }

  AvkUser _user(dynamic value) {
    if (value is! Map) throw Exception('اطلاعات حساب معتبر نیست.');
    return AvkUser(uid: (value['uid'] ?? '').toString(), phone: (value['phone'] ?? '').toString(),
      name: (value['name'] ?? 'کاربر آوای کویر').toString());
  }

  Future<void> restoreSession() async {
    if (_restored) return;
    _restored = true;
    final token = await _storage.read(key: 'avk_phone_session');
    if (token == null || token.isEmpty) return;
    try {
      final r = await _client.get(Uri.parse('${_base}me'),
        headers: {'Accept':'application/json','Authorization':'Bearer $token'}).timeout(const Duration(seconds:15));
      final data = await _decode(r);
      sessionToken = token;
      currentUser = _user(data['user']);
      _changes.add(currentUser);
    } catch (_) {
      await _storage.delete(key: 'avk_phone_session');
    }
  }

  Future<void> requestOtp(String phone) async {
    final r = await _client.post(Uri.parse('${_base}request-otp'),
      headers: const {'Accept':'application/json','Content-Type':'application/json; charset=utf-8'},
      body: jsonEncode({'phone':phone.trim()})).timeout(const Duration(seconds:25));
    await _decode(r);
  }

  Future<void> verifyOtp({required String phone, required String code}) async {
    final r = await _client.post(Uri.parse('${_base}verify-otp'),
      headers: const {'Accept':'application/json','Content-Type':'application/json; charset=utf-8'},
      body: jsonEncode({'phone':phone.trim(),'code':code.trim()})).timeout(const Duration(seconds:25));
    final data = await _decode(r);
    final token = (data['token'] ?? '').toString();
    if (token.isEmpty) throw Exception('اعتبار ورود از سرور دریافت نشد.');
    sessionToken = token;
    currentUser = _user(data['user']);
    await _storage.write(key:'avk_phone_session', value:token);
    _changes.add(currentUser);
  }

  Future<void> signOut() async {
    final token = sessionToken;
    if (token != null) {
      try { await _client.post(Uri.parse('${_base}logout'),
        headers:{'Accept':'application/json','Authorization':'Bearer $token'}).timeout(const Duration(seconds:10)); } catch (_) {}
    }
    sessionToken = null;
    currentUser = null;
    await _storage.delete(key:'avk_phone_session');
    _changes.add(null);
  }
}