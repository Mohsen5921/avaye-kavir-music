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
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: .045)),
      ),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () => _play(video),
            child: Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                color: const Color(0xFF30271B),
                borderRadius: BorderRadius.circular(13),
              ),
              clipBehavior: Clip.antiAlias,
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
                  const Center(
                    child: Icon(Icons.play_circle_fill, color: _gold, size: 29),
                  ),
                  if (isLocal)
                    const Positioned(
                      top: 2,
                      right: 2,
                      child: Icon(Icons.download_done, color: _gold, size: 16),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  video.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                if (video.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    video.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 5),
                Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    if (video.duration.isNotEmpty)
                      Expanded(
                        child: Text(
                          video.duration,
                          style: const TextStyle(color: _muted, fontSize: 10),
                        ),
                      )
                    else
                      const Spacer(),
                    if (isLocal)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        padding: EdgeInsets.zero,
                        tooltip: 'تماشای آفلاین',
                        onPressed: () => _play(video, offline: true),
                        icon: const Icon(Icons.play_circle_outline, color: _gold, size: 22),
                      )
                    else
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        padding: EdgeInsets.zero,
                        tooltip: isDownloading ? 'در حال دانلود' : 'دانلود',
                        onPressed: isDownloading ? null : () => _download(video),
                        icon: isDownloading
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(strokeWidth: 2, color: _gold),
                              )
                            : const Icon(Icons.download_outlined, color: _gold, size: 21),
                      ),
                  ],
                ),
              ],
            ),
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

  String _time(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0 ? '${hours.toString().padLeft(2, '0')}:$minutes:$seconds' : '$minutes:$seconds';
  }

  @override
  void initState() {
    super.initState();
    _controller = widget.localPath != null
        ? VideoPlayerController.file(File(widget.localPath!))
        : VideoPlayerController.networkUrl(Uri.parse(widget.video.videoUrl));
    _initialize = _controller.initialize().then((_) async {
      await _controller.setLooping(false);
      await _controller.play();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _togglePlayback() {
    if (!_controller.value.isInitialized) return;
    setState(() {
      if (_controller.value.isPlaying) {
        _controller.pause();
      } else {
        if (_controller.value.position >= _controller.value.duration) {
          _controller.seekTo(Duration.zero);
        }
        _controller.play();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: FutureBuilder<void>(
          future: _initialize,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, color: _gold, size: 42),
                      const SizedBox(height: 12),
                      const Text('پخش ویدئو ممکن نیست.', style: TextStyle(color: Colors.white)),
                      const SizedBox(height: 12),
                      TextButton(onPressed: () => Navigator.pop(context),
                          child: const Text('بازگشت', style: TextStyle(color: _gold))),
                    ],
                  ),
                );
              }
              return const Center(child: CircularProgressIndicator(color: _gold));
            }

            return ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _controller,
              builder: (context, value, _) {
                final aspect = value.aspectRatio > 0 ? value.aspectRatio : 9 / 16;
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 14, 12),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.arrow_back, color: _gold),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(widget.video.title,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: AspectRatio(
                            aspectRatio: aspect,
                            child: GestureDetector(
                              onTap: _togglePlayback,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  VideoPlayer(_controller),
                                  if (!value.isPlaying)
                                    Container(
                                      color: Colors.black26,
                                      child: Center(
                                        child: Icon(Icons.play_circle_fill, color: _gold, size: 76),
                                      ),
                                    ),
                                  if (value.isBuffering)
                                    const Center(child: CircularProgressIndicator(color: _gold)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
                      child: Column(
                        children: [
                          VideoProgressIndicator(
                            _controller,
                            allowScrubbing: true,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            colors: const VideoProgressColors(
                              playedColor: _gold,
                              bufferedColor: Colors.white38,
                              backgroundColor: Colors.white24,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text(_time(value.position),
                                style: const TextStyle(color: Colors.white70, fontSize: 12)),
                              const Spacer(),
                              IconButton(
                                onPressed: _togglePlayback,
                                iconSize: 38,
                                color: _gold,
                                icon: Icon(value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill),
                              ),
                              const Spacer(),
                              Text(_time(value.duration),
                                style: const TextStyle(color: Colors.white70, fontSize: 12)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
