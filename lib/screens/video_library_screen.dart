import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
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
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final items = await _service.fetchVideos();
      if (!mounted) return;
      setState(() { _videos = items; _loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _videos = [];
        _loading = false;
        _error = 'اتصال اینترنت برقرار نیست یا دریافت ویدئوها از سرور ناموفق بود. اینترنت را بررسی و دوباره تلاش کنید.';
      });
    }
  }

  Future<void> _play(MusicVideo video) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _VideoPlayerPage(video: video)));
  }

  @override
  void dispose() { _service.close(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: _gold,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 110),
        children: [
          const Text('موزیک‌ویدئوهای آوای کویر', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          const Text('پخش آنلاین موزیک‌ویدئوها', style: TextStyle(color: _muted)),
          const SizedBox(height: 18),
          if (_loading)
            const Padding(padding: EdgeInsets.all(35), child: Center(child: CircularProgressIndicator(color: _gold)))
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Column(children: [
                const Icon(Icons.wifi_off, color: _gold, size: 42),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: _muted, height: 1.8)),
                const SizedBox(height: 12),
                TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('تلاش دوباره')),
              ]),
            )
          else if (_videos.isEmpty)
            const Padding(padding: EdgeInsets.all(28), child: Text('هنوز ویدئویی منتشر نشده است.', textAlign: TextAlign.center, style: TextStyle(color: _muted, height: 1.8)))
          else
            ..._videos.map(_videoCard),
        ],
      ),
    );
  }

  Widget _videoCard(MusicVideo video) => Container(
    margin: const EdgeInsets.only(bottom: 15),
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(18)),
    clipBehavior: Clip.antiAlias,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(fit: StackFit.expand, children: [
          if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
            Image.network(video.thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _placeholder())
          else
            _placeholder(),
          Center(child: IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black, fixedSize: const Size(58, 58)),
            onPressed: () => _play(video),
            icon: const Icon(Icons.play_arrow, size: 34),
          )),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(video.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          if (video.description.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(video.description, style: const TextStyle(color: _muted, height: 1.5)),
          ],
          if (video.duration.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(video.duration, style: const TextStyle(color: _muted, fontSize: 12)),
          ],
        ]),
      ),
    ]),
  );

  Widget _placeholder() => Container(color: const Color(0xFF30271B), child: const Center(child: Icon(Icons.video_library_outlined, color: _gold, size: 55)));
}

class _VideoPlayerPage extends StatefulWidget {
  const _VideoPlayerPage({required this.video});
  final MusicVideo video;
  @override
  State<_VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<_VideoPlayerPage> {
  late final VideoPlayerController _controller;
  late final Future<void> _initialize;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.video.videoUrl));
    _initialize = _controller.initialize().then((_) { _controller.setLooping(false); _controller.play(); });
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.video.title)),
    backgroundColor: Colors.black,
    body: Center(
      child: FutureBuilder<void>(
        future: _initialize,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('پخش ویدئو ممکن نیست. اتصال اینترنت یا آدرس فایل ویدئویی را بررسی کنید.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, height: 1.8)),
          );
          if (snapshot.connectionState != ConnectionState.done) return const CircularProgressIndicator(color: _gold);
          return AspectRatio(
            aspectRatio: _controller.value.aspectRatio,
            child: Stack(alignment: Alignment.bottomCenter, children: [
              VideoPlayer(_controller),
              VideoProgressIndicator(_controller, allowScrubbing: true, colors: const VideoProgressColors(playedColor: _gold)),
              Align(alignment: Alignment.center, child: IconButton(
                iconSize: 64, color: _gold,
                onPressed: () => setState(() { _controller.value.isPlaying ? _controller.pause() : _controller.play(); }),
                icon: Icon(_controller.value.isPlaying ? Icons.pause_circle : Icons.play_circle),
              )),
            ]),
          );
        },
      ),
    ),
  );
}
