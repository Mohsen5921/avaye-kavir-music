import 'dart:convert';

import 'package:http/http.dart' as http;

/// A song returned by the existing Avaye Kavir website API.
class MusicTrack {
  final String id;
  final String title;
  final String artist;
  final String audioUrl;
  final String duration;
  final String? coverUrl;
  final String? album;

  const MusicTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.audioUrl,
    required this.duration,
    this.coverUrl,
    this.album,
  });

  factory MusicTrack.fromJson(Map<String, dynamic> json) {
    return MusicTrack(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      artist: (json['artist'] ?? 'آوای کویر').toString(),
      audioUrl: (json['audio_url'] ?? '').toString(),
      duration: (json['duration'] ?? '').toString(),
      coverUrl: (json['artwork_url'] ?? json['cover_url'])?.toString(),
      album: json['album']?.toString(),
    );
  }
}

/// Uses the site's existing API; no new WordPress endpoint is assumed.
class MusicCatalogService {
  MusicCatalogService({
    http.Client? client,
    this.endpoint = 'https://avakv.ir/wp-json/avaye-kavir/v1/catalog',
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String endpoint;

  Future<List<MusicTrack>> fetchTracks() async {
    final response = await _client.get(
      Uri.parse(endpoint),
      headers: const {'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw MusicCatalogException(
        'دریافت فهرست آهنگ‌ها ناموفق بود (${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final List<dynamic> items;

    if (decoded is List<dynamic>) {
      items = decoded;
    } else if (decoded is Map<String, dynamic> && decoded['tracks'] is List) {
      items = decoded['tracks'] as List<dynamic>;
    } else if (decoded is Map<String, dynamic> && decoded['data'] is List) {
      items = decoded['data'] as List<dynamic>;
    } else {
      throw const MusicCatalogException('ساختار پاسخ فهرست آهنگ‌ها معتبر نیست.');
    }

    return items
        .whereType<Map<String, dynamic>>()
        .map(MusicTrack.fromJson)
        .where((track) =>
            track.id.isNotEmpty &&
            track.title.isNotEmpty &&
            track.audioUrl.isNotEmpty)
        .toList(growable: false);
  }

  void close() => _client.close();
}

class MusicCatalogException implements Exception {
  final String message;
  const MusicCatalogException(this.message);

  @override
  String toString() => message;
}
