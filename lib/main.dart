import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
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
  int selectedTab = 0;
  String searchQuery = '';
  bool isPlaying = false;
  bool hasActiveSong = false;
  int selectedSong = 0;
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
      await player.setAudioSource(AudioSource.uri(
        Uri.parse(song.audioUrl!),
        tag: MediaItem(id: 'avaye-kavir-$index', title: song.title, artist: song.subtitle),
      ));
      if (mounted) setState(() { selectedSong = index; hasActiveSong = true; });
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
        bottomSheet: hasActiveSong ? _miniPlayer() : null,
      ),
    );
  }

  Widget _homePage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
    children: [
      Row(
        children: [
          const Icon(Icons.graphic_eq, color: gold, size: 30),
          const SizedBox(width: 9),
          const Expanded(child: Text('آوای کویر', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
          IconButton(
            tooltip: 'جستجوی آهنگ‌ها',
            onPressed: () => setState(() { selectedTab = 1; searchQuery = ''; }),
            icon: const Icon(Icons.search, color: gold),
          ),
        ],
      ),
      const SizedBox(height: 24),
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
        Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Text(catalogError ?? 'هنوز آهنگی در کتابخانه منتشر نشده است.', style: const TextStyle(color: muted)))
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
        IconButton(
          onPressed: () => _toggleSong(index),
          icon: Icon(isPlaying && selectedSong == index ? Icons.pause_circle : Icons.play_circle, color: gold, size: 30),
        ),
      ],
    ),
  );

  Widget _miniPlayer() => Container(
    height: 72,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(color: Color(0xFF242018), border: Border(top: BorderSide(color: gold, width: .5))),
    child: Row(
      children: [
        const Icon(Icons.album, color: gold, size: 34),
        const SizedBox(width: 12),
        Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(songs[selectedSong].title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const Text('آوای کویر', style: TextStyle(color: muted, fontSize: 11)),
        ])),
        IconButton(onPressed: _togglePlayback, icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow, color: gold)),
        IconButton(onPressed: _closePlayer, icon: const Icon(Icons.close, color: muted)),
      ],
    ),
  );
}

class Song {
  final String title;
  final String subtitle;
  final String duration;
  final String? audioUrl;
  const Song({required this.title, required this.subtitle, required this.duration, this.audioUrl});
}
