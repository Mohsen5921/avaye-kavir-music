import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

Stream<List<int>> _chunkedBytes(Uint8List bytes) async* {
  const chunkSize = 64 * 1024;
  for (var offset = 0; offset < bytes.length; offset += chunkSize) {
    final end = (offset + chunkSize < bytes.length) ? offset + chunkSize : bytes.length;
    yield Uint8List.sublistView(bytes, offset, end);
  }
}

class _ProgressMultipartRequest extends http.MultipartRequest {
  _ProgressMultipartRequest(
    super.method,
    super.url, {
    required this.onProgress,
  });

  final void Function(int sentBytes, int totalBytes)? onProgress;

  @override
  http.ByteStream finalize() {
    final totalBytes = contentLength;
    var sentBytes = 0;
    final stream = super.finalize();
    return http.ByteStream(
      stream.transform(
        StreamTransformer.fromHandlers(
          handleData: (chunk, sink) {
            sentBytes += chunk.length;
            onProgress?.call(sentBytes, totalBytes);
            sink.add(chunk);
          },
        ),
      ),
    );
  }
}

class WordPressApiService {
  WordPressApiService._();
  static final WordPressApiService instance = WordPressApiService._();
  static const String baseUrl = 'https://avakv.ir';
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  final http.Client _client = http.Client();
  String? _username;
  String? _applicationPassword;

  bool get isLoggedIn => _username != null && _applicationPassword != null;

  Future<void> restoreSession() async {
    _username = await _storage.read(key: 'avk_wp_username');
    _applicationPassword = await _storage.read(key: 'avk_wp_app_password');
  }

  Uri _uri(String path) => Uri.parse(baseUrl + '/wp-json/avaye-kavir/v1/' + path);

  Map<String, String> get _authHeaders {
    if (!isLoggedIn) throw Exception('ابتدا وارد حساب مدیر شوید.');
    final token = base64Encode(utf8.encode(_username! + ':' + _applicationPassword!));
    return {'Authorization': 'Basic ' + token, 'Accept': 'application/json'};
  }

  Future<Map<String, dynamic>> _decode(http.Response response) async {
    final body = utf8.decode(response.bodyBytes);
    dynamic value;
    try { value = jsonDecode(body); } catch (_) { value = <String, dynamic>{'message': body}; }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = value is Map ? (value['message'] ?? 'خطای ارتباط با سایت') : 'خطای ارتباط با سایت';
      throw Exception(message.toString());
    }
    return value is Map<String, dynamic> ? value : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> login(String username, String appPassword) async {
    final token = base64Encode(utf8.encode(username + ':' + appPassword));
    final response = await _client.get(_uri('admin/me'),
      headers: {'Authorization': 'Basic ' + token, 'Accept': 'application/json'})
      .timeout(const Duration(seconds: 20));
    final data = await _decode(response);
    if (data['is_admin'] != true) throw Exception('این حساب دسترسی مدیر سایت را ندارد.');
    _username = username;
    _applicationPassword = appPassword;
    await _storage.write(key: 'avk_wp_username', value: username);
    await _storage.write(key: 'avk_wp_app_password', value: appPassword);
    return data;
  }

  Future<void> logout() async {
    _username = null; _applicationPassword = null;
    await _storage.delete(key: 'avk_wp_username');
    await _storage.delete(key: 'avk_wp_app_password');
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final response = await _client.get(_uri(path), headers: _authHeaders)
      .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final response = await _client.post(_uri(path),
      headers: {..._authHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode(body)).timeout(const Duration(seconds: 30));
    return _decode(response);
  }

  Future<Map<String, dynamic>> _delete(String path) async {
    final response = await _client.delete(_uri(path), headers: _authHeaders)
      .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  Future<Map<String, dynamic>> uploadMedia({
    required Uint8List bytes,
    required String fileName,
    void Function(int sentBytes, int totalBytes)? onProgress,
    void Function(void Function() cancel)? onCancelReady,
  }) async {
    final request = _ProgressMultipartRequest(
      'POST',
      Uri.parse(baseUrl + '/wp-json/wp/v2/media'),
      onProgress: onProgress,
    );
    request.headers.addAll(_authHeaders);
    request.files.add(
      http.MultipartFile(
        'file',
        _chunkedBytes(bytes),
        bytes.length,
        filename: fileName,
      ),
    );
    request.fields['alt_text'] = fileName;

    // Use a dedicated client so this upload can be cancelled without disrupting API calls.
    final uploadClient = http.Client();
    var cancelled = false;
    void cancelUpload() {
      cancelled = true;
      uploadClient.close();
    }
    onCancelReady?.call(cancelUpload);
    try {
      final streamed = await uploadClient.send(request).timeout(const Duration(minutes: 3));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(minutes: 2));
      return _decode(response);
    } catch (error) {
      if (cancelled) throw Exception('آپلود توسط کاربر لغو شد.');
      rethrow;
    } finally {
      uploadClient.close();
    }
  }

  Future<Map<String, dynamic>> saveTrack({
    String? id, required String title, required String artist,
    required String album, required String duration, required String audioUrl,
    String lyrics = '', int? coverMediaId, String? categoryId,
    String keyboardPlayer = 'محمد صادق ناجی',
    String percussionPlayer = 'علی اصغر خاکزاد',
    String drumsPlayer = 'مهدی توکل',
    String soundEngineer = 'محسن فتاحی',
  }) => _post(id == null ? 'admin/tracks' : 'admin/tracks/' + id, {
    'title': title, 'artist': artist, 'album': album, 'duration': duration,
    'audio_url': audioUrl, 'lyrics': lyrics, 'category_id': categoryId ?? '',
    'keyboard_player': keyboardPlayer,
    'percussion_player': percussionPlayer,
    'drums_player': drumsPlayer,
    'sound_engineer': soundEngineer,
    if (coverMediaId != null) 'featured_media': coverMediaId,
  });

  Future<Map<String, dynamic>> saveVideo({
    String? id, required String title, required String description,
    required String duration, required String videoUrl, int? coverMediaId,
  }) => _post(id == null ? 'admin/videos' : 'admin/videos/' + id, {
    'title': title, 'description': description, 'duration': duration,
    'video_url': videoUrl, if (coverMediaId != null) 'featured_media': coverMediaId,
  });

  Future<void> deleteTrack(String id) async { await _delete('admin/tracks/' + id); }
  Future<void> deleteVideo(String id) async { await _delete('admin/videos/' + id); }

  Future<List<Map<String, dynamic>>> adminTracks() async =>
    List<Map<String, dynamic>>.from((await _get('admin/tracks'))['items'] ?? const []);
  Future<List<Map<String, dynamic>>> adminVideos() async =>
    List<Map<String, dynamic>>.from((await _get('admin/videos'))['items'] ?? const []);
  Future<List<Map<String, dynamic>>> adminBookings() async =>
    List<Map<String, dynamic>>.from((await _get('admin/bookings'))['items'] ?? const []);

  Future<Map<String, dynamic>> adminHomeConfig() async => _get('admin/home-config');

  Future<Map<String, dynamic>> adminPublicReferrals() async => _get('admin/public-referrals');

  Future<Map<String, dynamic>> adminStatistics() async => _get('admin/statistics');

  Future<Map<String, dynamic>> publicHomeConfig() async {
    final response = await _client.get(_uri('home-config'),
      headers: const {'Accept': 'application/json'}).timeout(const Duration(seconds: 15));
    return _decode(response);
  }

  Future<void> saveHomeConfig({
    required String bannerTitle,
    required String bannerSubtitle,
    required String bannerImage,
    required List<Map<String, dynamic>> categories,
    required List<Map<String, dynamic>> banners,
  }) async {
    await _post('admin/home-config', {
      'banner_title': bannerTitle,
      'banner_subtitle': bannerSubtitle,
      'banner_image': bannerImage,
      'banners': banners,
      'categories': categories,
    });
  }

  Future<void> updateBooking(String id, String status) async {
    await _post('admin/bookings/' + id, {'status': status});
  }

  Future<void> createBooking({
    required String name, required String phone, required String date,
    required String city, required String eventType, required String notes,
  }) async {
    final response = await _client.post(_uri('bookings'),
      headers: const {'Accept': 'application/json', 'Content-Type': 'application/json'},
      body: jsonEncode({'name': name, 'phone': phone, 'date': date,
        'city': city, 'event_type': eventType, 'notes': notes}))
      .timeout(const Duration(seconds: 25));
    await _decode(response);
  }

  void close() => _client.close();
}
