import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Stores downloaded songs inside the app's private documents directory.
class SongDownloadService {
  final http.Client _client = http.Client();

  Future<Directory> _directory() async {
    final root = await getApplicationDocumentsDirectory();
    final directory = Directory('${root.path}/offline_songs');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  String _safeId(String id) =>
      id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  String _extension(String url) {
    final path = Uri.tryParse(url)?.path ?? '';
    final last = path.split('/').last;
    final dot = last.lastIndexOf('.');
    if (dot >= 0) {
      final ext = last.substring(dot + 1).toLowerCase();
      if (const {'mp3', 'm4a', 'aac', 'ogg', 'wav', 'flac'}.contains(ext)) {
        return ext;
      }
    }
    return 'mp3';
  }

  Future<File> fileFor(String id, String url) async {
    final directory = await _directory();
    return File('${directory.path}/${_safeId(id)}.${_extension(url)}');
  }

  Future<File?> downloadedFile(String id, String url) async {
    final file = await fileFor(id, url);
    return await file.exists() && await file.length() > 0 ? file : null;
  }

  Future<File> download(String id, String url) async {
    final target = await fileFor(id, url);
    if (await target.exists() && await target.length() > 0) return target;

    final partial = File('${target.path}.part');
    try {
      final request = http.Request('GET', Uri.parse(url));
      request.headers['Accept'] = 'audio/*, */*';
      final response = await _client.send(request).timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != 200) {
        throw HttpException('دانلود آهنگ ناموفق بود (${response.statusCode}).');
      }
      final sink = partial.openWrite();
      await response.stream.pipe(sink);
      if (!await partial.exists() || await partial.length() == 0) {
        throw const HttpException('فایل دانلودشده خالی است.');
      }
      if (await target.exists()) await target.delete();
      return await partial.rename(target.path);
    } catch (_) {
      if (await partial.exists()) await partial.delete();
      rethrow;
    }
  }

  Future<void> delete(String id, String url) async {
    final file = await fileFor(id, url);
    if (await file.exists()) await file.delete();
  }

  void close() => _client.close();
}
