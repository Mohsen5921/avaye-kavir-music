import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'data/music_catalog_service.dart';
import 'data/song_download_service.dart';
import 'screens/video_library_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'ir.avakv.music.audio',
    androidNotificationChannelName: 'پخش موسیقی آوای کویر',
    androidNotificationOngoing: true,
  );
  runApp(const AvayeKavirApp());
}

const gold = Color(0xFFD6AD62);
const background = Color(0xFF101010);
const surface = Color(0xFF1B1B1B);
const muted = Color(0xFF9A9A9A);

class AvayeKavirApp extends StatelessWidget {
  const AvayeKavirApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'آوای کویر',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: const ColorScheme.dark(
          primary: gold,
          secondary: gold,
          surface: surface,
        ),
        fontFamily: 'Roboto',
      ),
      home: const MainScreen(),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selectedTab = 0;
  String searchQuery = '';
  bool isPlaying = false;
  bool hasActiveSong = false;
  int selectedSong = 0;
  late final AudioPlayer player;
  late final StreamSubscription<PlayerState> playerStateSubscription;

  final catalogService = MusicCatalogService();
  final downloadService = SongDownloadService();
  final Set<String> downloadedSongIds = {};
  final Set<String> downloadingSongIds = {};
  List<Song> songs = [];
  bool isLoadingCatalog = true;

  @override
  void initState() {
    super.initState();
    player = AudioPlayer();
    playerStateSubscription = player.playerStateStream.listen((state) {
      if (mounted) setState(() => isPlaying = state.playing);
    });
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    if (mounted) setState(() => isLoadingCatalog = true);
    try {
      final tracks = await catalogService.fetchTracks();
      if (!mounted) return;
      setState(() {
        songs = tracks.map((track) => Song(
          id: track.id,
          title: track.title,
          subtitle: track.artist,
          duration: track.duration,
          audioUrl: track.audioUrl,
        )).toList(growable: false);
        isLoadingCatalog = false;
      });
      final savedIds = <String>{};
      for (final track in tracks) {
        final file = await downloadService.downloadedFile(track.id, track.audioUrl);
        if (file != null) savedIds.add(track.id);
      }
      if (mounted) setState(() {
        downloadedSongIds
          ..clear()
          ..addAll(savedIds);
      });
    } catch (_) {
      if (mounted) setState(() {
        songs = [];
        isLoadingCatalog = false;
      });
    }
  }

  @override
  void dispose() {
    playerStateSubscription.cancel();
    catalogService.close();
    downloadService.close();
    player.dispose();
    super.dispose();
  }

  Future<void> _toggleSong(int index) async {
    final song = songs[index];
    if (song.audioUrl == null || song.audioUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فایل این آهنگ هنوز به کتابخانه برنامه اضافه نشده است.')),
      );
      return;
    }
    try {
      if (hasActiveSong && selectedSong == index) {
        if (player.playing) {
          await player.pause();
        } else {
          await player.play();
        }
        return;
      }
      final offlineFile = await downloadService.downloadedFile(song.id, song.audioUrl!);
      final mediaTag = MediaItem(id: 'avaye-kavir-${song.id}', title: song.title, artist: song.subtitle);
      if (offlineFile != null) {
        await player.setAudioSource(AudioSource.file(offlineFile.path, tag: mediaTag));
      } else {
        await player.setAudioSource(AudioSource.uri(
          Uri.parse(song.audioUrl!),
          tag: mediaTag,
        ));
      }
      if (mounted) setState(() { selectedSong = index; hasActiveSong = true; });
      await player.play();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پخش آهنگ انجام نشد؛ اتصال فایل صوتی را بررسی می‌کنیم.')),
        );
      }
    }
  }

  Future<void> _downloadSong(Song song) async {
    if (song.audioUrl == null || song.audioUrl!.isEmpty) return;
    if (downloadedSongIds.contains(song.id) || downloadingSongIds.contains(song.id)) return;
    setState(() => downloadingSongIds.add(song.id));
    try {
      await downloadService.download(song.id, song.audioUrl!);
      if (!mounted) return;
      setState(() => downloadedSongIds.add(song.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('آهنگ «${song.title}» برای پخش آفلاین ذخیره شد.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('دانلود آهنگ انجام نشد؛ اتصال اینترنت یا آدرس فایل را بررسی کنید.')),
      );
    } finally {
      if (mounted) setState(() => downloadingSongIds.remove(song.id));
    }
  }

  String _formatPlayerTime(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  Future<void> _showFullPlayer() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.88,
        minChildSize: 0.65,
        maxChildSize: 0.96,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Color(0xFF15130F),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: gold, width: 1)),
          ),
          child: StreamBuilder<Duration>(
            stream: player.positionStream,
            initialData: player.position,
            builder: (context, positionSnapshot) {
              final position = positionSnapshot.data ?? Duration.zero;
              final duration = player.duration ?? Duration.zero;
              final maxSeconds = duration.inSeconds > 0 ? duration.inSeconds.toDouble() : 1.0;
              final currentSong = songs.isNotEmpty && selectedSong < songs.length
                  ? songs[selectedSong]
                  : null;
              return ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 30),
                children: [
                  Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.white30, borderRadius: BorderRadius.circular(8)))),
                  const SizedBox(height: 28),
                  Container(
                    height: 250,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF594326), Color(0xFF211A10), Color(0xFF29231A)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(color: gold.withValues(alpha: .45)),
                    ),
                    child: const Center(child: Icon(Icons.graphic_eq, color: gold, size: 110)),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    currentSong?.title ?? 'آوای کویر',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(currentSong?.subtitle ?? 'آوای کویر', textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 15)),
                  const SizedBox(height: 28),
                  Slider(
                    value: position.inSeconds.toDouble().clamp(0.0, maxSeconds),
                    max: maxSeconds,
                    activeColor: gold,
                    inactiveColor: Colors.white24,
                    onChanged: duration == Duration.zero
                        ? null
                        : (value) => player.seek(Duration(seconds: value.round())),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_formatPlayerTime(position), style: const TextStyle(color: muted, fontSize: 12)),
                      Text(_formatPlayerTime(duration), style: const TextStyle(color: muted, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: '۱۰ ثانیه عقب',
                        iconSize: 30,
                        onPressed: () => player.seek(Duration(seconds: (position.inSeconds - 10).clamp(0, duration.inSeconds))),
                        icon: const Icon(Icons.replay_10, color: gold),
                      ),
                      const SizedBox(width: 22),
                      StreamBuilder<PlayerState>(
                        stream: player.playerStateStream,
                        initialData: player.playerState,
                        builder: (context, snapshot) {
                          final playing = snapshot.data?.playing ?? false;
                          return IconButton(
                            iconSize: 76,
                            onPressed: _togglePlayback,
                            icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill, color: gold),
                          );
                        },
                      ),
                      const SizedBox(width: 22),
                      IconButton(
                        tooltip: '۱۰ ثانیه جلو',
                        iconSize: 30,
                        onPressed: () => player.seek(position + const Duration(seconds: 10)),
                        icon: const Icon(Icons.forward_10, color: gold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextButton.icon(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.keyboard_arrow_down),
                    label: const Text('بستن پخش‌کننده'),
                    style: TextButton.styleFrom(foregroundColor: muted),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _togglePlayback() async {
    if (!hasActiveSong) return;
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _homePage(),
      _songsPage(),
      _videosPage(),
      _bookingPage(),
      _profilePage(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF171717),
          foregroundColor: gold,
          elevation: 0,
          title: const Row(
            children: [
              Icon(Icons.graphic_eq, color: gold, size: 25),
              SizedBox(width: 9),
              Text('آوای کویر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'جستجوی آهنگ‌ها',
              onPressed: () => setState(() => selectedTab = 1),
              icon: const Icon(Icons.search, color: gold),
            ),
          ],
        ),
        drawer: Drawer(
          backgroundColor: const Color(0xFF171717),
          child: SafeArea(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Container(
                  height: 155,
                  padding: const EdgeInsets.all(22),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF594326), Color(0xFF211A10), Color(0xFF171717)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(Icons.graphic_eq, color: gold, size: 38),
                      SizedBox(height: 10),
                      Text('آوای کویر', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                      Text('موسیقی و اجراهای آوای کویر', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                _drawerItem(context, icon: Icons.home_outlined, title: 'خانه', index: 0),
                _drawerItem(context, icon: Icons.library_music_outlined, title: 'آهنگ‌ها', index: 1),
                _drawerItem(context, icon: Icons.video_library_outlined, title: 'موزیک‌ویدئوها', index: 2),
                _drawerItem(context, icon: Icons.event_available_outlined, title: 'رزرو مراسم', index: 3),
                _drawerItem(context, icon: Icons.person_outline, title: 'حساب کاربری', index: 4),
                const Divider(color: Colors.white12, height: 24),
                ListTile(
                  leading: const Icon(Icons.refresh, color: gold),
                  title: const Text('به‌روزرسانی فهرست آهنگ‌ها'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _loadCatalog();
                  },
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          child: IndexedStack(index: selectedTab, children: pages),
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: const Color(0xFF171717),
          indicatorColor: gold.withValues(alpha: .16),
          selectedIndex: selectedTab,
          onDestinationSelected: (index) => setState(() => selectedTab = index),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'خانه'),
            NavigationDestination(icon: Icon(Icons.library_music_outlined), selectedIcon: Icon(Icons.library_music), label: 'آهنگ‌ها'),
            NavigationDestination(icon: Icon(Icons.video_library_outlined), selectedIcon: Icon(Icons.video_library), label: 'ویدئو'),
            NavigationDestination(icon: Icon(Icons.event_available_outlined), selectedIcon: Icon(Icons.event_available), label: 'رزرو'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حساب'),
          ],
        ),
      ),
    );
  }

  Widget _drawerItem(BuildContext context, {required IconData icon, required String title, required int index}) => ListTile(
    leading: Icon(icon, color: selectedTab == index ? gold : muted),
    title: Text(title, style: TextStyle(color: selectedTab == index ? gold : Colors.white)),
    selected: selectedTab == index,
    selectedTileColor: gold.withValues(alpha: .10),
    onTap: () {
      Navigator.of(context).pop();
      setState(() => selectedTab = index);
    },
  );

  Widget _homePage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
    children: [
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFF45351F), Color(0xFF211B13), Color(0xFF191919)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          border: Border.all(color: gold.withValues(alpha: .35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('صدای کویر،', style: TextStyle(color: gold, fontSize: 15)),
            const SizedBox(height: 5),
            const Text('همراه لحظه‌های شما', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            const Text('موسیقی‌ها و اجراهای آوای کویر را یک‌جا دنبال کنید.', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
              onPressed: () => setState(() => selectedTab = 1),
              icon: const Icon(Icons.play_arrow),
              label: const Text('رفتن به آهنگ‌ها'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 28),
      _sectionTitle('تازه‌ترین آهنگ‌ها', 'همه آهنگ‌ها', () => setState(() => selectedTab = 1)),
      const SizedBox(height: 12),
      if (isLoadingCatalog)
        const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: gold)))
      else if (songs.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('هنوز آهنگی در کتابخانه منتشر نشده است.', style: TextStyle(color: muted)))
      else
        ...songs.take(3).toList().asMap().entries.map((entry) => _songTile(entry.value, entry.key)),
      const SizedBox(height: 20),
      _sectionTitle('موزیک‌ویدئوها', 'مشاهده همه', () => setState(() => selectedTab = 2)),
      const SizedBox(height: 12),
      Container(
        height: 130,
        decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(18)),
        child: const Row(
          children: [
            SizedBox(width: 130, child: Center(child: Icon(Icons.play_circle_outline, color: gold, size: 54))),
            Expanded(child: Padding(
              padding: EdgeInsets.all(14),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('اجرای تصویری آوای کویر', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 7),
                Text('به‌زودی ویدئوهای گروه در این بخش قرار می‌گیرند.', style: TextStyle(color: muted, fontSize: 12)),
              ]),
            )),
          ],
        ),
      ),
    ],
  );

  Widget _songsPage() {
    final query = searchQuery.trim().toLowerCase();
    final filteredSongs = songs.where((song) {
      return song.title.toLowerCase().contains(query) ||
          song.subtitle.toLowerCase().contains(query);
    }).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('کتابخانه موسیقی', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('آهنگ‌های آوای کویر', style: TextStyle(color: muted)),
        const SizedBox(height: 16),
        TextField(
          textDirection: TextDirection.rtl,
          onChanged: (value) => setState(() => searchQuery = value),
          decoration: InputDecoration(
            hintText: 'جستجو بر اساس نام آهنگ یا خواننده',
            prefixIcon: const Icon(Icons.search, color: gold),
            filled: true,
            fillColor: surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            tooltip: 'بارگذاری دوباره',
            onPressed: _loadCatalog,
            icon: const Icon(Icons.refresh, color: gold),
          ),
        ),
        const SizedBox(height: 8),
        if (isLoadingCatalog)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: gold)))
        else if (songs.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('هنوز آهنگی در کتابخانه منتشر نشده است.', style: TextStyle(color: muted))))
        else if (filteredSongs.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('نتیجه‌ای برای جستجوی شما پیدا نشد.', style: TextStyle(color: muted))))
        else
          ...filteredSongs.map((song) => _songTile(song, songs.indexOf(song))),
      ],
    );
  }

  Widget _videosPage() => const VideoLibraryScreen();

  Widget _bookingPage() => _simplePage(
    icon: Icons.event_available_outlined,
    title: 'رزرو مراسم',
    description: 'درخواست اجرای آوای کویر را ثبت کنید. فرم رزرو و پیگیری درخواست در مرحله بعد متصل می‌شود.',
    action: 'ثبت درخواست رزرو',
  );

  Widget _profilePage() => _simplePage(
    icon: Icons.person_outline,
    title: 'حساب کاربری',
    description: 'ورود کاربران و دسترسی امن مدیر به پنل مدیریت در مرحله اتصال به سرور اضافه می‌شود.',
  );

  Widget _simplePage({required IconData icon, required String title, required String description, String? action}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: gold, size: 58),
          const SizedBox(height: 18),
          Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text(description, textAlign: TextAlign.center, style: const TextStyle(color: muted, height: 1.8)),
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
              onPressed: () {},
              child: Text(action),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _sectionTitle(String title, String action, VoidCallback onTap) => Row(
    children: [
      Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      TextButton(onPressed: onTap, child: Text(action, style: const TextStyle(color: gold, fontSize: 12))),
    ],
  );

  Widget _songTile(Song song, int index) => GestureDetector(
    onDoubleTap: _showFullPlayer,
    child: InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: () => _toggleSong(index),
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(15)),
        child: Row(
      children: [
        Container(
          width: 48, height: 48,
          decoration: BoxDecoration(color: const Color(0xFF3A2D1C), borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.music_note, color: gold),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(song.title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(song.subtitle, style: const TextStyle(color: muted, fontSize: 12)),
        ])),
        Text(song.duration, style: const TextStyle(color: muted, fontSize: 11)),
        if (downloadingSongIds.contains(song.id))
          const Padding(
            padding: EdgeInsets.all(10),
            child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: gold)),
          )
        else
          IconButton(
            tooltip: downloadedSongIds.contains(song.id) ? 'ذخیره‌شده برای پخش آفلاین' : 'دانلود برای پخش آفلاین',
            onPressed: downloadedSongIds.contains(song.id) ? null : () => _downloadSong(song),
            icon: Icon(
              downloadedSongIds.contains(song.id) ? Icons.download_done : Icons.download_outlined,
              color: downloadedSongIds.contains(song.id) ? gold : muted,
            ),
          ),
        Icon(
          isPlaying && selectedSong == index ? Icons.pause_circle : Icons.play_circle,
          color: gold,
          size: 30,
        ),
        ],
      ),
      ),
    ),
  );
}

class Song {
  final String id;
  final String title;
  final String subtitle;
  final String duration;
  final String? audioUrl;
  const Song({required this.id, required this.title, required this.subtitle, required this.duration, this.audioUrl});
}
