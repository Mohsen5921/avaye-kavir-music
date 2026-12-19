import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../data/music_video_service.dart';

const _gold = Color(0xFFD6AD62);
const _panel = Color(0xFF1B1B1B);
const _muted = Color(0xFF9A9A9A);

class VideoLibraryScreen extends StatefulWidget {
  const VideoLibraryScreen({super.key});

  @override
  State<VideoLibraryScreen> createState() => _VideoLibraryScreenState();
}

class _VideoLibraryScreenState extends State<VideoLibraryScreen> {
  final _service = MusicVideoService();
  List<MusicVideo> _videos = [];
  bool _loading = true;
  final Set<String> _downloading = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // First paint from the phone cache; do not hide existing videos behind a spinner.
    if (_videos.isEmpty) {
      final cached = await _service.fetchCachedVideos();
      if (!mounted) return;
      if (cached.isNotEmpty) {
        setState(() {
          _videos = cached;
          _loading = false;
        });
      }
    }
    try {
      final items = await _service.fetchVideos();
      if (!mounted) return;
      setState(() {
        _videos = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download(MusicVideo video) async {
    if (_downloading.contains(video.id)) return;
    setState(() => _downloading.add(video.id));
    try {
      final path = await _service.download(video);
      if (!mounted) return;
      setState(() {
        _videos = _videos.map((v) => v.id == video.id ? v.copyWith(localPath: path) : v).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ویدئو برای تماشای آفلاین ذخیره شد.')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('دانلود انجام نشد: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading.remove(video.id));
    }
  }

  Future<void> _play(MusicVideo video, {bool offline = false}) async {
    final path = offline ? video.localPath : null;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _VideoPlayerPage(video: video, localPath: path),
    ));
  }

  @override
  void dispose() {
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: _gold,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 110),
        children: [
          const Text('موزیک‌ویدئوهای آوای کویر',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          const Text('پخش آنلاین و ذخیره برای تماشای آفلاین',
              style: TextStyle(color: _muted)),
          const SizedBox(height: 18),
          if (_loading && _videos.isEmpty)
            const Padding(
              padding: EdgeInsets.all(35),
              child: Center(child: CircularProgressIndicator(color: _gold)),
            )
          else if (_videos.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Text('هنوز ویدئویی منتشر نشده است. برای تازه‌سازی صفحه را پایین بکشید.',
                  textAlign: TextAlign.center, style: TextStyle(color: _muted, height: 1.8)),
            )
          else
            ..._videos.map(_videoCard),
        ],
      ),
    );
  }

  Widget _videoCard(MusicVideo video) {
    final isLocal = video.localPath != null && File(video.localPath!).existsSync();
    final isDownloading = _downloading.contains(video.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 330),
              child: AspectRatio(
                aspectRatio: 9 / 16,
                child: Stack(
              fit: StackFit.expand,
              children: [
                if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: video.thumbnailUrl!,
                    fit: BoxFit.cover,
                    fadeInDuration: Duration.zero,
                    placeholder: (_, __) => _placeholder(),
                    errorWidget: (_, __, ___) => _placeholder(),
                  )
                else
                  _placeholder(),
                Center(
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: Colors.black,
                      fixedSize: const Size(58, 58),
                    ),
                    onPressed: () => _play(video),
                    icon: const Icon(Icons.play_arrow, size: 34),
                  ),
                ),
                if (isLocal)
                  const Positioned(
                    top: 10, right: 10,
                    child: Chip(
                      avatar: Icon(Icons.download_done, size: 16, color: Colors.black),
                      label: Text('آفلاین', style: TextStyle(color: Colors.black, fontSize: 11)),
                      backgroundColor: _gold,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(video.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              if (video.description.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(video.description, style: const TextStyle(color: _muted, height: 1.5)),
              ],
              const SizedBox(height: 10),
              Row(children: [
                if (video.duration.isNotEmpty)
                  Text(video.duration, style: const TextStyle(color: _muted, fontSize: 12)),
                const Spacer(),
                if (isLocal)
                  TextButton.icon(
                    onPressed: () => _play(video, offline: true),
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text('تماشای آفلاین'),
                  )
                else
                  TextButton.icon(
                    onPressed: isDownloading ? null : () => _download(video),
                    icon: isDownloading
                        ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: _gold))
                        : const Icon(Icons.download),
                    label: Text(isDownloading ? 'در حال دانلود' : 'دانلود'),
                  ),
              ]),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _placeholder() => Container(
    color: const Color(0xFF30271B),
    child: const Center(child: Icon(Icons.video_library_outlined, color: _gold, size: 55)),
  );
}

class _VideoPlayerPage extends StatefulWidget {
  const _VideoPlayerPage({required this.video, this.localPath});
  final MusicVideo video;
  final String? localPath;

  @override
  State<_VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<_VideoPlayerPage> {
  late final VideoPlayerController _controller;
  late final Future<void> _initialize;

  @override
  void initState() {
    super.initState();
    _controller = widget.localPath != null
        ? VideoPlayerController.file(File(widget.localPath!))
        : VideoPlayerController.networkUrl(Uri.parse(widget.video.videoUrl));
    _initialize = _controller.initialize().then((_) {
      _controller.setLooping(false);
      _controller.play();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.video.title)),
      backgroundColor: Colors.black,
      body: Center(
        child: FutureBuilder<void>(
          future: _initialize,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              if (snapshot.hasError) return const Text('پخش ویدئو ممکن نیست.');
              return const CircularProgressIndicator(color: _gold);
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: Container(
                    color: Colors.black,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Center(
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: SizedBox(
                              width: _controller.value.size.width,
                              height: _controller.value.size.height,
                              child: VideoPlayer(_controller),
                            ),
                          ),
                        ),
                        VideoProgressIndicator(
                          _controller,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                          colors: const VideoProgressColors(
                            playedColor: _gold,
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                        Align(
                          alignment: Alignment.center,
                          child: IconButton(
                            iconSize: 68,
                            color: _gold,
                            onPressed: () => setState(() {
                              _controller.value.isPlaying ? _controller.pause() : _controller.play();
                            }),
                            icon: Icon(
                              _controller.value.isPlaying ? Icons.pause_circle : Icons.play_circle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
