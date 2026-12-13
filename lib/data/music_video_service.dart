import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class MusicVideo {
  final String id;
  final String title;
  final String description;
  final String duration;
  final String videoUrl;
  final String? thumbnailUrl;
  final String? localPath;

  const MusicVideo({
    required this.id,
    required this.title,
    required this.description,
    required this.duration,
    required this.videoUrl,
    this.thumbnailUrl,
    this.localPath,
  });

  factory MusicVideo.fromJson(Map<String, dynamic> json) => MusicVideo(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        description: (json['description'] ?? '').toString(),
        duration: (json['duration'] ?? '').toString(),
        videoUrl: (json['video_url'] ?? '').toString(),
        thumbnailUrl: json['thumbnail_url']?.toString(),
        localPath: json['local_path']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'duration': duration,
        'video_url': videoUrl,
        'thumbnail_url': thumbnailUrl,
        if (localPath != null) 'local_path': localPath,
      };

  MusicVideo copyWith({String? localPath}) => MusicVideo(
        id: id,
        title: title,
        description: description,
        duration: duration,
        videoUrl: videoUrl,
        thumbnailUrl: thumbnailUrl,
        localPath: localPath ?? this.localPath,
      );
}

class MusicVideoService {
  MusicVideoService({http.Client? client})
      : _client = client ?? http.Client();

  static const endpoint = 'https://avakv.ir/wp-json/avaye-kavir/v1/videos';
  final http.Client _client;

  Future<Directory> _directory() async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory('${root.path}/avaye_kavir_videos');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  String _safeId(String id) =>
      id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<List<MusicVideo>> fetchVideos() async {
    final cache = await _readCache();
    try {
      final response = await _client
          .get(Uri.parse(endpoint), headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final raw = decoded is Map<String, dynamic> ? decoded['videos'] : decoded;
      if (raw is! List) throw const FormatException('Invalid videos response');
      final videos = raw
          .whereType<Map<String, dynamic>>()
          .map(MusicVideo.fromJson)
          .where((v) => v.id.isNotEmpty && v.title.isNotEmpty && v.videoUrl.isNotEmpty)
          .toList();
      final merged = videos.map((v) {
        MusicVideo? old;
        for (final cached in cache) {
          if (cached.id == v.id) { old = cached; break; }
        }
        final local = old?.localPath;
        return local != null && File(local).existsSync()
            ? v.copyWith(localPath: local)
            : v;
      }).toList(growable: false);
      await _writeCache(merged);
      return merged;
    } catch (_) {
      return cache.where((v) =>
          v.localPath != null && File(v.localPath!).existsSync()).toList();
    }
  }

  Future<List<MusicVideo>> _readCache() async {
    final file = File('${(await _directory()).path}/videos.json');
    if (!await file.exists()) return [];
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is! List) return [];
      return data.whereType<Map<String, dynamic>>()
          .map(MusicVideo.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeCache(List<MusicVideo> videos) async {
    final file = File('${(await _directory()).path}/videos.json');
    await file.writeAsString(jsonEncode(videos.map((v) => v.toJson()).toList()));
  }

  Future<String> download(MusicVideo video) async {
    final directory = await _directory();
    final path = '${directory.path}/video_${_safeId(video.id)}.mp4';
    final file = File(path);
    if (await file.exists() && await file.length() > 0) return path;

    final request = http.Request('GET', Uri.parse(video.videoUrl));
    request.headers['Accept'] = 'video/mp4,video/*;q=0.9,*/*;q=0.8';
    final response = await _client.send(request).timeout(const Duration(minutes: 5));
    if (response.statusCode != 200) {
      throw HttpException('دانلود ویدئو ناموفق بود (${response.statusCode})');
    }
    final sink = file.openWrite();
    try {
      await response.stream.pipe(sink);
      if (await file.length() == 0) throw const FileSystemException('فایل خالی است');
    } catch (_) {
      await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }

    final current = await _readCache();
    final updated = current.where((v) => v.id != video.id).toList()
      ..add(video.copyWith(localPath: path));
    await _writeCache(updated);
    return path;
  }

  Future<void> close() async => _client.close();
}
