import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// A song returned by the existing Avaye Kavir website API.
class MusicTrack {
  final String id;
  final String title;
  final String artist;
  final String audioUrl;
  final String duration;
  final String? coverUrl;
  final String? album;
  final int playCount;
  final String lyrics;
  final String categoryId;
  final String keyboardPlayer;
  final String percussionPlayer;
  final String drumsPlayer;
  final String soundEngineer;

  const MusicTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.audioUrl,
    required this.duration,
    this.coverUrl,
    this.album,
    this.playCount = 0,
    this.lyrics = '',
    this.categoryId = '',
    this.keyboardPlayer = '',
    this.percussionPlayer = '',
    this.drumsPlayer = '',
    this.soundEngineer = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'artist': artist, 'audio_url': audioUrl,
    'duration': duration, 'artwork_url': coverUrl, 'album': album,
    'play_count': playCount, 'lyrics': lyrics, 'category_id': categoryId,
    'keyboard_player': keyboardPlayer, 'percussion_player': percussionPlayer,
    'drums_player': drumsPlayer, 'sound_engineer': soundEngineer,
  };

  factory MusicTrack.fromJson(Map<String, dynamic> json) {
    return MusicTrack(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      artist: (json['artist'] ?? 'آوای کویر').toString(),
      audioUrl: (json['audio_url'] ?? '').toString(),
      duration: (json['duration'] ?? '').toString(),
      coverUrl: (json['artwork_url'] ?? json['cover_url'])?.toString(),
      album: json['album']?.toString(),
      playCount: int.tryParse((json['play_count'] ?? 0).toString()) ?? 0,
      lyrics: (json['lyrics'] ?? '').toString(),
      categoryId: (json['category_id'] ?? '').toString(),
      keyboardPlayer: (json['keyboard_player'] ?? '').toString(),
      percussionPlayer: (json['percussion_player'] ?? '').toString(),
      drumsPlayer: (json['drums_player'] ?? '').toString(),
      soundEngineer: (json['sound_engineer'] ?? '').toString(),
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

  static const _cacheKey = 'avk_music_catalog_cache_v1';

  Future<List<MusicTrack>> fetchCachedTracks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded.whereType<Map<String, dynamic>>()
          .map(MusicTrack.fromJson).toList(growable: false);
    } catch (_) {
      return [];
    }
  }

  Future<List<MusicTrack>> fetchTracks() async {
    final tracks = await _fetchFrom(Uri.parse(endpoint));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(tracks.map((t) => t.toJson()).toList()));
    } catch (_) {}
    return tracks;
  }

  Future<List<MusicTrack>> fetchPopular() => _fetchFrom(
    Uri.parse(endpoint.replaceFirst('/catalog', '/popular')),
  );

  Future<void> recordPlay(String id) async {
    final uri = Uri.parse(endpoint.replaceFirst('/catalog', '/tracks/' + id + '/play'));
    final response = await _client.post(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MusicCatalogException('ثبت پخش آهنگ ناموفق بود.');
    }
  }

  Future<List<MusicTrack>> _fetchFrom(Uri uri) async {
    final response = await _client.get(
      uri,
      headers: const {'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 8));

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
