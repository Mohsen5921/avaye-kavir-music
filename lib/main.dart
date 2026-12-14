import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'data/account_service.dart';
import 'data/music_catalog_service.dart';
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
  final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();
  int selectedTab = 0;
  String searchQuery = '';
  bool isPlaying = false;
  bool hasActiveSong = false;
  int selectedSong = 0;
  Song? activeSong;
  late final AudioPlayer player;
  late final StreamSubscription<PlayerState> playerStateSubscription;

  final catalogService = MusicCatalogService();
  final accountService = AccountService();
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();
  Map<String, dynamic>? currentUser;
  List<Map<String, dynamic>> managedUsers = [];
  bool accountLoading = true;
  bool accountBusy = false;
  String? accountError;
  List<Song> songs = [];
  List<Song> downloadedSongs = [];
  bool isDownloadingSong = false;
  bool isLoadingCatalog = true;
  String? catalogError;

  @override
  void initState() {
    super.initState();
    player = AudioPlayer();
    playerStateSubscription = player.playerStateStream.listen((state) {
      if (mounted) setState(() => isPlaying = state.playing);
    });
    _loadCatalog();
    _loadDownloadedSongs();
    _restoreSession();
  }


  Future<void> _restoreSession() async {
    try {
      final token = await accountService.readToken();
      if (token != null && token.isNotEmpty) {
        final user = await accountService.me();
        if (!mounted) return;
        setState(() => currentUser = user);
        if (user['is_admin'] == true) _loadManagedUsers();
      }
    } catch (error) {
      if (mounted) setState(() => accountError = error.toString());
    } finally {
      if (mounted) setState(() => accountLoading = false);
    }
  }

  Future<void> _login() async {
    if (usernameController.text.trim().isEmpty || passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('نام کاربری و رمز عبور را وارد کنید.')),
      );
      return;
    }
    setState(() { accountBusy = true; accountError = null; });
    try {
      final user = await accountService.login(
        usernameController.text.trim(),
        passwordController.text,
      );
      if (!mounted) return;
      setState(() {
        currentUser = user;
        passwordController.clear();
      });
      if (user['is_admin'] == true) await _loadManagedUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('با موفقیت وارد شدید.')),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => accountError = error.toString());
      }
    } finally {
      if (mounted) setState(() => accountBusy = false);
    }
  }

  Future<void> _logout() async {
    try {
      await accountService.logout();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      currentUser = null;
      managedUsers = [];
      accountError = null;
      passwordController.clear();
    });
  }

  Future<void> _loadManagedUsers() async {
    try {
      final users = await accountService.listUsers();
      if (mounted) setState(() => managedUsers = users);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  Future<void> _showCreateUserDialog() async {
    final name = TextEditingController();
    final username = TextEditingController();
    final password = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surface,
        title: const Text('ساخت حساب بارگذار آهنگ'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'نام و نام خانوادگی')),
              TextField(controller: username, decoration: const InputDecoration(labelText: 'نام کاربری')),
              TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'رمز عبور (حداقل ۱۰ کاراکتر)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              try {
                await accountService.createUser(
                  name: name.text.trim(),
                  username: username.text.trim(),
                  password: password.text,
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                await _loadManagedUsers();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('حساب کاربری ساخته شد و اجازه افزودن آهنگ دارد.')),
                  );
                }
              } catch (error) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(error.toString())),
                  );
                }
              }
            },
            child: const Text('ساخت حساب'),
          ),
        ],
      ),
    );
    name.dispose();
    username.dispose();
    password.dispose();
  }

  Future<void> _changeUserPermission(Map<String, dynamic> user, bool enabled) async {
    try {
      await accountService.setPermission(
        int.parse(user['id'].toString()),
        enabled,
      );
      await _loadManagedUsers();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  Future<void> _showUploadSongDialog() async {
    final title = TextEditingController();
    final artist = TextEditingController();
    final album = TextEditingController();
    final duration = TextEditingController();
    String? filePath;
    bool uploading = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: surface,
          title: const Text('افزودن و انتشار آهنگ'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: title, decoration: const InputDecoration(labelText: 'نام آهنگ')),
                TextField(controller: artist, decoration: const InputDecoration(labelText: 'نام خواننده')),
                TextField(controller: album, decoration: const InputDecoration(labelText: 'نام آلبوم (اختیاری)')),
                TextField(controller: duration, decoration: const InputDecoration(labelText: 'مدت آهنگ (اختیاری، مثال ۴:۲۸)')),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: uploading ? null : () async {
                    final result = await FilePicker.platform.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: const ['mp3'],
                    );
                    if (result != null && result.files.single.path != null) {
                      setDialogState(() => filePath = result.files.single.path);
                    }
                  },
                  icon: const Icon(Icons.audio_file),
                  label: Text(filePath == null ? 'انتخاب فایل MP3' : 'فایل انتخاب شد'),
                ),
                const Text('حداکثر حجم فایل: ۳۰ مگابایت', style: TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: uploading ? null : () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: uploading ? null : () async {
                if (title.text.trim().isEmpty || artist.text.trim().isEmpty || filePath == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('نام آهنگ، خواننده و فایل MP3 را وارد کنید.')),
                  );
                  return;
                }
                setDialogState(() => uploading = true);
                try {
                  await accountService.uploadSong(
                    title: title.text.trim(),
                    artist: artist.text.trim(),
                    album: album.text.trim(),
                    duration: duration.text.trim(),
                    filePath: filePath!,
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  await _loadCatalog();
                  if (mounted) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      const SnackBar(content: Text('آهنگ منتشر شد و برای همه کاربران قابل مشاهده است.')),
                    );
                  }
                } catch (error) {
                  setDialogState(() => uploading = false);
                  if (mounted) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(content: Text(error.toString())),
                    );
                  }
                }
              },
              child: uploading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('انتشار آهنگ'),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    artist.dispose();
    album.dispose();
    duration.dispose();
  }

  Future<Directory> _downloadDirectory() async {
    final root = await getApplicationDocumentsDirectory();
    final directory = Directory('${root.path}/music_downloads');
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  Future<void> _loadDownloadedSongs() async {
    try {
      final directory = await _downloadDirectory();
      final files = directory.listSync().whereType<File>().where((file) => file.path.toLowerCase().endsWith('.mp3'));
      final loaded = <Song>[];
      for (final file in files) {
        final name = file.uri.pathSegments.last.replaceAll('.mp3', '');
        final parts = name.split('__');
        loaded.add(Song(
          title: parts.isNotEmpty ? Uri.decodeComponent(parts.first) : 'آهنگ دانلودشده',
          subtitle: parts.length > 1 ? Uri.decodeComponent(parts[1]) : 'آوای کویر',
          duration: '',
          audioUrl: null,
          localPath: file.path,
        ));
      }
      if (mounted) setState(() => downloadedSongs = loaded);
    } catch (_) {}
  }

  Future<void> _downloadSong(Song song) async {
    final url = song.audioUrl;
    if (url == null || url.isEmpty) return;
    if (mounted) setState(() => isDownloadingSong = true);
    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(minutes: 5));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        throw Exception('دریافت فایل آهنگ ناموفق بود.');
      }
      final directory = await _downloadDirectory();
      String safe(String value) => Uri.encodeComponent(value.trim()).replaceAll('/', '_').replaceAll('..', '_');
      final file = File('${directory.path}/${safe(song.title)}__${safe(song.subtitle)}.mp3');
      await file.writeAsBytes(response.bodyBytes, flush: true);
      await _loadDownloadedSongs();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('آهنگ با موفقیت دانلود شد و در بخش دانلودشده‌ها قرار گرفت.')),
        );      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('دانلود انجام نشد: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => isDownloadingSong = false);
    }
  }

  Future<void> _playDownloadedSong(Song song, int index) async {
    try {
      await player.setAudioSource(AudioSource.file(
        song.localPath!,
        tag: MediaItem(id: 'avaye-kavir-downloaded-$index', title: song.title, artist: song.subtitle),
      ));
      if (mounted) setState(() { selectedSong = 0; activeSong = song; hasActiveSong = true; });
      await player.play();
    } catch (_) {      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پخش فایل دانلودشده ممکن نیست.')),
        );
      }
    }
  }

  Future<void> _showDownloadedSongs() async {
    await _loadDownloadedSongs();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: surface,
      isScrollControlled: true,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * .72,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('آهنگ‌های دانلودشده', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  child: downloadedSongs.isEmpty
                      ? const Center(child: Text('هنوز آهنگی دانلود نکرده‌اید.', style: TextStyle(color: muted)))
                      : ListView.builder(
                          itemCount: downloadedSongs.length,
                          itemBuilder: (context, index) {
                            final song = downloadedSongs[index];
                            return ListTile(
                              leading: const CircleAvatar(backgroundColor: Color(0xFF3A2D1C), child: Icon(Icons.music_note, color: gold)),
                              title: Text(song.title),
                              subtitle: Text(song.subtitle, style: const TextStyle(color: muted)),
                              trailing: IconButton(
                                icon: const Icon(Icons.play_circle_fill, color: gold, size: 30),
                                onPressed: () => _playDownloadedSong(song, index),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openDrawerItem(String item) {
    Navigator.pop(context);
    switch (item) {
      case 'حساب کاربری':
        setState(() => selectedTab = 4);
        break;
      case 'دانلودشده‌ها':
        _showDownloadedSongs();
        break;
      case 'پلی‌لیست من':
        _showInfoDialog('پلی‌لیست من', 'در نسخه بعدی امکان ساخت و مدیریت فهرست آهنگ‌های دلخواه اضافه می‌شود.', Icons.queue_music);
        break;
      case 'دسته‌بندی':
        _showInfoDialog('دسته‌بندی آهنگ‌ها', 'آهنگ‌ها بر اساس آلبوم و سبک در این بخش دسته‌بندی خواهند شد.', Icons.category_outlined);
        break;
      case 'تنظیمات':
        _showInfoDialog('تنظیمات', 'تنظیمات برنامه آوای کویر به‌زودی در این بخش قرار می‌گیرد.', Icons.settings_outlined);
        break;
      case 'نسخه نرم‌افزار':
        _showInfoDialog('نسخه نرم‌افزار', 'آوای کویر - نسخه ۱.۰.۰', Icons.info_outline);
        break;
      case 'بروزرسانی نرم‌افزار':
        _showInfoDialog('بروزرسانی نرم‌افزار', 'برای دریافت نسخه جدید، لطفاً صفحه انتشارهای برنامه را بررسی کنید.', Icons.system_update_alt);
        break;
      case 'درباره آوای کویر':
        _showInfoDialog('درباره آوای کویر', 'اپلیکیشن رسمی موسیقی و اجراهای گروه آوای کویر.', Icons.graphic_eq);
        break;
      case 'پشتیبانی و ارتباط با ما':
        _showInfoDialog('پشتیبانی', 'راه‌های ارتباطی گروه در این بخش قرار خواهد گرفت.', Icons.support_agent);
        break;
    }
  }

  Future<void> _showInfoDialog(String title, String message, IconData icon) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surface,
        icon: Icon(icon, color: gold, size: 34),
        title: Text(title, textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: muted, height: 1.8)),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('باشه'))],
      ),
    );
  }

  Widget _appDrawer() => Drawer(
    backgroundColor: const Color(0xFF171411),
    child: SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFF594326), Color(0xFF211A12)], begin: Alignment.topRight, end: Alignment.bottomLeft),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.graphic_eq_rounded, color: gold, size: 42),
                SizedBox(height: 10),
                Text('آوای کویر', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('همراه صدای ماندگار کویر', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _drawerTile(Icons.person_outline_rounded, 'حساب کاربری'),
          _drawerTile(Icons.settings_outlined, 'تنظیمات'),
          _drawerTile(Icons.download_done_rounded, 'دانلودشده‌ها'),
          _drawerTile(Icons.queue_music_rounded, 'پلی‌لیست من'),
          _drawerTile(Icons.category_outlined, 'دسته‌بندی'),
          const Divider(color: Colors.white12, height: 24),
          _drawerTile(Icons.info_outline_rounded, 'نسخه نرم‌افزار'),
          _drawerTile(Icons.system_update_alt_rounded, 'بروزرسانی نرم‌افزار'),
          _drawerTile(Icons.graphic_eq_rounded, 'درباره آوای کویر'),
          _drawerTile(Icons.support_agent_rounded, 'پشتیبانی و ارتباط با ما'),
          const Padding(
            padding: EdgeInsets.all(18),
            child: Text('طراحی‌شده با عشق به موسیقی', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11)),
          ),
        ],
      ),
    ),
  );

  Widget _drawerTile(IconData icon, String title) => ListTile(
    leading: Icon(icon, color: gold),
    title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    trailing: const Icon(Icons.chevron_left, color: muted, size: 18),
    onTap: () => _openDrawerItem(title),
  );

  Future<void> _loadCatalog() async {
    if (mounted) setState(() => isLoadingCatalog = true);
    try {
      final tracks = await catalogService.fetchTracks();
      if (!mounted) return;
      setState(() {
        songs = tracks.map((track) => Song(
          title: track.title,
          subtitle: track.artist,
          duration: track.duration,
          audioUrl: track.audioUrl,
        )).toList(growable: false);
        isLoadingCatalog = false;
        catalogError = null;
      });
    } catch (_) {
      if (mounted) setState(() {
        songs = [];
        isLoadingCatalog = false;
        catalogError = 'اینترنت گوشی شما وصل نیست. لطفاً اینترنت را روشن کنید و دوباره تلاش کنید.';
      });
    }
  }

  @override
  void dispose() {
    playerStateSubscription.cancel();
    catalogService.close();
    accountService.close();
    usernameController.dispose();
    passwordController.dispose();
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
      final source = song.localPath != null
          ? AudioSource.file(song.localPath!, tag: MediaItem(id: 'avaye-kavir-local-$index', title: song.title, artist: song.subtitle))
          : AudioSource.uri(Uri.parse(song.audioUrl!), tag: MediaItem(id: 'avaye-kavir-$index', title: song.title, artist: song.subtitle));
      await player.setAudioSource(source);
      if (mounted) setState(() { selectedSong = index; activeSong = song; hasActiveSong = true; });
      await player.play();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('برای پخش آهنگ، اینترنت لازم است. لطفاً اینترنت گوشی را روشن کنید و دوباره تلاش کنید.')),
        );
      }
    }
  }

  Future<void> _togglePlayback() async {
    if (!hasActiveSong) return;
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  Future<void> _closePlayer() async {
    await player.stop();
    if (mounted) setState(() { hasActiveSong = false; isPlaying = false; });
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
        key: scaffoldKey,
        drawer: _appDrawer(),
        body: SafeArea(
          child: IndexedStack(index: selectedTab, children: pages),
        ),
        bottomNavigationBar: NavigationBar(
          height: 76,
          elevation: 18,
          backgroundColor: const Color(0xFF151515),
          surfaceTintColor: Colors.transparent,
          indicatorColor: gold.withValues(alpha: .19),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: selectedTab,
          onDestinationSelected: (index) => setState(() => selectedTab = index),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined, size: 23), selectedIcon: Icon(Icons.home_rounded, color: gold, size: 24), label: 'خانه'),
            NavigationDestination(icon: Icon(Icons.library_music_outlined, size: 23), selectedIcon: Icon(Icons.library_music_rounded, color: gold, size: 24), label: 'آهنگ‌ها'),
            NavigationDestination(icon: Icon(Icons.video_library_outlined, size: 23), selectedIcon: Icon(Icons.video_library_rounded, color: gold, size: 24), label: 'ویدئو'),
            NavigationDestination(icon: Icon(Icons.event_available_outlined, size: 23), selectedIcon: Icon(Icons.event_available_rounded, color: gold, size: 24), label: 'رزرو'),
            NavigationDestination(icon: Icon(Icons.person_outline_rounded, size: 23), selectedIcon: Icon(Icons.person_rounded, color: gold, size: 24), label: 'حساب'),
          ],
        ),
        bottomSheet: hasActiveSong ? _miniPlayer() : null,
      ),
    );
  }

  Widget _homePage() => ListView(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 118),
    children: [
      Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: gold.withValues(alpha: .13),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: gold.withValues(alpha: .35)),
            ),
            child: const Icon(Icons.graphic_eq_rounded, color: gold, size: 27),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('آوای کویر', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: .2)),
                SizedBox(height: 2),
                Text('موسیقی، خاطره، کویر', style: TextStyle(color: muted, fontSize: 11)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'منوی برنامه',
            onPressed: () => scaffoldKey.currentState?.openDrawer(),
            icon: const Icon(Icons.menu_rounded, color: gold),
          ),
          IconButton(
            tooltip: 'جستجوی آهنگ‌ها',
            onPressed: () => setState(() { selectedTab = 1; searchQuery = ''; }),
            style: IconButton.styleFrom(
              backgroundColor: surface,
              side: BorderSide(color: gold.withValues(alpha: .22)),
            ),
            icon: const Icon(Icons.search_rounded, color: gold),
          ),
        ],
      ),
      const SizedBox(height: 22),
      Container(
        height: 218,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(27),
          border: Border.all(color: gold.withValues(alpha: .48)),
          gradient: const LinearGradient(
            colors: [Color(0xFF5A4324), Color(0xFF302316), Color(0xFF171411)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          boxShadow: [
            BoxShadow(color: gold.withValues(alpha: .10), blurRadius: 24, spreadRadius: 1),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              left: -32,
              top: -38,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: gold.withValues(alpha: .13), width: 1.5),
                ),
              ),
            ),
            Positioned(
              left: 18,
              top: 28,
              child: Icon(Icons.graphic_eq_rounded, size: 112, color: gold.withValues(alpha: .15)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 21, 22, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome, color: gold, size: 17),
                      const SizedBox(width: 6),
                      Text('صدای کویر', style: TextStyle(color: gold.withValues(alpha: .95), fontSize: 13, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 11),
                  const Text('همراه لحظه‌های شما', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, height: 1.25)),                  const SizedBox(height: 9),
                  const Text(
                    'با تازه‌ترین آهنگ‌ها و اجراهای گروه آوای کویر همراه شوید.',
                    style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.8),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: const Color(0xFF17120A),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => setState(() => selectedTab = 1),
                    icon: const Icon(Icons.play_arrow_rounded, size: 21),
                    label: const Text('شنیدن آهنگ‌ها', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      const Text('دسترسی سریع', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Row(
        children: [
          _quickHomeCard(Icons.library_music_rounded, 'آهنگ‌ها', 'شنیدن آثار', 1),
          const SizedBox(width: 10),
          _quickHomeCard(Icons.ondemand_video_rounded, 'ویدئوها', 'تماشای اجراها', 2),
          const SizedBox(width: 10),
          _quickHomeCard(Icons.event_available_rounded, 'رزرو اجرا', 'ثبت درخواست', 3),
        ],
      ),
      const SizedBox(height: 25),
      _sectionTitle('تازه‌ترین آهنگ‌ها', 'همه آهنگ‌ها', () => setState(() => selectedTab = 1)),
      const SizedBox(height: 12),
      if (isLoadingCatalog)
        const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: gold)))      else if (songs.isEmpty)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(18)),
          child: Text(catalogError ?? 'هنوز آهنگی در کتابخانه منتشر نشده است.', style: const TextStyle(color: muted)),
        )
      else
        ...songs.take(3).toList().asMap().entries.map((entry) => _songTile(entry.value, entry.key)),
      const SizedBox(height: 23),
      _sectionTitle('موزیک‌ویدئوها', 'مشاهده همه', () => setState(() => selectedTab = 2)),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: Colors.white.withValues(alpha: .055)),
        ),
        child: Row(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: const LinearGradient(
                  colors: [Color(0xFF6A4D26), Color(0xFF2C2115)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
              ),
              child: const Icon(Icons.play_circle_fill_rounded, color: gold, size: 43),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('اجرای تصویری آوای کویر', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  SizedBox(height: 7),
                  Text('لحظه‌های اجرا و خاطره‌های گروه را تماشا کنید.', style: TextStyle(color: muted, fontSize: 11, height: 1.7)),
                ],
              ),
            ),
            IconButton(
              onPressed: () => setState(() => selectedTab = 2),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, color: gold, size: 17),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: gold.withValues(alpha: .07),
          border: Border.all(color: gold.withValues(alpha: .18)),
        ),
        child: const Row(
          children: [
            Icon(Icons.music_note_rounded, color: gold, size: 22),
            SizedBox(width: 10),
            Expanded(child: Text('آوای کویر؛ روایت موسیقی از دل کویر', style: TextStyle(color: Color(0xFFE7D6B8), fontSize: 12, fontWeight: FontWeight.w600))),
          ],
        ),
      ),
    ],
  );

  Widget _quickHomeCard(IconData icon, String title, String subtitle, int tab) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => selectedTab = tab),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: .16)),
          ),
          child: Column(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: gold, size: 22),
              ),
              const SizedBox(height: 9),
              Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(fontSize: 9, color: muted)),
            ],
          ),
        ),
      ),
    );
  }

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
        if (currentUser?['can_upload'] == true) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
            onPressed: _showUploadSongDialog,
            icon: const Icon(Icons.add),
            label: const Text('افزودن آهنگ'),
          ),
        ],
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
          Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(catalogError ?? 'هنوز آهنگی در کتابخانه منتشر نشده است.', style: const TextStyle(color: muted), textAlign: TextAlign.center)))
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

  Widget _profilePage() {
    if (accountLoading) {
      return const Center(child: CircularProgressIndicator(color: gold));
    }
    if (currentUser == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Icon(Icons.person_outline, color: gold, size: 58),
          const SizedBox(height: 16),
          const Text('ورود به حساب کاربری', textAlign: TextAlign.center, style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          const Text('برای افزودن آهنگ، با حسابی که مدیر در اختیارتان گذاشته وارد شوید.', textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.7)),
          const SizedBox(height: 24),
          TextField(controller: usernameController, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'نام کاربری', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: passwordController, obscureText: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رمز عبور', border: OutlineInputBorder())),
          if (accountError != null) ...[
            const SizedBox(height: 12),
            Text(accountError!, style: const TextStyle(color: Colors.redAccent)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
            onPressed: accountBusy ? null : _login,
            child: accountBusy ? const CircularProgressIndicator() : const Text('ورود'),
          ),
        ],
      );
    }

    final isAdmin = currentUser?['is_admin'] == true;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(Icons.account_circle_outlined, color: gold, size: 58),
        const SizedBox(height: 12),
        Text(currentUser?['name']?.toString() ?? 'کاربر', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        Text(currentUser?['username']?.toString() ?? '', textAlign: TextAlign.center, style: const TextStyle(color: muted)),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(14)),
          child: Text(
            isAdmin ? 'مدیر برنامه: امکان مدیریت حساب‌ها و افزودن آهنگ دارید.' : 'حساب شما مجاز به افزودن آهنگ است.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: gold),
          ),
        ),
        if (isAdmin) ...[
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(child: Text('مدیریت حساب‌ها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
              IconButton(onPressed: _loadManagedUsers, icon: const Icon(Icons.refresh, color: gold)),
            ],
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
            onPressed: _showCreateUserDialog,
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('ساخت حساب جدید'),
          ),
          const SizedBox(height: 12),
          if (managedUsers.isEmpty)
            const Text('هنوز حساب بارگذاری ساخته نشده است.', style: TextStyle(color: muted))
          else
            ...managedUsers.map((user) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(user['name']?.toString() ?? user['username'].toString()),
              subtitle: Text(user['username']?.toString() ?? ''),
              value: user['enabled'] == true,
              activeColor: gold,
              onChanged: (value) => _changeUserPermission(user, value),
            )),
        ],
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: _logout,
          icon: const Icon(Icons.logout),
          label: const Text('خروج از حساب'),
        ),
      ],
    );
  }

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

  Widget _songTile(Song song, int index) => Container(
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
        if (song.localPath == null && song.audioUrl != null)
          IconButton(
            tooltip: 'دانلود آهنگ',
            onPressed: isDownloadingSong ? null : () => _downloadSong(song),
            icon: const Icon(Icons.download_rounded, color: gold, size: 22),
          ),
        IconButton(
          onPressed: () => _toggleSong(index),
          icon: Icon(isPlaying && selectedSong == index ? Icons.pause_circle : Icons.play_circle, color: gold, size: 30),
        ),
      ],
    ),
  );

  String _formatPlayerTime(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _showFullPlayer() async {
    if (activeSong == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF302416), Color(0xFF15120E), Color(0xFF090909)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 22),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: gold, size: 32),
                        ),
                        const Expanded(
                          child: Text('در حال پخش', textAlign: TextAlign.center,
                            style: TextStyle(color: gold, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    const Spacer(),
                    Container(
                      width:  min(270, MediaQuery.of(sheetContext).size.width * .72),
                      height: min(270, MediaQuery.of(sheetContext).size.width * .72),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: gold.withValues(alpha: .55), width: 1.5),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF72532C), Color(0xFF302316), Color(0xFF17120C)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        boxShadow: [
                          BoxShadow(color: gold.withValues(alpha: .18), blurRadius: 35, spreadRadius: 2),
                        ],
                      ),
                      child: const Center(
                        child: Icon(Icons.graphic_eq_rounded, color: gold, size: 118),
                      ),
                    ),
                    const Spacer(),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(activeSong!.title,
                            maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          Text(activeSong!.subtitle,
                            style: const TextStyle(color: muted, fontSize: 15)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    StreamBuilder<Duration>(
                      stream: player.positionStream,
                      builder: (context, snapshot) {
                        final position = snapshot.data ?? Duration.zero;
                        final duration = player.duration ?? Duration.zero;
                        final maxMs = duration.inMilliseconds.toDouble();
                        final sliderMax = maxMs > 0 ? maxMs : 1.0;
                        final value = position.inMilliseconds.toDouble().clamp(0.0, sliderMax);
                        return Column(
                          children: [
                            Slider(
                              min: 0,
                              max: sliderMax,
                              value: value,
                              activeColor: gold,
                              inactiveColor: Colors.white24,
                              onChanged: duration == Duration.zero
                                  ? null
                                  : (next) => player.seek(Duration(milliseconds: next.round())),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(_formatPlayerTime(position), style: const TextStyle(color: muted, fontSize: 12)),
                                Text(_formatPlayerTime(duration), style: const TextStyle(color: muted, fontSize: 12)),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          onPressed: () => player.seek(Duration.zero),
                          icon: const Icon(Icons.replay_10_rounded, color: Colors.white70, size: 30),
                        ),
                        const SizedBox(width: 22),
                        StreamBuilder<PlayerState>(
                          stream: player.playerStateStream,
                          builder: (context, snapshot) {
                            final playing = snapshot.data?.playing ?? player.playing;
                            return IconButton(
                              onPressed: _togglePlayback,
                              iconSize: 76,
                              style: IconButton.styleFrom(
                                backgroundColor: gold,
                                foregroundColor: const Color(0xFF17120A),
                              ),
                              icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 48),
                            );
                          },
                        ),
                        const SizedBox(width: 22),
                        IconButton(
                          onPressed: () => player.seek(player.position + const Duration(seconds: 10)),
                          icon: const Icon(Icons.forward_10_rounded, color: Colors.white70, size: 30),
                        ),
                      ],
                    ),
                    const Spacer(),
                    const Text('آوای کویر • موسیقی، خاطره، کویر',
                      style: TextStyle(color: muted, fontSize: 12)),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniPlayer() => InkWell(
    onTap: _showFullPlayer,
    child: Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(color: Color(0xFF242018), border: Border(top: BorderSide(color: gold, width: .5))),
      child: Row(
        children: [
        const Icon(Icons.album, color: gold, size: 34),
        const SizedBox(width: 12),
        Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(activeSong?.title ?? 'آوای کویر', style: const TextStyle(fontWeight: FontWeight.bold)),
          const Text('آوای کویر', style: TextStyle(color: muted, fontSize: 11)),
        ])),
        IconButton(onPressed: _togglePlayback, icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow, color: gold)),
          IconButton(onPressed: _closePlayer, icon: const Icon(Icons.close, color: muted)),
        ],
      ),
    ),
  );
}

class Song {
  final String title;
  final String subtitle;
  final String duration;
  final String? audioUrl;
  final String? localPath;
  const Song({required this.title, required this.subtitle, required this.duration, this.audioUrl, this.localPath});
}