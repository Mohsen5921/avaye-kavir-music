import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class MusicVideo {
  final String id;
  final String title;
  final String description;
  final String duration;
  final String videoUrl;
  final String? thumbnailUrl;

  const MusicVideo({required this.id, required this.title, required this.description, required this.duration, required this.videoUrl, this.thumbnailUrl});

  factory MusicVideo.fromJson(Map<String, dynamic> json) => MusicVideo(
    id: (json['id'] ?? '').toString(),
    title: (json['title'] ?? '').toString(),
    description: (json['description'] ?? '').toString(),
    duration: (json['duration'] ?? '').toString(),
    videoUrl: (json['video_url'] ?? '').toString(),
    thumbnailUrl: json['thumbnail_url']?.toString(),
  );
}

class MusicVideoService {
  MusicVideoService({http.Client? client}) : _client = client ?? http.Client();
  static const endpoint = 'https://avakv.ir/wp-json/avaye-kavir/v1/videos';
  final http.Client _client;

  Future<List<MusicVideo>> fetchVideos() async {
    final response = await _client.get(Uri.parse(endpoint), headers: const {'Accept': 'application/json'}).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw HttpException('دریافت ویدئوها ناموفق بود (${response.statusCode}).');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final raw = decoded is Map<String, dynamic> ? decoded['videos'] : decoded;
    if (raw is! List) throw const FormatException('پاسخ سرور برای ویدئوها معتبر نیست.');
    return raw.whereType<Map<String, dynamic>>().map(MusicVideo.fromJson).where((v) => v.id.isNotEmpty && v.title.isNotEmpty && v.videoUrl.isNotEmpty).toList(growable: false);
  }

  Future<void> close() async => _client.close();
}
