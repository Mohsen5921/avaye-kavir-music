import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_messaging/firebase_messaging.dart';

class AvkUser {
  const AvkUser({
    required this.uid,
    required this.phone,
    this.name = 'کاربر آوای کویر',
    this.avatarUrl = '',
    this.notifyNewTracks = true,
    this.notifyBookings = true,
  });

  final String uid;
  final String phone;
  final String name;
  final String avatarUrl;
  final bool notifyNewTracks;
  final bool notifyBookings;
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
  bool needsProfileCompletion = false;

  bool _profileIsIncomplete(AvkUser user) {
    final name = user.name.trim();
    final phoneDigits = user.phone.replaceAll(RegExp(r'\D'), '');
    final nameDigits = name.replaceAll(RegExp(r'\\D'), '');
    return name.isEmpty ||
        name == 'کاربر آوای کویر' ||
        (nameDigits.isNotEmpty && nameDigits == phoneDigits);
  }
  Stream<AvkUser?> get authStateChanges => _changes.stream;

  Future<Map<String, dynamic>> _decode(http.Response response) async {
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      data = {};
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(data is Map
          ? (data['message'] ?? 'درخواست انجام نشد.').toString()
          : 'درخواست انجام نشد.');
    }
    return data is Map<String, dynamic> ? data : <String, dynamic>{};
  }

  AvkUser _user(dynamic value) {
    if (value is! Map) throw Exception('اطلاعات حساب معتبر نیست.');
    return AvkUser(
      uid: (value['uid'] ?? '').toString(),
      phone: (value['phone'] ?? '').toString(),
      name: (value['name'] ?? 'کاربر آوای کویر').toString(),
      avatarUrl: (value['avatar_url'] ?? '').toString(),
      notifyNewTracks: value['notify_new_tracks'] != false,
      notifyBookings: value['notify_bookings'] != false,
    );
  }

  Map<String, String> _headers(String token) => {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      };

  Future<AvkUser> _loadProfile(String token, {dynamic fallback}) async {
    try {
      final response = await _client
          .get(Uri.parse('${_base}profile'), headers: _headers(token))
          .timeout(const Duration(seconds: 15));
      final data = await _decode(response);
      return _user(data['user']);
    } catch (_) {
      if (fallback is Map) return _user(fallback);
      rethrow;
    }
  }

  void _publishUser(AvkUser user) {
    currentUser = user;
    _changes.add(user);
    _syncReleaseNotifications(user.notifyNewTracks);
  }

  Future<void> _syncReleaseNotifications(bool enabled) async {
    try {
      final messaging = FirebaseMessaging.instance;
      if (enabled) {
        await messaging.subscribeToTopic('avaye-kavir-new-releases');
      } else {
        await messaging.unsubscribeFromTopic('avaye-kavir-new-releases');
      }
    } catch (_) {
      // Profile settings remain saved on the server; messaging can sync next time.
    }
  }

  Future<void> restoreSession() async {
    if (_restored) return;
    _restored = true;
    final token = await _storage.read(key: 'avk_phone_session');
    if (token == null || token.isEmpty) return;
    try {
      final response = await _client
          .get(Uri.parse('${_base}me'), headers: _headers(token))
          .timeout(const Duration(seconds: 15));
      final data = await _decode(response);
      sessionToken = token;
      final user = await _loadProfile(token, fallback: data['user']);
      needsProfileCompletion = _profileIsIncomplete(user);
      if (!needsProfileCompletion) _publishUser(user);
    } catch (_) {
      await _storage.delete(key: 'avk_phone_session');
      sessionToken = null;
    }
  }

  Future<void> recordPublicReferral() async {
    final token = sessionToken;
    if (token == null) throw Exception('ابتدا وارد حساب کاربری شوید.');
    final response = await _client.post(
      Uri.parse('https://avakv.ir/wp-json/avaye-kavir/v1/auth/public-referral'),
      headers: {..._headers(token), 'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode({'code': 'AVAYEKVR'}),
    ).timeout(const Duration(seconds: 20));
    await _decode(response);
  }

  Future<void> requestOtp(String phone) async {
    final response = await _client
        .post(
          Uri.parse('${_base}request-otp'),
          headers: const {
            'Accept': 'application/json',
            'Content-Type': 'application/json; charset=utf-8'
          },
          body: jsonEncode({'phone': phone.trim()}),
        )
        .timeout(const Duration(seconds: 25));
    await _decode(response);
  }

  Future<void> verifyOtp({required String phone, required String code}) async {
    final response = await _client
        .post(
          Uri.parse('${_base}verify-otp'),
          headers: const {
            'Accept': 'application/json',
            'Content-Type': 'application/json; charset=utf-8'
          },
          body: jsonEncode({'phone': phone.trim(), 'code': code.trim()}),
        )
        .timeout(const Duration(seconds: 25));
    final data = await _decode(response);
    final token = (data['token'] ?? '').toString();
    if (token.isEmpty) throw Exception('اعتبار ورود از سرور دریافت نشد.');
    sessionToken = token;
    await _storage.write(key: 'avk_phone_session', value: token);
    final user = await _loadProfile(token, fallback: data['user']);
    needsProfileCompletion = _profileIsIncomplete(user);
    if (!needsProfileCompletion) _publishUser(user);
  }

  Future<AvkUser> completeProfile({required String firstName, required String lastName}) async {
    final first = firstName.trim();
    final last = lastName.trim();
    if (first.length < 2 || last.length < 2) throw Exception('نام و نام خانوادگی را کامل وارد کنید.');
    final user = await updateProfile(name: '$first $last', firstName: first, lastName: last);
    needsProfileCompletion = false;
    return user;
  }

  Future<AvkUser> updateProfile({
    String? name,
    String? firstName,
    String? lastName,
    bool? notifyNewTracks,
    bool? notifyBookings,
  }) async {
    final token = sessionToken;
    if (token == null) throw Exception('ابتدا وارد حساب کاربری شوید.');
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name.trim();
    if (firstName != null) body['first_name'] = firstName.trim();
    if (lastName != null) body['last_name'] = lastName.trim();
    if (notifyNewTracks != null) body['notify_new_tracks'] = notifyNewTracks;
    if (notifyBookings != null) body['notify_bookings'] = notifyBookings;
    final response = await _client
        .post(
          Uri.parse('${_base}profile'),
          headers: {
            ..._headers(token),
            'Content-Type': 'application/json; charset=utf-8',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    final data = await _decode(response);
    final user = _user(data['user']);
    _publishUser(user);
    return user;
  }

  Future<AvkUser> uploadAvatar(String filePath) async {
    final token = sessionToken;
    if (token == null) throw Exception('ابتدا وارد حساب کاربری شوید.');
    final request = http.MultipartRequest('POST', Uri.parse('${_base}avatar'));
    request.headers.addAll(_headers(token));
    request.files.add(await http.MultipartFile.fromPath('avatar', filePath));
    final streamed = await _client.send(request).timeout(const Duration(seconds: 45));
    final response = await http.Response.fromStream(streamed);
    final data = await _decode(response);
    final user = _user(data['user']);
    _publishUser(user);
    return user;
  }

  Future<AvkUser> deleteAvatar() async {
    final token = sessionToken;
    if (token == null) throw Exception('ابتدا وارد حساب کاربری شوید.');
    final response = await _client
        .delete(Uri.parse('${_base}avatar'), headers: _headers(token))
        .timeout(const Duration(seconds: 20));
    final data = await _decode(response);
    final user = _user(data['user']);
    _publishUser(user);
    return user;
  }

  Future<void> signOut() async {
    final token = sessionToken;
    if (token != null) {
      try {
        await _client
            .post(
              Uri.parse('${_base}logout'),
              headers: _headers(token),
            )
            .timeout(const Duration(seconds: 10));
      } catch (_) {}
    }
    sessionToken = null;
    currentUser = null;
    needsProfileCompletion = false;
    await _storage.delete(key: 'avk_phone_session');
    _changes.add(null);
    await _syncReleaseNotifications(true);
  }
}
