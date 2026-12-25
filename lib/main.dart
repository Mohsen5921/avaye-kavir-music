// Build trigger: use the updated Avaye Kavir logo asset.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'data/user_auth_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:audio_service/audio_service.dart';
import 'services/avaye_kavir_audio_handler.dart';
import 'data/music_catalog_service.dart';
import 'data/song_download_service.dart';
import 'data/music_video_service.dart';
import 'screens/video_library_screen.dart';
import 'screens/booking_screen.dart';
import 'screens/account_manager_screen.dart';
import 'screens/user_account_screen.dart';
import 'screens/general_settings_screen.dart';
import 'data/wordpress_api_service.dart';

@pragma('vm:entry-point')
Future<void> avkFirebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

final FlutterLocalNotificationsPlugin avkLocalNotifications =
    FlutterLocalNotificationsPlugin();

const AndroidNotificationChannel avkNewReleaseChannel = AndroidNotificationChannel(
  'avk_new_releases',
  'آهنگ‌های تازه آوای کویر',
  description: 'اعلان انتشار آهنگ‌های تازه در آوای کویر',
  importance: Importance.high,
  playSound: true,
);

Future<void> _initializeAvkLocalNotifications() async {
  const settings = InitializationSettings(
    android: AndroidInitializationSettings('@drawable/avk_notification'),
  );
  await avkLocalNotifications.initialize(settings);
  final android = avkLocalNotifications
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(avkNewReleaseChannel);
}

Future<void> _showAvkForegroundNotification(RemoteMessage message) async {
  final title = message.notification?.title ?? 'آهنگ تازه در آوای کویر';
  final body = message.notification?.body ?? 'کتابخانه موسیقی به‌روزرسانی شد.';
  await avkLocalNotifications.show(
    DateTime.now().millisecondsSinceEpoch.remainder(1000000),
    title,
    body,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'avk_new_releases',
        'آهنگ‌های تازه آوای کویر',
        channelDescription: 'اعلان انتشار آهنگ‌های تازه در آوای کویر',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@drawable/avk_notification',
        playSound: true,
      ),
    ),
  );
}

late final AvayeKavirAudioHandler avayeKavirAudioHandler;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await UserAuthService.instance.restoreSession();
  await _initializeAvkLocalNotifications();
  FirebaseMessaging.onBackgroundMessage(avkFirebaseMessagingBackgroundHandler);
  // Create the media playback channel explicitly before AudioService starts.
  // Android keeps notification channels once created, and AudioService uses
  // this exact channel ID for its ongoing media notification.
  final androidNotifications = avkLocalNotifications
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await androidNotifications?.createNotificationChannel(
    const AndroidNotificationChannel(
      'ir.avkav.music.audio.v3',
      'پخش موسیقی آوای کویر',
      description: 'نمایش آهنگ در حال پخش و کنترل‌های موسیقی',
      importance: Importance.low,
      playSound: false,
    ),
  );
  avayeKavirAudioHandler = await AudioService.init<AvayeKavirAudioHandler>(
    builder: AvayeKavirAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'ir.avkav.music.audio.v3',
      androidNotificationChannelName: 'پخش موسیقی آوای کویر',
      androidNotificationChannelDescription: 'نمایش آهنگ در حال پخش و کنترل‌های موسیقی',
      androidNotificationIcon: 'drawable/avk_notification',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  runApp(const AvayeKavirApp());
  // Push setup is optional; do not make the user wait for it before the app opens.
  unawaited(_configurePushMessaging());
}

Future<void> _configurePushMessaging() async {
  try {
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    await messaging.subscribeToTopic('avaye-kavir-new-releases');
  } catch (_) {
    // Notifications are optional.
  }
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
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFB88736),
            foregroundColor: const Color(0xFF160F06),
            elevation: 3,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFFFD978), width: 1),
            ),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB88736),
            foregroundColor: const Color(0xFF160F06),
            elevation: 3,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFFFD978), width: 1),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFE7C47A),
            side: const BorderSide(color: Color(0xFFB88736), width: 1.2),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xFFE7C47A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        fontFamily: 'Roboto',
      ),
      home: const StartupSplashScreen(),
    );
  }
}

class StartupSplashScreen extends StatefulWidget {
  const StartupSplashScreen({super.key});

  @override
  State<StartupSplashScreen> createState() => _StartupSplashScreenState();
}

class _StartupSplashScreenState extends State<StartupSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..forward();
    _scale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    Future<void>.delayed(const Duration(milliseconds: 1700), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          pageBuilder: (_, __, ___) => const MainScreen(),
          transitionDuration: const Duration(milliseconds: 350),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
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
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.15),
            radius: 1.15,
            colors: [Color(0xFF332719), Color(0xFF17130F), Color(0xFF080808)],
            stops: [0, 0.52, 1],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                scale: _scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 184,
                      height: 184,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: gold.withValues(alpha: 0.55), width: 1.2),
                        boxShadow: [
                          BoxShadow(
                            color: gold.withValues(alpha: 0.16),
                            blurRadius: 34,
                            spreadRadius: 3,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/avaye_kavir_logo.jpg',
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.music_note_rounded,
                            color: gold,
                            size: 92,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 25),
                    const Text(
                      'آوای کویر',
                      style: TextStyle(
                        color: gold,
                        fontSize: 31,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 42),
                    const SizedBox(
                      width: 118,
                      child: LinearProgressIndicator(
                        minHeight: 2.5,
                        backgroundColor: Color(0xFF55432A),
                        color: gold,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'در حال آماده‌سازی...',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int selectedTab = 0;
  bool _isExitDialogOpen = false;
  String searchQuery = '';
  String appVersion = 'در حال دریافت...';
  bool isPlaying = false;
  bool hasActiveSong = false;
  int selectedSong = 0;
  List<String> playQueueIds = [];
  int playQueueIndex = 0;
  bool _isAdvancingQueue = false;
  late final AudioPlayer player;
  late final AnimationController _equalizerController;
  late final StreamSubscription<PlayerState> playerStateSubscription;
  late final StreamSubscription<AvkUser?> authStateSubscription;
  late final StreamSubscription<RemoteMessage> notificationSubscription;

  final catalogService = MusicCatalogService();
  final downloadService = SongDownloadService();
  final _homeVideoService = MusicVideoService();
  List<MusicVideo> _homeVideos = [];
  bool _homeVideosLoading = true;
  final Set<String> downloadedSongIds = {};
  final Set<String> favoriteSongIds = {};
  bool showFavoritesOnly = false;
  bool showPlaylistsOnly = false;
  bool showHistoryOnly = false;
  bool showDownloadedOnly = false;
  List<String> playHistoryIds = [];
  String get _historyStorageKey => 'user_play_history_${UserAuthService.instance.currentUser?.uid ?? 'guest'}';
  String get _favoriteStorageKey => 'favorite_song_ids_${UserAuthService.instance.currentUser?.uid ?? 'guest'}';
  List<Map<String, dynamic>> playlists = [];
  final Set<String> downloadingSongIds = {};
  List<Song> songs = [];
  List<Song> popularSongs = [];
  bool isLoadingCatalog = true;
  String homeBannerTitle = 'آوای کویر';
  String homeBannerSubtitle = 'موسیقی برای لحظه‌های ماندگار';
  String homeBannerImage = '';
  List<Map<String, dynamic>> homeBanners = [];
  int currentBannerIndex = 0;
  final PageController bannerPageController = PageController();
  Timer? bannerTimer;
  List<Map<String, dynamic>> homeCategories = [];
  String? selectedCategoryId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAppVersion();
    player = avayeKavirAudioHandler.player;
    _equalizerController = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    notificationSubscription = FirebaseMessaging.onMessage.listen((message) {
      unawaited(_showAvkForegroundNotification(message));
      if (!mounted) return;
      final title = message.notification?.title ?? 'آهنگ تازه در آوای کویر';
      final body = message.notification?.body ?? 'کتابخانه موسیقی به‌روزرسانی شد.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            textDirection: TextDirection.rtl,
            children: [
              const Icon(Icons.music_note_rounded, color: gold, size: 25),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$title\n$body',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Color(0xFFFFE2A0),
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF21190F),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    });
    playerStateSubscription = player.playerStateStream.listen((state) {
      if (mounted) setState(() => isPlaying = state.playing);
      if (state.playing) {
        if (!_equalizerController.isAnimating) _equalizerController.repeat();
      } else {
        _equalizerController.stop();
      }
      if (state.processingState == ProcessingState.completed && !_isAdvancingQueue) {
        _isAdvancingQueue = true;
        unawaited(_playNextSong().whenComplete(() => _isAdvancingQueue = false));
      }
    });
    authStateSubscription = UserAuthService.instance.authStateChanges.listen((user) {
      if (!mounted) return;
      setState(() {
        if (user == null) selectedTab = 4;
        else selectedTab = 0;
      });
      _loadPlayHistory();
      _loadPlaylists();
      _loadFavorites();
    });
    _loadCatalog();
    _loadFavorites();
    _loadPlaylists();
    _loadPlayHistory();
    _loadHomeConfig();
    _loadHomeVideos();

    // Check for a newer published build after the home screen is ready.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted) unawaited(_checkForUpdatesOnStartup());
      });
    });
  }

  bool _hasCheckedStartupUpdate = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_hasCheckedStartupUpdate) {
      Future<void>.delayed(const Duration(seconds: 1), () {
        if (mounted && !_hasCheckedStartupUpdate) unawaited(_checkForUpdatesOnStartup());
      });
    }
  }

  Future<void> _checkForUpdatesOnStartup() async {
    if (_hasCheckedStartupUpdate) return;

    try {
      const repository = 'Mohsen5921/avaye-kavir-music';
      // Use the same GitHub Releases API as the working manual update check.
      final response = await http.get(
        Uri.parse('https://api.github.com/repos/$repository/releases/latest'),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'AvayeKavir-Android',
          'Cache-Control': 'no-cache',
        },
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        throw HttpException('GitHub release check returned ${response.statusCode}');
      }

      final release = jsonDecode(response.body) as Map<String, dynamic>;
      final tag = (release['tag_name'] ?? '').toString();
      final buildMatch = RegExp(r'^avk-build-(\d+)$').firstMatch(tag);
      final latestBuild = buildMatch == null ? null : int.tryParse(buildMatch.group(1)!);
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;

      if (!mounted || latestBuild == null || latestBuild <= currentBuild) return;

      final assets = release['assets'] as List<dynamic>? ?? const [];
      Map<String, dynamic>? apkAsset;
      for (final item in assets) {
        if (item is Map<String, dynamic> &&
            (item['name'] ?? '').toString().toLowerCase() == 'app-release.apk') {
          apkAsset = item;
          break;
        }
      }
      final apkUrl = (apkAsset?['browser_download_url'] ?? '').toString();
      if (apkUrl.isEmpty) {
        throw Exception('Latest GitHub release has no downloadable app-release.apk asset');
      }
      _hasCheckedStartupUpdate = true;

      final latestVersion = (release['name'] ?? tag).toString();
      final rawNotes = (release['body'] ?? '').toString().trim();
      final notes = rawNotes.isEmpty
          ? 'بهبود عملکرد برنامه و اضافه شدن قابلیت‌های جدید.'
          : rawNotes
              .replaceAll(RegExp(r'(?m)^#{1,6}\\s*'), '')
              .replaceAll(RegExp(r'(?m)^[-*]\\s*'), '• ')
              .trim();
      if (!mounted) return;
      final shouldInstall = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF242019),
          title: const Text(
            'نسخه جدید آوای کویر آماده است',
            style: TextStyle(color: gold, fontWeight: FontWeight.bold),
            textAlign: TextAlign.right,
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  latestVersion,
                  style: const TextStyle(color: gold, fontWeight: FontWeight.w600),
                  textAlign: TextAlign.right,
                ),
                const SizedBox(height: 12),
                const Text(
                  'امکانات و تغییرات این نسخه:',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.right,
                ),
                const SizedBox(height: 8),
                Text(
                  notes,
                  style: const TextStyle(color: Colors.white70, height: 1.7),
                  textAlign: TextAlign.right,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('بعداً'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.download_rounded),
              label: const Text('دانلود و نصب'),
            ),
          ],
        ),
      );
      if (shouldInstall == true) {
        await _downloadAndInstallUpdate(apkUrl);
      }
    } catch (error) {
      debugPrint('Avaye Kavir startup update check failed: $error');
    }
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => appVersion = '${info.version} (ساخت ${info.buildNumber})');
    } catch (_) {
      if (mounted) setState(() => appVersion = 'نامشخص');
    }
  }

  Future<void> _openAppUpdates() async {
    try {
      final response = await http.get(
        Uri.parse('https://api.github.com/repos/Mohsen5921/avaye-kavir-music/releases/latest'),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'AvayeKavir-Android',
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      ).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception('release lookup failed');
      final release = jsonDecode(response.body) as Map<String, dynamic>;
      final tag = (release['tag_name'] ?? '').toString();
      final buildMatch = RegExp(r'^avk-build-(\d+)$').firstMatch(tag);
      final latestBuild = buildMatch == null ? null : int.tryParse(buildMatch.group(1)!);
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;
      final assets = (release['assets'] as List<dynamic>? ?? const []);
      Map<String, dynamic>? apkAsset;
      for (final item in assets) {
        if (item is Map<String, dynamic> && (item['name'] ?? '').toString().toLowerCase() == 'app-release.apk') { apkAsset = item; break; }
      }
      final apkUrl = (apkAsset?['browser_download_url'] ?? '').toString();
      if (!mounted) return;
      if (latestBuild != null && latestBuild > currentBuild && apkUrl.isNotEmpty) {
        final latestVersion = (release['name'] ?? tag).toString();
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: const Color(0xFF242019),
            title: const Text('نسخه جدید آوای کویر آماده است', style: TextStyle(color: gold)),
            content: Text('نسخه نصب‌شده: ${info.version} (ساخت ${info.buildNumber})\nنسخه جدید: $latestVersion\n\nبا انتخاب دریافت، فایل نصب دانلود و پنجره نصب اندروید باز می‌شود.', style: const TextStyle(color: Colors.white)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بعداً')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('دانلود و نصب')),
            ],
          ),
        );
        if (confirm == true) await _downloadAndInstallUpdate(apkUrl);
      } else if (latestBuild != null && latestBuild > currentBuild) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('فایل نصب نسخه جدید در دسترس نیست؛ کمی بعد دوباره تلاش کنید.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF21190F),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
            ),
            content: const Row(
              textDirection: TextDirection.rtl,
              children: [
                Icon(Icons.check_circle_rounded, color: Color(0xFFFFD477), size: 23),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'برنامه شما به‌روز است؛ نسخه جدیدی منتشر نشده است.',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Color(0xFFFFE2A0), fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بررسی نسخه جدید انجام نشد؛ اتصال اینترنت را بررسی کنید.')));
    }
  }

  Future<void> _downloadAndInstallUpdate(String apkUrl) async {
    var dialogOpen = true;
    var downloadedBytes = 0;
    var totalBytes = 0;
    StateSetter? updateProgressDialog;
    final client = http.Client();
    IOSink? fileSink;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          updateProgressDialog = setDialogState;
          final hasTotal = totalBytes > 0;
          final progress = hasTotal
              ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
              : null;
          final percent = hasTotal ? ' ${(progress! * 100).round()}٪' : '';
          final downloadedMb = downloadedBytes / (1024 * 1024);
          final totalMb = totalBytes / (1024 * 1024);
          return AlertDialog(
            backgroundColor: const Color(0xFF242019),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'در حال دریافت نسخه جدید آوای کویر',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: gold,
                  backgroundColor: Colors.white24,
                ),
                const SizedBox(height: 12),
                Text(
                  hasTotal
                      ? '${downloadedMb.toStringAsFixed(1)} از ${totalMb.toStringAsFixed(1)} مگابایت$percent'
                      : '${downloadedMb.toStringAsFixed(1)} مگابایت دریافت شده',
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 5),
                const Text(
                  'لطفاً تا پایان دریافت، برنامه را نبندید.',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          );
        },
      ),
    );

    try {
      final request = http.Request('GET', Uri.parse(apkUrl));
      request.headers['Accept'] = 'application/vnd.android.package-archive';
      final response = await client.send(request).timeout(
        const Duration(seconds: 45),
        onTimeout: () => throw TimeoutException('پاسخی از سرور دریافت نشد.'),
      );
      if (response.statusCode != 200) {
        throw HttpException('سرور فایل نصب را ارسال نکرد (کد ${response.statusCode}).');
      }

      totalBytes = response.contentLength ??
          int.tryParse(response.headers['content-length'] ?? '') ??
          0;
      final directory = await getTemporaryDirectory();
      final apkFile = File('${directory.path}/avaye-kavir-update.apk');
      if (await apkFile.exists()) await apkFile.delete();
      fileSink = apkFile.openWrite();

      // A stream timeout prevents the installer dialog from waiting forever
      // when the connection stalls after the server has responded.
      final downloadStream = response.stream.timeout(
        const Duration(seconds: 45),
        onTimeout: (sink) => sink.addError(
          TimeoutException('دریافت فایل بیش از ۴۵ ثانیه متوقف شد.'),
        ),
      );
      await for (final chunk in downloadStream) {
        fileSink.add(chunk);
        downloadedBytes += chunk.length;
        if (dialogOpen && mounted && updateProgressDialog != null) {
          updateProgressDialog!(() {});
        }
      }

      await fileSink.flush();
      await fileSink.close();
      fileSink = null;

      final actualLength = await apkFile.length();
      if (actualLength < 1024 || (totalBytes > 0 && actualLength != totalBytes)) {
        throw HttpException('فایل نصب ناقص دریافت شده است. لطفاً دوباره تلاش کنید.');
      }

      final signature = await apkFile.openRead(0, 2).fold<List<int>>(
        <int>[],
        (bytes, chunk) => bytes..addAll(chunk),
      );
      if (signature.length < 2 || signature[0] != 0x50 || signature[1] != 0x4B) {
        throw HttpException('فایل دریافتی APK معتبر نیست.');
      }

      if (!mounted) return;
      if (dialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogOpen = false;
      }

      final result = await OpenFilex.open(
        apkFile.path,
        type: 'application/vnd.android.package-archive',
      );
      if (!mounted) return;

      if (result.type == ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('فایل نصب آماده است. در پنجره اندروید گزینه «نصب» را بزنید.'),
            duration: Duration(seconds: 7),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'فایل دانلود شد، اما باز کردن نصب‌کننده انجام نشد. از تنظیمات گوشی، اجازه «نصب برنامه‌های ناشناس» را برای آوای کویر فعال کنید و دوباره تلاش کنید. ${result.message}',
            ),
            duration: const Duration(seconds: 10),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        if (dialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
          dialogOpen = false;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('دریافت نسخه جدید ناموفق بود: ${error is TimeoutException ? 'اتصال اینترنت کند یا متوقف شده است' : error.toString()}'),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } finally {
      try {
        await fileSink?.close();
      } catch (_) {}
      client.close();
    }
  }

  void _applyHomeConfig(Map<String, dynamic> config) {
    if (!mounted) return;
    setState(() {
      homeBannerTitle = (config['banner_title'] ?? 'آوای کویر').toString();
      homeBannerSubtitle = (config['banner_subtitle'] ?? 'موسیقی برای لحظه‌های ماندگار').toString();
      homeBannerImage = (config['banner_image'] ?? '').toString();
      homeBanners = List<Map<String, dynamic>>.from(config['banners'] ?? const []);
      if (homeBanners.isEmpty && homeBannerImage.isNotEmpty) {
        homeBanners = [{'id': 'legacy-banner', 'image_url': homeBannerImage, 'link_url': '', 'interval_seconds': 5}];
      }
      currentBannerIndex = 0;
      homeCategories = List<Map<String, dynamic>>.from(config['categories'] ?? const []);
    });
    _scheduleNextBanner();
  }

  Future<void> _loadHomeConfig() async {
    final prefs = await SharedPreferences.getInstance();
    // Show the last successful banner configuration immediately on app startup.
    final cachedConfig = prefs.getString('avk_home_config_cache');
    if (cachedConfig != null && cachedConfig.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedConfig);
        if (decoded is Map<String, dynamic>) _applyHomeConfig(decoded);
      } catch (_) {}
    }

    // Refresh in the background and keep the cache ready for the next launch.
    try {
      final config = await WordPressApiService.instance.publicHomeConfig();
      if (!mounted) return;
      _applyHomeConfig(config);
      unawaited(prefs.setString('avk_home_config_cache', jsonEncode(config)));
    } catch (_) {
      // Keep showing the last cached banners when the site is slow or offline.
    }
  }

  void _scheduleNextBanner() {
    bannerTimer?.cancel();
    if (!mounted || homeBanners.length < 2) return;
    final rawSeconds = homeBanners[currentBannerIndex]['interval_seconds'];
    final seconds = (rawSeconds is num ? rawSeconds.toInt() : int.tryParse('$rawSeconds') ?? 5).clamp(2, 60);
    bannerTimer = Timer(Duration(seconds: seconds), () {
      if (!mounted || !bannerPageController.hasClients || homeBanners.length < 2) return;
      final next = (currentBannerIndex + 1) % homeBanners.length;
      bannerPageController.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  Future<void> _openBannerLink(Map<String, dynamic> banner) async {
    final value = (banner['link_url'] ?? '').toString().trim();
    if (value.isEmpty) return;
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https'].contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    var savedFavorites = prefs.getStringList(_favoriteStorageKey);
    // Keep favorites saved by older app versions for guest users.
    if (savedFavorites == null && UserAuthService.instance.currentUser == null) {
      savedFavorites = prefs.getStringList('favorite_song_ids') ?? const <String>[];
      await prefs.setStringList(_favoriteStorageKey, savedFavorites);
    }
    if (!mounted) return;
    setState(() {
      favoriteSongIds
        ..clear()
        ..addAll(savedFavorites ?? const <String>[]);
    });
  }

  Future<void> _toggleFavorite(Song song) async {
    final wasFavorite = favoriteSongIds.contains(song.id);
    setState(() {
      if (wasFavorite) {
        favoriteSongIds.remove(song.id);
      } else {
        favoriteSongIds.add(song.id);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoriteStorageKey, favoriteSongIds.toList());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(wasFavorite ? 'از علاقه‌مندی‌ها حذف شد.' : 'به علاقه‌مندی‌ها اضافه شد.')),
    );
  }

  String get _playlistStorageKey {
    final uid = UserAuthService.instance.currentUser?.uid;
    return 'user_playlists_${uid ?? 'signed_out'}';
  }

  Future<void> _loadPlayHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_historyStorageKey) ?? const <String>[];
    final latestOnly = saved.isEmpty ? <String>[] : <String>[saved.first];
    if (saved.length != latestOnly.length) {
      await prefs.setStringList(_historyStorageKey, latestOnly);
    }
    if (!mounted) return;
    setState(() => playHistoryIds = latestOnly);
  }

  Future<void> _recordPlayHistory(Song song) async {
    // Keep only the most recently played song in the history shortcut.
    final updated = <String>[song.id];
    if (mounted) setState(() => playHistoryIds = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyStorageKey, updated);
    } catch (_) {
      // History storage must never interrupt audio playback.
    }
  }

  Future<void> _loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playlistStorageKey);
    if (!mounted) return;
    try {
      final decoded = raw == null ? <dynamic>[] : jsonDecode(raw) as List<dynamic>;
      setState(() {
        playlists = decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => playlists = []);
    }
  }

  Future<void> _savePlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playlistStorageKey, jsonEncode(playlists));
  }

  Future<void> _createPlaylist() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ساخت پلی‌لیست ابتدا وارد حساب کاربری شوید.')),
      );
      return;
    }
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ساخت پلی‌لیست جدید'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'نام پلی‌لیست'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('ساختن')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() => playlists.add({'id': id, 'name': name.trim(), 'song_ids': <String>[]}));
    await _savePlaylists();
  }

  Future<void> _addSongToPlaylist(Song song) async {
    if (UserAuthService.instance.currentUser == null) {
      setState(() {
        selectedTab = 4;
        showPlaylistsOnly = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای استفاده از پلی‌لیست شخصی، ابتدا وارد حساب شوید یا ثبت‌نام کنید.')),
      );
      return;
    }
    if (playlists.isEmpty) {
      await _createPlaylist();
      if (playlists.isEmpty) return;
    }
    final selectedId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('افزودن «${song.title}» به پلی‌لیست'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: playlists.map((playlist) => ListTile(
              title: Text(playlist['name'].toString()),
              leading: const Icon(Icons.queue_music, color: gold),
              onTap: () => Navigator.pop(dialogContext, playlist['id'].toString()),
            )).toList(),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف'))],
      ),
    );
    if (selectedId == null) return;
    setState(() {
      final playlist = playlists.firstWhere((item) => item['id'] == selectedId);
      final ids = List<String>.from(playlist['song_ids'] ?? const []);
      if (!ids.contains(song.id)) ids.add(song.id);
      playlist['song_ids'] = ids;
    });
    await _savePlaylists();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آهنگ به پلی‌لیست اضافه شد.')));
  }

  Future<void> _renamePlaylist(Map<String, dynamic> playlist) async {
    final controller = TextEditingController(text: playlist['name']?.toString() ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تغییر نام پلی‌لیست'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'نام جدید پلی‌لیست'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('ذخیره')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;
    setState(() => playlist['name'] = name.trim());
    await _savePlaylists();
  }

  Future<void> _deletePlaylist(String id) async {
    setState(() => playlists.removeWhere((item) => item['id'] == id));
    await _savePlaylists();
  }

  List<Song> _songsFromTracks(List<MusicTrack> tracks) => tracks.map((track) => Song(
    id: track.id,
    title: track.title,
    subtitle: track.artist,
    duration: track.duration,
    audioUrl: track.audioUrl,
    coverUrl: track.coverUrl,
    playCount: track.playCount,
    lyrics: track.lyrics,
    categoryId: track.categoryId,
    keyboardPlayer: track.keyboardPlayer,
    percussionPlayer: track.percussionPlayer,
    drumsPlayer: track.drumsPlayer,
    soundEngineer: track.soundEngineer,
  )).toList(growable: false);

  Future<void> _loadCatalog() async {
    if (songs.isEmpty && mounted) setState(() => isLoadingCatalog = true);
    try {
      // Render the last successful catalog immediately; network refresh follows.
      final cachedTracks = await catalogService.fetchCachedTracks();
      if (cachedTracks.isNotEmpty && songs.isEmpty && mounted) {
        setState(() {
          songs = _songsFromTracks(cachedTracks);
          popularSongs = cachedTracks.where((track) => track.playCount > 0)
            .map((track) => _songsFromTracks([track]).first).toList(growable: false);
          isLoadingCatalog = false;
        });
      }

      final tracks = await catalogService.fetchTracks();
      if (!mounted) return;
      final popularTracks = tracks.where((track) => track.playCount > 0).toList()
        ..sort((a, b) => b.playCount.compareTo(a.playCount));
      setState(() {
        songs = _songsFromTracks(tracks);
        popularSongs = _songsFromTracks(popularTracks);
        isLoadingCatalog = false;
      });
      // Popularity is optional; never hold the home screen waiting for it.
      unawaited(_refreshPopular());
      unawaited(_checkForNewReleaseNotice(tracks));

      final savedIds = <String>{};
      for (final track in tracks) {
        final file = await downloadService.downloadedFile(track.id, track.audioUrl);
        if (file != null) savedIds.add(track.id);
      }
      if (mounted) setState(() {
        downloadedSongIds..clear()..addAll(savedIds);
      });
    } catch (_) {
      if (mounted) setState(() {
        if (songs.isEmpty) popularSongs = [];
        isLoadingCatalog = false;
      });
    }
  }

    Future<void> _checkForNewReleaseNotice(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      const key = 'avk_last_seen_release_id';
      final newestId = tracks.first.id;
      final previousId = prefs.getString(key);
      await prefs.setString(key, newestId);
      if (previousId != null && previousId.isNotEmpty && previousId != newestId && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: const Color(0xFF21190F),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
          ),
          content: const Row(
            textDirection: TextDirection.rtl,
            children: [
              Icon(Icons.music_note_rounded, color: Color(0xFFFFD477), size: 25),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'آهنگ تازه‌ای در آوای کویر منتشر شده است.',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: Color(0xFFFFE2A0), fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'مشاهده',
            textColor: Color(0xFFFFD477),
            onPressed: () {
              setState(() { selectedTab = 1; showFavoritesOnly = false; showHistoryOnly = false; showPlaylistsOnly = false; });
            },
          ),
          duration: const Duration(seconds: 5),
        ));
      }
    } catch (_) {}
  }

  Future<void> _refreshHome() async {
    await Future.wait([
      _loadCatalog(),
      _loadHomeConfig(),
      _loadFavorites(),
      _loadHomeVideos(),
    ]);
  }

  Future<void> _loadHomeVideos() async {
    try {
      final cached = await _homeVideoService.fetchCachedVideos();
      if (cached.isNotEmpty && mounted) {
        setState(() {
          _homeVideos = cached;
          _homeVideosLoading = false;
        });
      }
      final videos = await _homeVideoService.fetchVideos();
      if (!mounted) return;
      setState(() {
        _homeVideos = videos;
        _homeVideosLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _homeVideosLoading = false);
    }
  }

  Future<void> _refreshPopular() async {
    try {
      final tracks = await catalogService.fetchPopular();
      if (!mounted || tracks.isEmpty) return;
      setState(() {
        popularSongs = tracks.map((track) => Song(
          id: track.id, title: track.title, subtitle: track.artist,
          duration: track.duration, audioUrl: track.audioUrl,
          coverUrl: track.coverUrl, playCount: track.playCount,
          categoryId: track.categoryId,
        )).toList(growable: false);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    bannerTimer?.cancel();
    _equalizerController.dispose();
    bannerPageController.dispose();
    playerStateSubscription.cancel();
    authStateSubscription.cancel();
    notificationSubscription.cancel();
    catalogService.close();
    downloadService.close();
    _homeVideoService.close();
    super.dispose();
  }

  Future<void> _toggleSong(int index, {bool forceLoad = false}) async {
    final song = songs[index];
    if (song.audioUrl == null || song.audioUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فایل این آهنگ هنوز به کتابخانه برنامه اضافه نشده است.')),
      );
      return;
    }
    try {
      if (playQueueIds.isEmpty || !playQueueIds.contains(song.id)) {
        playQueueIds = songs.skip(index).map((item) => item.id).toList();
        playQueueIndex = 0;
      } else {
        playQueueIndex = playQueueIds.indexOf(song.id);
      }
      if (!forceLoad && hasActiveSong && selectedSong == index) {
        if (player.playing) {
          await player.pause();
        } else {
          // Do not wait for the entire track to finish; the full player
          // must open immediately after the user taps a song.
          unawaited(avayeKavirAudioHandler.play());
        }
        return;
      }

      final offlineFile = await downloadService.downloadedFile(song.id, song.audioUrl!);
      final mediaTag = MediaItem(
        id: 'avaye-kavir-${song.id}',
        title: song.title,
        artist: song.subtitle,
        artUri: song.coverUrl == null ? null : Uri.tryParse(song.coverUrl!),
      );
      final audioSource = offlineFile != null
          ? AudioSource.file(offlineFile.path, tag: mediaTag)
          : AudioSource.uri(Uri.parse(song.audioUrl!), tag: mediaTag);

      // Android may still be restoring the audio session immediately after
      // an APK update. Retry source preparation once before reporting failure.
      try {
        await player.setAudioSource(audioSource, preload: true);
      } catch (firstError) {
        debugPrint('AVK first audio source attempt failed: $firstError');
        try {
          await player.stop();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 350));
        await player.setAudioSource(audioSource, preload: true);
      }

      avayeKavirAudioHandler.publishMediaItem(mediaTag);
      if (mounted) setState(() { selectedSong = index; hasActiveSong = true; });

      // Start playback without awaiting the track's completion.
      // Awaiting just_audio's play() future can keep _openSong waiting,
      // leaving only the mini-player visible until playback ends.
      unawaited(avayeKavirAudioHandler.play());
      unawaited(_recordPlayHistory(song));
      unawaited(
        catalogService.recordPlay(song.id).then((_) => _refreshPopular()).catchError((_) {}),
      );
    } catch (error, stackTrace) {
      debugPrint('AVK song playback failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پخش آهنگ انجام نشد؛ دوباره تلاش کنید. اگر تکرار شد، خطا را برای پشتیبانی ارسال کنید.')),
        );
      }
    }
  }

  Future<void> _openSong(int index) async {
    if (hasActiveSong && selectedSong == index) {
      await _showFullPlayer();
      return;
    }

    // Open the full player immediately; prepare the selected audio source
    // in the background so network and file checks do not delay the UI.
    if (mounted) {
      setState(() {
        selectedSong = index;
        hasActiveSong = true;
      });
    }
    unawaited(_toggleSong(index, forceLoad: true));
    await _showFullPlayer();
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

  Future<void> _showEqualizer() async {
    final equalizer = avayeKavirAudioHandler.equalizer;
    try {
      final parameters = await equalizer.parameters;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: const Color(0xFF201A12),
              title: const Row(
                children: [
                  Icon(Icons.equalizer_rounded, color: gold),
                  SizedBox(width: 10),
                  Text('اکولایزر آوای کویر', style: TextStyle(color: gold, fontSize: 18)),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: gold,
                      title: const Text('فعال‌سازی اکولایزر'),
                      value: equalizer.enabled,
                      onChanged: (value) async {
                        await equalizer.setEnabled(value);
                        setDialogState(() {});
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _equalizerPreset('عادی', const [0, 0, 0, 0, 0], parameters, setDialogState),
                        _equalizerPreset('بیس قوی', const [5, 4, 1, 0, 1], parameters, setDialogState),
                        _equalizerPreset('صدای شفاف', const [-1, 1, 4, 3, 2], parameters, setDialogState),
                        _equalizerPreset('پاپ', const [2, 3, 0, 2, 3], parameters, setDialogState),
                        _equalizerPreset('کلاسیک', const [3, 2, 0, 2, 3], parameters, setDialogState),
                        _equalizerPreset('راک', const [4, 2, -1, 2, 4], parameters, setDialogState),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ...parameters.bands.map((band) {
                      final frequency = band.centerFrequency >= 1000
                          ? '${(band.centerFrequency / 1000).toStringAsFixed(1)} kHz'
                          : '${band.centerFrequency.round()} Hz';
                      return Row(
                        children: [
                          SizedBox(
                            width: 52,
                            child: Text(frequency, style: const TextStyle(color: Colors.white70, fontSize: 10)),
                          ),
                          Expanded(
                            child: Slider(
                              min: parameters.minDecibels,
                              max: parameters.maxDecibels,
                              value: band.gain.clamp(parameters.minDecibels, parameters.maxDecibels),
                              activeColor: gold,
                              inactiveColor: Colors.white24,
                              onChanged: (value) async {
                                await band.setGain(value);
                                setDialogState(() {});
                              },
                            ),
                          ),
                          SizedBox(
                            width: 38,
                            child: Text('${band.gain.toStringAsFixed(1)} dB',
                              textAlign: TextAlign.left,
                              style: const TextStyle(color: gold, fontSize: 10)),
                          ),
                        ],
                      );
                    }),
                    const Text(
                      'تغییرات مستقیماً روی صدای آهنگ در حال پخش اعمال می‌شود.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.6),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('بستن', style: TextStyle(color: gold)),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اکولایزر در این دستگاه در دسترس نیست.')),
        );
      }
    }
  }

  Widget _equalizerPreset(
    String title,
    List<double> gains,
    AndroidEqualizerParameters parameters,
    StateSetter setDialogState,
  ) {
    return OutlinedButton(
      onPressed: () async {
        for (var i = 0; i < parameters.bands.length; i++) {
          final gain = gains[i % gains.length]
              .clamp(parameters.minDecibels, parameters.maxDecibels)
              .toDouble();
          await parameters.bands[i].setGain(gain);
        }
        await avayeKavirAudioHandler.equalizer.setEnabled(true);
        setDialogState(() {});
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: gold,
        side: BorderSide(color: gold.withValues(alpha: .55)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      child: Text(title, style: const TextStyle(fontSize: 11)),
    );
  }

  Future<void> _showFullPlayer() async {
    if (!hasActiveSong || songs.isEmpty) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: const Color(0xFF100F0D),
        child: SafeArea(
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
              if (currentSong == null) return const SizedBox.shrink();
              final isFavorite = favoriteSongIds.contains(currentSong.id);
              final artSize = (MediaQuery.of(context).size.width - 64).clamp(0.0, 310.0).toDouble();
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -.45),
                          radius: 1.15,
                          colors: [const Color(0xFF49351D).withValues(alpha: .55), const Color(0xFF100F0D), const Color(0xFF080808)],
                          stops: const [0, .58, 1],
                        ),
                      ),
                    ),
                  ),
                  ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'بستن پخش‌کننده',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: gold, size: 32),
                          ),
                          const Expanded(
                            child: Column(
                              children: [
                                Text('در حال پخش', style: TextStyle(color: gold, fontSize: 15, fontWeight: FontWeight.bold)),
                                SizedBox(height: 3),
                                Text('آوای کویر', style: TextStyle(color: muted, fontSize: 11)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'صف پخش',
                            onPressed: _showPlayQueue,
                            icon: const Icon(Icons.queue_music_rounded, color: gold, size: 25),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Center(
                        child: SizedBox(
                          width: 244, height: 244,
                          child: Stack(alignment: Alignment.center, children: [
                            Container(width: 238, height: 238, decoration: BoxDecoration(shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: gold.withValues(alpha: .24), blurRadius: 38, spreadRadius: 8)])),
                            Container(width: 218, height: 218, padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(
                                colors: [Color(0xFFFFE6A3), Color(0xFF9A7137), Color(0xFFFFD978), Color(0xFF5A3D1D)],
                                begin: Alignment.topLeft, end: Alignment.bottomRight)),
                              child: ClipOval(child: currentSong.coverUrl != null && currentSong.coverUrl!.isNotEmpty
                                ? Image.network(currentSong.coverUrl!, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF241D13),
                                    child: Center(child: Icon(Icons.mic_rounded, color: gold, size: 86))))
                                : const ColoredBox(color: Color(0xFF241D13),
                                  child: Center(child: Icon(Icons.mic_rounded, color: gold, size: 86)))),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedBuilder(
                                  animation: _equalizerController,
                                  builder: (context, child) => CustomPaint(
                                    size: const Size(244, 244),
                                    painter: _CircularEqualizerPainter(_equalizerController.value),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 30),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(currentSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 7),
                                Text(currentSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xFFC0B7A7), fontSize: 14)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: isFavorite ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
                            onPressed: () => _toggleFavorite(currentSong),
                            icon: Icon(isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              color: isFavorite ? const Color(0xFFE36A65) : gold, size: 28),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        ),
                        child: Slider(
                          value: position.inSeconds.toDouble().clamp(0.0, maxSeconds),
                          max: maxSeconds,
                          activeColor: const Color(0xFFFFD77A),
                          inactiveColor: Colors.white24,
                          onChanged: duration == Duration.zero
                              ? null
                              : (value) => player.seek(Duration(seconds: value.round())),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_formatPlayerTime(position), style: const TextStyle(color: muted, fontSize: 12)),
                            Text(_formatPlayerTime(duration), style: const TextStyle(color: muted, fontSize: 12)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                        IconButton(tooltip: 'پخش تصادفی', onPressed: () async {
                          final enabled = !player.shuffleModeEnabled;
                          await player.setShuffleModeEnabled(enabled);
                          if (mounted) setState(() {});
                        }, icon: Icon(Icons.shuffle_rounded,
                          color: player.shuffleModeEnabled ? const Color(0xFFFFD77A) : gold, size: 27)),
                        IconButton(tooltip: 'آهنگ قبلی', onPressed: _playPreviousSong,
                          icon: const Icon(Icons.skip_previous_rounded, color: gold, size: 36)),
                        StreamBuilder<PlayerState>(stream: player.playerStateStream, initialData: player.playerState,
                          builder: (context, snapshot) {
                            final playing = snapshot.data?.playing ?? false;
                            return Container(decoration: BoxDecoration(shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: gold.withValues(alpha: .28), blurRadius: 24, spreadRadius: 2)]),
                              child: IconButton(tooltip: playing ? 'مکث' : 'پخش', iconSize: 72,
                                onPressed: _togglePlayback,
                                icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                                  color: const Color(0xFFFFD77A))));
                          }),
                        IconButton(tooltip: 'آهنگ بعدی', onPressed: _playNextSong,
                          icon: const Icon(Icons.skip_next_rounded, color: gold, size: 36)),
                        IconButton(tooltip: 'تکرار آهنگ', onPressed: () async {
                          final enabled = player.loopMode != LoopMode.one;
                          await player.setLoopMode(enabled ? LoopMode.one : LoopMode.off);
                          if (mounted) setState(() {});
                        }, icon: Icon(Icons.repeat_one_rounded,
                          color: player.loopMode == LoopMode.one ? const Color(0xFFFFD77A) : gold, size: 27)),
                      ]),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(child: _playerActionButton(
                            icon: Icons.queue_music_rounded,
                            label: 'صف پخش (' + playQueueIds.length.toString() + ')',
                            onTap: _showPlayQueue,
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: _playerActionButton(
                            icon: Icons.equalizer_rounded,
                            label: 'اکولایزر',
                            onTap: _showEqualizer,
                          )),
                        ],
                      ),
                      if (playQueueIds.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Container(decoration: BoxDecoration(color: const Color(0xFF17130E),
                          borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withValues(alpha: .55))),
                          child: Column(children: [
                            Padding(padding: const EdgeInsets.fromLTRB(14, 11, 14, 8),
                              child: Row(children: [
                                const Icon(Icons.queue_music_rounded, color: gold, size: 21),
                                const SizedBox(width: 8),
                                Expanded(child: Text('صف پخش (${playQueueIds.length})',
                                  style: const TextStyle(color: Color(0xFFFFE4A5), fontWeight: FontWeight.bold))),
                              ])),
                            ...playQueueIds.asMap().entries.map((entry) {
                              final queueSong = songs.where((song) => song.id == entry.value).firstOrNull;
                              if (queueSong == null) return const SizedBox.shrink();
                              final isCurrent = entry.key == playQueueIndex;
                              return InkWell(onTap: () => _playQueueAt(entry.key),
                                child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isCurrent ? const Color(0xFF3A2A14).withValues(alpha: .72) : Colors.transparent,
                                    border: Border(top: BorderSide(color: gold.withValues(alpha: .16))),
                                  ),
                                  child: Row(children: [
                                    ClipRRect(borderRadius: BorderRadius.circular(8),
                                      child: queueSong.coverUrl != null && queueSong.coverUrl!.isNotEmpty
                                        ? Image.network(queueSong.coverUrl!, width: 42, height: 42, fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const SizedBox(width: 42, height: 42,
                                            child: Icon(Icons.music_note, color: gold)))
                                        : const SizedBox(width: 42, height: 42, child: Icon(Icons.music_note, color: gold))),
                                    const SizedBox(width: 11),
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(queueSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: isCurrent ? const Color(0xFFFFD77A) : Colors.white,
                                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                                      Text(queueSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: muted, fontSize: 11)),
                                    ])),
                                    if (isCurrent) const Icon(Icons.equalizer_rounded, color: gold, size: 22),
                                  ])));
                            }),
                          ])),
                      ],
                      if (currentSong.hasCrew) ...[
                        const SizedBox(height: 14),
                        _crewCreditsCard(currentSong),
                      ],
                      if (currentSong.lyrics.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _playerActionButton(
                          icon: Icons.lyrics_outlined,
                          label: 'نمایش متن ترانه',
                          onTap: () => _showLyrics(currentSong),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _TrackCommentsSection(song: currentSong),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _crewCreditsCard(Song song) {
    final credits = <MapEntry<String, String>>[
      MapEntry('نوازنده کیبورد', song.keyboardPlayer),
      MapEntry('نوازنده پرکاشن', song.percussionPlayer),
      MapEntry('نوازنده ضرب و تمپو', song.drumsPlayer),
      MapEntry('صدابردار و تنظیم صدا', song.soundEngineer),
    ].where((item) => item.value.trim().isNotEmpty).toList(growable: false);
    if (credits.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF17130D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: gold.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.groups_rounded, color: gold, size: 20),
            SizedBox(width: 8),
            Text('عوامل و نوازندگان', style: TextStyle(
              color: gold, fontWeight: FontWeight.bold, fontSize: 15)),
          ]),
          const SizedBox(height: 10),
          ...credits.map((item) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(item.key,
                  style: const TextStyle(color: muted, fontSize: 12))),
                const SizedBox(width: 12),
                Flexible(child: Text(item.value,
                  textAlign: TextAlign.left,
                  style: const TextStyle(color: Colors.white, fontSize: 13,
                    fontWeight: FontWeight.w600))),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _playerActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          splashColor: gold.withValues(alpha: .18),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFF3B2A16), Color(0xFF17130E), Color(0xFF302111)],
              ),
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: const Color(0xFFD8B66D), width: 1.25),
              boxShadow: [BoxShadow(color: gold.withValues(alpha: .14), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: const Color(0xFFFFD77A), size: 22),
                const SizedBox(width: 12),
                Text(label, style: const TextStyle(color: Color(0xFFFFE4A5), fontSize: 16, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _playQueueAt(int queueIndex) async {
    if (queueIndex < 0 || queueIndex >= playQueueIds.length) return;
    final songId = playQueueIds[queueIndex];
    final songIndex = songs.indexWhere((song) => song.id == songId);
    if (songIndex < 0) return;
    setState(() => playQueueIndex = queueIndex);
    if (hasActiveSong && selectedSong == songIndex) {
      await player.seek(Duration.zero);
      await player.play();
    } else {
      await _toggleSong(songIndex);
    }
  }

  void _addSongToQueue(Song song) {
    if (playQueueIds.contains(song.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('این آهنگ از قبل در صف پخش قرار دارد.')),
      );
      return;
    }
    setState(() {
      if (playQueueIds.isEmpty) {
        playQueueIds.add(song.id);
        playQueueIndex = 0;
      } else {
        playQueueIds.insert((playQueueIndex + 1).clamp(0, playQueueIds.length).toInt(), song.id);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('«${song.title}» به صف پخش اضافه شد.')),
    );
  }

  Future<void> _showPlayQueue() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1812),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refreshSheet) {
          final queuedSongs = playQueueIds
              .map((id) => songs.where((song) => song.id == id).firstOrNull)
              .whereType<Song>()
              .toList();
          return SafeArea(
            child: SizedBox(
              height: 440,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.queue_music_rounded, color: gold),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text('صف پخش (${playQueueIds.length} آهنگ)',
                            style: const TextStyle(color: gold, fontSize: 17, fontWeight: FontWeight.bold)),
                        ),
                        TextButton(
                          onPressed: playQueueIds.isEmpty ? null : () {
                            setState(() {
                              playQueueIds = playQueueIndex < playQueueIds.length
                                  ? playQueueIds.sublist(playQueueIndex)
                                  : <String>[];
                              playQueueIndex = 0;
                            });
                            refreshSheet(() {});
                          },
                          child: const Text('پاک‌کردن آهنگ‌های بعدی'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 1),
                  if (queuedSongs.isEmpty)
                    const Expanded(child: Center(child: Text('صف پخش خالی است.', style: TextStyle(color: muted))))
                  else
                    Expanded(
                      child: ReorderableListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: queuedSongs.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            final currentId = playQueueIds.isNotEmpty && playQueueIndex < playQueueIds.length
                                ? playQueueIds[playQueueIndex] : null;
                            if (newIndex > oldIndex) newIndex--;
                            final moved = playQueueIds.removeAt(oldIndex);
                            playQueueIds.insert(newIndex, moved);
                            if (currentId != null) playQueueIndex = playQueueIds.indexOf(currentId).clamp(0, playQueueIds.length - 1).toInt();
                          });
                          refreshSheet(() {});
                        },
                        itemBuilder: (context, index) {
                          final song = queuedSongs[index];
                          final isCurrent = playQueueIds.indexOf(song.id) == playQueueIndex;
                          return ListTile(
                            key: ValueKey('queue-${song.id}'),
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF3A2D1C),
                              backgroundImage: song.coverUrl != null && song.coverUrl!.isNotEmpty
                                  ? NetworkImage(song.coverUrl!) : null,
                              child: song.coverUrl == null || song.coverUrl!.isEmpty
                                  ? const Icon(Icons.music_note, color: gold) : null,
                            ),
                            title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: isCurrent ? gold : Colors.white, fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                            subtitle: Text(isCurrent ? 'در حال پخش' : song.subtitle,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 11)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'حذف از صف',
                                  onPressed: () async {
                                    final removedIndex = playQueueIds.indexOf(song.id);
                                    final wasCurrent = removedIndex == playQueueIndex;
                                    setState(() {
                                      playQueueIds.remove(song.id);
                                      if (playQueueIds.isEmpty) {
                                        playQueueIndex = 0;
                                      } else if (removedIndex < playQueueIndex) {
                                        playQueueIndex--;
                                      } else if (wasCurrent) {
                                        playQueueIndex = playQueueIndex.clamp(0, playQueueIds.length - 1).toInt();
                                      }
                                    });
                                    refreshSheet(() {});
                                    if (wasCurrent) {
                                      if (playQueueIds.isEmpty) {
                                        await player.pause();
                                        if (mounted) setState(() => hasActiveSong = false);
                                      } else {
                                        await _playQueueAt(playQueueIndex);
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.remove_circle_outline, color: Colors.white54),
                                ),
                                const Icon(Icons.drag_handle, color: muted),
                              ],
                            ),
                            onTap: () async {
                              final queueIndex = playQueueIds.indexOf(song.id);
                              await _playQueueAt(queueIndex);
                              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                            },
                          );
                        },
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          if (mounted) {
                            setState(() {
                              selectedTab = 1;
                              showFavoritesOnly = false;
                              showHistoryOnly = false;
                              showPlaylistsOnly = false;
                              selectedCategoryId = null;
                              searchQuery = '';
                            });
                          }
                        },
                        icon: const Icon(Icons.add, color: gold),
                        label: const Text('افزودن آهنگ از کتابخانه', style: TextStyle(color: gold)),
                        style: OutlinedButton.styleFrom(side: BorderSide(color: gold.withValues(alpha: .5))),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _playNextSong() async {
    if (!hasActiveSong) return;
    if (playQueueIds.isEmpty) {
      if (songs.isEmpty || selectedSong + 1 >= songs.length) return;
      await _toggleSong(selectedSong + 1);
      return;
    }
    if (playQueueIndex + 1 < playQueueIds.length) {
      await _playQueueAt(playQueueIndex + 1);
    }
  }

  Future<void> _playPreviousSong() async {
    if (!hasActiveSong) return;
    if (player.position > const Duration(seconds: 3)) {
      await player.seek(Duration.zero);
      return;
    }
    if (playQueueIndex > 0) await _playQueueAt(playQueueIndex - 1);
  }

  Future<void> _stopMiniPlayer() async {
    await player.pause();
    await player.seek(Duration.zero);
  }

  Future<void> _closeMiniPlayer() async {
    await avayeKavirAudioHandler.stop();
    if (mounted) setState(() => hasActiveSong = false);
  }

  Widget _buildMiniPlayer() {
    final currentSong = songs.isNotEmpty && selectedSong < songs.length
        ? songs[selectedSong]
        : null;
    if (currentSong == null) return const SizedBox.shrink();

    return Material(
      color: const Color(0xFF17140F),
      child: InkWell(
        onTap: _showFullPlayer,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: gold.withValues(alpha: .55))),
            gradient: const LinearGradient(
              colors: [Color(0xFF282015), Color(0xFF111111)],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(
                      width: 43,
                      height: 43,
                      child: currentSong.coverUrl != null && currentSong.coverUrl!.isNotEmpty
                          ? Image.network(currentSong.coverUrl!, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const ColoredBox(
                                color: Color(0xFF302719),
                                child: Icon(Icons.music_note, color: gold),
                              ))
                          : const ColoredBox(
                              color: Color(0xFF302719),
                              child: Icon(Icons.music_note, color: gold),
                            ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(currentSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 3),
                        Text(currentSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 10)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'آهنگ قبلی',
                    visualDensity: VisualDensity.compact,
                    onPressed: _playPreviousSong,
                    icon: const Icon(Icons.skip_previous_rounded, color: gold, size: 25),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    initialData: player.playerState,
                    builder: (context, snapshot) {
                      final playing = snapshot.data?.playing ?? false;
                      return IconButton(
                        tooltip: playing ? 'مکث' : 'ادامه پخش',
                        visualDensity: VisualDensity.compact,
                        onPressed: _togglePlayback,
                        icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                          color: gold, size: 31),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'آهنگ بعدی',
                    visualDensity: VisualDensity.compact,
                    onPressed: _playNextSong,
                    icon: const Icon(Icons.skip_next_rounded, color: gold, size: 25),
                  ),
                  IconButton(
                    tooltip: 'توقف آهنگ',
                    visualDensity: VisualDensity.compact,
                    onPressed: _stopMiniPlayer,
                    icon: const Icon(Icons.stop_circle_outlined, color: Colors.white70, size: 23),
                  ),
                  IconButton(
                    tooltip: 'بستن و قطع پخش',
                    visualDensity: VisualDensity.compact,
                    onPressed: _closeMiniPlayer,
                    icon: const Icon(Icons.close, color: Colors.redAccent, size: 22),
                  ),
                ],
              ),
              StreamBuilder<Duration>(
                stream: player.positionStream,
                initialData: player.position,
                builder: (context, snapshot) {
                  final duration = player.duration ?? Duration.zero;
                  final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
                  final value = (snapshot.data ?? Duration.zero).inMilliseconds.toDouble().clamp(0.0, max);
                  return SizedBox(
                    height: 3,
                    child: LinearProgressIndicator(
                      value: duration.inMilliseconds > 0 ? value / max : 0,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(gold),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLyrics(Song song) async {
    final lyrics = song.lyrics.trim();
    if (lyrics.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surface,
        title: Text('متن ترانه | ${song.title}', style: const TextStyle(color: gold, fontSize: 17)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(lyrics, textAlign: TextAlign.center, style: const TextStyle(height: 2, fontSize: 15)),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))],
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
      const AccountManagerScreen(),
      const GeneralSettingsScreen(),
      _aboutPage(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop || _isExitDialogOpen) return;
          _isExitDialogOpen = true;
          showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              backgroundColor: const Color(0xFF242019),
              title: const Text('خروج از آوای کویر', style: TextStyle(color: Colors.white)),
              content: const Text('آیا می‌خواهید از برنامه خارج شوید؟', style: TextStyle(color: Colors.white70)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('ادامه استفاده'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('خروج', style: TextStyle(color: gold)),
                ),
              ],
            ),
          ).then((shouldExit) {
            _isExitDialogOpen = false;
            if (shouldExit == true) {
              player.pause();
              SystemNavigator.pop();
            }
          });
        },
        child: Scaffold(
        appBar: UserAuthService.instance.currentUser == null ? null : AppBar(
          backgroundColor: const Color(0xFF171717),
          foregroundColor: gold,
          elevation: 0,
          title: const SizedBox.shrink(),
          actions: [
            IconButton(
              tooltip: 'فعال‌سازی اعلان‌ها',
              onPressed: _enableHomeNotifications,
              icon: const Icon(Icons.notifications_none_rounded, color: gold),
            ),
            IconButton(
              tooltip: 'جستجوی آهنگ‌ها',
              onPressed: () => setState(() => selectedTab = 1),
              icon: const Icon(Icons.search, color: gold),
            ),
          ],
        ),
        drawer: UserAuthService.instance.currentUser == null ? null : Drawer(
          width: 318,
          backgroundColor: const Color(0xFF090909),
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8A642D), Color(0xFF342411), Color(0xFF090909)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    border: Border(bottom: BorderSide(color: const Color(0xFFFFD978).withValues(alpha: .75), width: 1.2)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 86,
                        height: 86,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black,
                          border: Border.all(color: gold, width: 1.5),
                          boxShadow: [BoxShadow(color: gold.withValues(alpha: .32), blurRadius: 24, spreadRadius: 2)],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/avaye_kavir_logo.jpg',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.graphic_eq, color: gold, size: 48),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text('آوای کویر', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 5),
                      const Text('موسیقی، هنر و لحظه‌های ماندگار', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
                    children: [
                      if (homeCategories.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(10, 0, 10, 8),
                          child: Text('دسته‌بندی‌ها', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                        ),
                        ...homeCategories.map((category) => ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                          leading: Container(
                            width: 46,
                            height: 46,
                            padding: const EdgeInsets.all(1.2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(13),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFE6A3), Color(0xFFB78335), Color(0xFF493016)],
                              ),
                              boxShadow: [
                                BoxShadow(color: gold.withValues(alpha: .16), blurRadius: 10, spreadRadius: 1),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: (category['image_url'] ?? '').toString().isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: category['image_url'].toString(),
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(colors: [Color(0xFF302313), Color(0xFF15110B)]),
                                      ),
                                      child: Icon(Icons.graphic_eq_rounded, color: Color(0xFFFFD978), size: 25),
                                    ),
                                  )
                                : const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(colors: [Color(0xFF302313), Color(0xFF15110B)]),
                                    ),
                                    child: Icon(Icons.graphic_eq_rounded, color: Color(0xFFFFD978), size: 25),
                                  ),
                            ),
                          ),
                          title: Text((category['name'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontSize: 13)),
                          onTap: () {
                            setState(() {
                              selectedCategoryId = (category['id'] ?? '').toString();
                              selectedTab = 1;
                              showFavoritesOnly = false;
                              showHistoryOnly = false;
                              showPlaylistsOnly = false;
                            });
                            Navigator.of(context).pop();
                          },
                        )),
                        const Divider(color: Colors.white12),
                      ],
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 0, 10, 10),
                        child: Text('منوی اصلی', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      _drawerItem(context, icon: Icons.home_rounded, title: 'صفحه اصلی', index: 0),
                      _drawerItem(context, icon: Icons.library_music_rounded, title: 'آهنگ‌ها', index: 1),
                      _drawerItem(context, icon: Icons.video_library_rounded, title: 'موزیک‌ویدئوها', index: 2),
                      const SizedBox(height: 14),
                      const Divider(color: Colors.white12),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Text('حساب کاربری و خدمات', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      _drawerItem(context, icon: Icons.person_rounded, title: 'حساب کاربری', index: 4),
                      _drawerItem(context, icon: Icons.event_available_rounded, title: 'رزرو مراسم', index: 3),
                      _drawerItem(context, icon: Icons.settings_outlined, title: 'تنظیمات عمومی', index: 6),
                      _drawerItem(context, icon: Icons.admin_panel_settings_outlined, title: 'پنل مدیریت آوای کویر', index: 5),
                      _drawerItem(context, icon: Icons.info_outline_rounded, title: 'درباره آوای کویر', index: 7),
                      const SizedBox(height: 8),
                      const Divider(color: Colors.white12),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Text('امکانات', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.system_update_alt_rounded, color: gold),
                        title: const Text('بررسی و دریافت به‌روزرسانی', style: TextStyle(color: Colors.white, fontSize: 13)),
                        subtitle: Text('نسخه فعلی: $appVersion', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                        onTap: () {
                          Navigator.of(context).pop();
                          _openAppUpdates();
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.refresh_rounded, color: gold),
                        title: const Text('به‌روزرسانی فهرست آهنگ‌ها', style: TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () {
                          Navigator.of(context).pop();
                          _refreshHome();
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.exit_to_app_rounded, color: gold),
                        title: const Text('خروج از برنامه', style: TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () {
                          Navigator.of(context).pop();
                          showDialog<void>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              backgroundColor: const Color(0xFF242019),
                              title: const Text('خروج از آوای کویر', style: TextStyle(color: Colors.white)),
                              content: const Text('آیا می‌خواهید از برنامه خارج شوید؟', style: TextStyle(color: Colors.white70)),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(dialogContext).pop(),
                                  child: const Text('ادامه استفاده'),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Navigator.of(dialogContext).pop();
                                    player.pause();
                                    SystemNavigator.pop();
                                  },
                                  child: const Text('خروج', style: TextStyle(color: gold)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.music_note, color: gold, size: 17),
                      const SizedBox(width: 7),
                      Text('آوای کویر', style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          child: UserAuthService.instance.currentUser == null
              ? _profilePage()
              : IndexedStack(index: selectedTab, children: pages),
        ),
        bottomNavigationBar: UserAuthService.instance.currentUser == null ? null : Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasActiveSong) _buildMiniPlayer(),
            Container(
              decoration: const BoxDecoration(
                color: Color(0xFF171717),
                border: Border(top: BorderSide(color: Color(0xFF4A3820), width: 0.8)),
              ),
              padding: const EdgeInsets.fromLTRB(5, 7, 5, 5),
              child: SafeArea(
                top: false,
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    _bottomNavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'خانه', index: 0),
                    _bottomNavItem(icon: Icons.library_music_outlined, activeIcon: Icons.library_music_rounded, label: 'آهنگ‌ها', index: 1),
                    _bottomNavItem(icon: Icons.video_library_outlined, activeIcon: Icons.video_library_rounded, label: 'ویدئو', index: 2),
                    _bottomNavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'حساب کاربری', index: 4),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _bottomNavItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
  }) {
    final selected = selectedTab == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            selectedTab = index;
            if (index == 1) {
              showPlaylistsOnly = false;
              showFavoritesOnly = false;
              showHistoryOnly = false;
              showDownloadedOnly = false;
              selectedCategoryId = null;
              searchQuery = '';
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  width: selected ? 48 : 42,
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    gradient: selected
                        ? const LinearGradient(
                            colors: [Color(0xFFE7C47A), Color(0xFFB88736)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          )
                        : null,
                    color: selected ? null : Colors.transparent,
                    border: selected
                        ? Border.all(color: const Color(0xFFFFE2A0), width: 0.8)
                        : null,
                  ),
                  child: Icon(
                    selected ? activeIcon : icon,
                    size: 23,
                    color: selected ? const Color(0xFF21170A) : const Color(0xFFE6E0D6),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? const Color(0xFFE7C47A) : Colors.white70,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _drawerItem(BuildContext context, {required IconData icon, required String title, required int index}) => Container(
    margin: const EdgeInsets.only(bottom: 7),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: selectedTab == index
          ? const LinearGradient(colors: [Color(0xFF6D4D20), Color(0xFF2C1F10)])
          : null,
      color: selectedTab == index ? null : const Color(0xFF12100D),
      border: Border.all(
        color: selectedTab == index ? const Color(0xFFFFD978) : const Color(0xFF8A6A39).withValues(alpha: .28),
      ),
    ),
    child: ListTile(
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
      leading: Icon(icon, color: selectedTab == index ? const Color(0xFFFFE3A0) : const Color(0xFFC49A55), size: 23),
      title: Text(
        title,
        style: TextStyle(
          color: selectedTab == index ? gold : Colors.white,
          fontSize: 14,
          fontWeight: selectedTab == index ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      trailing: Icon(Icons.chevron_left_rounded, color: selectedTab == index ? const Color(0xFFFFE3A0) : const Color(0xFF80663D), size: 20),
      onTap: () {
        Navigator.of(context).pop();
        setState(() => selectedTab = index);
      },
    ),
  );

  Future<void> _enableHomeNotifications() async {
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await FirebaseMessaging.instance.subscribeToTopic('avaye-kavir-new-releases');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اعلان‌های آوای کویر برای این دستگاه فعال شد.')),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اجازه اعلان‌ها از تنظیمات گوشی فعال نشده است.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فعال‌سازی اعلان‌ها انجام نشد؛ دوباره تلاش کنید.')),
      );
    }
  }

  Widget _homeLibraryShortcut({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: gold, size: 20),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFFFE2A0),
        side: BorderSide(color: gold.withValues(alpha: .65)),
        backgroundColor: const Color(0xFF17120B).withValues(alpha: .88),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  void _openLibraryShortcut({
    bool playlists = false,
    bool favorites = false,
    bool history = false,
    bool downloads = false,
  }) {
    setState(() {
      selectedTab = 1;
      showPlaylistsOnly = playlists;
      showFavoritesOnly = favorites;
      showHistoryOnly = history;
      showDownloadedOnly = downloads;
      if (!playlists) searchQuery = '';
    });
    if (playlists) _loadPlaylists();
    if (history) _loadPlayHistory();
  }

  Widget _homePage() => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: SvgPicture.asset(
          'assets/images/avaye_kavir_bronze_gold_background.svg',
          fit: BoxFit.cover,
        ),
      ),
      Container(color: Colors.black.withValues(alpha: .24)),
      RefreshIndicator(
        onRefresh: _refreshHome,
        color: gold,
        backgroundColor: surface,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(17, 14, 17, 128),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Center(
                child: Image.asset(
                  'assets/images/avaye_kavir_gold_title.png',
                  height: 104,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            if (homeBanners.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  height: 190,
                  decoration: BoxDecoration(
                    border: Border.all(color: gold.withValues(alpha: .65), width: 1.1),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .12), blurRadius: 18)],
                  ),
                  child: PageView.builder(
                    controller: bannerPageController,
                    itemCount: homeBanners.length,
                    onPageChanged: (index) {
                      setState(() => currentBannerIndex = index);
                      _scheduleNextBanner();
                    },
                    itemBuilder: (context, index) {
                      final banner = homeBanners[index];
                      final imageUrl = (banner['image_url'] ?? '').toString();
                      return InkWell(
                        onTap: () => _openBannerLink(banner),
                        child: imageUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                fadeInDuration: Duration.zero,
                                placeholder: (_, __) => const ColoredBox(color: Color(0xFF302719)),
                                errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF302719)),
                              )
                            : const ColoredBox(color: Color(0xFF302719)),
                      );
                    },
                  ),
                ),
              ),
              if (homeBanners.length > 1) ...[
                const SizedBox(height: 9),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(homeBanners.length, (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: currentBannerIndex == index ? 20 : 6,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: currentBannerIndex == index ? gold : gold.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  )),
                ),
              ],
              const SizedBox(height: 12),
            ],
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.queue_music_rounded,
                        label: 'پلی‌لیست‌های من',
                        onTap: () => _openLibraryShortcut(playlists: true),
                      )),
                      const SizedBox(width: 9),
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.favorite_rounded,
                        label: 'آهنگ‌های لایک‌شده',
                        onTap: () => _openLibraryShortcut(favorites: true),
                      )),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.history_rounded,
                        label: 'اخیراً شنیده‌شده',
                        onTap: () => _openLibraryShortcut(history: true),
                      )),
                      const SizedBox(width: 9),
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.download_done_rounded,
                        label: 'آهنگ‌های دانلودشده',
                        onTap: () => _openLibraryShortcut(downloads: true),
                      )),
                    ],
                  ),
                ],
              ),
            ),
            if (songs.isNotEmpty) ...[
              _sectionTitle('انتخاب ویژه امروز', 'پخش آهنگ', () {
                final day = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
                _openSong(day % songs.length);
              }),
              const SizedBox(height: 9),
              _homeFeaturedCard(),
              const SizedBox(height: 24),
            ],
            if (homeCategories.isNotEmpty) ...[
              _sectionTitle('دسته‌بندی موسیقی', 'همه آهنگ‌ها', () => setState(() => selectedTab = 1)),
              const SizedBox(height: 11),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: homeCategories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final category = homeCategories[index];
                    final name = (category['name'] ?? '').toString();
                    final image = (category['image_url'] ?? '').toString();
                    return InkWell(
                      onTap: () => setState(() {
                        selectedCategoryId = (category['id'] ?? '').toString();
                        selectedTab = 1;
                      }),
                      borderRadius: BorderRadius.circular(17),
                      child: Container(
                        width: 104,
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(17),
                          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF49351D), Color(0xFF17120B)]),
                          border: Border.all(color: gold.withValues(alpha: .52)),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: image.isNotEmpty
                                      ? CachedNetworkImage(imageUrl: image, fit: BoxFit.cover, errorWidget: (_, __, ___) => _homeSongPlaceholder())
                                      : _homeSongPlaceholder(),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFE7B2), fontSize: 11, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
            ],
            _sectionTitle('تازه‌ترین آهنگ‌ها', 'مشاهده همه', () => setState(() => selectedTab = 1)),
            const SizedBox(height: 10),
            if (isLoadingCatalog)
              const Padding(padding: EdgeInsets.all(22), child: Center(child: CircularProgressIndicator(color: gold)))
            else if (songs.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF211B13), borderRadius: BorderRadius.circular(17), border: Border.all(color: gold.withValues(alpha: .25))),
                child: const Text('هنوز آهنگی منتشر نشده است.', style: TextStyle(color: muted), textAlign: TextAlign.center),
              )
            else
              SizedBox(
                height: 190,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: songs.length < 8 ? songs.length : 8,
                  separatorBuilder: (_, __) => const SizedBox(width: 11),
                  itemBuilder: (context, index) => _homeSongCard(songs[index]),
                ),
              ),
            const SizedBox(height: 24),
            _sectionTitle('تازه‌ترین ویدئوها', 'مشاهده همه', () => setState(() => selectedTab = 2)),
            const SizedBox(height: 10),
            if (_homeVideosLoading)
              const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: gold)))
            else if (_homeVideos.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF211B13), borderRadius: BorderRadius.circular(17), border: Border.all(color: gold.withValues(alpha: .25))),
                child: const Text('هنوز ویدئویی منتشر نشده است.', style: TextStyle(color: muted), textAlign: TextAlign.center),
              )
            else
              SizedBox(
                height: 285,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _homeVideos.length < 6 ? _homeVideos.length : 6,
                  separatorBuilder: (_, __) => const SizedBox(width: 11),
                  itemBuilder: (context, index) => _homeVideoCard(_homeVideos[index]),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _homeVideoCard(MusicVideo video) => InkWell(
    onTap: () => setState(() => selectedTab = 2),
    borderRadius: BorderRadius.circular(16),
    child: Container(
      width: 150,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: gold.withValues(alpha: .28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: video.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF302719)),
                  )
                else
                  const ColoredBox(color: Color(0xFF302719)),
                const Center(
                  child: CircleAvatar(
                    backgroundColor: gold,
                    foregroundColor: Colors.black,
                    child: Icon(Icons.play_arrow_rounded, size: 27),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
            child: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.4)),
          ),
        ],
      ),
    ),
  );

  Widget _homeFeaturedCard() {
    final dayNumber = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
    final featured = songs[dayNumber % songs.length];
    final songIndex = songs.indexWhere((item) => item.id == featured.id);
    return InkWell(
      onTap: songIndex < 0 ? null : () => _openSong(songIndex),
      borderRadius: BorderRadius.circular(19),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: const Color(0xFF211B13).withValues(alpha: .96),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: gold.withValues(alpha: .42)),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: 66,
                height: 66,
                child: featured.coverUrl != null && featured.coverUrl!.isNotEmpty
                    ? Image.network(featured.coverUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _homeSongPlaceholder())
                    : _homeSongPlaceholder(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('آهنگ منتخب امروز', style: TextStyle(color: gold, fontSize: 10, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(featured.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(featured.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 10)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: gold, shape: BoxShape.circle),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 25),
            ),
          ],
        ),
      ),
    );
  }

  Widget _homeSongCard(Song song) {
    final songIndex = songs.indexWhere((item) => item.id == song.id);
    return InkWell(
      onTap: songIndex < 0 ? null : () => _openSong(songIndex),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 148,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: gold.withValues(alpha: .20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: double.infinity,
                height: 126,
                child: song.coverUrl != null && song.coverUrl!.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: song.coverUrl!,
                        fit: BoxFit.cover,
                        fadeInDuration: Duration.zero,
                        placeholder: (_, __) => _homeSongPlaceholder(),
                        errorWidget: (_, __, ___) => _homeSongPlaceholder(),
                      )
                    : _homeSongPlaceholder(),
              ),
            ),
            const SizedBox(height: 9),
            Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text(song.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _homeSongPlaceholder() => Container(
    color: const Color(0xFF3A2D1C),
    child: const Center(child: Icon(Icons.music_note_rounded, color: gold, size: 42)),
  );

  Widget _homeMenuTile(IconData icon, String title, VoidCallback onTap) =>
      Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(23),
          splashColor: gold.withValues(alpha: .16),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF302314), Color(0xFF17130E), Color(0xFF241A0D)],
              ),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: const Color(0xFFD8B66D), width: 1.35),
              boxShadow: [
                BoxShadow(color: gold.withValues(alpha: .20), blurRadius: 15, spreadRadius: 1, offset: const Offset(0, 5)),
                const BoxShadow(color: Colors.black54, blurRadius: 7, offset: Offset(0, 4)),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFE6A0), Color(0xFFC28B32), Color(0xFF8C5D1C)],
                    ),
                    border: Border.all(color: const Color(0xFFFFE7A5), width: 1),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .28), blurRadius: 10)],
                  ),
                  child: Icon(icon, color: const Color(0xFF211608), size: 23),
                ),
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(title, textAlign: TextAlign.center, maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFFFE7B2), fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _homeQuickCard(IconData icon, String title, String subtitle, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: .24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: gold, size: 28),
              const SizedBox(height: 13),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 5),
              Text(subtitle, style: const TextStyle(color: muted, fontSize: 11)),
            ],
          ),
        ),
      );

  Widget _categoryChoiceCard({
    required String title,
    required String imageUrl,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 88,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF3B2B17) : surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? gold : Colors.white12, width: selected ? 1.4 : 1),
          ),
          child: Column(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: double.infinity,
                  child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(imageUrl: imageUrl, fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const Icon(Icons.category, color: gold, size: 28))
                    : const Icon(Icons.library_music, color: gold, size: 28),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: selected ? gold : Colors.white, fontSize: 11)),
          ]),
        ),
      ),
    );
  }

  Widget _songsPage() {
    final query = searchQuery.trim().toLowerCase();
    final filteredSongs = songs.where((song) {
      final matchesQuery = song.title.toLowerCase().contains(query) ||
          song.subtitle.toLowerCase().contains(query);
      final matchesFavorite = !showFavoritesOnly || favoriteSongIds.contains(song.id);
      final matchesHistory = !showHistoryOnly || playHistoryIds.contains(song.id);
      final matchesDownloaded = !showDownloadedOnly || downloadedSongIds.contains(song.id);
      final matchesCategory = selectedCategoryId == null || song.categoryId == selectedCategoryId;
      return matchesQuery && matchesFavorite && matchesHistory && matchesDownloaded && matchesCategory;
    }).toList();
    if (showHistoryOnly) {
      filteredSongs.sort((a, b) => playHistoryIds.indexOf(a.id).compareTo(playHistoryIds.indexOf(b.id)));
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 4),
        if (homeCategories.isNotEmpty) ...[
          SizedBox(
            height: 104,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _categoryChoiceCard(title: 'همه', imageUrl: '', selected: selectedCategoryId == null,
                  onTap: () => setState(() => selectedCategoryId = null)),
                ...homeCategories.map((category) => _categoryChoiceCard(
                  title: (category['name'] ?? '').toString(),
                  imageUrl: (category['image_url'] ?? '').toString(),
                  selected: selectedCategoryId == (category['id'] ?? '').toString(),
                  onTap: () => setState(() => selectedCategoryId = (category['id'] ?? '').toString()),
                )),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (showPlaylistsOnly) ...[
          const SizedBox(height: 12),
          if (UserAuthService.instance.currentUser == null)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: gold.withValues(alpha: .30)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.lock_outline_rounded, color: gold, size: 38),
                  const SizedBox(height: 10),
                  const Text('ورود به حساب کاربری لازم است', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 7),
                  const Text(
                    'برای ساخت و مشاهده پلی‌لیست‌های شخصی، ابتدا وارد حساب شوید یا ثبت‌نام کنید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, height: 1.6),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => setState(() => selectedTab = 4),
                    icon: const Icon(Icons.person_outline),
                    label: const Text('ورود / ثبت‌نام'),
                    style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
                  ),
                ],
              ),
            )
          else ...[
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _createPlaylist,
                icon: const Icon(Icons.add),
                label: const Text('ساخت پلی‌لیست'),
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
              ),
            ),
            const SizedBox(height: 8),
            if (playlists.isEmpty)
              const Text('هنوز پلی‌لیستی نساخته‌اید.', style: TextStyle(color: muted))
            else
            ...playlists.map((playlist) {
              final ids = List<String>.from(playlist['song_ids'] ?? const []);
              final playlistSongs = songs.where((song) => ids.contains(song.id)).toList();
              return Card(
                color: surface,
                child: ExpansionTile(
                  leading: const Icon(Icons.queue_music, color: gold),
                  title: Text(playlist['name'].toString()),
                  subtitle: Text('${playlistSongs.length} آهنگ'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'تغییر نام پلی‌لیست',
                        icon: const Icon(Icons.edit_outlined, color: gold),
                        onPressed: () => _renamePlaylist(playlist),
                      ),
                      IconButton(
                        tooltip: 'حذف پلی‌لیست',
                        icon: const Icon(Icons.delete_outline, color: muted),
                        onPressed: () => _deletePlaylist(playlist['id'].toString()),
                      ),
                    ],
                  ),
                  children: playlistSongs.isEmpty
                      ? [const ListTile(title: Text('هنوز آهنگی به این پلی‌لیست اضافه نشده است.', style: TextStyle(color: muted)))]
                      : playlistSongs.map((song) => ListTile(
                          title: Text(song.title),
                          subtitle: Text(song.subtitle),
                          trailing: IconButton(
                            tooltip: 'حذف از پلی‌لیست',
                            icon: const Icon(Icons.remove_circle_outline, color: muted),
                            onPressed: () async {
                              setState(() {
                                ids.remove(song.id);
                                playlist['song_ids'] = ids;
                              });
                              await _savePlaylists();
                            },
                          ),
                          onTap: () => _openSong(songs.indexOf(song)),
                        )).toList(),
                ),
              );
            }),
          ],
        ],
        const SizedBox(height: 14),
        const SizedBox(height: 12),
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
          alignment: Alignment.centerRight,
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
          Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              showHistoryOnly ? 'هنوز آهنگی پخش نکرده‌اید.' : showFavoritesOnly ? 'هنوز آهنگی به علاقه‌مندی‌ها اضافه نکرده‌اید.' : showDownloadedOnly ? 'هنوز آهنگی دانلود نکرده‌اید.' : 'نتیجه‌ای برای جستجوی شما پیدا نشد.',
              style: const TextStyle(color: muted),
              textAlign: TextAlign.center,
            ),
          ))
        else
          ...filteredSongs.map((song) => _songTile(song, songs.indexOf(song))),
      ],
    );
  }

  Widget _aboutPage() {
    const members = [
      ('محمد صادق ناجی', 'نوازنده کیبورد', Icons.piano_rounded),
      ('میلاد اولیایی', 'خواننده', Icons.mic_rounded),
      ('علی اصغر خاکزاد', 'نوازنده پرکاشن', Icons.music_note_rounded),
      ('مهدی توکل', 'نوازنده ضرب و تمپو', Icons.album_rounded),
      ('محسن فتاحی', 'صدابردار و تنظیم صدا', Icons.graphic_eq_rounded),
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF21180D), Color(0xFF090909), Color(0xFF090909)],
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 36),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: gold.withValues(alpha: .55)),
              gradient: const LinearGradient(
                colors: [Color(0xFF59401F), Color(0xFF21180D), Color(0xFF100D09)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Column(
              children: [
                Image.asset('assets/images/avaye_kavir_logo.jpg', width: 92, height: 92, fit: BoxFit.contain),
                const SizedBox(height: 14),
                const Text('درباره آوای کویر', style: TextStyle(color: Color(0xFFFFD978), fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                const Text(
                  'آوای کویر، همراهی هنر و موسیقی؛ برای ساختن لحظه‌هایی ماندگار و خاطره‌انگیز.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.9, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Align(
            alignment: Alignment.centerRight,
            child: Text('اعضای گروه', style: TextStyle(color: Color(0xFFFFD978), fontSize: 19, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 12),
          ...members.map((member) => Container(
            margin: const EdgeInsets.only(bottom: 11),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
            decoration: BoxDecoration(
              color: const Color(0xFF17130D),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: const Color(0xFF9B7138).withValues(alpha: .55)),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF3A2A16),
                    border: Border.all(color: gold.withValues(alpha: .7)),
                  ),
                  child: Icon(member.$3, color: gold, size: 23),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(member.$1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                      const SizedBox(height: 5),
                      Text(member.$2, style: const TextStyle(color: Color(0xFFD8B878), fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          )),
          const SizedBox(height: 10),
          const Text('آوای کویر؛ صدایی از دل کویر، برای دل‌ها', textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFD5B16C), fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _videosPage() => const VideoLibraryScreen();

  Widget _bookingPage() => const BookingScreen();

  Widget _profilePage() => UserAccountScreen(
    onOpenLibrary: (section) {
      setState(() {
        selectedTab = 1;
        selectedCategoryId = null;
        showFavoritesOnly = section == 'favorites';
        showPlaylistsOnly = section == 'playlists';
        showHistoryOnly = section == 'history';
        searchQuery = '';
      });
      if (section == 'favorites') _loadFavorites();
      if (section == 'playlists') _loadPlaylists();
      if (section == 'history') _loadPlayHistory();
    },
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

  Future<void> _shareSong(Song song) async {
    final text = '🎵 ${song.title}\n${song.subtitle}\n\nشنیدن آهنگ در آوای کویر:\n${song.audioUrl}\n\nhttps://avakv.ir';
    try {
      await Share.share(text, subject: 'آهنگ ${song.title} - آوای کویر');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اشتراک‌گذاری آهنگ انجام نشد.')),
      );
    }
  }

  Widget _songTile(Song song, int index) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .045)),
    ),
    child: Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openSong(index),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A2D1C),
                  borderRadius: BorderRadius.circular(13),
                ),
                clipBehavior: Clip.antiAlias,
                child: song.coverUrl != null && song.coverUrl!.isNotEmpty
                    ? Image.network(
                        song.coverUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(Icons.music_note, color: gold, size: 28),
                      )
                    : const Icon(Icons.music_note, color: gold, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      song.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                    if (song.duration.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        song.duration,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: muted, fontSize: 10),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Divider(height: 1, color: Color(0xFF35302A)),
        const SizedBox(height: 3),
        Row(
          textDirection: TextDirection.rtl,
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: isPlaying && selectedSong == index ? 'توقف' : 'پخش آهنگ',
              onPressed: () => _openSong(index),
              icon: Icon(
                isPlaying && selectedSong == index ? Icons.pause_circle_filled : Icons.play_circle_fill,
                color: gold,
                size: 30,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: downloadedSongIds.contains(song.id) ? 'ذخیره‌شده برای پخش آفلاین' : 'دانلود برای پخش آفلاین',
              onPressed: downloadedSongIds.contains(song.id) || downloadingSongIds.contains(song.id)
                  ? null
                  : () => _downloadSong(song),
              icon: downloadingSongIds.contains(song.id)
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: gold))
                  : Icon(
                      downloadedSongIds.contains(song.id) ? Icons.download_done : Icons.download_outlined,
                      color: downloadedSongIds.contains(song.id) ? gold : muted,
                    ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: favoriteSongIds.contains(song.id) ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
              onPressed: () => _toggleFavorite(song),
              icon: Icon(
                favoriteSongIds.contains(song.id) ? Icons.favorite : Icons.favorite_border,
                color: favoriteSongIds.contains(song.id) ? gold : muted,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'اشتراک‌گذاری آهنگ',
              onPressed: () => _shareSong(song),
              icon: const Icon(Icons.share_outlined, color: muted),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'افزودن به صف پخش',
              onPressed: () => _addSongToQueue(song),
              icon: const Icon(Icons.add_to_queue_rounded, color: gold),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'افزودن به پلی‌لیست',
              onPressed: () => _addSongToPlaylist(song),
              icon: const Icon(Icons.playlist_add, color: gold),
            ),
          ],
        ),
      ],
    ),
  );

}

class _TrackCommentsSection extends StatefulWidget {
  const _TrackCommentsSection({required this.song});

  final Song song;

  @override
  State<_TrackCommentsSection> createState() => _TrackCommentsSectionState();
}

class _TrackCommentsSectionState extends State<_TrackCommentsSection> {
  static const String _endpoint = 'https://avakv.ir/wp-json/avaye-kavir/v1/comments';
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void didUpdateWidget(covariant _TrackCommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) _loadComments();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final trackId = int.tryParse(widget.song.id);
      if (trackId == null) throw Exception('شناسه آهنگ معتبر نیست.');
      final response = await http.get(
        Uri.parse(_endpoint).replace(queryParameters: {'track_id': '$trackId'}),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200) {
        final message = decoded is Map ? (decoded['message'] ?? '').toString() : '';
        throw Exception(message.isNotEmpty ? message : 'دریافت نظرها انجام نشد.');
      }
      final items = decoded is Map && decoded['comments'] is List
          ? decoded['comments'] as List
          : const [];
      if (!mounted) return;
      setState(() {
        _comments = items.whereType<Map>().map((item) =>
          Map<String, dynamic>.from(item)).toList(growable: false);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _submitComment() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ثبت نظر ابتدا از بخش حساب کاربری وارد شوید.')),
      );
      return;
    }
    final comment = _controller.text.trim();
    if (comment.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لطفاً متن نظر را بنویسید.')),
      );
      return;
    }
    final trackId = int.tryParse(widget.song.id);
    if (trackId == null) return;

    setState(() => _sending = true);
    try {
      final token = UserAuthService.instance.sessionToken;
      if (token == null || token.isEmpty) throw Exception('اعتبار ورود دریافت نشد؛ دوباره وارد حساب شوید.');
      final response = await http.post(
        Uri.parse(_endpoint),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json; charset=utf-8',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'track_id': trackId, 'comment': comment}),
      ).timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? (decoded['message'] ?? '').toString() : '';
        throw Exception(message.isNotEmpty ? message : 'ثبت نظر انجام نشد.');
      }
      _controller.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نظر شما ثبت شد و پس از تأیید مدیر نمایش داده می‌شود.'),
          duration: Duration(seconds: 4),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openCommentForm() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ثبت نظر ابتدا از بخش حساب کاربری وارد شوید.')),
      );
      return;
    }
    _controller.clear();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF201A12),
          title: const Text('نظر شما درباره این آهنگ', style: TextStyle(color: gold)),
          content: TextField(
            controller: _controller,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textDirection: TextDirection.rtl,
            decoration: InputDecoration(
              hintText: 'متن نظر خود را بنویسید...',
              filled: true,
              fillColor: const Color(0xFF15120D),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton.icon(
              onPressed: _sending ? null : () async {
                Navigator.pop(dialogContext);
                await _submitComment();
              },
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('ارسال نظر'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF17130D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: gold.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.rate_review_outlined, color: gold, size: 21),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('نظر کاربران', style: TextStyle(
                  color: gold, fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              IconButton(
                tooltip: 'بارگذاری دوباره نظرها',
                onPressed: _loading ? null : _loadComments,
                icon: const Icon(Icons.refresh_rounded, color: gold, size: 21),
              ),
            ],
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 42,
            child: OutlinedButton.icon(
              onPressed: _sending ? null : _openCommentForm,
              icon: const Icon(Icons.edit_note_rounded, size: 20),
              label: const Text('ثبت نظر درباره این آهنگ'),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(color: gold, strokeWidth: 2),
            ))
          else if (_error != null)
            Row(
              children: [
                const Icon(Icons.info_outline, color: muted, size: 17),
                const SizedBox(width: 7),
                Expanded(child: Text(_error!, style: const TextStyle(color: muted, fontSize: 12))),
              ],
            )
          else if (_comments.isEmpty)
            const Text('هنوز نظری برای این آهنگ منتشر نشده است.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.8))
          else
            ..._comments.map((item) => Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFF211B12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: gold.withValues(alpha: .16)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text((item['name'] ?? 'کاربر آوای کویر').toString(),
                    style: const TextStyle(color: gold, fontWeight: FontWeight.w600, fontSize: 12)),
                  const SizedBox(height: 6),
                  Text((item['comment'] ?? '').toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.8)),
                ],
              ),
            )),
        ],
      ),
    );
  }
}

class Song {
  final String id;
  final String title;
  final String subtitle;
  final String duration;
  final String? audioUrl;
  final String? coverUrl;
  final int playCount;
  final String lyrics;
  final String categoryId;
  final String keyboardPlayer;
  final String percussionPlayer;
  final String drumsPlayer;
  final String soundEngineer;
  bool get hasCrew => keyboardPlayer.trim().isNotEmpty || percussionPlayer.trim().isNotEmpty || drumsPlayer.trim().isNotEmpty || soundEngineer.trim().isNotEmpty;
  const Song({required this.id, required this.title, required this.subtitle, required this.duration, this.audioUrl, this.coverUrl, this.playCount = 0, this.lyrics = '', this.categoryId = '', this.keyboardPlayer = '', this.percussionPlayer = '', this.drumsPlayer = '', this.soundEngineer = ''});
}

class _CircularEqualizerPainter extends CustomPainter {
  final double animationValue;
  const _CircularEqualizerPainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const count = 56;
    const baseRadius = 111.0;
    final paint = Paint()
      ..color = const Color(0xFFFFC94F).withValues(alpha: .95)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 - math.pi / 2;
      final wave = math.sin(animationValue * math.pi * 2 + i * .63).abs();
      final length = 4.0 + wave * 9.0;
      final inner = Offset(
        center.dx + math.cos(angle) * baseRadius,
        center.dy + math.sin(angle) * baseRadius,
      );
      final outer = Offset(
        center.dx + math.cos(angle) * (baseRadius + length),
        center.dy + math.sin(angle) * (baseRadius + length),
      );
      canvas.drawLine(inner, outer, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CircularEqualizerPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}


// Build trigger: verify startup update prompt from installed build 228.

// Build trigger: publish build 231 to verify automatic startup update detection.
).firstMatch(tag);
      final latestBuild = int.tryParse(buildMatch?.group(1) ?? '');
      if (latestBuild == null) throw FormatException('Invalid latest release tag: $tag');
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;

      if (!mounted || latestBuild == null || latestBuild <= currentBuild) return;

      final assets = release['assets'] as List<dynamic>? ?? const [];
      final hasApk = assets.any((item) =>
          item is Map<String, dynamic> &&
          (item['name'] ?? '').toString().toLowerCase() == 'app-release.apk');
      if (!hasApk) {
        throw Exception('Latest GitHub release has no app-release.apk asset');
      }

      final latestVersion = (release['name'] ?? tag).toString();
      final rawNotes = (release['body'] ?? '').toString().trim();
      final notes = rawNotes.isEmpty
          ? 'بهبود عملکرد برنامه و اضافه شدن قابلیت‌های جدید.'
          : rawNotes
              .replaceAll(RegExp(r'(?m)^#{1,6}\\s*'), '')
              .replaceAll(RegExp(r'(?m)^[-*]\\s*'), '• ')
              .trim();
      final apkUrl =
          'https://github.com/$repository/releases/latest/download/app-release.apk';

      if (!mounted) return;
      final shouldInstall = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF242019),
          title: const Text(
            'نسخه جدید آوای کویر آماده است',
            style: TextStyle(color: gold, fontWeight: FontWeight.bold),
            textAlign: TextAlign.right,
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  latestVersion,
                  style: const TextStyle(color: gold, fontWeight: FontWeight.w600),
                  textAlign: TextAlign.right,
                ),
                const SizedBox(height: 12),
                const Text(
                  'امکانات و تغییرات این نسخه:',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.right,
                ),
                const SizedBox(height: 8),
                Text(
                  notes,
                  style: const TextStyle(color: Colors.white70, height: 1.7),
                  textAlign: TextAlign.right,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('بعداً'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.download_rounded),
              label: const Text('دانلود و نصب'),
            ),
          ],
        ),
      );
      if (shouldInstall == true) {
        await _downloadAndInstallUpdate(apkUrl);
      }
    } catch (error) {
      debugPrint('Avaye Kavir startup update check failed: $error');
    }
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => appVersion = '${info.version} (ساخت ${info.buildNumber})');
    } catch (_) {
      if (mounted) setState(() => appVersion = 'نامشخص');
    }
  }

  Future<void> _openAppUpdates() async {
    try {
      final response = await http.get(
        Uri.parse('https://api.github.com/repos/Mohsen5921/avaye-kavir-music/releases/latest'),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'AvayeKavir-Android',
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      ).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception('release lookup failed');
      final release = jsonDecode(response.body) as Map<String, dynamic>;
      final tag = (release['tag_name'] ?? '').toString();
      final latestBuild = int.tryParse(tag.replaceFirst('avk-build-', ''));
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;
      final assets = (release['assets'] as List<dynamic>? ?? const []);
      Map<String, dynamic>? apkAsset;
      for (final item in assets) {
        if (item is Map<String, dynamic> && (item['name'] ?? '').toString().toLowerCase() == 'app-release.apk') { apkAsset = item; break; }
      }
      final apkUrl = (apkAsset?['browser_download_url'] ?? '').toString();
      if (!mounted) return;
      if (latestBuild != null && latestBuild > currentBuild && apkUrl.isNotEmpty) {
        final latestVersion = (release['name'] ?? tag).toString();
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: const Color(0xFF242019),
            title: const Text('نسخه جدید آوای کویر آماده است', style: TextStyle(color: gold)),
            content: Text('نسخه نصب‌شده: ${info.version} (ساخت ${info.buildNumber})\nنسخه جدید: $latestVersion\n\nبا انتخاب دریافت، فایل نصب دانلود و پنجره نصب اندروید باز می‌شود.', style: const TextStyle(color: Colors.white)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بعداً')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('دانلود و نصب')),
            ],
          ),
        );
        if (confirm == true) await _downloadAndInstallUpdate(apkUrl);
      } else if (latestBuild != null && latestBuild > currentBuild) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('فایل نصب نسخه جدید در دسترس نیست؛ کمی بعد دوباره تلاش کنید.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF21190F),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
            ),
            content: const Row(
              textDirection: TextDirection.rtl,
              children: [
                Icon(Icons.check_circle_rounded, color: Color(0xFFFFD477), size: 23),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'برنامه شما به‌روز است؛ نسخه جدیدی منتشر نشده است.',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Color(0xFFFFE2A0), fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بررسی نسخه جدید انجام نشد؛ اتصال اینترنت را بررسی کنید.')));
    }
  }

  Future<void> _downloadAndInstallUpdate(String apkUrl) async {
    var dialogOpen = true;
    var downloadedBytes = 0;
    var totalBytes = 0;
    StateSetter? updateProgressDialog;
    final client = http.Client();
    IOSink? fileSink;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          updateProgressDialog = setDialogState;
          final hasTotal = totalBytes > 0;
          final progress = hasTotal
              ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
              : null;
          final percent = hasTotal ? ' ${(progress! * 100).round()}٪' : '';
          final downloadedMb = downloadedBytes / (1024 * 1024);
          final totalMb = totalBytes / (1024 * 1024);
          return AlertDialog(
            backgroundColor: const Color(0xFF242019),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'در حال دریافت نسخه جدید آوای کویر',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: gold,
                  backgroundColor: Colors.white24,
                ),
                const SizedBox(height: 12),
                Text(
                  hasTotal
                      ? '${downloadedMb.toStringAsFixed(1)} از ${totalMb.toStringAsFixed(1)} مگابایت$percent'
                      : '${downloadedMb.toStringAsFixed(1)} مگابایت دریافت شده',
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 5),
                const Text(
                  'لطفاً تا پایان دریافت، برنامه را نبندید.',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          );
        },
      ),
    );

    try {
      final request = http.Request('GET', Uri.parse(apkUrl));
      request.headers['Accept'] = 'application/vnd.android.package-archive';
      final response = await client.send(request).timeout(
        const Duration(seconds: 45),
        onTimeout: () => throw TimeoutException('پاسخی از سرور دریافت نشد.'),
      );
      if (response.statusCode != 200) {
        throw HttpException('سرور فایل نصب را ارسال نکرد (کد ${response.statusCode}).');
      }

      totalBytes = response.contentLength ??
          int.tryParse(response.headers['content-length'] ?? '') ??
          0;
      final directory = await getTemporaryDirectory();
      final apkFile = File('${directory.path}/avaye-kavir-update.apk');
      if (await apkFile.exists()) await apkFile.delete();
      fileSink = apkFile.openWrite();

      // A stream timeout prevents the installer dialog from waiting forever
      // when the connection stalls after the server has responded.
      final downloadStream = response.stream.timeout(
        const Duration(seconds: 45),
        onTimeout: (sink) => sink.addError(
          TimeoutException('دریافت فایل بیش از ۴۵ ثانیه متوقف شد.'),
        ),
      );
      await for (final chunk in downloadStream) {
        fileSink.add(chunk);
        downloadedBytes += chunk.length;
        if (dialogOpen && mounted && updateProgressDialog != null) {
          updateProgressDialog!(() {});
        }
      }

      await fileSink.flush();
      await fileSink.close();
      fileSink = null;

      final actualLength = await apkFile.length();
      if (actualLength < 1024 || (totalBytes > 0 && actualLength != totalBytes)) {
        throw HttpException('فایل نصب ناقص دریافت شده است. لطفاً دوباره تلاش کنید.');
      }

      final signature = await apkFile.openRead(0, 2).fold<List<int>>(
        <int>[],
        (bytes, chunk) => bytes..addAll(chunk),
      );
      if (signature.length < 2 || signature[0] != 0x50 || signature[1] != 0x4B) {
        throw HttpException('فایل دریافتی APK معتبر نیست.');
      }

      if (!mounted) return;
      if (dialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogOpen = false;
      }

      final result = await OpenFilex.open(
        apkFile.path,
        type: 'application/vnd.android.package-archive',
      );
      if (!mounted) return;

      if (result.type == ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('فایل نصب آماده است. در پنجره اندروید گزینه «نصب» را بزنید.'),
            duration: Duration(seconds: 7),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'فایل دانلود شد، اما باز کردن نصب‌کننده انجام نشد. از تنظیمات گوشی، اجازه «نصب برنامه‌های ناشناس» را برای آوای کویر فعال کنید و دوباره تلاش کنید. ${result.message}',
            ),
            duration: const Duration(seconds: 10),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        if (dialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
          dialogOpen = false;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('دریافت نسخه جدید ناموفق بود: ${error is TimeoutException ? 'اتصال اینترنت کند یا متوقف شده است' : error.toString()}'),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } finally {
      try {
        await fileSink?.close();
      } catch (_) {}
      client.close();
    }
  }

  void _applyHomeConfig(Map<String, dynamic> config) {
    if (!mounted) return;
    setState(() {
      homeBannerTitle = (config['banner_title'] ?? 'آوای کویر').toString();
      homeBannerSubtitle = (config['banner_subtitle'] ?? 'موسیقی برای لحظه‌های ماندگار').toString();
      homeBannerImage = (config['banner_image'] ?? '').toString();
      homeBanners = List<Map<String, dynamic>>.from(config['banners'] ?? const []);
      if (homeBanners.isEmpty && homeBannerImage.isNotEmpty) {
        homeBanners = [{'id': 'legacy-banner', 'image_url': homeBannerImage, 'link_url': '', 'interval_seconds': 5}];
      }
      currentBannerIndex = 0;
      homeCategories = List<Map<String, dynamic>>.from(config['categories'] ?? const []);
    });
    _scheduleNextBanner();
  }

  Future<void> _loadHomeConfig() async {
    final prefs = await SharedPreferences.getInstance();
    // Show the last successful banner configuration immediately on app startup.
    final cachedConfig = prefs.getString('avk_home_config_cache');
    if (cachedConfig != null && cachedConfig.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedConfig);
        if (decoded is Map<String, dynamic>) _applyHomeConfig(decoded);
      } catch (_) {}
    }

    // Refresh in the background and keep the cache ready for the next launch.
    try {
      final config = await WordPressApiService.instance.publicHomeConfig();
      if (!mounted) return;
      _applyHomeConfig(config);
      unawaited(prefs.setString('avk_home_config_cache', jsonEncode(config)));
    } catch (_) {
      // Keep showing the last cached banners when the site is slow or offline.
    }
  }

  void _scheduleNextBanner() {
    bannerTimer?.cancel();
    if (!mounted || homeBanners.length < 2) return;
    final rawSeconds = homeBanners[currentBannerIndex]['interval_seconds'];
    final seconds = (rawSeconds is num ? rawSeconds.toInt() : int.tryParse('$rawSeconds') ?? 5).clamp(2, 60);
    bannerTimer = Timer(Duration(seconds: seconds), () {
      if (!mounted || !bannerPageController.hasClients || homeBanners.length < 2) return;
      final next = (currentBannerIndex + 1) % homeBanners.length;
      bannerPageController.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  Future<void> _openBannerLink(Map<String, dynamic> banner) async {
    final value = (banner['link_url'] ?? '').toString().trim();
    if (value.isEmpty) return;
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https'].contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    var savedFavorites = prefs.getStringList(_favoriteStorageKey);
    // Keep favorites saved by older app versions for guest users.
    if (savedFavorites == null && UserAuthService.instance.currentUser == null) {
      savedFavorites = prefs.getStringList('favorite_song_ids') ?? const <String>[];
      await prefs.setStringList(_favoriteStorageKey, savedFavorites);
    }
    if (!mounted) return;
    setState(() {
      favoriteSongIds
        ..clear()
        ..addAll(savedFavorites ?? const <String>[]);
    });
  }

  Future<void> _toggleFavorite(Song song) async {
    final wasFavorite = favoriteSongIds.contains(song.id);
    setState(() {
      if (wasFavorite) {
        favoriteSongIds.remove(song.id);
      } else {
        favoriteSongIds.add(song.id);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoriteStorageKey, favoriteSongIds.toList());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(wasFavorite ? 'از علاقه‌مندی‌ها حذف شد.' : 'به علاقه‌مندی‌ها اضافه شد.')),
    );
  }

  String get _playlistStorageKey {
    final uid = UserAuthService.instance.currentUser?.uid;
    return 'user_playlists_${uid ?? 'signed_out'}';
  }

  Future<void> _loadPlayHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_historyStorageKey) ?? const <String>[];
    final latestOnly = saved.isEmpty ? <String>[] : <String>[saved.first];
    if (saved.length != latestOnly.length) {
      await prefs.setStringList(_historyStorageKey, latestOnly);
    }
    if (!mounted) return;
    setState(() => playHistoryIds = latestOnly);
  }

  Future<void> _recordPlayHistory(Song song) async {
    // Keep only the most recently played song in the history shortcut.
    final updated = <String>[song.id];
    if (mounted) setState(() => playHistoryIds = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyStorageKey, updated);
    } catch (_) {
      // History storage must never interrupt audio playback.
    }
  }

  Future<void> _loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playlistStorageKey);
    if (!mounted) return;
    try {
      final decoded = raw == null ? <dynamic>[] : jsonDecode(raw) as List<dynamic>;
      setState(() {
        playlists = decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => playlists = []);
    }
  }

  Future<void> _savePlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playlistStorageKey, jsonEncode(playlists));
  }

  Future<void> _createPlaylist() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ساخت پلی‌لیست ابتدا وارد حساب کاربری شوید.')),
      );
      return;
    }
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ساخت پلی‌لیست جدید'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'نام پلی‌لیست'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('ساختن')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() => playlists.add({'id': id, 'name': name.trim(), 'song_ids': <String>[]}));
    await _savePlaylists();
  }

  Future<void> _addSongToPlaylist(Song song) async {
    if (UserAuthService.instance.currentUser == null) {
      setState(() {
        selectedTab = 4;
        showPlaylistsOnly = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای استفاده از پلی‌لیست شخصی، ابتدا وارد حساب شوید یا ثبت‌نام کنید.')),
      );
      return;
    }
    if (playlists.isEmpty) {
      await _createPlaylist();
      if (playlists.isEmpty) return;
    }
    final selectedId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('افزودن «${song.title}» به پلی‌لیست'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: playlists.map((playlist) => ListTile(
              title: Text(playlist['name'].toString()),
              leading: const Icon(Icons.queue_music, color: gold),
              onTap: () => Navigator.pop(dialogContext, playlist['id'].toString()),
            )).toList(),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف'))],
      ),
    );
    if (selectedId == null) return;
    setState(() {
      final playlist = playlists.firstWhere((item) => item['id'] == selectedId);
      final ids = List<String>.from(playlist['song_ids'] ?? const []);
      if (!ids.contains(song.id)) ids.add(song.id);
      playlist['song_ids'] = ids;
    });
    await _savePlaylists();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آهنگ به پلی‌لیست اضافه شد.')));
  }

  Future<void> _renamePlaylist(Map<String, dynamic> playlist) async {
    final controller = TextEditingController(text: playlist['name']?.toString() ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تغییر نام پلی‌لیست'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'نام جدید پلی‌لیست'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('ذخیره')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;
    setState(() => playlist['name'] = name.trim());
    await _savePlaylists();
  }

  Future<void> _deletePlaylist(String id) async {
    setState(() => playlists.removeWhere((item) => item['id'] == id));
    await _savePlaylists();
  }

  List<Song> _songsFromTracks(List<MusicTrack> tracks) => tracks.map((track) => Song(
    id: track.id,
    title: track.title,
    subtitle: track.artist,
    duration: track.duration,
    audioUrl: track.audioUrl,
    coverUrl: track.coverUrl,
    playCount: track.playCount,
    lyrics: track.lyrics,
    categoryId: track.categoryId,
    keyboardPlayer: track.keyboardPlayer,
    percussionPlayer: track.percussionPlayer,
    drumsPlayer: track.drumsPlayer,
    soundEngineer: track.soundEngineer,
  )).toList(growable: false);

  Future<void> _loadCatalog() async {
    if (songs.isEmpty && mounted) setState(() => isLoadingCatalog = true);
    try {
      // Render the last successful catalog immediately; network refresh follows.
      final cachedTracks = await catalogService.fetchCachedTracks();
      if (cachedTracks.isNotEmpty && songs.isEmpty && mounted) {
        setState(() {
          songs = _songsFromTracks(cachedTracks);
          popularSongs = cachedTracks.where((track) => track.playCount > 0)
            .map((track) => _songsFromTracks([track]).first).toList(growable: false);
          isLoadingCatalog = false;
        });
      }

      final tracks = await catalogService.fetchTracks();
      if (!mounted) return;
      final popularTracks = tracks.where((track) => track.playCount > 0).toList()
        ..sort((a, b) => b.playCount.compareTo(a.playCount));
      setState(() {
        songs = _songsFromTracks(tracks);
        popularSongs = _songsFromTracks(popularTracks);
        isLoadingCatalog = false;
      });
      // Popularity is optional; never hold the home screen waiting for it.
      unawaited(_refreshPopular());
      unawaited(_checkForNewReleaseNotice(tracks));

      final savedIds = <String>{};
      for (final track in tracks) {
        final file = await downloadService.downloadedFile(track.id, track.audioUrl);
        if (file != null) savedIds.add(track.id);
      }
      if (mounted) setState(() {
        downloadedSongIds..clear()..addAll(savedIds);
      });
    } catch (_) {
      if (mounted) setState(() {
        if (songs.isEmpty) popularSongs = [];
        isLoadingCatalog = false;
      });
    }
  }

    Future<void> _checkForNewReleaseNotice(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      const key = 'avk_last_seen_release_id';
      final newestId = tracks.first.id;
      final previousId = prefs.getString(key);
      await prefs.setString(key, newestId);
      if (previousId != null && previousId.isNotEmpty && previousId != newestId && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: const Color(0xFF21190F),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
          ),
          content: const Row(
            textDirection: TextDirection.rtl,
            children: [
              Icon(Icons.music_note_rounded, color: Color(0xFFFFD477), size: 25),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'آهنگ تازه‌ای در آوای کویر منتشر شده است.',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: Color(0xFFFFE2A0), fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'مشاهده',
            textColor: Color(0xFFFFD477),
            onPressed: () {
              setState(() { selectedTab = 1; showFavoritesOnly = false; showHistoryOnly = false; showPlaylistsOnly = false; });
            },
          ),
          duration: const Duration(seconds: 5),
        ));
      }
    } catch (_) {}
  }

  Future<void> _refreshHome() async {
    await Future.wait([
      _loadCatalog(),
      _loadHomeConfig(),
      _loadFavorites(),
      _loadHomeVideos(),
    ]);
  }

  Future<void> _loadHomeVideos() async {
    try {
      final cached = await _homeVideoService.fetchCachedVideos();
      if (cached.isNotEmpty && mounted) {
        setState(() {
          _homeVideos = cached;
          _homeVideosLoading = false;
        });
      }
      final videos = await _homeVideoService.fetchVideos();
      if (!mounted) return;
      setState(() {
        _homeVideos = videos;
        _homeVideosLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _homeVideosLoading = false);
    }
  }

  Future<void> _refreshPopular() async {
    try {
      final tracks = await catalogService.fetchPopular();
      if (!mounted || tracks.isEmpty) return;
      setState(() {
        popularSongs = tracks.map((track) => Song(
          id: track.id, title: track.title, subtitle: track.artist,
          duration: track.duration, audioUrl: track.audioUrl,
          coverUrl: track.coverUrl, playCount: track.playCount,
          categoryId: track.categoryId,
        )).toList(growable: false);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    bannerTimer?.cancel();
    _equalizerController.dispose();
    bannerPageController.dispose();
    playerStateSubscription.cancel();
    authStateSubscription.cancel();
    notificationSubscription.cancel();
    catalogService.close();
    downloadService.close();
    _homeVideoService.close();
    super.dispose();
  }

  Future<void> _toggleSong(int index, {bool forceLoad = false}) async {
    final song = songs[index];
    if (song.audioUrl == null || song.audioUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فایل این آهنگ هنوز به کتابخانه برنامه اضافه نشده است.')),
      );
      return;
    }
    try {
      if (playQueueIds.isEmpty || !playQueueIds.contains(song.id)) {
        playQueueIds = songs.skip(index).map((item) => item.id).toList();
        playQueueIndex = 0;
      } else {
        playQueueIndex = playQueueIds.indexOf(song.id);
      }
      if (!forceLoad && hasActiveSong && selectedSong == index) {
        if (player.playing) {
          await player.pause();
        } else {
          // Do not wait for the entire track to finish; the full player
          // must open immediately after the user taps a song.
          unawaited(avayeKavirAudioHandler.play());
        }
        return;
      }

      final offlineFile = await downloadService.downloadedFile(song.id, song.audioUrl!);
      final mediaTag = MediaItem(
        id: 'avaye-kavir-${song.id}',
        title: song.title,
        artist: song.subtitle,
        artUri: song.coverUrl == null ? null : Uri.tryParse(song.coverUrl!),
      );
      final audioSource = offlineFile != null
          ? AudioSource.file(offlineFile.path, tag: mediaTag)
          : AudioSource.uri(Uri.parse(song.audioUrl!), tag: mediaTag);

      // Android may still be restoring the audio session immediately after
      // an APK update. Retry source preparation once before reporting failure.
      try {
        await player.setAudioSource(audioSource, preload: true);
      } catch (firstError) {
        debugPrint('AVK first audio source attempt failed: $firstError');
        try {
          await player.stop();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 350));
        await player.setAudioSource(audioSource, preload: true);
      }

      avayeKavirAudioHandler.publishMediaItem(mediaTag);
      if (mounted) setState(() { selectedSong = index; hasActiveSong = true; });

      // Start playback without awaiting the track's completion.
      // Awaiting just_audio's play() future can keep _openSong waiting,
      // leaving only the mini-player visible until playback ends.
      unawaited(avayeKavirAudioHandler.play());
      unawaited(_recordPlayHistory(song));
      unawaited(
        catalogService.recordPlay(song.id).then((_) => _refreshPopular()).catchError((_) {}),
      );
    } catch (error, stackTrace) {
      debugPrint('AVK song playback failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پخش آهنگ انجام نشد؛ دوباره تلاش کنید. اگر تکرار شد، خطا را برای پشتیبانی ارسال کنید.')),
        );
      }
    }
  }

  Future<void> _openSong(int index) async {
    if (hasActiveSong && selectedSong == index) {
      await _showFullPlayer();
      return;
    }

    // Open the full player immediately; prepare the selected audio source
    // in the background so network and file checks do not delay the UI.
    if (mounted) {
      setState(() {
        selectedSong = index;
        hasActiveSong = true;
      });
    }
    unawaited(_toggleSong(index, forceLoad: true));
    await _showFullPlayer();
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

  Future<void> _showEqualizer() async {
    final equalizer = avayeKavirAudioHandler.equalizer;
    try {
      final parameters = await equalizer.parameters;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: const Color(0xFF201A12),
              title: const Row(
                children: [
                  Icon(Icons.equalizer_rounded, color: gold),
                  SizedBox(width: 10),
                  Text('اکولایزر آوای کویر', style: TextStyle(color: gold, fontSize: 18)),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: gold,
                      title: const Text('فعال‌سازی اکولایزر'),
                      value: equalizer.enabled,
                      onChanged: (value) async {
                        await equalizer.setEnabled(value);
                        setDialogState(() {});
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _equalizerPreset('عادی', const [0, 0, 0, 0, 0], parameters, setDialogState),
                        _equalizerPreset('بیس قوی', const [5, 4, 1, 0, 1], parameters, setDialogState),
                        _equalizerPreset('صدای شفاف', const [-1, 1, 4, 3, 2], parameters, setDialogState),
                        _equalizerPreset('پاپ', const [2, 3, 0, 2, 3], parameters, setDialogState),
                        _equalizerPreset('کلاسیک', const [3, 2, 0, 2, 3], parameters, setDialogState),
                        _equalizerPreset('راک', const [4, 2, -1, 2, 4], parameters, setDialogState),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ...parameters.bands.map((band) {
                      final frequency = band.centerFrequency >= 1000
                          ? '${(band.centerFrequency / 1000).toStringAsFixed(1)} kHz'
                          : '${band.centerFrequency.round()} Hz';
                      return Row(
                        children: [
                          SizedBox(
                            width: 52,
                            child: Text(frequency, style: const TextStyle(color: Colors.white70, fontSize: 10)),
                          ),
                          Expanded(
                            child: Slider(
                              min: parameters.minDecibels,
                              max: parameters.maxDecibels,
                              value: band.gain.clamp(parameters.minDecibels, parameters.maxDecibels),
                              activeColor: gold,
                              inactiveColor: Colors.white24,
                              onChanged: (value) async {
                                await band.setGain(value);
                                setDialogState(() {});
                              },
                            ),
                          ),
                          SizedBox(
                            width: 38,
                            child: Text('${band.gain.toStringAsFixed(1)} dB',
                              textAlign: TextAlign.left,
                              style: const TextStyle(color: gold, fontSize: 10)),
                          ),
                        ],
                      );
                    }),
                    const Text(
                      'تغییرات مستقیماً روی صدای آهنگ در حال پخش اعمال می‌شود.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.6),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('بستن', style: TextStyle(color: gold)),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اکولایزر در این دستگاه در دسترس نیست.')),
        );
      }
    }
  }

  Widget _equalizerPreset(
    String title,
    List<double> gains,
    AndroidEqualizerParameters parameters,
    StateSetter setDialogState,
  ) {
    return OutlinedButton(
      onPressed: () async {
        for (var i = 0; i < parameters.bands.length; i++) {
          final gain = gains[i % gains.length]
              .clamp(parameters.minDecibels, parameters.maxDecibels)
              .toDouble();
          await parameters.bands[i].setGain(gain);
        }
        await avayeKavirAudioHandler.equalizer.setEnabled(true);
        setDialogState(() {});
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: gold,
        side: BorderSide(color: gold.withValues(alpha: .55)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      child: Text(title, style: const TextStyle(fontSize: 11)),
    );
  }

  Future<void> _showFullPlayer() async {
    if (!hasActiveSong || songs.isEmpty) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: const Color(0xFF100F0D),
        child: SafeArea(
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
              if (currentSong == null) return const SizedBox.shrink();
              final isFavorite = favoriteSongIds.contains(currentSong.id);
              final artSize = (MediaQuery.of(context).size.width - 64).clamp(0.0, 310.0).toDouble();
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -.45),
                          radius: 1.15,
                          colors: [const Color(0xFF49351D).withValues(alpha: .55), const Color(0xFF100F0D), const Color(0xFF080808)],
                          stops: const [0, .58, 1],
                        ),
                      ),
                    ),
                  ),
                  ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'بستن پخش‌کننده',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: gold, size: 32),
                          ),
                          const Expanded(
                            child: Column(
                              children: [
                                Text('در حال پخش', style: TextStyle(color: gold, fontSize: 15, fontWeight: FontWeight.bold)),
                                SizedBox(height: 3),
                                Text('آوای کویر', style: TextStyle(color: muted, fontSize: 11)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'صف پخش',
                            onPressed: _showPlayQueue,
                            icon: const Icon(Icons.queue_music_rounded, color: gold, size: 25),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Center(
                        child: SizedBox(
                          width: 244, height: 244,
                          child: Stack(alignment: Alignment.center, children: [
                            Container(width: 238, height: 238, decoration: BoxDecoration(shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: gold.withValues(alpha: .24), blurRadius: 38, spreadRadius: 8)])),
                            Container(width: 218, height: 218, padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(
                                colors: [Color(0xFFFFE6A3), Color(0xFF9A7137), Color(0xFFFFD978), Color(0xFF5A3D1D)],
                                begin: Alignment.topLeft, end: Alignment.bottomRight)),
                              child: ClipOval(child: currentSong.coverUrl != null && currentSong.coverUrl!.isNotEmpty
                                ? Image.network(currentSong.coverUrl!, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF241D13),
                                    child: Center(child: Icon(Icons.mic_rounded, color: gold, size: 86))))
                                : const ColoredBox(color: Color(0xFF241D13),
                                  child: Center(child: Icon(Icons.mic_rounded, color: gold, size: 86)))),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedBuilder(
                                  animation: _equalizerController,
                                  builder: (context, child) => CustomPaint(
                                    size: const Size(244, 244),
                                    painter: _CircularEqualizerPainter(_equalizerController.value),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 30),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(currentSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 7),
                                Text(currentSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xFFC0B7A7), fontSize: 14)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: isFavorite ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
                            onPressed: () => _toggleFavorite(currentSong),
                            icon: Icon(isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              color: isFavorite ? const Color(0xFFE36A65) : gold, size: 28),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        ),
                        child: Slider(
                          value: position.inSeconds.toDouble().clamp(0.0, maxSeconds),
                          max: maxSeconds,
                          activeColor: const Color(0xFFFFD77A),
                          inactiveColor: Colors.white24,
                          onChanged: duration == Duration.zero
                              ? null
                              : (value) => player.seek(Duration(seconds: value.round())),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_formatPlayerTime(position), style: const TextStyle(color: muted, fontSize: 12)),
                            Text(_formatPlayerTime(duration), style: const TextStyle(color: muted, fontSize: 12)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                        IconButton(tooltip: 'پخش تصادفی', onPressed: () async {
                          final enabled = !player.shuffleModeEnabled;
                          await player.setShuffleModeEnabled(enabled);
                          if (mounted) setState(() {});
                        }, icon: Icon(Icons.shuffle_rounded,
                          color: player.shuffleModeEnabled ? const Color(0xFFFFD77A) : gold, size: 27)),
                        IconButton(tooltip: 'آهنگ قبلی', onPressed: _playPreviousSong,
                          icon: const Icon(Icons.skip_previous_rounded, color: gold, size: 36)),
                        StreamBuilder<PlayerState>(stream: player.playerStateStream, initialData: player.playerState,
                          builder: (context, snapshot) {
                            final playing = snapshot.data?.playing ?? false;
                            return Container(decoration: BoxDecoration(shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: gold.withValues(alpha: .28), blurRadius: 24, spreadRadius: 2)]),
                              child: IconButton(tooltip: playing ? 'مکث' : 'پخش', iconSize: 72,
                                onPressed: _togglePlayback,
                                icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                                  color: const Color(0xFFFFD77A))));
                          }),
                        IconButton(tooltip: 'آهنگ بعدی', onPressed: _playNextSong,
                          icon: const Icon(Icons.skip_next_rounded, color: gold, size: 36)),
                        IconButton(tooltip: 'تکرار آهنگ', onPressed: () async {
                          final enabled = player.loopMode != LoopMode.one;
                          await player.setLoopMode(enabled ? LoopMode.one : LoopMode.off);
                          if (mounted) setState(() {});
                        }, icon: Icon(Icons.repeat_one_rounded,
                          color: player.loopMode == LoopMode.one ? const Color(0xFFFFD77A) : gold, size: 27)),
                      ]),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(child: _playerActionButton(
                            icon: Icons.queue_music_rounded,
                            label: 'صف پخش (' + playQueueIds.length.toString() + ')',
                            onTap: _showPlayQueue,
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: _playerActionButton(
                            icon: Icons.equalizer_rounded,
                            label: 'اکولایزر',
                            onTap: _showEqualizer,
                          )),
                        ],
                      ),
                      if (playQueueIds.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Container(decoration: BoxDecoration(color: const Color(0xFF17130E),
                          borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withValues(alpha: .55))),
                          child: Column(children: [
                            Padding(padding: const EdgeInsets.fromLTRB(14, 11, 14, 8),
                              child: Row(children: [
                                const Icon(Icons.queue_music_rounded, color: gold, size: 21),
                                const SizedBox(width: 8),
                                Expanded(child: Text('صف پخش (${playQueueIds.length})',
                                  style: const TextStyle(color: Color(0xFFFFE4A5), fontWeight: FontWeight.bold))),
                              ])),
                            ...playQueueIds.asMap().entries.map((entry) {
                              final queueSong = songs.where((song) => song.id == entry.value).firstOrNull;
                              if (queueSong == null) return const SizedBox.shrink();
                              final isCurrent = entry.key == playQueueIndex;
                              return InkWell(onTap: () => _playQueueAt(entry.key),
                                child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isCurrent ? const Color(0xFF3A2A14).withValues(alpha: .72) : Colors.transparent,
                                    border: Border(top: BorderSide(color: gold.withValues(alpha: .16))),
                                  ),
                                  child: Row(children: [
                                    ClipRRect(borderRadius: BorderRadius.circular(8),
                                      child: queueSong.coverUrl != null && queueSong.coverUrl!.isNotEmpty
                                        ? Image.network(queueSong.coverUrl!, width: 42, height: 42, fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const SizedBox(width: 42, height: 42,
                                            child: Icon(Icons.music_note, color: gold)))
                                        : const SizedBox(width: 42, height: 42, child: Icon(Icons.music_note, color: gold))),
                                    const SizedBox(width: 11),
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(queueSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: isCurrent ? const Color(0xFFFFD77A) : Colors.white,
                                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                                      Text(queueSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: muted, fontSize: 11)),
                                    ])),
                                    if (isCurrent) const Icon(Icons.equalizer_rounded, color: gold, size: 22),
                                  ])));
                            }),
                          ])),
                      ],
                      if (currentSong.hasCrew) ...[
                        const SizedBox(height: 14),
                        _crewCreditsCard(currentSong),
                      ],
                      if (currentSong.lyrics.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _playerActionButton(
                          icon: Icons.lyrics_outlined,
                          label: 'نمایش متن ترانه',
                          onTap: () => _showLyrics(currentSong),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _TrackCommentsSection(song: currentSong),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _crewCreditsCard(Song song) {
    final credits = <MapEntry<String, String>>[
      MapEntry('نوازنده کیبورد', song.keyboardPlayer),
      MapEntry('نوازنده پرکاشن', song.percussionPlayer),
      MapEntry('نوازنده ضرب و تمپو', song.drumsPlayer),
      MapEntry('صدابردار و تنظیم صدا', song.soundEngineer),
    ].where((item) => item.value.trim().isNotEmpty).toList(growable: false);
    if (credits.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF17130D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: gold.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.groups_rounded, color: gold, size: 20),
            SizedBox(width: 8),
            Text('عوامل و نوازندگان', style: TextStyle(
              color: gold, fontWeight: FontWeight.bold, fontSize: 15)),
          ]),
          const SizedBox(height: 10),
          ...credits.map((item) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(item.key,
                  style: const TextStyle(color: muted, fontSize: 12))),
                const SizedBox(width: 12),
                Flexible(child: Text(item.value,
                  textAlign: TextAlign.left,
                  style: const TextStyle(color: Colors.white, fontSize: 13,
                    fontWeight: FontWeight.w600))),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _playerActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          splashColor: gold.withValues(alpha: .18),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFF3B2A16), Color(0xFF17130E), Color(0xFF302111)],
              ),
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: const Color(0xFFD8B66D), width: 1.25),
              boxShadow: [BoxShadow(color: gold.withValues(alpha: .14), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: const Color(0xFFFFD77A), size: 22),
                const SizedBox(width: 12),
                Text(label, style: const TextStyle(color: Color(0xFFFFE4A5), fontSize: 16, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _playQueueAt(int queueIndex) async {
    if (queueIndex < 0 || queueIndex >= playQueueIds.length) return;
    final songId = playQueueIds[queueIndex];
    final songIndex = songs.indexWhere((song) => song.id == songId);
    if (songIndex < 0) return;
    setState(() => playQueueIndex = queueIndex);
    if (hasActiveSong && selectedSong == songIndex) {
      await player.seek(Duration.zero);
      await player.play();
    } else {
      await _toggleSong(songIndex);
    }
  }

  void _addSongToQueue(Song song) {
    if (playQueueIds.contains(song.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('این آهنگ از قبل در صف پخش قرار دارد.')),
      );
      return;
    }
    setState(() {
      if (playQueueIds.isEmpty) {
        playQueueIds.add(song.id);
        playQueueIndex = 0;
      } else {
        playQueueIds.insert((playQueueIndex + 1).clamp(0, playQueueIds.length).toInt(), song.id);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('«${song.title}» به صف پخش اضافه شد.')),
    );
  }

  Future<void> _showPlayQueue() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1812),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refreshSheet) {
          final queuedSongs = playQueueIds
              .map((id) => songs.where((song) => song.id == id).firstOrNull)
              .whereType<Song>()
              .toList();
          return SafeArea(
            child: SizedBox(
              height: 440,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.queue_music_rounded, color: gold),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text('صف پخش (${playQueueIds.length} آهنگ)',
                            style: const TextStyle(color: gold, fontSize: 17, fontWeight: FontWeight.bold)),
                        ),
                        TextButton(
                          onPressed: playQueueIds.isEmpty ? null : () {
                            setState(() {
                              playQueueIds = playQueueIndex < playQueueIds.length
                                  ? playQueueIds.sublist(playQueueIndex)
                                  : <String>[];
                              playQueueIndex = 0;
                            });
                            refreshSheet(() {});
                          },
                          child: const Text('پاک‌کردن آهنگ‌های بعدی'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 1),
                  if (queuedSongs.isEmpty)
                    const Expanded(child: Center(child: Text('صف پخش خالی است.', style: TextStyle(color: muted))))
                  else
                    Expanded(
                      child: ReorderableListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: queuedSongs.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            final currentId = playQueueIds.isNotEmpty && playQueueIndex < playQueueIds.length
                                ? playQueueIds[playQueueIndex] : null;
                            if (newIndex > oldIndex) newIndex--;
                            final moved = playQueueIds.removeAt(oldIndex);
                            playQueueIds.insert(newIndex, moved);
                            if (currentId != null) playQueueIndex = playQueueIds.indexOf(currentId).clamp(0, playQueueIds.length - 1).toInt();
                          });
                          refreshSheet(() {});
                        },
                        itemBuilder: (context, index) {
                          final song = queuedSongs[index];
                          final isCurrent = playQueueIds.indexOf(song.id) == playQueueIndex;
                          return ListTile(
                            key: ValueKey('queue-${song.id}'),
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF3A2D1C),
                              backgroundImage: song.coverUrl != null && song.coverUrl!.isNotEmpty
                                  ? NetworkImage(song.coverUrl!) : null,
                              child: song.coverUrl == null || song.coverUrl!.isEmpty
                                  ? const Icon(Icons.music_note, color: gold) : null,
                            ),
                            title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: isCurrent ? gold : Colors.white, fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                            subtitle: Text(isCurrent ? 'در حال پخش' : song.subtitle,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 11)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'حذف از صف',
                                  onPressed: () async {
                                    final removedIndex = playQueueIds.indexOf(song.id);
                                    final wasCurrent = removedIndex == playQueueIndex;
                                    setState(() {
                                      playQueueIds.remove(song.id);
                                      if (playQueueIds.isEmpty) {
                                        playQueueIndex = 0;
                                      } else if (removedIndex < playQueueIndex) {
                                        playQueueIndex--;
                                      } else if (wasCurrent) {
                                        playQueueIndex = playQueueIndex.clamp(0, playQueueIds.length - 1).toInt();
                                      }
                                    });
                                    refreshSheet(() {});
                                    if (wasCurrent) {
                                      if (playQueueIds.isEmpty) {
                                        await player.pause();
                                        if (mounted) setState(() => hasActiveSong = false);
                                      } else {
                                        await _playQueueAt(playQueueIndex);
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.remove_circle_outline, color: Colors.white54),
                                ),
                                const Icon(Icons.drag_handle, color: muted),
                              ],
                            ),
                            onTap: () async {
                              final queueIndex = playQueueIds.indexOf(song.id);
                              await _playQueueAt(queueIndex);
                              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                            },
                          );
                        },
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          if (mounted) {
                            setState(() {
                              selectedTab = 1;
                              showFavoritesOnly = false;
                              showHistoryOnly = false;
                              showPlaylistsOnly = false;
                              selectedCategoryId = null;
                              searchQuery = '';
                            });
                          }
                        },
                        icon: const Icon(Icons.add, color: gold),
                        label: const Text('افزودن آهنگ از کتابخانه', style: TextStyle(color: gold)),
                        style: OutlinedButton.styleFrom(side: BorderSide(color: gold.withValues(alpha: .5))),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _playNextSong() async {
    if (!hasActiveSong) return;
    if (playQueueIds.isEmpty) {
      if (songs.isEmpty || selectedSong + 1 >= songs.length) return;
      await _toggleSong(selectedSong + 1);
      return;
    }
    if (playQueueIndex + 1 < playQueueIds.length) {
      await _playQueueAt(playQueueIndex + 1);
    }
  }

  Future<void> _playPreviousSong() async {
    if (!hasActiveSong) return;
    if (player.position > const Duration(seconds: 3)) {
      await player.seek(Duration.zero);
      return;
    }
    if (playQueueIndex > 0) await _playQueueAt(playQueueIndex - 1);
  }

  Future<void> _stopMiniPlayer() async {
    await player.pause();
    await player.seek(Duration.zero);
  }

  Future<void> _closeMiniPlayer() async {
    await avayeKavirAudioHandler.stop();
    if (mounted) setState(() => hasActiveSong = false);
  }

  Widget _buildMiniPlayer() {
    final currentSong = songs.isNotEmpty && selectedSong < songs.length
        ? songs[selectedSong]
        : null;
    if (currentSong == null) return const SizedBox.shrink();

    return Material(
      color: const Color(0xFF17140F),
      child: InkWell(
        onTap: _showFullPlayer,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: gold.withValues(alpha: .55))),
            gradient: const LinearGradient(
              colors: [Color(0xFF282015), Color(0xFF111111)],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(
                      width: 43,
                      height: 43,
                      child: currentSong.coverUrl != null && currentSong.coverUrl!.isNotEmpty
                          ? Image.network(currentSong.coverUrl!, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const ColoredBox(
                                color: Color(0xFF302719),
                                child: Icon(Icons.music_note, color: gold),
                              ))
                          : const ColoredBox(
                              color: Color(0xFF302719),
                              child: Icon(Icons.music_note, color: gold),
                            ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(currentSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 3),
                        Text(currentSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 10)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'آهنگ قبلی',
                    visualDensity: VisualDensity.compact,
                    onPressed: _playPreviousSong,
                    icon: const Icon(Icons.skip_previous_rounded, color: gold, size: 25),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    initialData: player.playerState,
                    builder: (context, snapshot) {
                      final playing = snapshot.data?.playing ?? false;
                      return IconButton(
                        tooltip: playing ? 'مکث' : 'ادامه پخش',
                        visualDensity: VisualDensity.compact,
                        onPressed: _togglePlayback,
                        icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                          color: gold, size: 31),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'آهنگ بعدی',
                    visualDensity: VisualDensity.compact,
                    onPressed: _playNextSong,
                    icon: const Icon(Icons.skip_next_rounded, color: gold, size: 25),
                  ),
                  IconButton(
                    tooltip: 'توقف آهنگ',
                    visualDensity: VisualDensity.compact,
                    onPressed: _stopMiniPlayer,
                    icon: const Icon(Icons.stop_circle_outlined, color: Colors.white70, size: 23),
                  ),
                  IconButton(
                    tooltip: 'بستن و قطع پخش',
                    visualDensity: VisualDensity.compact,
                    onPressed: _closeMiniPlayer,
                    icon: const Icon(Icons.close, color: Colors.redAccent, size: 22),
                  ),
                ],
              ),
              StreamBuilder<Duration>(
                stream: player.positionStream,
                initialData: player.position,
                builder: (context, snapshot) {
                  final duration = player.duration ?? Duration.zero;
                  final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
                  final value = (snapshot.data ?? Duration.zero).inMilliseconds.toDouble().clamp(0.0, max);
                  return SizedBox(
                    height: 3,
                    child: LinearProgressIndicator(
                      value: duration.inMilliseconds > 0 ? value / max : 0,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(gold),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLyrics(Song song) async {
    final lyrics = song.lyrics.trim();
    if (lyrics.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surface,
        title: Text('متن ترانه | ${song.title}', style: const TextStyle(color: gold, fontSize: 17)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(lyrics, textAlign: TextAlign.center, style: const TextStyle(height: 2, fontSize: 15)),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))],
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
      const AccountManagerScreen(),
      const GeneralSettingsScreen(),
      _aboutPage(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop || _isExitDialogOpen) return;
          _isExitDialogOpen = true;
          showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              backgroundColor: const Color(0xFF242019),
              title: const Text('خروج از آوای کویر', style: TextStyle(color: Colors.white)),
              content: const Text('آیا می‌خواهید از برنامه خارج شوید؟', style: TextStyle(color: Colors.white70)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('ادامه استفاده'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('خروج', style: TextStyle(color: gold)),
                ),
              ],
            ),
          ).then((shouldExit) {
            _isExitDialogOpen = false;
            if (shouldExit == true) {
              player.pause();
              SystemNavigator.pop();
            }
          });
        },
        child: Scaffold(
        appBar: UserAuthService.instance.currentUser == null ? null : AppBar(
          backgroundColor: const Color(0xFF171717),
          foregroundColor: gold,
          elevation: 0,
          title: const SizedBox.shrink(),
          actions: [
            IconButton(
              tooltip: 'فعال‌سازی اعلان‌ها',
              onPressed: _enableHomeNotifications,
              icon: const Icon(Icons.notifications_none_rounded, color: gold),
            ),
            IconButton(
              tooltip: 'جستجوی آهنگ‌ها',
              onPressed: () => setState(() => selectedTab = 1),
              icon: const Icon(Icons.search, color: gold),
            ),
          ],
        ),
        drawer: UserAuthService.instance.currentUser == null ? null : Drawer(
          width: 318,
          backgroundColor: const Color(0xFF090909),
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8A642D), Color(0xFF342411), Color(0xFF090909)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    border: Border(bottom: BorderSide(color: const Color(0xFFFFD978).withValues(alpha: .75), width: 1.2)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 86,
                        height: 86,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black,
                          border: Border.all(color: gold, width: 1.5),
                          boxShadow: [BoxShadow(color: gold.withValues(alpha: .32), blurRadius: 24, spreadRadius: 2)],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/avaye_kavir_logo.jpg',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.graphic_eq, color: gold, size: 48),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text('آوای کویر', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 5),
                      const Text('موسیقی، هنر و لحظه‌های ماندگار', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
                    children: [
                      if (homeCategories.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(10, 0, 10, 8),
                          child: Text('دسته‌بندی‌ها', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                        ),
                        ...homeCategories.map((category) => ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                          leading: Container(
                            width: 46,
                            height: 46,
                            padding: const EdgeInsets.all(1.2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(13),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFE6A3), Color(0xFFB78335), Color(0xFF493016)],
                              ),
                              boxShadow: [
                                BoxShadow(color: gold.withValues(alpha: .16), blurRadius: 10, spreadRadius: 1),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: (category['image_url'] ?? '').toString().isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: category['image_url'].toString(),
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(colors: [Color(0xFF302313), Color(0xFF15110B)]),
                                      ),
                                      child: Icon(Icons.graphic_eq_rounded, color: Color(0xFFFFD978), size: 25),
                                    ),
                                  )
                                : const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(colors: [Color(0xFF302313), Color(0xFF15110B)]),
                                    ),
                                    child: Icon(Icons.graphic_eq_rounded, color: Color(0xFFFFD978), size: 25),
                                  ),
                            ),
                          ),
                          title: Text((category['name'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontSize: 13)),
                          onTap: () {
                            setState(() {
                              selectedCategoryId = (category['id'] ?? '').toString();
                              selectedTab = 1;
                              showFavoritesOnly = false;
                              showHistoryOnly = false;
                              showPlaylistsOnly = false;
                            });
                            Navigator.of(context).pop();
                          },
                        )),
                        const Divider(color: Colors.white12),
                      ],
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 0, 10, 10),
                        child: Text('منوی اصلی', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      _drawerItem(context, icon: Icons.home_rounded, title: 'صفحه اصلی', index: 0),
                      _drawerItem(context, icon: Icons.library_music_rounded, title: 'آهنگ‌ها', index: 1),
                      _drawerItem(context, icon: Icons.video_library_rounded, title: 'موزیک‌ویدئوها', index: 2),
                      const SizedBox(height: 14),
                      const Divider(color: Colors.white12),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Text('حساب کاربری و خدمات', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      _drawerItem(context, icon: Icons.person_rounded, title: 'حساب کاربری', index: 4),
                      _drawerItem(context, icon: Icons.event_available_rounded, title: 'رزرو مراسم', index: 3),
                      _drawerItem(context, icon: Icons.settings_outlined, title: 'تنظیمات عمومی', index: 6),
                      _drawerItem(context, icon: Icons.admin_panel_settings_outlined, title: 'پنل مدیریت آوای کویر', index: 5),
                      _drawerItem(context, icon: Icons.info_outline_rounded, title: 'درباره آوای کویر', index: 7),
                      const SizedBox(height: 8),
                      const Divider(color: Colors.white12),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Text('امکانات', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.system_update_alt_rounded, color: gold),
                        title: const Text('بررسی و دریافت به‌روزرسانی', style: TextStyle(color: Colors.white, fontSize: 13)),
                        subtitle: Text('نسخه فعلی: $appVersion', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                        onTap: () {
                          Navigator.of(context).pop();
                          _openAppUpdates();
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.refresh_rounded, color: gold),
                        title: const Text('به‌روزرسانی فهرست آهنگ‌ها', style: TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () {
                          Navigator.of(context).pop();
                          _refreshHome();
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.exit_to_app_rounded, color: gold),
                        title: const Text('خروج از برنامه', style: TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () {
                          Navigator.of(context).pop();
                          showDialog<void>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              backgroundColor: const Color(0xFF242019),
                              title: const Text('خروج از آوای کویر', style: TextStyle(color: Colors.white)),
                              content: const Text('آیا می‌خواهید از برنامه خارج شوید؟', style: TextStyle(color: Colors.white70)),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(dialogContext).pop(),
                                  child: const Text('ادامه استفاده'),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Navigator.of(dialogContext).pop();
                                    player.pause();
                                    SystemNavigator.pop();
                                  },
                                  child: const Text('خروج', style: TextStyle(color: gold)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.music_note, color: gold, size: 17),
                      const SizedBox(width: 7),
                      Text('آوای کویر', style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          child: UserAuthService.instance.currentUser == null
              ? _profilePage()
              : IndexedStack(index: selectedTab, children: pages),
        ),
        bottomNavigationBar: UserAuthService.instance.currentUser == null ? null : Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasActiveSong) _buildMiniPlayer(),
            Container(
              decoration: const BoxDecoration(
                color: Color(0xFF171717),
                border: Border(top: BorderSide(color: Color(0xFF4A3820), width: 0.8)),
              ),
              padding: const EdgeInsets.fromLTRB(5, 7, 5, 5),
              child: SafeArea(
                top: false,
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    _bottomNavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'خانه', index: 0),
                    _bottomNavItem(icon: Icons.library_music_outlined, activeIcon: Icons.library_music_rounded, label: 'آهنگ‌ها', index: 1),
                    _bottomNavItem(icon: Icons.video_library_outlined, activeIcon: Icons.video_library_rounded, label: 'ویدئو', index: 2),
                    _bottomNavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'حساب کاربری', index: 4),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _bottomNavItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
  }) {
    final selected = selectedTab == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            selectedTab = index;
            if (index == 1) {
              showPlaylistsOnly = false;
              showFavoritesOnly = false;
              showHistoryOnly = false;
              showDownloadedOnly = false;
              selectedCategoryId = null;
              searchQuery = '';
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  width: selected ? 48 : 42,
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    gradient: selected
                        ? const LinearGradient(
                            colors: [Color(0xFFE7C47A), Color(0xFFB88736)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          )
                        : null,
                    color: selected ? null : Colors.transparent,
                    border: selected
                        ? Border.all(color: const Color(0xFFFFE2A0), width: 0.8)
                        : null,
                  ),
                  child: Icon(
                    selected ? activeIcon : icon,
                    size: 23,
                    color: selected ? const Color(0xFF21170A) : const Color(0xFFE6E0D6),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? const Color(0xFFE7C47A) : Colors.white70,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _drawerItem(BuildContext context, {required IconData icon, required String title, required int index}) => Container(
    margin: const EdgeInsets.only(bottom: 7),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: selectedTab == index
          ? const LinearGradient(colors: [Color(0xFF6D4D20), Color(0xFF2C1F10)])
          : null,
      color: selectedTab == index ? null : const Color(0xFF12100D),
      border: Border.all(
        color: selectedTab == index ? const Color(0xFFFFD978) : const Color(0xFF8A6A39).withValues(alpha: .28),
      ),
    ),
    child: ListTile(
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
      leading: Icon(icon, color: selectedTab == index ? const Color(0xFFFFE3A0) : const Color(0xFFC49A55), size: 23),
      title: Text(
        title,
        style: TextStyle(
          color: selectedTab == index ? gold : Colors.white,
          fontSize: 14,
          fontWeight: selectedTab == index ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      trailing: Icon(Icons.chevron_left_rounded, color: selectedTab == index ? const Color(0xFFFFE3A0) : const Color(0xFF80663D), size: 20),
      onTap: () {
        Navigator.of(context).pop();
        setState(() => selectedTab = index);
      },
    ),
  );

  Future<void> _enableHomeNotifications() async {
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await FirebaseMessaging.instance.subscribeToTopic('avaye-kavir-new-releases');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اعلان‌های آوای کویر برای این دستگاه فعال شد.')),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اجازه اعلان‌ها از تنظیمات گوشی فعال نشده است.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فعال‌سازی اعلان‌ها انجام نشد؛ دوباره تلاش کنید.')),
      );
    }
  }

  Widget _homeLibraryShortcut({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: gold, size: 20),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFFFE2A0),
        side: BorderSide(color: gold.withValues(alpha: .65)),
        backgroundColor: const Color(0xFF17120B).withValues(alpha: .88),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  void _openLibraryShortcut({
    bool playlists = false,
    bool favorites = false,
    bool history = false,
    bool downloads = false,
  }) {
    setState(() {
      selectedTab = 1;
      showPlaylistsOnly = playlists;
      showFavoritesOnly = favorites;
      showHistoryOnly = history;
      showDownloadedOnly = downloads;
      if (!playlists) searchQuery = '';
    });
    if (playlists) _loadPlaylists();
    if (history) _loadPlayHistory();
  }

  Widget _homePage() => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: SvgPicture.asset(
          'assets/images/avaye_kavir_bronze_gold_background.svg',
          fit: BoxFit.cover,
        ),
      ),
      Container(color: Colors.black.withValues(alpha: .24)),
      RefreshIndicator(
        onRefresh: _refreshHome,
        color: gold,
        backgroundColor: surface,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(17, 14, 17, 128),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Center(
                child: Image.asset(
                  'assets/images/avaye_kavir_gold_title.png',
                  height: 104,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            if (homeBanners.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  height: 190,
                  decoration: BoxDecoration(
                    border: Border.all(color: gold.withValues(alpha: .65), width: 1.1),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .12), blurRadius: 18)],
                  ),
                  child: PageView.builder(
                    controller: bannerPageController,
                    itemCount: homeBanners.length,
                    onPageChanged: (index) {
                      setState(() => currentBannerIndex = index);
                      _scheduleNextBanner();
                    },
                    itemBuilder: (context, index) {
                      final banner = homeBanners[index];
                      final imageUrl = (banner['image_url'] ?? '').toString();
                      return InkWell(
                        onTap: () => _openBannerLink(banner),
                        child: imageUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                fadeInDuration: Duration.zero,
                                placeholder: (_, __) => const ColoredBox(color: Color(0xFF302719)),
                                errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF302719)),
                              )
                            : const ColoredBox(color: Color(0xFF302719)),
                      );
                    },
                  ),
                ),
              ),
              if (homeBanners.length > 1) ...[
                const SizedBox(height: 9),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(homeBanners.length, (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: currentBannerIndex == index ? 20 : 6,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: currentBannerIndex == index ? gold : gold.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  )),
                ),
              ],
              const SizedBox(height: 12),
            ],
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.queue_music_rounded,
                        label: 'پلی‌لیست‌های من',
                        onTap: () => _openLibraryShortcut(playlists: true),
                      )),
                      const SizedBox(width: 9),
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.favorite_rounded,
                        label: 'آهنگ‌های لایک‌شده',
                        onTap: () => _openLibraryShortcut(favorites: true),
                      )),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.history_rounded,
                        label: 'اخیراً شنیده‌شده',
                        onTap: () => _openLibraryShortcut(history: true),
                      )),
                      const SizedBox(width: 9),
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.download_done_rounded,
                        label: 'آهنگ‌های دانلودشده',
                        onTap: () => _openLibraryShortcut(downloads: true),
                      )),
                    ],
                  ),
                ],
              ),
            ),
            if (songs.isNotEmpty) ...[
              _sectionTitle('انتخاب ویژه امروز', 'پخش آهنگ', () {
                final day = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
                _openSong(day % songs.length);
              }),
              const SizedBox(height: 9),
              _homeFeaturedCard(),
              const SizedBox(height: 24),
            ],
            if (homeCategories.isNotEmpty) ...[
              _sectionTitle('دسته‌بندی موسیقی', 'همه آهنگ‌ها', () => setState(() => selectedTab = 1)),
              const SizedBox(height: 11),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: homeCategories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final category = homeCategories[index];
                    final name = (category['name'] ?? '').toString();
                    final image = (category['image_url'] ?? '').toString();
                    return InkWell(
                      onTap: () => setState(() {
                        selectedCategoryId = (category['id'] ?? '').toString();
                        selectedTab = 1;
                      }),
                      borderRadius: BorderRadius.circular(17),
                      child: Container(
                        width: 104,
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(17),
                          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF49351D), Color(0xFF17120B)]),
                          border: Border.all(color: gold.withValues(alpha: .52)),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: image.isNotEmpty
                                      ? CachedNetworkImage(imageUrl: image, fit: BoxFit.cover, errorWidget: (_, __, ___) => _homeSongPlaceholder())
                                      : _homeSongPlaceholder(),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFE7B2), fontSize: 11, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
            ],
            _sectionTitle('تازه‌ترین آهنگ‌ها', 'مشاهده همه', () => setState(() => selectedTab = 1)),
            const SizedBox(height: 10),
            if (isLoadingCatalog)
              const Padding(padding: EdgeInsets.all(22), child: Center(child: CircularProgressIndicator(color: gold)))
            else if (songs.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF211B13), borderRadius: BorderRadius.circular(17), border: Border.all(color: gold.withValues(alpha: .25))),
                child: const Text('هنوز آهنگی منتشر نشده است.', style: TextStyle(color: muted), textAlign: TextAlign.center),
              )
            else
              SizedBox(
                height: 190,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: songs.length < 8 ? songs.length : 8,
                  separatorBuilder: (_, __) => const SizedBox(width: 11),
                  itemBuilder: (context, index) => _homeSongCard(songs[index]),
                ),
              ),
            const SizedBox(height: 24),
            _sectionTitle('تازه‌ترین ویدئوها', 'مشاهده همه', () => setState(() => selectedTab = 2)),
            const SizedBox(height: 10),
            if (_homeVideosLoading)
              const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: gold)))
            else if (_homeVideos.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF211B13), borderRadius: BorderRadius.circular(17), border: Border.all(color: gold.withValues(alpha: .25))),
                child: const Text('هنوز ویدئویی منتشر نشده است.', style: TextStyle(color: muted), textAlign: TextAlign.center),
              )
            else
              SizedBox(
                height: 285,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _homeVideos.length < 6 ? _homeVideos.length : 6,
                  separatorBuilder: (_, __) => const SizedBox(width: 11),
                  itemBuilder: (context, index) => _homeVideoCard(_homeVideos[index]),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _homeVideoCard(MusicVideo video) => InkWell(
    onTap: () => setState(() => selectedTab = 2),
    borderRadius: BorderRadius.circular(16),
    child: Container(
      width: 150,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: gold.withValues(alpha: .28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: video.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF302719)),
                  )
                else
                  const ColoredBox(color: Color(0xFF302719)),
                const Center(
                  child: CircleAvatar(
                    backgroundColor: gold,
                    foregroundColor: Colors.black,
                    child: Icon(Icons.play_arrow_rounded, size: 27),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
            child: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.4)),
          ),
        ],
      ),
    ),
  );

  Widget _homeFeaturedCard() {
    final dayNumber = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
    final featured = songs[dayNumber % songs.length];
    final songIndex = songs.indexWhere((item) => item.id == featured.id);
    return InkWell(
      onTap: songIndex < 0 ? null : () => _openSong(songIndex),
      borderRadius: BorderRadius.circular(19),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: const Color(0xFF211B13).withValues(alpha: .96),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: gold.withValues(alpha: .42)),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: 66,
                height: 66,
                child: featured.coverUrl != null && featured.coverUrl!.isNotEmpty
                    ? Image.network(featured.coverUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _homeSongPlaceholder())
                    : _homeSongPlaceholder(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('آهنگ منتخب امروز', style: TextStyle(color: gold, fontSize: 10, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(featured.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(featured.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 10)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: gold, shape: BoxShape.circle),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 25),
            ),
          ],
        ),
      ),
    );
  }

  Widget _homeSongCard(Song song) {
    final songIndex = songs.indexWhere((item) => item.id == song.id);
    return InkWell(
      onTap: songIndex < 0 ? null : () => _openSong(songIndex),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 148,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: gold.withValues(alpha: .20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: double.infinity,
                height: 126,
                child: song.coverUrl != null && song.coverUrl!.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: song.coverUrl!,
                        fit: BoxFit.cover,
                        fadeInDuration: Duration.zero,
                        placeholder: (_, __) => _homeSongPlaceholder(),
                        errorWidget: (_, __, ___) => _homeSongPlaceholder(),
                      )
                    : _homeSongPlaceholder(),
              ),
            ),
            const SizedBox(height: 9),
            Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text(song.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _homeSongPlaceholder() => Container(
    color: const Color(0xFF3A2D1C),
    child: const Center(child: Icon(Icons.music_note_rounded, color: gold, size: 42)),
  );

  Widget _homeMenuTile(IconData icon, String title, VoidCallback onTap) =>
      Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(23),
          splashColor: gold.withValues(alpha: .16),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF302314), Color(0xFF17130E), Color(0xFF241A0D)],
              ),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: const Color(0xFFD8B66D), width: 1.35),
              boxShadow: [
                BoxShadow(color: gold.withValues(alpha: .20), blurRadius: 15, spreadRadius: 1, offset: const Offset(0, 5)),
                const BoxShadow(color: Colors.black54, blurRadius: 7, offset: Offset(0, 4)),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFE6A0), Color(0xFFC28B32), Color(0xFF8C5D1C)],
                    ),
                    border: Border.all(color: const Color(0xFFFFE7A5), width: 1),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .28), blurRadius: 10)],
                  ),
                  child: Icon(icon, color: const Color(0xFF211608), size: 23),
                ),
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(title, textAlign: TextAlign.center, maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFFFE7B2), fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _homeQuickCard(IconData icon, String title, String subtitle, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: .24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: gold, size: 28),
              const SizedBox(height: 13),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 5),
              Text(subtitle, style: const TextStyle(color: muted, fontSize: 11)),
            ],
          ),
        ),
      );

  Widget _categoryChoiceCard({
    required String title,
    required String imageUrl,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 88,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF3B2B17) : surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? gold : Colors.white12, width: selected ? 1.4 : 1),
          ),
          child: Column(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: double.infinity,
                  child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(imageUrl: imageUrl, fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const Icon(Icons.category, color: gold, size: 28))
                    : const Icon(Icons.library_music, color: gold, size: 28),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: selected ? gold : Colors.white, fontSize: 11)),
          ]),
        ),
      ),
    );
  }

  Widget _songsPage() {
    final query = searchQuery.trim().toLowerCase();
    final filteredSongs = songs.where((song) {
      final matchesQuery = song.title.toLowerCase().contains(query) ||
          song.subtitle.toLowerCase().contains(query);
      final matchesFavorite = !showFavoritesOnly || favoriteSongIds.contains(song.id);
      final matchesHistory = !showHistoryOnly || playHistoryIds.contains(song.id);
      final matchesDownloaded = !showDownloadedOnly || downloadedSongIds.contains(song.id);
      final matchesCategory = selectedCategoryId == null || song.categoryId == selectedCategoryId;
      return matchesQuery && matchesFavorite && matchesHistory && matchesDownloaded && matchesCategory;
    }).toList();
    if (showHistoryOnly) {
      filteredSongs.sort((a, b) => playHistoryIds.indexOf(a.id).compareTo(playHistoryIds.indexOf(b.id)));
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 4),
        if (homeCategories.isNotEmpty) ...[
          SizedBox(
            height: 104,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _categoryChoiceCard(title: 'همه', imageUrl: '', selected: selectedCategoryId == null,
                  onTap: () => setState(() => selectedCategoryId = null)),
                ...homeCategories.map((category) => _categoryChoiceCard(
                  title: (category['name'] ?? '').toString(),
                  imageUrl: (category['image_url'] ?? '').toString(),
                  selected: selectedCategoryId == (category['id'] ?? '').toString(),
                  onTap: () => setState(() => selectedCategoryId = (category['id'] ?? '').toString()),
                )),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (showPlaylistsOnly) ...[
          const SizedBox(height: 12),
          if (UserAuthService.instance.currentUser == null)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: gold.withValues(alpha: .30)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.lock_outline_rounded, color: gold, size: 38),
                  const SizedBox(height: 10),
                  const Text('ورود به حساب کاربری لازم است', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 7),
                  const Text(
                    'برای ساخت و مشاهده پلی‌لیست‌های شخصی، ابتدا وارد حساب شوید یا ثبت‌نام کنید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, height: 1.6),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => setState(() => selectedTab = 4),
                    icon: const Icon(Icons.person_outline),
                    label: const Text('ورود / ثبت‌نام'),
                    style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
                  ),
                ],
              ),
            )
          else ...[
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _createPlaylist,
                icon: const Icon(Icons.add),
                label: const Text('ساخت پلی‌لیست'),
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
              ),
            ),
            const SizedBox(height: 8),
            if (playlists.isEmpty)
              const Text('هنوز پلی‌لیستی نساخته‌اید.', style: TextStyle(color: muted))
            else
            ...playlists.map((playlist) {
              final ids = List<String>.from(playlist['song_ids'] ?? const []);
              final playlistSongs = songs.where((song) => ids.contains(song.id)).toList();
              return Card(
                color: surface,
                child: ExpansionTile(
                  leading: const Icon(Icons.queue_music, color: gold),
                  title: Text(playlist['name'].toString()),
                  subtitle: Text('${playlistSongs.length} آهنگ'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'تغییر نام پلی‌لیست',
                        icon: const Icon(Icons.edit_outlined, color: gold),
                        onPressed: () => _renamePlaylist(playlist),
                      ),
                      IconButton(
                        tooltip: 'حذف پلی‌لیست',
                        icon: const Icon(Icons.delete_outline, color: muted),
                        onPressed: () => _deletePlaylist(playlist['id'].toString()),
                      ),
                    ],
                  ),
                  children: playlistSongs.isEmpty
                      ? [const ListTile(title: Text('هنوز آهنگی به این پلی‌لیست اضافه نشده است.', style: TextStyle(color: muted)))]
                      : playlistSongs.map((song) => ListTile(
                          title: Text(song.title),
                          subtitle: Text(song.subtitle),
                          trailing: IconButton(
                            tooltip: 'حذف از پلی‌لیست',
                            icon: const Icon(Icons.remove_circle_outline, color: muted),
                            onPressed: () async {
                              setState(() {
                                ids.remove(song.id);
                                playlist['song_ids'] = ids;
                              });
                              await _savePlaylists();
                            },
                          ),
                          onTap: () => _openSong(songs.indexOf(song)),
                        )).toList(),
                ),
              );
            }),
          ],
        ],
        const SizedBox(height: 14),
        const SizedBox(height: 12),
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
          alignment: Alignment.centerRight,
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
          Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              showHistoryOnly ? 'هنوز آهنگی پخش نکرده‌اید.' : showFavoritesOnly ? 'هنوز آهنگی به علاقه‌مندی‌ها اضافه نکرده‌اید.' : showDownloadedOnly ? 'هنوز آهنگی دانلود نکرده‌اید.' : 'نتیجه‌ای برای جستجوی شما پیدا نشد.',
              style: const TextStyle(color: muted),
              textAlign: TextAlign.center,
            ),
          ))
        else
          ...filteredSongs.map((song) => _songTile(song, songs.indexOf(song))),
      ],
    );
  }

  Widget _aboutPage() {
    const members = [
      ('محمد صادق ناجی', 'نوازنده کیبورد', Icons.piano_rounded),
      ('میلاد اولیایی', 'خواننده', Icons.mic_rounded),
      ('علی اصغر خاکزاد', 'نوازنده پرکاشن', Icons.music_note_rounded),
      ('مهدی توکل', 'نوازنده ضرب و تمپو', Icons.album_rounded),
      ('محسن فتاحی', 'صدابردار و تنظیم صدا', Icons.graphic_eq_rounded),
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF21180D), Color(0xFF090909), Color(0xFF090909)],
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 36),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: gold.withValues(alpha: .55)),
              gradient: const LinearGradient(
                colors: [Color(0xFF59401F), Color(0xFF21180D), Color(0xFF100D09)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Column(
              children: [
                Image.asset('assets/images/avaye_kavir_logo.jpg', width: 92, height: 92, fit: BoxFit.contain),
                const SizedBox(height: 14),
                const Text('درباره آوای کویر', style: TextStyle(color: Color(0xFFFFD978), fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                const Text(
                  'آوای کویر، همراهی هنر و موسیقی؛ برای ساختن لحظه‌هایی ماندگار و خاطره‌انگیز.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.9, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Align(
            alignment: Alignment.centerRight,
            child: Text('اعضای گروه', style: TextStyle(color: Color(0xFFFFD978), fontSize: 19, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 12),
          ...members.map((member) => Container(
            margin: const EdgeInsets.only(bottom: 11),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
            decoration: BoxDecoration(
              color: const Color(0xFF17130D),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: const Color(0xFF9B7138).withValues(alpha: .55)),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF3A2A16),
                    border: Border.all(color: gold.withValues(alpha: .7)),
                  ),
                  child: Icon(member.$3, color: gold, size: 23),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(member.$1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                      const SizedBox(height: 5),
                      Text(member.$2, style: const TextStyle(color: Color(0xFFD8B878), fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          )),
          const SizedBox(height: 10),
          const Text('آوای کویر؛ صدایی از دل کویر، برای دل‌ها', textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFD5B16C), fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _videosPage() => const VideoLibraryScreen();

  Widget _bookingPage() => const BookingScreen();

  Widget _profilePage() => UserAccountScreen(
    onOpenLibrary: (section) {
      setState(() {
        selectedTab = 1;
        selectedCategoryId = null;
        showFavoritesOnly = section == 'favorites';
        showPlaylistsOnly = section == 'playlists';
        showHistoryOnly = section == 'history';
        searchQuery = '';
      });
      if (section == 'favorites') _loadFavorites();
      if (section == 'playlists') _loadPlaylists();
      if (section == 'history') _loadPlayHistory();
    },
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

  Future<void> _shareSong(Song song) async {
    final text = '🎵 ${song.title}\n${song.subtitle}\n\nشنیدن آهنگ در آوای کویر:\n${song.audioUrl}\n\nhttps://avakv.ir';
    try {
      await Share.share(text, subject: 'آهنگ ${song.title} - آوای کویر');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اشتراک‌گذاری آهنگ انجام نشد.')),
      );
    }
  }

  Widget _songTile(Song song, int index) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .045)),
    ),
    child: Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openSong(index),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A2D1C),
                  borderRadius: BorderRadius.circular(13),
                ),
                clipBehavior: Clip.antiAlias,
                child: song.coverUrl != null && song.coverUrl!.isNotEmpty
                    ? Image.network(
                        song.coverUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(Icons.music_note, color: gold, size: 28),
                      )
                    : const Icon(Icons.music_note, color: gold, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      song.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                    if (song.duration.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        song.duration,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: muted, fontSize: 10),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Divider(height: 1, color: Color(0xFF35302A)),
        const SizedBox(height: 3),
        Row(
          textDirection: TextDirection.rtl,
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: isPlaying && selectedSong == index ? 'توقف' : 'پخش آهنگ',
              onPressed: () => _openSong(index),
              icon: Icon(
                isPlaying && selectedSong == index ? Icons.pause_circle_filled : Icons.play_circle_fill,
                color: gold,
                size: 30,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: downloadedSongIds.contains(song.id) ? 'ذخیره‌شده برای پخش آفلاین' : 'دانلود برای پخش آفلاین',
              onPressed: downloadedSongIds.contains(song.id) || downloadingSongIds.contains(song.id)
                  ? null
                  : () => _downloadSong(song),
              icon: downloadingSongIds.contains(song.id)
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: gold))
                  : Icon(
                      downloadedSongIds.contains(song.id) ? Icons.download_done : Icons.download_outlined,
                      color: downloadedSongIds.contains(song.id) ? gold : muted,
                    ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: favoriteSongIds.contains(song.id) ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
              onPressed: () => _toggleFavorite(song),
              icon: Icon(
                favoriteSongIds.contains(song.id) ? Icons.favorite : Icons.favorite_border,
                color: favoriteSongIds.contains(song.id) ? gold : muted,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'اشتراک‌گذاری آهنگ',
              onPressed: () => _shareSong(song),
              icon: const Icon(Icons.share_outlined, color: muted),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'افزودن به صف پخش',
              onPressed: () => _addSongToQueue(song),
              icon: const Icon(Icons.add_to_queue_rounded, color: gold),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'افزودن به پلی‌لیست',
              onPressed: () => _addSongToPlaylist(song),
              icon: const Icon(Icons.playlist_add, color: gold),
            ),
          ],
        ),
      ],
    ),
  );

}

class _TrackCommentsSection extends StatefulWidget {
  const _TrackCommentsSection({required this.song});

  final Song song;

  @override
  State<_TrackCommentsSection> createState() => _TrackCommentsSectionState();
}

class _TrackCommentsSectionState extends State<_TrackCommentsSection> {
  static const String _endpoint = 'https://avakv.ir/wp-json/avaye-kavir/v1/comments';
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void didUpdateWidget(covariant _TrackCommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) _loadComments();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final trackId = int.tryParse(widget.song.id);
      if (trackId == null) throw Exception('شناسه آهنگ معتبر نیست.');
      final response = await http.get(
        Uri.parse(_endpoint).replace(queryParameters: {'track_id': '$trackId'}),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200) {
        final message = decoded is Map ? (decoded['message'] ?? '').toString() : '';
        throw Exception(message.isNotEmpty ? message : 'دریافت نظرها انجام نشد.');
      }
      final items = decoded is Map && decoded['comments'] is List
          ? decoded['comments'] as List
          : const [];
      if (!mounted) return;
      setState(() {
        _comments = items.whereType<Map>().map((item) =>
          Map<String, dynamic>.from(item)).toList(growable: false);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _submitComment() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ثبت نظر ابتدا از بخش حساب کاربری وارد شوید.')),
      );
      return;
    }
    final comment = _controller.text.trim();
    if (comment.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لطفاً متن نظر را بنویسید.')),
      );
      return;
    }
    final trackId = int.tryParse(widget.song.id);
    if (trackId == null) return;

    setState(() => _sending = true);
    try {
      final token = UserAuthService.instance.sessionToken;
      if (token == null || token.isEmpty) throw Exception('اعتبار ورود دریافت نشد؛ دوباره وارد حساب شوید.');
      final response = await http.post(
        Uri.parse(_endpoint),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json; charset=utf-8',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'track_id': trackId, 'comment': comment}),
      ).timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? (decoded['message'] ?? '').toString() : '';
        throw Exception(message.isNotEmpty ? message : 'ثبت نظر انجام نشد.');
      }
      _controller.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نظر شما ثبت شد و پس از تأیید مدیر نمایش داده می‌شود.'),
          duration: Duration(seconds: 4),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openCommentForm() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ثبت نظر ابتدا از بخش حساب کاربری وارد شوید.')),
      );
      return;
    }
    _controller.clear();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF201A12),
          title: const Text('نظر شما درباره این آهنگ', style: TextStyle(color: gold)),
          content: TextField(
            controller: _controller,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textDirection: TextDirection.rtl,
            decoration: InputDecoration(
              hintText: 'متن نظر خود را بنویسید...',
              filled: true,
              fillColor: const Color(0xFF15120D),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton.icon(
              onPressed: _sending ? null : () async {
                Navigator.pop(dialogContext);
                await _submitComment();
              },
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('ارسال نظر'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF17130D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: gold.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.rate_review_outlined, color: gold, size: 21),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('نظر کاربران', style: TextStyle(
                  color: gold, fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              IconButton(
                tooltip: 'بارگذاری دوباره نظرها',
                onPressed: _loading ? null : _loadComments,
                icon: const Icon(Icons.refresh_rounded, color: gold, size: 21),
              ),
            ],
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 42,
            child: OutlinedButton.icon(
              onPressed: _sending ? null : _openCommentForm,
              icon: const Icon(Icons.edit_note_rounded, size: 20),
              label: const Text('ثبت نظر درباره این آهنگ'),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(color: gold, strokeWidth: 2),
            ))
          else if (_error != null)
            Row(
              children: [
                const Icon(Icons.info_outline, color: muted, size: 17),
                const SizedBox(width: 7),
                Expanded(child: Text(_error!, style: const TextStyle(color: muted, fontSize: 12))),
              ],
            )
          else if (_comments.isEmpty)
            const Text('هنوز نظری برای این آهنگ منتشر نشده است.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.8))
          else
            ..._comments.map((item) => Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFF211B12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: gold.withValues(alpha: .16)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text((item['name'] ?? 'کاربر آوای کویر').toString(),
                    style: const TextStyle(color: gold, fontWeight: FontWeight.w600, fontSize: 12)),
                  const SizedBox(height: 6),
                  Text((item['comment'] ?? '').toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.8)),
                ],
              ),
            )),
        ],
      ),
    );
  }
}

class Song {
  final String id;
  final String title;
  final String subtitle;
  final String duration;
  final String? audioUrl;
  final String? coverUrl;
  final int playCount;
  final String lyrics;
  final String categoryId;
  final String keyboardPlayer;
  final String percussionPlayer;
  final String drumsPlayer;
  final String soundEngineer;
  bool get hasCrew => keyboardPlayer.trim().isNotEmpty || percussionPlayer.trim().isNotEmpty || drumsPlayer.trim().isNotEmpty || soundEngineer.trim().isNotEmpty;
  const Song({required this.id, required this.title, required this.subtitle, required this.duration, this.audioUrl, this.coverUrl, this.playCount = 0, this.lyrics = '', this.categoryId = '', this.keyboardPlayer = '', this.percussionPlayer = '', this.drumsPlayer = '', this.soundEngineer = ''});
}

class _CircularEqualizerPainter extends CustomPainter {
  final double animationValue;
  const _CircularEqualizerPainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const count = 56;
    const baseRadius = 111.0;
    final paint = Paint()
      ..color = const Color(0xFFFFC94F).withValues(alpha: .95)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 - math.pi / 2;
      final wave = math.sin(animationValue * math.pi * 2 + i * .63).abs();
      final length = 4.0 + wave * 9.0;
      final inner = Offset(
        center.dx + math.cos(angle) * baseRadius,
        center.dy + math.sin(angle) * baseRadius,
      );
      final outer = Offset(
        center.dx + math.cos(angle) * (baseRadius + length),
        center.dy + math.sin(angle) * (baseRadius + length),
      );
      canvas.drawLine(inner, outer, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CircularEqualizerPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}


// Build trigger: verify startup update prompt from installed build 228.

// Build trigger: publish build 231 to verify automatic startup update detection.
).firstMatch(tag);
      final latestBuild = int.tryParse(buildMatch?.group(1) ?? '');
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;
      final assets = (release['assets'] as List<dynamic>? ?? const []);
      Map<String, dynamic>? apkAsset;
      for (final item in assets) {
        if (item is Map<String, dynamic> && (item['name'] ?? '').toString().toLowerCase() == 'app-release.apk') { apkAsset = item; break; }
      }
      final apkUrl = (apkAsset?['browser_download_url'] ?? '').toString();
      if (!mounted) return;
      if (latestBuild != null && latestBuild > currentBuild && apkUrl.isNotEmpty) {
        final latestVersion = (release['name'] ?? tag).toString();
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: const Color(0xFF242019),
            title: const Text('نسخه جدید آوای کویر آماده است', style: TextStyle(color: gold)),
            content: Text('نسخه نصب‌شده: ${info.version} (ساخت ${info.buildNumber})\nنسخه جدید: $latestVersion\n\nبا انتخاب دریافت، فایل نصب دانلود و پنجره نصب اندروید باز می‌شود.', style: const TextStyle(color: Colors.white)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بعداً')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('دانلود و نصب')),
            ],
          ),
        );
        if (confirm == true) await _downloadAndInstallUpdate(apkUrl);
      } else if (latestBuild != null && latestBuild > currentBuild) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('فایل نصب نسخه جدید در دسترس نیست؛ کمی بعد دوباره تلاش کنید.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF21190F),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
            ),
            content: const Row(
              textDirection: TextDirection.rtl,
              children: [
                Icon(Icons.check_circle_rounded, color: Color(0xFFFFD477), size: 23),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'برنامه شما به‌روز است؛ نسخه جدیدی منتشر نشده است.',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Color(0xFFFFE2A0), fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بررسی نسخه جدید انجام نشد؛ اتصال اینترنت را بررسی کنید.')));
    }
  }

  Future<void> _downloadAndInstallUpdate(String apkUrl) async {
    var dialogOpen = true;
    var downloadedBytes = 0;
    var totalBytes = 0;
    StateSetter? updateProgressDialog;
    final client = http.Client();
    IOSink? fileSink;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          updateProgressDialog = setDialogState;
          final hasTotal = totalBytes > 0;
          final progress = hasTotal
              ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
              : null;
          final percent = hasTotal ? ' ${(progress! * 100).round()}٪' : '';
          final downloadedMb = downloadedBytes / (1024 * 1024);
          final totalMb = totalBytes / (1024 * 1024);
          return AlertDialog(
            backgroundColor: const Color(0xFF242019),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'در حال دریافت نسخه جدید آوای کویر',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: gold,
                  backgroundColor: Colors.white24,
                ),
                const SizedBox(height: 12),
                Text(
                  hasTotal
                      ? '${downloadedMb.toStringAsFixed(1)} از ${totalMb.toStringAsFixed(1)} مگابایت$percent'
                      : '${downloadedMb.toStringAsFixed(1)} مگابایت دریافت شده',
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 5),
                const Text(
                  'لطفاً تا پایان دریافت، برنامه را نبندید.',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          );
        },
      ),
    );

    try {
      final request = http.Request('GET', Uri.parse(apkUrl));
      request.headers['Accept'] = 'application/vnd.android.package-archive';
      final response = await client.send(request).timeout(
        const Duration(seconds: 45),
        onTimeout: () => throw TimeoutException('پاسخی از سرور دریافت نشد.'),
      );
      if (response.statusCode != 200) {
        throw HttpException('سرور فایل نصب را ارسال نکرد (کد ${response.statusCode}).');
      }

      totalBytes = response.contentLength ??
          int.tryParse(response.headers['content-length'] ?? '') ??
          0;
      final directory = await getTemporaryDirectory();
      final apkFile = File('${directory.path}/avaye-kavir-update.apk');
      if (await apkFile.exists()) await apkFile.delete();
      fileSink = apkFile.openWrite();

      // A stream timeout prevents the installer dialog from waiting forever
      // when the connection stalls after the server has responded.
      final downloadStream = response.stream.timeout(
        const Duration(seconds: 45),
        onTimeout: (sink) => sink.addError(
          TimeoutException('دریافت فایل بیش از ۴۵ ثانیه متوقف شد.'),
        ),
      );
      await for (final chunk in downloadStream) {
        fileSink.add(chunk);
        downloadedBytes += chunk.length;
        if (dialogOpen && mounted && updateProgressDialog != null) {
          updateProgressDialog!(() {});
        }
      }

      await fileSink.flush();
      await fileSink.close();
      fileSink = null;

      final actualLength = await apkFile.length();
      if (actualLength < 1024 || (totalBytes > 0 && actualLength != totalBytes)) {
        throw HttpException('فایل نصب ناقص دریافت شده است. لطفاً دوباره تلاش کنید.');
      }

      final signature = await apkFile.openRead(0, 2).fold<List<int>>(
        <int>[],
        (bytes, chunk) => bytes..addAll(chunk),
      );
      if (signature.length < 2 || signature[0] != 0x50 || signature[1] != 0x4B) {
        throw HttpException('فایل دریافتی APK معتبر نیست.');
      }

      if (!mounted) return;
      if (dialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogOpen = false;
      }

      final result = await OpenFilex.open(
        apkFile.path,
        type: 'application/vnd.android.package-archive',
      );
      if (!mounted) return;

      if (result.type == ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('فایل نصب آماده است. در پنجره اندروید گزینه «نصب» را بزنید.'),
            duration: Duration(seconds: 7),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'فایل دانلود شد، اما باز کردن نصب‌کننده انجام نشد. از تنظیمات گوشی، اجازه «نصب برنامه‌های ناشناس» را برای آوای کویر فعال کنید و دوباره تلاش کنید. ${result.message}',
            ),
            duration: const Duration(seconds: 10),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        if (dialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
          dialogOpen = false;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('دریافت نسخه جدید ناموفق بود: ${error is TimeoutException ? 'اتصال اینترنت کند یا متوقف شده است' : error.toString()}'),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } finally {
      try {
        await fileSink?.close();
      } catch (_) {}
      client.close();
    }
  }

  void _applyHomeConfig(Map<String, dynamic> config) {
    if (!mounted) return;
    setState(() {
      homeBannerTitle = (config['banner_title'] ?? 'آوای کویر').toString();
      homeBannerSubtitle = (config['banner_subtitle'] ?? 'موسیقی برای لحظه‌های ماندگار').toString();
      homeBannerImage = (config['banner_image'] ?? '').toString();
      homeBanners = List<Map<String, dynamic>>.from(config['banners'] ?? const []);
      if (homeBanners.isEmpty && homeBannerImage.isNotEmpty) {
        homeBanners = [{'id': 'legacy-banner', 'image_url': homeBannerImage, 'link_url': '', 'interval_seconds': 5}];
      }
      currentBannerIndex = 0;
      homeCategories = List<Map<String, dynamic>>.from(config['categories'] ?? const []);
    });
    _scheduleNextBanner();
  }

  Future<void> _loadHomeConfig() async {
    final prefs = await SharedPreferences.getInstance();
    // Show the last successful banner configuration immediately on app startup.
    final cachedConfig = prefs.getString('avk_home_config_cache');
    if (cachedConfig != null && cachedConfig.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedConfig);
        if (decoded is Map<String, dynamic>) _applyHomeConfig(decoded);
      } catch (_) {}
    }

    // Refresh in the background and keep the cache ready for the next launch.
    try {
      final config = await WordPressApiService.instance.publicHomeConfig();
      if (!mounted) return;
      _applyHomeConfig(config);
      unawaited(prefs.setString('avk_home_config_cache', jsonEncode(config)));
    } catch (_) {
      // Keep showing the last cached banners when the site is slow or offline.
    }
  }

  void _scheduleNextBanner() {
    bannerTimer?.cancel();
    if (!mounted || homeBanners.length < 2) return;
    final rawSeconds = homeBanners[currentBannerIndex]['interval_seconds'];
    final seconds = (rawSeconds is num ? rawSeconds.toInt() : int.tryParse('$rawSeconds') ?? 5).clamp(2, 60);
    bannerTimer = Timer(Duration(seconds: seconds), () {
      if (!mounted || !bannerPageController.hasClients || homeBanners.length < 2) return;
      final next = (currentBannerIndex + 1) % homeBanners.length;
      bannerPageController.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  Future<void> _openBannerLink(Map<String, dynamic> banner) async {
    final value = (banner['link_url'] ?? '').toString().trim();
    if (value.isEmpty) return;
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https'].contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    var savedFavorites = prefs.getStringList(_favoriteStorageKey);
    // Keep favorites saved by older app versions for guest users.
    if (savedFavorites == null && UserAuthService.instance.currentUser == null) {
      savedFavorites = prefs.getStringList('favorite_song_ids') ?? const <String>[];
      await prefs.setStringList(_favoriteStorageKey, savedFavorites);
    }
    if (!mounted) return;
    setState(() {
      favoriteSongIds
        ..clear()
        ..addAll(savedFavorites ?? const <String>[]);
    });
  }

  Future<void> _toggleFavorite(Song song) async {
    final wasFavorite = favoriteSongIds.contains(song.id);
    setState(() {
      if (wasFavorite) {
        favoriteSongIds.remove(song.id);
      } else {
        favoriteSongIds.add(song.id);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoriteStorageKey, favoriteSongIds.toList());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(wasFavorite ? 'از علاقه‌مندی‌ها حذف شد.' : 'به علاقه‌مندی‌ها اضافه شد.')),
    );
  }

  String get _playlistStorageKey {
    final uid = UserAuthService.instance.currentUser?.uid;
    return 'user_playlists_${uid ?? 'signed_out'}';
  }

  Future<void> _loadPlayHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_historyStorageKey) ?? const <String>[];
    final latestOnly = saved.isEmpty ? <String>[] : <String>[saved.first];
    if (saved.length != latestOnly.length) {
      await prefs.setStringList(_historyStorageKey, latestOnly);
    }
    if (!mounted) return;
    setState(() => playHistoryIds = latestOnly);
  }

  Future<void> _recordPlayHistory(Song song) async {
    // Keep only the most recently played song in the history shortcut.
    final updated = <String>[song.id];
    if (mounted) setState(() => playHistoryIds = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyStorageKey, updated);
    } catch (_) {
      // History storage must never interrupt audio playback.
    }
  }

  Future<void> _loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playlistStorageKey);
    if (!mounted) return;
    try {
      final decoded = raw == null ? <dynamic>[] : jsonDecode(raw) as List<dynamic>;
      setState(() {
        playlists = decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => playlists = []);
    }
  }

  Future<void> _savePlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playlistStorageKey, jsonEncode(playlists));
  }

  Future<void> _createPlaylist() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ساخت پلی‌لیست ابتدا وارد حساب کاربری شوید.')),
      );
      return;
    }
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ساخت پلی‌لیست جدید'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'نام پلی‌لیست'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('ساختن')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() => playlists.add({'id': id, 'name': name.trim(), 'song_ids': <String>[]}));
    await _savePlaylists();
  }

  Future<void> _addSongToPlaylist(Song song) async {
    if (UserAuthService.instance.currentUser == null) {
      setState(() {
        selectedTab = 4;
        showPlaylistsOnly = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای استفاده از پلی‌لیست شخصی، ابتدا وارد حساب شوید یا ثبت‌نام کنید.')),
      );
      return;
    }
    if (playlists.isEmpty) {
      await _createPlaylist();
      if (playlists.isEmpty) return;
    }
    final selectedId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('افزودن «${song.title}» به پلی‌لیست'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: playlists.map((playlist) => ListTile(
              title: Text(playlist['name'].toString()),
              leading: const Icon(Icons.queue_music, color: gold),
              onTap: () => Navigator.pop(dialogContext, playlist['id'].toString()),
            )).toList(),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف'))],
      ),
    );
    if (selectedId == null) return;
    setState(() {
      final playlist = playlists.firstWhere((item) => item['id'] == selectedId);
      final ids = List<String>.from(playlist['song_ids'] ?? const []);
      if (!ids.contains(song.id)) ids.add(song.id);
      playlist['song_ids'] = ids;
    });
    await _savePlaylists();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آهنگ به پلی‌لیست اضافه شد.')));
  }

  Future<void> _renamePlaylist(Map<String, dynamic> playlist) async {
    final controller = TextEditingController(text: playlist['name']?.toString() ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تغییر نام پلی‌لیست'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'نام جدید پلی‌لیست'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('ذخیره')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;
    setState(() => playlist['name'] = name.trim());
    await _savePlaylists();
  }

  Future<void> _deletePlaylist(String id) async {
    setState(() => playlists.removeWhere((item) => item['id'] == id));
    await _savePlaylists();
  }

  List<Song> _songsFromTracks(List<MusicTrack> tracks) => tracks.map((track) => Song(
    id: track.id,
    title: track.title,
    subtitle: track.artist,
    duration: track.duration,
    audioUrl: track.audioUrl,
    coverUrl: track.coverUrl,
    playCount: track.playCount,
    lyrics: track.lyrics,
    categoryId: track.categoryId,
    keyboardPlayer: track.keyboardPlayer,
    percussionPlayer: track.percussionPlayer,
    drumsPlayer: track.drumsPlayer,
    soundEngineer: track.soundEngineer,
  )).toList(growable: false);

  Future<void> _loadCatalog() async {
    if (songs.isEmpty && mounted) setState(() => isLoadingCatalog = true);
    try {
      // Render the last successful catalog immediately; network refresh follows.
      final cachedTracks = await catalogService.fetchCachedTracks();
      if (cachedTracks.isNotEmpty && songs.isEmpty && mounted) {
        setState(() {
          songs = _songsFromTracks(cachedTracks);
          popularSongs = cachedTracks.where((track) => track.playCount > 0)
            .map((track) => _songsFromTracks([track]).first).toList(growable: false);
          isLoadingCatalog = false;
        });
      }

      final tracks = await catalogService.fetchTracks();
      if (!mounted) return;
      final popularTracks = tracks.where((track) => track.playCount > 0).toList()
        ..sort((a, b) => b.playCount.compareTo(a.playCount));
      setState(() {
        songs = _songsFromTracks(tracks);
        popularSongs = _songsFromTracks(popularTracks);
        isLoadingCatalog = false;
      });
      // Popularity is optional; never hold the home screen waiting for it.
      unawaited(_refreshPopular());
      unawaited(_checkForNewReleaseNotice(tracks));

      final savedIds = <String>{};
      for (final track in tracks) {
        final file = await downloadService.downloadedFile(track.id, track.audioUrl);
        if (file != null) savedIds.add(track.id);
      }
      if (mounted) setState(() {
        downloadedSongIds..clear()..addAll(savedIds);
      });
    } catch (_) {
      if (mounted) setState(() {
        if (songs.isEmpty) popularSongs = [];
        isLoadingCatalog = false;
      });
    }
  }

    Future<void> _checkForNewReleaseNotice(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      const key = 'avk_last_seen_release_id';
      final newestId = tracks.first.id;
      final previousId = prefs.getString(key);
      await prefs.setString(key, newestId);
      if (previousId != null && previousId.isNotEmpty && previousId != newestId && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: const Color(0xFF21190F),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
          ),
          content: const Row(
            textDirection: TextDirection.rtl,
            children: [
              Icon(Icons.music_note_rounded, color: Color(0xFFFFD477), size: 25),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'آهنگ تازه‌ای در آوای کویر منتشر شده است.',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: Color(0xFFFFE2A0), fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'مشاهده',
            textColor: Color(0xFFFFD477),
            onPressed: () {
              setState(() { selectedTab = 1; showFavoritesOnly = false; showHistoryOnly = false; showPlaylistsOnly = false; });
            },
          ),
          duration: const Duration(seconds: 5),
        ));
      }
    } catch (_) {}
  }

  Future<void> _refreshHome() async {
    await Future.wait([
      _loadCatalog(),
      _loadHomeConfig(),
      _loadFavorites(),
      _loadHomeVideos(),
    ]);
  }

  Future<void> _loadHomeVideos() async {
    try {
      final cached = await _homeVideoService.fetchCachedVideos();
      if (cached.isNotEmpty && mounted) {
        setState(() {
          _homeVideos = cached;
          _homeVideosLoading = false;
        });
      }
      final videos = await _homeVideoService.fetchVideos();
      if (!mounted) return;
      setState(() {
        _homeVideos = videos;
        _homeVideosLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _homeVideosLoading = false);
    }
  }

  Future<void> _refreshPopular() async {
    try {
      final tracks = await catalogService.fetchPopular();
      if (!mounted || tracks.isEmpty) return;
      setState(() {
        popularSongs = tracks.map((track) => Song(
          id: track.id, title: track.title, subtitle: track.artist,
          duration: track.duration, audioUrl: track.audioUrl,
          coverUrl: track.coverUrl, playCount: track.playCount,
          categoryId: track.categoryId,
        )).toList(growable: false);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    bannerTimer?.cancel();
    _equalizerController.dispose();
    bannerPageController.dispose();
    playerStateSubscription.cancel();
    authStateSubscription.cancel();
    notificationSubscription.cancel();
    catalogService.close();
    downloadService.close();
    _homeVideoService.close();
    super.dispose();
  }

  Future<void> _toggleSong(int index, {bool forceLoad = false}) async {
    final song = songs[index];
    if (song.audioUrl == null || song.audioUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فایل این آهنگ هنوز به کتابخانه برنامه اضافه نشده است.')),
      );
      return;
    }
    try {
      if (playQueueIds.isEmpty || !playQueueIds.contains(song.id)) {
        playQueueIds = songs.skip(index).map((item) => item.id).toList();
        playQueueIndex = 0;
      } else {
        playQueueIndex = playQueueIds.indexOf(song.id);
      }
      if (!forceLoad && hasActiveSong && selectedSong == index) {
        if (player.playing) {
          await player.pause();
        } else {
          // Do not wait for the entire track to finish; the full player
          // must open immediately after the user taps a song.
          unawaited(avayeKavirAudioHandler.play());
        }
        return;
      }

      final offlineFile = await downloadService.downloadedFile(song.id, song.audioUrl!);
      final mediaTag = MediaItem(
        id: 'avaye-kavir-${song.id}',
        title: song.title,
        artist: song.subtitle,
        artUri: song.coverUrl == null ? null : Uri.tryParse(song.coverUrl!),
      );
      final audioSource = offlineFile != null
          ? AudioSource.file(offlineFile.path, tag: mediaTag)
          : AudioSource.uri(Uri.parse(song.audioUrl!), tag: mediaTag);

      // Android may still be restoring the audio session immediately after
      // an APK update. Retry source preparation once before reporting failure.
      try {
        await player.setAudioSource(audioSource, preload: true);
      } catch (firstError) {
        debugPrint('AVK first audio source attempt failed: $firstError');
        try {
          await player.stop();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 350));
        await player.setAudioSource(audioSource, preload: true);
      }

      avayeKavirAudioHandler.publishMediaItem(mediaTag);
      if (mounted) setState(() { selectedSong = index; hasActiveSong = true; });

      // Start playback without awaiting the track's completion.
      // Awaiting just_audio's play() future can keep _openSong waiting,
      // leaving only the mini-player visible until playback ends.
      unawaited(avayeKavirAudioHandler.play());
      unawaited(_recordPlayHistory(song));
      unawaited(
        catalogService.recordPlay(song.id).then((_) => _refreshPopular()).catchError((_) {}),
      );
    } catch (error, stackTrace) {
      debugPrint('AVK song playback failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پخش آهنگ انجام نشد؛ دوباره تلاش کنید. اگر تکرار شد، خطا را برای پشتیبانی ارسال کنید.')),
        );
      }
    }
  }

  Future<void> _openSong(int index) async {
    if (hasActiveSong && selectedSong == index) {
      await _showFullPlayer();
      return;
    }

    // Open the full player immediately; prepare the selected audio source
    // in the background so network and file checks do not delay the UI.
    if (mounted) {
      setState(() {
        selectedSong = index;
        hasActiveSong = true;
      });
    }
    unawaited(_toggleSong(index, forceLoad: true));
    await _showFullPlayer();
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

  Future<void> _showEqualizer() async {
    final equalizer = avayeKavirAudioHandler.equalizer;
    try {
      final parameters = await equalizer.parameters;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: const Color(0xFF201A12),
              title: const Row(
                children: [
                  Icon(Icons.equalizer_rounded, color: gold),
                  SizedBox(width: 10),
                  Text('اکولایزر آوای کویر', style: TextStyle(color: gold, fontSize: 18)),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: gold,
                      title: const Text('فعال‌سازی اکولایزر'),
                      value: equalizer.enabled,
                      onChanged: (value) async {
                        await equalizer.setEnabled(value);
                        setDialogState(() {});
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _equalizerPreset('عادی', const [0, 0, 0, 0, 0], parameters, setDialogState),
                        _equalizerPreset('بیس قوی', const [5, 4, 1, 0, 1], parameters, setDialogState),
                        _equalizerPreset('صدای شفاف', const [-1, 1, 4, 3, 2], parameters, setDialogState),
                        _equalizerPreset('پاپ', const [2, 3, 0, 2, 3], parameters, setDialogState),
                        _equalizerPreset('کلاسیک', const [3, 2, 0, 2, 3], parameters, setDialogState),
                        _equalizerPreset('راک', const [4, 2, -1, 2, 4], parameters, setDialogState),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ...parameters.bands.map((band) {
                      final frequency = band.centerFrequency >= 1000
                          ? '${(band.centerFrequency / 1000).toStringAsFixed(1)} kHz'
                          : '${band.centerFrequency.round()} Hz';
                      return Row(
                        children: [
                          SizedBox(
                            width: 52,
                            child: Text(frequency, style: const TextStyle(color: Colors.white70, fontSize: 10)),
                          ),
                          Expanded(
                            child: Slider(
                              min: parameters.minDecibels,
                              max: parameters.maxDecibels,
                              value: band.gain.clamp(parameters.minDecibels, parameters.maxDecibels),
                              activeColor: gold,
                              inactiveColor: Colors.white24,
                              onChanged: (value) async {
                                await band.setGain(value);
                                setDialogState(() {});
                              },
                            ),
                          ),
                          SizedBox(
                            width: 38,
                            child: Text('${band.gain.toStringAsFixed(1)} dB',
                              textAlign: TextAlign.left,
                              style: const TextStyle(color: gold, fontSize: 10)),
                          ),
                        ],
                      );
                    }),
                    const Text(
                      'تغییرات مستقیماً روی صدای آهنگ در حال پخش اعمال می‌شود.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.6),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('بستن', style: TextStyle(color: gold)),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اکولایزر در این دستگاه در دسترس نیست.')),
        );
      }
    }
  }

  Widget _equalizerPreset(
    String title,
    List<double> gains,
    AndroidEqualizerParameters parameters,
    StateSetter setDialogState,
  ) {
    return OutlinedButton(
      onPressed: () async {
        for (var i = 0; i < parameters.bands.length; i++) {
          final gain = gains[i % gains.length]
              .clamp(parameters.minDecibels, parameters.maxDecibels)
              .toDouble();
          await parameters.bands[i].setGain(gain);
        }
        await avayeKavirAudioHandler.equalizer.setEnabled(true);
        setDialogState(() {});
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: gold,
        side: BorderSide(color: gold.withValues(alpha: .55)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      child: Text(title, style: const TextStyle(fontSize: 11)),
    );
  }

  Future<void> _showFullPlayer() async {
    if (!hasActiveSong || songs.isEmpty) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: const Color(0xFF100F0D),
        child: SafeArea(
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
              if (currentSong == null) return const SizedBox.shrink();
              final isFavorite = favoriteSongIds.contains(currentSong.id);
              final artSize = (MediaQuery.of(context).size.width - 64).clamp(0.0, 310.0).toDouble();
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -.45),
                          radius: 1.15,
                          colors: [const Color(0xFF49351D).withValues(alpha: .55), const Color(0xFF100F0D), const Color(0xFF080808)],
                          stops: const [0, .58, 1],
                        ),
                      ),
                    ),
                  ),
                  ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'بستن پخش‌کننده',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: gold, size: 32),
                          ),
                          const Expanded(
                            child: Column(
                              children: [
                                Text('در حال پخش', style: TextStyle(color: gold, fontSize: 15, fontWeight: FontWeight.bold)),
                                SizedBox(height: 3),
                                Text('آوای کویر', style: TextStyle(color: muted, fontSize: 11)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'صف پخش',
                            onPressed: _showPlayQueue,
                            icon: const Icon(Icons.queue_music_rounded, color: gold, size: 25),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Center(
                        child: SizedBox(
                          width: 244, height: 244,
                          child: Stack(alignment: Alignment.center, children: [
                            Container(width: 238, height: 238, decoration: BoxDecoration(shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: gold.withValues(alpha: .24), blurRadius: 38, spreadRadius: 8)])),
                            Container(width: 218, height: 218, padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(
                                colors: [Color(0xFFFFE6A3), Color(0xFF9A7137), Color(0xFFFFD978), Color(0xFF5A3D1D)],
                                begin: Alignment.topLeft, end: Alignment.bottomRight)),
                              child: ClipOval(child: currentSong.coverUrl != null && currentSong.coverUrl!.isNotEmpty
                                ? Image.network(currentSong.coverUrl!, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF241D13),
                                    child: Center(child: Icon(Icons.mic_rounded, color: gold, size: 86))))
                                : const ColoredBox(color: Color(0xFF241D13),
                                  child: Center(child: Icon(Icons.mic_rounded, color: gold, size: 86)))),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedBuilder(
                                  animation: _equalizerController,
                                  builder: (context, child) => CustomPaint(
                                    size: const Size(244, 244),
                                    painter: _CircularEqualizerPainter(_equalizerController.value),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 30),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(currentSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 7),
                                Text(currentSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xFFC0B7A7), fontSize: 14)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: isFavorite ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
                            onPressed: () => _toggleFavorite(currentSong),
                            icon: Icon(isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              color: isFavorite ? const Color(0xFFE36A65) : gold, size: 28),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        ),
                        child: Slider(
                          value: position.inSeconds.toDouble().clamp(0.0, maxSeconds),
                          max: maxSeconds,
                          activeColor: const Color(0xFFFFD77A),
                          inactiveColor: Colors.white24,
                          onChanged: duration == Duration.zero
                              ? null
                              : (value) => player.seek(Duration(seconds: value.round())),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_formatPlayerTime(position), style: const TextStyle(color: muted, fontSize: 12)),
                            Text(_formatPlayerTime(duration), style: const TextStyle(color: muted, fontSize: 12)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                        IconButton(tooltip: 'پخش تصادفی', onPressed: () async {
                          final enabled = !player.shuffleModeEnabled;
                          await player.setShuffleModeEnabled(enabled);
                          if (mounted) setState(() {});
                        }, icon: Icon(Icons.shuffle_rounded,
                          color: player.shuffleModeEnabled ? const Color(0xFFFFD77A) : gold, size: 27)),
                        IconButton(tooltip: 'آهنگ قبلی', onPressed: _playPreviousSong,
                          icon: const Icon(Icons.skip_previous_rounded, color: gold, size: 36)),
                        StreamBuilder<PlayerState>(stream: player.playerStateStream, initialData: player.playerState,
                          builder: (context, snapshot) {
                            final playing = snapshot.data?.playing ?? false;
                            return Container(decoration: BoxDecoration(shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: gold.withValues(alpha: .28), blurRadius: 24, spreadRadius: 2)]),
                              child: IconButton(tooltip: playing ? 'مکث' : 'پخش', iconSize: 72,
                                onPressed: _togglePlayback,
                                icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                                  color: const Color(0xFFFFD77A))));
                          }),
                        IconButton(tooltip: 'آهنگ بعدی', onPressed: _playNextSong,
                          icon: const Icon(Icons.skip_next_rounded, color: gold, size: 36)),
                        IconButton(tooltip: 'تکرار آهنگ', onPressed: () async {
                          final enabled = player.loopMode != LoopMode.one;
                          await player.setLoopMode(enabled ? LoopMode.one : LoopMode.off);
                          if (mounted) setState(() {});
                        }, icon: Icon(Icons.repeat_one_rounded,
                          color: player.loopMode == LoopMode.one ? const Color(0xFFFFD77A) : gold, size: 27)),
                      ]),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(child: _playerActionButton(
                            icon: Icons.queue_music_rounded,
                            label: 'صف پخش (' + playQueueIds.length.toString() + ')',
                            onTap: _showPlayQueue,
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: _playerActionButton(
                            icon: Icons.equalizer_rounded,
                            label: 'اکولایزر',
                            onTap: _showEqualizer,
                          )),
                        ],
                      ),
                      if (playQueueIds.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Container(decoration: BoxDecoration(color: const Color(0xFF17130E),
                          borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withValues(alpha: .55))),
                          child: Column(children: [
                            Padding(padding: const EdgeInsets.fromLTRB(14, 11, 14, 8),
                              child: Row(children: [
                                const Icon(Icons.queue_music_rounded, color: gold, size: 21),
                                const SizedBox(width: 8),
                                Expanded(child: Text('صف پخش (${playQueueIds.length})',
                                  style: const TextStyle(color: Color(0xFFFFE4A5), fontWeight: FontWeight.bold))),
                              ])),
                            ...playQueueIds.asMap().entries.map((entry) {
                              final queueSong = songs.where((song) => song.id == entry.value).firstOrNull;
                              if (queueSong == null) return const SizedBox.shrink();
                              final isCurrent = entry.key == playQueueIndex;
                              return InkWell(onTap: () => _playQueueAt(entry.key),
                                child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isCurrent ? const Color(0xFF3A2A14).withValues(alpha: .72) : Colors.transparent,
                                    border: Border(top: BorderSide(color: gold.withValues(alpha: .16))),
                                  ),
                                  child: Row(children: [
                                    ClipRRect(borderRadius: BorderRadius.circular(8),
                                      child: queueSong.coverUrl != null && queueSong.coverUrl!.isNotEmpty
                                        ? Image.network(queueSong.coverUrl!, width: 42, height: 42, fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const SizedBox(width: 42, height: 42,
                                            child: Icon(Icons.music_note, color: gold)))
                                        : const SizedBox(width: 42, height: 42, child: Icon(Icons.music_note, color: gold))),
                                    const SizedBox(width: 11),
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(queueSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: isCurrent ? const Color(0xFFFFD77A) : Colors.white,
                                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                                      Text(queueSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: muted, fontSize: 11)),
                                    ])),
                                    if (isCurrent) const Icon(Icons.equalizer_rounded, color: gold, size: 22),
                                  ])));
                            }),
                          ])),
                      ],
                      if (currentSong.hasCrew) ...[
                        const SizedBox(height: 14),
                        _crewCreditsCard(currentSong),
                      ],
                      if (currentSong.lyrics.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _playerActionButton(
                          icon: Icons.lyrics_outlined,
                          label: 'نمایش متن ترانه',
                          onTap: () => _showLyrics(currentSong),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _TrackCommentsSection(song: currentSong),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _crewCreditsCard(Song song) {
    final credits = <MapEntry<String, String>>[
      MapEntry('نوازنده کیبورد', song.keyboardPlayer),
      MapEntry('نوازنده پرکاشن', song.percussionPlayer),
      MapEntry('نوازنده ضرب و تمپو', song.drumsPlayer),
      MapEntry('صدابردار و تنظیم صدا', song.soundEngineer),
    ].where((item) => item.value.trim().isNotEmpty).toList(growable: false);
    if (credits.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF17130D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: gold.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.groups_rounded, color: gold, size: 20),
            SizedBox(width: 8),
            Text('عوامل و نوازندگان', style: TextStyle(
              color: gold, fontWeight: FontWeight.bold, fontSize: 15)),
          ]),
          const SizedBox(height: 10),
          ...credits.map((item) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(item.key,
                  style: const TextStyle(color: muted, fontSize: 12))),
                const SizedBox(width: 12),
                Flexible(child: Text(item.value,
                  textAlign: TextAlign.left,
                  style: const TextStyle(color: Colors.white, fontSize: 13,
                    fontWeight: FontWeight.w600))),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _playerActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          splashColor: gold.withValues(alpha: .18),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFF3B2A16), Color(0xFF17130E), Color(0xFF302111)],
              ),
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: const Color(0xFFD8B66D), width: 1.25),
              boxShadow: [BoxShadow(color: gold.withValues(alpha: .14), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: const Color(0xFFFFD77A), size: 22),
                const SizedBox(width: 12),
                Text(label, style: const TextStyle(color: Color(0xFFFFE4A5), fontSize: 16, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _playQueueAt(int queueIndex) async {
    if (queueIndex < 0 || queueIndex >= playQueueIds.length) return;
    final songId = playQueueIds[queueIndex];
    final songIndex = songs.indexWhere((song) => song.id == songId);
    if (songIndex < 0) return;
    setState(() => playQueueIndex = queueIndex);
    if (hasActiveSong && selectedSong == songIndex) {
      await player.seek(Duration.zero);
      await player.play();
    } else {
      await _toggleSong(songIndex);
    }
  }

  void _addSongToQueue(Song song) {
    if (playQueueIds.contains(song.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('این آهنگ از قبل در صف پخش قرار دارد.')),
      );
      return;
    }
    setState(() {
      if (playQueueIds.isEmpty) {
        playQueueIds.add(song.id);
        playQueueIndex = 0;
      } else {
        playQueueIds.insert((playQueueIndex + 1).clamp(0, playQueueIds.length).toInt(), song.id);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('«${song.title}» به صف پخش اضافه شد.')),
    );
  }

  Future<void> _showPlayQueue() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1812),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refreshSheet) {
          final queuedSongs = playQueueIds
              .map((id) => songs.where((song) => song.id == id).firstOrNull)
              .whereType<Song>()
              .toList();
          return SafeArea(
            child: SizedBox(
              height: 440,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.queue_music_rounded, color: gold),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text('صف پخش (${playQueueIds.length} آهنگ)',
                            style: const TextStyle(color: gold, fontSize: 17, fontWeight: FontWeight.bold)),
                        ),
                        TextButton(
                          onPressed: playQueueIds.isEmpty ? null : () {
                            setState(() {
                              playQueueIds = playQueueIndex < playQueueIds.length
                                  ? playQueueIds.sublist(playQueueIndex)
                                  : <String>[];
                              playQueueIndex = 0;
                            });
                            refreshSheet(() {});
                          },
                          child: const Text('پاک‌کردن آهنگ‌های بعدی'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 1),
                  if (queuedSongs.isEmpty)
                    const Expanded(child: Center(child: Text('صف پخش خالی است.', style: TextStyle(color: muted))))
                  else
                    Expanded(
                      child: ReorderableListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: queuedSongs.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            final currentId = playQueueIds.isNotEmpty && playQueueIndex < playQueueIds.length
                                ? playQueueIds[playQueueIndex] : null;
                            if (newIndex > oldIndex) newIndex--;
                            final moved = playQueueIds.removeAt(oldIndex);
                            playQueueIds.insert(newIndex, moved);
                            if (currentId != null) playQueueIndex = playQueueIds.indexOf(currentId).clamp(0, playQueueIds.length - 1).toInt();
                          });
                          refreshSheet(() {});
                        },
                        itemBuilder: (context, index) {
                          final song = queuedSongs[index];
                          final isCurrent = playQueueIds.indexOf(song.id) == playQueueIndex;
                          return ListTile(
                            key: ValueKey('queue-${song.id}'),
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF3A2D1C),
                              backgroundImage: song.coverUrl != null && song.coverUrl!.isNotEmpty
                                  ? NetworkImage(song.coverUrl!) : null,
                              child: song.coverUrl == null || song.coverUrl!.isEmpty
                                  ? const Icon(Icons.music_note, color: gold) : null,
                            ),
                            title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: isCurrent ? gold : Colors.white, fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                            subtitle: Text(isCurrent ? 'در حال پخش' : song.subtitle,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 11)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'حذف از صف',
                                  onPressed: () async {
                                    final removedIndex = playQueueIds.indexOf(song.id);
                                    final wasCurrent = removedIndex == playQueueIndex;
                                    setState(() {
                                      playQueueIds.remove(song.id);
                                      if (playQueueIds.isEmpty) {
                                        playQueueIndex = 0;
                                      } else if (removedIndex < playQueueIndex) {
                                        playQueueIndex--;
                                      } else if (wasCurrent) {
                                        playQueueIndex = playQueueIndex.clamp(0, playQueueIds.length - 1).toInt();
                                      }
                                    });
                                    refreshSheet(() {});
                                    if (wasCurrent) {
                                      if (playQueueIds.isEmpty) {
                                        await player.pause();
                                        if (mounted) setState(() => hasActiveSong = false);
                                      } else {
                                        await _playQueueAt(playQueueIndex);
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.remove_circle_outline, color: Colors.white54),
                                ),
                                const Icon(Icons.drag_handle, color: muted),
                              ],
                            ),
                            onTap: () async {
                              final queueIndex = playQueueIds.indexOf(song.id);
                              await _playQueueAt(queueIndex);
                              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                            },
                          );
                        },
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          if (mounted) {
                            setState(() {
                              selectedTab = 1;
                              showFavoritesOnly = false;
                              showHistoryOnly = false;
                              showPlaylistsOnly = false;
                              selectedCategoryId = null;
                              searchQuery = '';
                            });
                          }
                        },
                        icon: const Icon(Icons.add, color: gold),
                        label: const Text('افزودن آهنگ از کتابخانه', style: TextStyle(color: gold)),
                        style: OutlinedButton.styleFrom(side: BorderSide(color: gold.withValues(alpha: .5))),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _playNextSong() async {
    if (!hasActiveSong) return;
    if (playQueueIds.isEmpty) {
      if (songs.isEmpty || selectedSong + 1 >= songs.length) return;
      await _toggleSong(selectedSong + 1);
      return;
    }
    if (playQueueIndex + 1 < playQueueIds.length) {
      await _playQueueAt(playQueueIndex + 1);
    }
  }

  Future<void> _playPreviousSong() async {
    if (!hasActiveSong) return;
    if (player.position > const Duration(seconds: 3)) {
      await player.seek(Duration.zero);
      return;
    }
    if (playQueueIndex > 0) await _playQueueAt(playQueueIndex - 1);
  }

  Future<void> _stopMiniPlayer() async {
    await player.pause();
    await player.seek(Duration.zero);
  }

  Future<void> _closeMiniPlayer() async {
    await avayeKavirAudioHandler.stop();
    if (mounted) setState(() => hasActiveSong = false);
  }

  Widget _buildMiniPlayer() {
    final currentSong = songs.isNotEmpty && selectedSong < songs.length
        ? songs[selectedSong]
        : null;
    if (currentSong == null) return const SizedBox.shrink();

    return Material(
      color: const Color(0xFF17140F),
      child: InkWell(
        onTap: _showFullPlayer,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: gold.withValues(alpha: .55))),
            gradient: const LinearGradient(
              colors: [Color(0xFF282015), Color(0xFF111111)],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(
                      width: 43,
                      height: 43,
                      child: currentSong.coverUrl != null && currentSong.coverUrl!.isNotEmpty
                          ? Image.network(currentSong.coverUrl!, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const ColoredBox(
                                color: Color(0xFF302719),
                                child: Icon(Icons.music_note, color: gold),
                              ))
                          : const ColoredBox(
                              color: Color(0xFF302719),
                              child: Icon(Icons.music_note, color: gold),
                            ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(currentSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 3),
                        Text(currentSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 10)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'آهنگ قبلی',
                    visualDensity: VisualDensity.compact,
                    onPressed: _playPreviousSong,
                    icon: const Icon(Icons.skip_previous_rounded, color: gold, size: 25),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    initialData: player.playerState,
                    builder: (context, snapshot) {
                      final playing = snapshot.data?.playing ?? false;
                      return IconButton(
                        tooltip: playing ? 'مکث' : 'ادامه پخش',
                        visualDensity: VisualDensity.compact,
                        onPressed: _togglePlayback,
                        icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                          color: gold, size: 31),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'آهنگ بعدی',
                    visualDensity: VisualDensity.compact,
                    onPressed: _playNextSong,
                    icon: const Icon(Icons.skip_next_rounded, color: gold, size: 25),
                  ),
                  IconButton(
                    tooltip: 'توقف آهنگ',
                    visualDensity: VisualDensity.compact,
                    onPressed: _stopMiniPlayer,
                    icon: const Icon(Icons.stop_circle_outlined, color: Colors.white70, size: 23),
                  ),
                  IconButton(
                    tooltip: 'بستن و قطع پخش',
                    visualDensity: VisualDensity.compact,
                    onPressed: _closeMiniPlayer,
                    icon: const Icon(Icons.close, color: Colors.redAccent, size: 22),
                  ),
                ],
              ),
              StreamBuilder<Duration>(
                stream: player.positionStream,
                initialData: player.position,
                builder: (context, snapshot) {
                  final duration = player.duration ?? Duration.zero;
                  final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
                  final value = (snapshot.data ?? Duration.zero).inMilliseconds.toDouble().clamp(0.0, max);
                  return SizedBox(
                    height: 3,
                    child: LinearProgressIndicator(
                      value: duration.inMilliseconds > 0 ? value / max : 0,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(gold),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLyrics(Song song) async {
    final lyrics = song.lyrics.trim();
    if (lyrics.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surface,
        title: Text('متن ترانه | ${song.title}', style: const TextStyle(color: gold, fontSize: 17)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(lyrics, textAlign: TextAlign.center, style: const TextStyle(height: 2, fontSize: 15)),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))],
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
      const AccountManagerScreen(),
      const GeneralSettingsScreen(),
      _aboutPage(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop || _isExitDialogOpen) return;
          _isExitDialogOpen = true;
          showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              backgroundColor: const Color(0xFF242019),
              title: const Text('خروج از آوای کویر', style: TextStyle(color: Colors.white)),
              content: const Text('آیا می‌خواهید از برنامه خارج شوید؟', style: TextStyle(color: Colors.white70)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('ادامه استفاده'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('خروج', style: TextStyle(color: gold)),
                ),
              ],
            ),
          ).then((shouldExit) {
            _isExitDialogOpen = false;
            if (shouldExit == true) {
              player.pause();
              SystemNavigator.pop();
            }
          });
        },
        child: Scaffold(
        appBar: UserAuthService.instance.currentUser == null ? null : AppBar(
          backgroundColor: const Color(0xFF171717),
          foregroundColor: gold,
          elevation: 0,
          title: const SizedBox.shrink(),
          actions: [
            IconButton(
              tooltip: 'فعال‌سازی اعلان‌ها',
              onPressed: _enableHomeNotifications,
              icon: const Icon(Icons.notifications_none_rounded, color: gold),
            ),
            IconButton(
              tooltip: 'جستجوی آهنگ‌ها',
              onPressed: () => setState(() => selectedTab = 1),
              icon: const Icon(Icons.search, color: gold),
            ),
          ],
        ),
        drawer: UserAuthService.instance.currentUser == null ? null : Drawer(
          width: 318,
          backgroundColor: const Color(0xFF090909),
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8A642D), Color(0xFF342411), Color(0xFF090909)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    border: Border(bottom: BorderSide(color: const Color(0xFFFFD978).withValues(alpha: .75), width: 1.2)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 86,
                        height: 86,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black,
                          border: Border.all(color: gold, width: 1.5),
                          boxShadow: [BoxShadow(color: gold.withValues(alpha: .32), blurRadius: 24, spreadRadius: 2)],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/avaye_kavir_logo.jpg',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.graphic_eq, color: gold, size: 48),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text('آوای کویر', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 5),
                      const Text('موسیقی، هنر و لحظه‌های ماندگار', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
                    children: [
                      if (homeCategories.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(10, 0, 10, 8),
                          child: Text('دسته‌بندی‌ها', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                        ),
                        ...homeCategories.map((category) => ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                          leading: Container(
                            width: 46,
                            height: 46,
                            padding: const EdgeInsets.all(1.2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(13),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFE6A3), Color(0xFFB78335), Color(0xFF493016)],
                              ),
                              boxShadow: [
                                BoxShadow(color: gold.withValues(alpha: .16), blurRadius: 10, spreadRadius: 1),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: (category['image_url'] ?? '').toString().isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: category['image_url'].toString(),
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(colors: [Color(0xFF302313), Color(0xFF15110B)]),
                                      ),
                                      child: Icon(Icons.graphic_eq_rounded, color: Color(0xFFFFD978), size: 25),
                                    ),
                                  )
                                : const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(colors: [Color(0xFF302313), Color(0xFF15110B)]),
                                    ),
                                    child: Icon(Icons.graphic_eq_rounded, color: Color(0xFFFFD978), size: 25),
                                  ),
                            ),
                          ),
                          title: Text((category['name'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontSize: 13)),
                          onTap: () {
                            setState(() {
                              selectedCategoryId = (category['id'] ?? '').toString();
                              selectedTab = 1;
                              showFavoritesOnly = false;
                              showHistoryOnly = false;
                              showPlaylistsOnly = false;
                            });
                            Navigator.of(context).pop();
                          },
                        )),
                        const Divider(color: Colors.white12),
                      ],
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 0, 10, 10),
                        child: Text('منوی اصلی', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      _drawerItem(context, icon: Icons.home_rounded, title: 'صفحه اصلی', index: 0),
                      _drawerItem(context, icon: Icons.library_music_rounded, title: 'آهنگ‌ها', index: 1),
                      _drawerItem(context, icon: Icons.video_library_rounded, title: 'موزیک‌ویدئوها', index: 2),
                      const SizedBox(height: 14),
                      const Divider(color: Colors.white12),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Text('حساب کاربری و خدمات', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      _drawerItem(context, icon: Icons.person_rounded, title: 'حساب کاربری', index: 4),
                      _drawerItem(context, icon: Icons.event_available_rounded, title: 'رزرو مراسم', index: 3),
                      _drawerItem(context, icon: Icons.settings_outlined, title: 'تنظیمات عمومی', index: 6),
                      _drawerItem(context, icon: Icons.admin_panel_settings_outlined, title: 'پنل مدیریت آوای کویر', index: 5),
                      _drawerItem(context, icon: Icons.info_outline_rounded, title: 'درباره آوای کویر', index: 7),
                      const SizedBox(height: 8),
                      const Divider(color: Colors.white12),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Text('امکانات', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.system_update_alt_rounded, color: gold),
                        title: const Text('بررسی و دریافت به‌روزرسانی', style: TextStyle(color: Colors.white, fontSize: 13)),
                        subtitle: Text('نسخه فعلی: $appVersion', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                        onTap: () {
                          Navigator.of(context).pop();
                          _openAppUpdates();
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.refresh_rounded, color: gold),
                        title: const Text('به‌روزرسانی فهرست آهنگ‌ها', style: TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () {
                          Navigator.of(context).pop();
                          _refreshHome();
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.exit_to_app_rounded, color: gold),
                        title: const Text('خروج از برنامه', style: TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () {
                          Navigator.of(context).pop();
                          showDialog<void>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              backgroundColor: const Color(0xFF242019),
                              title: const Text('خروج از آوای کویر', style: TextStyle(color: Colors.white)),
                              content: const Text('آیا می‌خواهید از برنامه خارج شوید؟', style: TextStyle(color: Colors.white70)),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(dialogContext).pop(),
                                  child: const Text('ادامه استفاده'),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Navigator.of(dialogContext).pop();
                                    player.pause();
                                    SystemNavigator.pop();
                                  },
                                  child: const Text('خروج', style: TextStyle(color: gold)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.music_note, color: gold, size: 17),
                      const SizedBox(width: 7),
                      Text('آوای کویر', style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          child: UserAuthService.instance.currentUser == null
              ? _profilePage()
              : IndexedStack(index: selectedTab, children: pages),
        ),
        bottomNavigationBar: UserAuthService.instance.currentUser == null ? null : Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasActiveSong) _buildMiniPlayer(),
            Container(
              decoration: const BoxDecoration(
                color: Color(0xFF171717),
                border: Border(top: BorderSide(color: Color(0xFF4A3820), width: 0.8)),
              ),
              padding: const EdgeInsets.fromLTRB(5, 7, 5, 5),
              child: SafeArea(
                top: false,
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    _bottomNavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'خانه', index: 0),
                    _bottomNavItem(icon: Icons.library_music_outlined, activeIcon: Icons.library_music_rounded, label: 'آهنگ‌ها', index: 1),
                    _bottomNavItem(icon: Icons.video_library_outlined, activeIcon: Icons.video_library_rounded, label: 'ویدئو', index: 2),
                    _bottomNavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'حساب کاربری', index: 4),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _bottomNavItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
  }) {
    final selected = selectedTab == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            selectedTab = index;
            if (index == 1) {
              showPlaylistsOnly = false;
              showFavoritesOnly = false;
              showHistoryOnly = false;
              showDownloadedOnly = false;
              selectedCategoryId = null;
              searchQuery = '';
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  width: selected ? 48 : 42,
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    gradient: selected
                        ? const LinearGradient(
                            colors: [Color(0xFFE7C47A), Color(0xFFB88736)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          )
                        : null,
                    color: selected ? null : Colors.transparent,
                    border: selected
                        ? Border.all(color: const Color(0xFFFFE2A0), width: 0.8)
                        : null,
                  ),
                  child: Icon(
                    selected ? activeIcon : icon,
                    size: 23,
                    color: selected ? const Color(0xFF21170A) : const Color(0xFFE6E0D6),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? const Color(0xFFE7C47A) : Colors.white70,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _drawerItem(BuildContext context, {required IconData icon, required String title, required int index}) => Container(
    margin: const EdgeInsets.only(bottom: 7),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: selectedTab == index
          ? const LinearGradient(colors: [Color(0xFF6D4D20), Color(0xFF2C1F10)])
          : null,
      color: selectedTab == index ? null : const Color(0xFF12100D),
      border: Border.all(
        color: selectedTab == index ? const Color(0xFFFFD978) : const Color(0xFF8A6A39).withValues(alpha: .28),
      ),
    ),
    child: ListTile(
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
      leading: Icon(icon, color: selectedTab == index ? const Color(0xFFFFE3A0) : const Color(0xFFC49A55), size: 23),
      title: Text(
        title,
        style: TextStyle(
          color: selectedTab == index ? gold : Colors.white,
          fontSize: 14,
          fontWeight: selectedTab == index ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      trailing: Icon(Icons.chevron_left_rounded, color: selectedTab == index ? const Color(0xFFFFE3A0) : const Color(0xFF80663D), size: 20),
      onTap: () {
        Navigator.of(context).pop();
        setState(() => selectedTab = index);
      },
    ),
  );

  Future<void> _enableHomeNotifications() async {
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await FirebaseMessaging.instance.subscribeToTopic('avaye-kavir-new-releases');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اعلان‌های آوای کویر برای این دستگاه فعال شد.')),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اجازه اعلان‌ها از تنظیمات گوشی فعال نشده است.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فعال‌سازی اعلان‌ها انجام نشد؛ دوباره تلاش کنید.')),
      );
    }
  }

  Widget _homeLibraryShortcut({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: gold, size: 20),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFFFE2A0),
        side: BorderSide(color: gold.withValues(alpha: .65)),
        backgroundColor: const Color(0xFF17120B).withValues(alpha: .88),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  void _openLibraryShortcut({
    bool playlists = false,
    bool favorites = false,
    bool history = false,
    bool downloads = false,
  }) {
    setState(() {
      selectedTab = 1;
      showPlaylistsOnly = playlists;
      showFavoritesOnly = favorites;
      showHistoryOnly = history;
      showDownloadedOnly = downloads;
      if (!playlists) searchQuery = '';
    });
    if (playlists) _loadPlaylists();
    if (history) _loadPlayHistory();
  }

  Widget _homePage() => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: SvgPicture.asset(
          'assets/images/avaye_kavir_bronze_gold_background.svg',
          fit: BoxFit.cover,
        ),
      ),
      Container(color: Colors.black.withValues(alpha: .24)),
      RefreshIndicator(
        onRefresh: _refreshHome,
        color: gold,
        backgroundColor: surface,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(17, 14, 17, 128),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Center(
                child: Image.asset(
                  'assets/images/avaye_kavir_gold_title.png',
                  height: 104,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            if (homeBanners.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  height: 190,
                  decoration: BoxDecoration(
                    border: Border.all(color: gold.withValues(alpha: .65), width: 1.1),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .12), blurRadius: 18)],
                  ),
                  child: PageView.builder(
                    controller: bannerPageController,
                    itemCount: homeBanners.length,
                    onPageChanged: (index) {
                      setState(() => currentBannerIndex = index);
                      _scheduleNextBanner();
                    },
                    itemBuilder: (context, index) {
                      final banner = homeBanners[index];
                      final imageUrl = (banner['image_url'] ?? '').toString();
                      return InkWell(
                        onTap: () => _openBannerLink(banner),
                        child: imageUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                fadeInDuration: Duration.zero,
                                placeholder: (_, __) => const ColoredBox(color: Color(0xFF302719)),
                                errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF302719)),
                              )
                            : const ColoredBox(color: Color(0xFF302719)),
                      );
                    },
                  ),
                ),
              ),
              if (homeBanners.length > 1) ...[
                const SizedBox(height: 9),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(homeBanners.length, (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: currentBannerIndex == index ? 20 : 6,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: currentBannerIndex == index ? gold : gold.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  )),
                ),
              ],
              const SizedBox(height: 12),
            ],
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.queue_music_rounded,
                        label: 'پلی‌لیست‌های من',
                        onTap: () => _openLibraryShortcut(playlists: true),
                      )),
                      const SizedBox(width: 9),
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.favorite_rounded,
                        label: 'آهنگ‌های لایک‌شده',
                        onTap: () => _openLibraryShortcut(favorites: true),
                      )),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.history_rounded,
                        label: 'اخیراً شنیده‌شده',
                        onTap: () => _openLibraryShortcut(history: true),
                      )),
                      const SizedBox(width: 9),
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.download_done_rounded,
                        label: 'آهنگ‌های دانلودشده',
                        onTap: () => _openLibraryShortcut(downloads: true),
                      )),
                    ],
                  ),
                ],
              ),
            ),
            if (songs.isNotEmpty) ...[
              _sectionTitle('انتخاب ویژه امروز', 'پخش آهنگ', () {
                final day = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
                _openSong(day % songs.length);
              }),
              const SizedBox(height: 9),
              _homeFeaturedCard(),
              const SizedBox(height: 24),
            ],
            if (homeCategories.isNotEmpty) ...[
              _sectionTitle('دسته‌بندی موسیقی', 'همه آهنگ‌ها', () => setState(() => selectedTab = 1)),
              const SizedBox(height: 11),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: homeCategories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final category = homeCategories[index];
                    final name = (category['name'] ?? '').toString();
                    final image = (category['image_url'] ?? '').toString();
                    return InkWell(
                      onTap: () => setState(() {
                        selectedCategoryId = (category['id'] ?? '').toString();
                        selectedTab = 1;
                      }),
                      borderRadius: BorderRadius.circular(17),
                      child: Container(
                        width: 104,
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(17),
                          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF49351D), Color(0xFF17120B)]),
                          border: Border.all(color: gold.withValues(alpha: .52)),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: image.isNotEmpty
                                      ? CachedNetworkImage(imageUrl: image, fit: BoxFit.cover, errorWidget: (_, __, ___) => _homeSongPlaceholder())
                                      : _homeSongPlaceholder(),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFE7B2), fontSize: 11, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
            ],
            _sectionTitle('تازه‌ترین آهنگ‌ها', 'مشاهده همه', () => setState(() => selectedTab = 1)),
            const SizedBox(height: 10),
            if (isLoadingCatalog)
              const Padding(padding: EdgeInsets.all(22), child: Center(child: CircularProgressIndicator(color: gold)))
            else if (songs.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF211B13), borderRadius: BorderRadius.circular(17), border: Border.all(color: gold.withValues(alpha: .25))),
                child: const Text('هنوز آهنگی منتشر نشده است.', style: TextStyle(color: muted), textAlign: TextAlign.center),
              )
            else
              SizedBox(
                height: 190,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: songs.length < 8 ? songs.length : 8,
                  separatorBuilder: (_, __) => const SizedBox(width: 11),
                  itemBuilder: (context, index) => _homeSongCard(songs[index]),
                ),
              ),
            const SizedBox(height: 24),
            _sectionTitle('تازه‌ترین ویدئوها', 'مشاهده همه', () => setState(() => selectedTab = 2)),
            const SizedBox(height: 10),
            if (_homeVideosLoading)
              const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: gold)))
            else if (_homeVideos.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF211B13), borderRadius: BorderRadius.circular(17), border: Border.all(color: gold.withValues(alpha: .25))),
                child: const Text('هنوز ویدئویی منتشر نشده است.', style: TextStyle(color: muted), textAlign: TextAlign.center),
              )
            else
              SizedBox(
                height: 285,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _homeVideos.length < 6 ? _homeVideos.length : 6,
                  separatorBuilder: (_, __) => const SizedBox(width: 11),
                  itemBuilder: (context, index) => _homeVideoCard(_homeVideos[index]),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _homeVideoCard(MusicVideo video) => InkWell(
    onTap: () => setState(() => selectedTab = 2),
    borderRadius: BorderRadius.circular(16),
    child: Container(
      width: 150,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: gold.withValues(alpha: .28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: video.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF302719)),
                  )
                else
                  const ColoredBox(color: Color(0xFF302719)),
                const Center(
                  child: CircleAvatar(
                    backgroundColor: gold,
                    foregroundColor: Colors.black,
                    child: Icon(Icons.play_arrow_rounded, size: 27),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
            child: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.4)),
          ),
        ],
      ),
    ),
  );

  Widget _homeFeaturedCard() {
    final dayNumber = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
    final featured = songs[dayNumber % songs.length];
    final songIndex = songs.indexWhere((item) => item.id == featured.id);
    return InkWell(
      onTap: songIndex < 0 ? null : () => _openSong(songIndex),
      borderRadius: BorderRadius.circular(19),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: const Color(0xFF211B13).withValues(alpha: .96),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: gold.withValues(alpha: .42)),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: 66,
                height: 66,
                child: featured.coverUrl != null && featured.coverUrl!.isNotEmpty
                    ? Image.network(featured.coverUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _homeSongPlaceholder())
                    : _homeSongPlaceholder(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('آهنگ منتخب امروز', style: TextStyle(color: gold, fontSize: 10, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(featured.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(featured.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 10)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: gold, shape: BoxShape.circle),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 25),
            ),
          ],
        ),
      ),
    );
  }

  Widget _homeSongCard(Song song) {
    final songIndex = songs.indexWhere((item) => item.id == song.id);
    return InkWell(
      onTap: songIndex < 0 ? null : () => _openSong(songIndex),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 148,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: gold.withValues(alpha: .20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: double.infinity,
                height: 126,
                child: song.coverUrl != null && song.coverUrl!.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: song.coverUrl!,
                        fit: BoxFit.cover,
                        fadeInDuration: Duration.zero,
                        placeholder: (_, __) => _homeSongPlaceholder(),
                        errorWidget: (_, __, ___) => _homeSongPlaceholder(),
                      )
                    : _homeSongPlaceholder(),
              ),
            ),
            const SizedBox(height: 9),
            Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text(song.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _homeSongPlaceholder() => Container(
    color: const Color(0xFF3A2D1C),
    child: const Center(child: Icon(Icons.music_note_rounded, color: gold, size: 42)),
  );

  Widget _homeMenuTile(IconData icon, String title, VoidCallback onTap) =>
      Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(23),
          splashColor: gold.withValues(alpha: .16),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF302314), Color(0xFF17130E), Color(0xFF241A0D)],
              ),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: const Color(0xFFD8B66D), width: 1.35),
              boxShadow: [
                BoxShadow(color: gold.withValues(alpha: .20), blurRadius: 15, spreadRadius: 1, offset: const Offset(0, 5)),
                const BoxShadow(color: Colors.black54, blurRadius: 7, offset: Offset(0, 4)),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFE6A0), Color(0xFFC28B32), Color(0xFF8C5D1C)],
                    ),
                    border: Border.all(color: const Color(0xFFFFE7A5), width: 1),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .28), blurRadius: 10)],
                  ),
                  child: Icon(icon, color: const Color(0xFF211608), size: 23),
                ),
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(title, textAlign: TextAlign.center, maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFFFE7B2), fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _homeQuickCard(IconData icon, String title, String subtitle, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: .24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: gold, size: 28),
              const SizedBox(height: 13),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 5),
              Text(subtitle, style: const TextStyle(color: muted, fontSize: 11)),
            ],
          ),
        ),
      );

  Widget _categoryChoiceCard({
    required String title,
    required String imageUrl,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 88,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF3B2B17) : surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? gold : Colors.white12, width: selected ? 1.4 : 1),
          ),
          child: Column(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: double.infinity,
                  child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(imageUrl: imageUrl, fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const Icon(Icons.category, color: gold, size: 28))
                    : const Icon(Icons.library_music, color: gold, size: 28),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: selected ? gold : Colors.white, fontSize: 11)),
          ]),
        ),
      ),
    );
  }

  Widget _songsPage() {
    final query = searchQuery.trim().toLowerCase();
    final filteredSongs = songs.where((song) {
      final matchesQuery = song.title.toLowerCase().contains(query) ||
          song.subtitle.toLowerCase().contains(query);
      final matchesFavorite = !showFavoritesOnly || favoriteSongIds.contains(song.id);
      final matchesHistory = !showHistoryOnly || playHistoryIds.contains(song.id);
      final matchesDownloaded = !showDownloadedOnly || downloadedSongIds.contains(song.id);
      final matchesCategory = selectedCategoryId == null || song.categoryId == selectedCategoryId;
      return matchesQuery && matchesFavorite && matchesHistory && matchesDownloaded && matchesCategory;
    }).toList();
    if (showHistoryOnly) {
      filteredSongs.sort((a, b) => playHistoryIds.indexOf(a.id).compareTo(playHistoryIds.indexOf(b.id)));
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 4),
        if (homeCategories.isNotEmpty) ...[
          SizedBox(
            height: 104,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _categoryChoiceCard(title: 'همه', imageUrl: '', selected: selectedCategoryId == null,
                  onTap: () => setState(() => selectedCategoryId = null)),
                ...homeCategories.map((category) => _categoryChoiceCard(
                  title: (category['name'] ?? '').toString(),
                  imageUrl: (category['image_url'] ?? '').toString(),
                  selected: selectedCategoryId == (category['id'] ?? '').toString(),
                  onTap: () => setState(() => selectedCategoryId = (category['id'] ?? '').toString()),
                )),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (showPlaylistsOnly) ...[
          const SizedBox(height: 12),
          if (UserAuthService.instance.currentUser == null)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: gold.withValues(alpha: .30)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.lock_outline_rounded, color: gold, size: 38),
                  const SizedBox(height: 10),
                  const Text('ورود به حساب کاربری لازم است', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 7),
                  const Text(
                    'برای ساخت و مشاهده پلی‌لیست‌های شخصی، ابتدا وارد حساب شوید یا ثبت‌نام کنید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, height: 1.6),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => setState(() => selectedTab = 4),
                    icon: const Icon(Icons.person_outline),
                    label: const Text('ورود / ثبت‌نام'),
                    style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
                  ),
                ],
              ),
            )
          else ...[
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _createPlaylist,
                icon: const Icon(Icons.add),
                label: const Text('ساخت پلی‌لیست'),
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
              ),
            ),
            const SizedBox(height: 8),
            if (playlists.isEmpty)
              const Text('هنوز پلی‌لیستی نساخته‌اید.', style: TextStyle(color: muted))
            else
            ...playlists.map((playlist) {
              final ids = List<String>.from(playlist['song_ids'] ?? const []);
              final playlistSongs = songs.where((song) => ids.contains(song.id)).toList();
              return Card(
                color: surface,
                child: ExpansionTile(
                  leading: const Icon(Icons.queue_music, color: gold),
                  title: Text(playlist['name'].toString()),
                  subtitle: Text('${playlistSongs.length} آهنگ'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'تغییر نام پلی‌لیست',
                        icon: const Icon(Icons.edit_outlined, color: gold),
                        onPressed: () => _renamePlaylist(playlist),
                      ),
                      IconButton(
                        tooltip: 'حذف پلی‌لیست',
                        icon: const Icon(Icons.delete_outline, color: muted),
                        onPressed: () => _deletePlaylist(playlist['id'].toString()),
                      ),
                    ],
                  ),
                  children: playlistSongs.isEmpty
                      ? [const ListTile(title: Text('هنوز آهنگی به این پلی‌لیست اضافه نشده است.', style: TextStyle(color: muted)))]
                      : playlistSongs.map((song) => ListTile(
                          title: Text(song.title),
                          subtitle: Text(song.subtitle),
                          trailing: IconButton(
                            tooltip: 'حذف از پلی‌لیست',
                            icon: const Icon(Icons.remove_circle_outline, color: muted),
                            onPressed: () async {
                              setState(() {
                                ids.remove(song.id);
                                playlist['song_ids'] = ids;
                              });
                              await _savePlaylists();
                            },
                          ),
                          onTap: () => _openSong(songs.indexOf(song)),
                        )).toList(),
                ),
              );
            }),
          ],
        ],
        const SizedBox(height: 14),
        const SizedBox(height: 12),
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
          alignment: Alignment.centerRight,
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
          Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              showHistoryOnly ? 'هنوز آهنگی پخش نکرده‌اید.' : showFavoritesOnly ? 'هنوز آهنگی به علاقه‌مندی‌ها اضافه نکرده‌اید.' : showDownloadedOnly ? 'هنوز آهنگی دانلود نکرده‌اید.' : 'نتیجه‌ای برای جستجوی شما پیدا نشد.',
              style: const TextStyle(color: muted),
              textAlign: TextAlign.center,
            ),
          ))
        else
          ...filteredSongs.map((song) => _songTile(song, songs.indexOf(song))),
      ],
    );
  }

  Widget _aboutPage() {
    const members = [
      ('محمد صادق ناجی', 'نوازنده کیبورد', Icons.piano_rounded),
      ('میلاد اولیایی', 'خواننده', Icons.mic_rounded),
      ('علی اصغر خاکزاد', 'نوازنده پرکاشن', Icons.music_note_rounded),
      ('مهدی توکل', 'نوازنده ضرب و تمپو', Icons.album_rounded),
      ('محسن فتاحی', 'صدابردار و تنظیم صدا', Icons.graphic_eq_rounded),
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF21180D), Color(0xFF090909), Color(0xFF090909)],
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 36),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: gold.withValues(alpha: .55)),
              gradient: const LinearGradient(
                colors: [Color(0xFF59401F), Color(0xFF21180D), Color(0xFF100D09)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Column(
              children: [
                Image.asset('assets/images/avaye_kavir_logo.jpg', width: 92, height: 92, fit: BoxFit.contain),
                const SizedBox(height: 14),
                const Text('درباره آوای کویر', style: TextStyle(color: Color(0xFFFFD978), fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                const Text(
                  'آوای کویر، همراهی هنر و موسیقی؛ برای ساختن لحظه‌هایی ماندگار و خاطره‌انگیز.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.9, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Align(
            alignment: Alignment.centerRight,
            child: Text('اعضای گروه', style: TextStyle(color: Color(0xFFFFD978), fontSize: 19, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 12),
          ...members.map((member) => Container(
            margin: const EdgeInsets.only(bottom: 11),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
            decoration: BoxDecoration(
              color: const Color(0xFF17130D),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: const Color(0xFF9B7138).withValues(alpha: .55)),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF3A2A16),
                    border: Border.all(color: gold.withValues(alpha: .7)),
                  ),
                  child: Icon(member.$3, color: gold, size: 23),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(member.$1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                      const SizedBox(height: 5),
                      Text(member.$2, style: const TextStyle(color: Color(0xFFD8B878), fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          )),
          const SizedBox(height: 10),
          const Text('آوای کویر؛ صدایی از دل کویر، برای دل‌ها', textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFD5B16C), fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _videosPage() => const VideoLibraryScreen();

  Widget _bookingPage() => const BookingScreen();

  Widget _profilePage() => UserAccountScreen(
    onOpenLibrary: (section) {
      setState(() {
        selectedTab = 1;
        selectedCategoryId = null;
        showFavoritesOnly = section == 'favorites';
        showPlaylistsOnly = section == 'playlists';
        showHistoryOnly = section == 'history';
        searchQuery = '';
      });
      if (section == 'favorites') _loadFavorites();
      if (section == 'playlists') _loadPlaylists();
      if (section == 'history') _loadPlayHistory();
    },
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

  Future<void> _shareSong(Song song) async {
    final text = '🎵 ${song.title}\n${song.subtitle}\n\nشنیدن آهنگ در آوای کویر:\n${song.audioUrl}\n\nhttps://avakv.ir';
    try {
      await Share.share(text, subject: 'آهنگ ${song.title} - آوای کویر');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اشتراک‌گذاری آهنگ انجام نشد.')),
      );
    }
  }

  Widget _songTile(Song song, int index) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .045)),
    ),
    child: Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openSong(index),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A2D1C),
                  borderRadius: BorderRadius.circular(13),
                ),
                clipBehavior: Clip.antiAlias,
                child: song.coverUrl != null && song.coverUrl!.isNotEmpty
                    ? Image.network(
                        song.coverUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(Icons.music_note, color: gold, size: 28),
                      )
                    : const Icon(Icons.music_note, color: gold, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      song.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                    if (song.duration.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        song.duration,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: muted, fontSize: 10),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Divider(height: 1, color: Color(0xFF35302A)),
        const SizedBox(height: 3),
        Row(
          textDirection: TextDirection.rtl,
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: isPlaying && selectedSong == index ? 'توقف' : 'پخش آهنگ',
              onPressed: () => _openSong(index),
              icon: Icon(
                isPlaying && selectedSong == index ? Icons.pause_circle_filled : Icons.play_circle_fill,
                color: gold,
                size: 30,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: downloadedSongIds.contains(song.id) ? 'ذخیره‌شده برای پخش آفلاین' : 'دانلود برای پخش آفلاین',
              onPressed: downloadedSongIds.contains(song.id) || downloadingSongIds.contains(song.id)
                  ? null
                  : () => _downloadSong(song),
              icon: downloadingSongIds.contains(song.id)
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: gold))
                  : Icon(
                      downloadedSongIds.contains(song.id) ? Icons.download_done : Icons.download_outlined,
                      color: downloadedSongIds.contains(song.id) ? gold : muted,
                    ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: favoriteSongIds.contains(song.id) ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
              onPressed: () => _toggleFavorite(song),
              icon: Icon(
                favoriteSongIds.contains(song.id) ? Icons.favorite : Icons.favorite_border,
                color: favoriteSongIds.contains(song.id) ? gold : muted,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'اشتراک‌گذاری آهنگ',
              onPressed: () => _shareSong(song),
              icon: const Icon(Icons.share_outlined, color: muted),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'افزودن به صف پخش',
              onPressed: () => _addSongToQueue(song),
              icon: const Icon(Icons.add_to_queue_rounded, color: gold),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'افزودن به پلی‌لیست',
              onPressed: () => _addSongToPlaylist(song),
              icon: const Icon(Icons.playlist_add, color: gold),
            ),
          ],
        ),
      ],
    ),
  );

}

class _TrackCommentsSection extends StatefulWidget {
  const _TrackCommentsSection({required this.song});

  final Song song;

  @override
  State<_TrackCommentsSection> createState() => _TrackCommentsSectionState();
}

class _TrackCommentsSectionState extends State<_TrackCommentsSection> {
  static const String _endpoint = 'https://avakv.ir/wp-json/avaye-kavir/v1/comments';
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void didUpdateWidget(covariant _TrackCommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) _loadComments();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final trackId = int.tryParse(widget.song.id);
      if (trackId == null) throw Exception('شناسه آهنگ معتبر نیست.');
      final response = await http.get(
        Uri.parse(_endpoint).replace(queryParameters: {'track_id': '$trackId'}),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200) {
        final message = decoded is Map ? (decoded['message'] ?? '').toString() : '';
        throw Exception(message.isNotEmpty ? message : 'دریافت نظرها انجام نشد.');
      }
      final items = decoded is Map && decoded['comments'] is List
          ? decoded['comments'] as List
          : const [];
      if (!mounted) return;
      setState(() {
        _comments = items.whereType<Map>().map((item) =>
          Map<String, dynamic>.from(item)).toList(growable: false);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _submitComment() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ثبت نظر ابتدا از بخش حساب کاربری وارد شوید.')),
      );
      return;
    }
    final comment = _controller.text.trim();
    if (comment.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لطفاً متن نظر را بنویسید.')),
      );
      return;
    }
    final trackId = int.tryParse(widget.song.id);
    if (trackId == null) return;

    setState(() => _sending = true);
    try {
      final token = UserAuthService.instance.sessionToken;
      if (token == null || token.isEmpty) throw Exception('اعتبار ورود دریافت نشد؛ دوباره وارد حساب شوید.');
      final response = await http.post(
        Uri.parse(_endpoint),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json; charset=utf-8',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'track_id': trackId, 'comment': comment}),
      ).timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? (decoded['message'] ?? '').toString() : '';
        throw Exception(message.isNotEmpty ? message : 'ثبت نظر انجام نشد.');
      }
      _controller.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نظر شما ثبت شد و پس از تأیید مدیر نمایش داده می‌شود.'),
          duration: Duration(seconds: 4),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openCommentForm() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ثبت نظر ابتدا از بخش حساب کاربری وارد شوید.')),
      );
      return;
    }
    _controller.clear();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF201A12),
          title: const Text('نظر شما درباره این آهنگ', style: TextStyle(color: gold)),
          content: TextField(
            controller: _controller,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textDirection: TextDirection.rtl,
            decoration: InputDecoration(
              hintText: 'متن نظر خود را بنویسید...',
              filled: true,
              fillColor: const Color(0xFF15120D),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton.icon(
              onPressed: _sending ? null : () async {
                Navigator.pop(dialogContext);
                await _submitComment();
              },
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('ارسال نظر'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF17130D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: gold.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.rate_review_outlined, color: gold, size: 21),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('نظر کاربران', style: TextStyle(
                  color: gold, fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              IconButton(
                tooltip: 'بارگذاری دوباره نظرها',
                onPressed: _loading ? null : _loadComments,
                icon: const Icon(Icons.refresh_rounded, color: gold, size: 21),
              ),
            ],
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 42,
            child: OutlinedButton.icon(
              onPressed: _sending ? null : _openCommentForm,
              icon: const Icon(Icons.edit_note_rounded, size: 20),
              label: const Text('ثبت نظر درباره این آهنگ'),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(color: gold, strokeWidth: 2),
            ))
          else if (_error != null)
            Row(
              children: [
                const Icon(Icons.info_outline, color: muted, size: 17),
                const SizedBox(width: 7),
                Expanded(child: Text(_error!, style: const TextStyle(color: muted, fontSize: 12))),
              ],
            )
          else if (_comments.isEmpty)
            const Text('هنوز نظری برای این آهنگ منتشر نشده است.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.8))
          else
            ..._comments.map((item) => Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFF211B12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: gold.withValues(alpha: .16)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text((item['name'] ?? 'کاربر آوای کویر').toString(),
                    style: const TextStyle(color: gold, fontWeight: FontWeight.w600, fontSize: 12)),
                  const SizedBox(height: 6),
                  Text((item['comment'] ?? '').toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.8)),
                ],
              ),
            )),
        ],
      ),
    );
  }
}

class Song {
  final String id;
  final String title;
  final String subtitle;
  final String duration;
  final String? audioUrl;
  final String? coverUrl;
  final int playCount;
  final String lyrics;
  final String categoryId;
  final String keyboardPlayer;
  final String percussionPlayer;
  final String drumsPlayer;
  final String soundEngineer;
  bool get hasCrew => keyboardPlayer.trim().isNotEmpty || percussionPlayer.trim().isNotEmpty || drumsPlayer.trim().isNotEmpty || soundEngineer.trim().isNotEmpty;
  const Song({required this.id, required this.title, required this.subtitle, required this.duration, this.audioUrl, this.coverUrl, this.playCount = 0, this.lyrics = '', this.categoryId = '', this.keyboardPlayer = '', this.percussionPlayer = '', this.drumsPlayer = '', this.soundEngineer = ''});
}

class _CircularEqualizerPainter extends CustomPainter {
  final double animationValue;
  const _CircularEqualizerPainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const count = 56;
    const baseRadius = 111.0;
    final paint = Paint()
      ..color = const Color(0xFFFFC94F).withValues(alpha: .95)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 - math.pi / 2;
      final wave = math.sin(animationValue * math.pi * 2 + i * .63).abs();
      final length = 4.0 + wave * 9.0;
      final inner = Offset(
        center.dx + math.cos(angle) * baseRadius,
        center.dy + math.sin(angle) * baseRadius,
      );
      final outer = Offset(
        center.dx + math.cos(angle) * (baseRadius + length),
        center.dy + math.sin(angle) * (baseRadius + length),
      );
      canvas.drawLine(inner, outer, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CircularEqualizerPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}


// Build trigger: verify startup update prompt from installed build 228.

// Build trigger: publish build 231 to verify automatic startup update detection.
).firstMatch(tag);
      final latestBuild = int.tryParse(buildMatch?.group(1) ?? '');
      if (latestBuild == null) throw FormatException('Invalid latest release tag: $tag');
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;

      if (!mounted || latestBuild == null || latestBuild <= currentBuild) return;

      final assets = release['assets'] as List<dynamic>? ?? const [];
      final hasApk = assets.any((item) =>
          item is Map<String, dynamic> &&
          (item['name'] ?? '').toString().toLowerCase() == 'app-release.apk');
      if (!hasApk) {
        throw Exception('Latest GitHub release has no app-release.apk asset');
      }

      final latestVersion = (release['name'] ?? tag).toString();
      final rawNotes = (release['body'] ?? '').toString().trim();
      final notes = rawNotes.isEmpty
          ? 'بهبود عملکرد برنامه و اضافه شدن قابلیت‌های جدید.'
          : rawNotes
              .replaceAll(RegExp(r'(?m)^#{1,6}\\s*'), '')
              .replaceAll(RegExp(r'(?m)^[-*]\\s*'), '• ')
              .trim();
      final apkUrl =
          'https://github.com/$repository/releases/latest/download/app-release.apk';

      if (!mounted) return;
      final shouldInstall = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF242019),
          title: const Text(
            'نسخه جدید آوای کویر آماده است',
            style: TextStyle(color: gold, fontWeight: FontWeight.bold),
            textAlign: TextAlign.right,
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  latestVersion,
                  style: const TextStyle(color: gold, fontWeight: FontWeight.w600),
                  textAlign: TextAlign.right,
                ),
                const SizedBox(height: 12),
                const Text(
                  'امکانات و تغییرات این نسخه:',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.right,
                ),
                const SizedBox(height: 8),
                Text(
                  notes,
                  style: const TextStyle(color: Colors.white70, height: 1.7),
                  textAlign: TextAlign.right,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('بعداً'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.download_rounded),
              label: const Text('دانلود و نصب'),
            ),
          ],
        ),
      );
      if (shouldInstall == true) {
        await _downloadAndInstallUpdate(apkUrl);
      }
    } catch (error) {
      debugPrint('Avaye Kavir startup update check failed: $error');
    }
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => appVersion = '${info.version} (ساخت ${info.buildNumber})');
    } catch (_) {
      if (mounted) setState(() => appVersion = 'نامشخص');
    }
  }

  Future<void> _openAppUpdates() async {
    try {
      final response = await http.get(
        Uri.parse('https://api.github.com/repos/Mohsen5921/avaye-kavir-music/releases/latest'),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'AvayeKavir-Android',
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      ).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception('release lookup failed');
      final release = jsonDecode(response.body) as Map<String, dynamic>;
      final tag = (release['tag_name'] ?? '').toString();
      final latestBuild = int.tryParse(tag.replaceFirst('avk-build-', ''));
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;
      final assets = (release['assets'] as List<dynamic>? ?? const []);
      Map<String, dynamic>? apkAsset;
      for (final item in assets) {
        if (item is Map<String, dynamic> && (item['name'] ?? '').toString().toLowerCase() == 'app-release.apk') { apkAsset = item; break; }
      }
      final apkUrl = (apkAsset?['browser_download_url'] ?? '').toString();
      if (!mounted) return;
      if (latestBuild != null && latestBuild > currentBuild && apkUrl.isNotEmpty) {
        final latestVersion = (release['name'] ?? tag).toString();
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: const Color(0xFF242019),
            title: const Text('نسخه جدید آوای کویر آماده است', style: TextStyle(color: gold)),
            content: Text('نسخه نصب‌شده: ${info.version} (ساخت ${info.buildNumber})\nنسخه جدید: $latestVersion\n\nبا انتخاب دریافت، فایل نصب دانلود و پنجره نصب اندروید باز می‌شود.', style: const TextStyle(color: Colors.white)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بعداً')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('دانلود و نصب')),
            ],
          ),
        );
        if (confirm == true) await _downloadAndInstallUpdate(apkUrl);
      } else if (latestBuild != null && latestBuild > currentBuild) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('فایل نصب نسخه جدید در دسترس نیست؛ کمی بعد دوباره تلاش کنید.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF21190F),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
            ),
            content: const Row(
              textDirection: TextDirection.rtl,
              children: [
                Icon(Icons.check_circle_rounded, color: Color(0xFFFFD477), size: 23),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'برنامه شما به‌روز است؛ نسخه جدیدی منتشر نشده است.',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Color(0xFFFFE2A0), fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بررسی نسخه جدید انجام نشد؛ اتصال اینترنت را بررسی کنید.')));
    }
  }

  Future<void> _downloadAndInstallUpdate(String apkUrl) async {
    var dialogOpen = true;
    var downloadedBytes = 0;
    var totalBytes = 0;
    StateSetter? updateProgressDialog;
    final client = http.Client();
    IOSink? fileSink;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          updateProgressDialog = setDialogState;
          final hasTotal = totalBytes > 0;
          final progress = hasTotal
              ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
              : null;
          final percent = hasTotal ? ' ${(progress! * 100).round()}٪' : '';
          final downloadedMb = downloadedBytes / (1024 * 1024);
          final totalMb = totalBytes / (1024 * 1024);
          return AlertDialog(
            backgroundColor: const Color(0xFF242019),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'در حال دریافت نسخه جدید آوای کویر',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: gold,
                  backgroundColor: Colors.white24,
                ),
                const SizedBox(height: 12),
                Text(
                  hasTotal
                      ? '${downloadedMb.toStringAsFixed(1)} از ${totalMb.toStringAsFixed(1)} مگابایت$percent'
                      : '${downloadedMb.toStringAsFixed(1)} مگابایت دریافت شده',
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 5),
                const Text(
                  'لطفاً تا پایان دریافت، برنامه را نبندید.',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          );
        },
      ),
    );

    try {
      final request = http.Request('GET', Uri.parse(apkUrl));
      request.headers['Accept'] = 'application/vnd.android.package-archive';
      final response = await client.send(request).timeout(
        const Duration(seconds: 45),
        onTimeout: () => throw TimeoutException('پاسخی از سرور دریافت نشد.'),
      );
      if (response.statusCode != 200) {
        throw HttpException('سرور فایل نصب را ارسال نکرد (کد ${response.statusCode}).');
      }

      totalBytes = response.contentLength ??
          int.tryParse(response.headers['content-length'] ?? '') ??
          0;
      final directory = await getTemporaryDirectory();
      final apkFile = File('${directory.path}/avaye-kavir-update.apk');
      if (await apkFile.exists()) await apkFile.delete();
      fileSink = apkFile.openWrite();

      // A stream timeout prevents the installer dialog from waiting forever
      // when the connection stalls after the server has responded.
      final downloadStream = response.stream.timeout(
        const Duration(seconds: 45),
        onTimeout: (sink) => sink.addError(
          TimeoutException('دریافت فایل بیش از ۴۵ ثانیه متوقف شد.'),
        ),
      );
      await for (final chunk in downloadStream) {
        fileSink.add(chunk);
        downloadedBytes += chunk.length;
        if (dialogOpen && mounted && updateProgressDialog != null) {
          updateProgressDialog!(() {});
        }
      }

      await fileSink.flush();
      await fileSink.close();
      fileSink = null;

      final actualLength = await apkFile.length();
      if (actualLength < 1024 || (totalBytes > 0 && actualLength != totalBytes)) {
        throw HttpException('فایل نصب ناقص دریافت شده است. لطفاً دوباره تلاش کنید.');
      }

      final signature = await apkFile.openRead(0, 2).fold<List<int>>(
        <int>[],
        (bytes, chunk) => bytes..addAll(chunk),
      );
      if (signature.length < 2 || signature[0] != 0x50 || signature[1] != 0x4B) {
        throw HttpException('فایل دریافتی APK معتبر نیست.');
      }

      if (!mounted) return;
      if (dialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogOpen = false;
      }

      final result = await OpenFilex.open(
        apkFile.path,
        type: 'application/vnd.android.package-archive',
      );
      if (!mounted) return;

      if (result.type == ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('فایل نصب آماده است. در پنجره اندروید گزینه «نصب» را بزنید.'),
            duration: Duration(seconds: 7),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'فایل دانلود شد، اما باز کردن نصب‌کننده انجام نشد. از تنظیمات گوشی، اجازه «نصب برنامه‌های ناشناس» را برای آوای کویر فعال کنید و دوباره تلاش کنید. ${result.message}',
            ),
            duration: const Duration(seconds: 10),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        if (dialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
          dialogOpen = false;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('دریافت نسخه جدید ناموفق بود: ${error is TimeoutException ? 'اتصال اینترنت کند یا متوقف شده است' : error.toString()}'),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } finally {
      try {
        await fileSink?.close();
      } catch (_) {}
      client.close();
    }
  }

  void _applyHomeConfig(Map<String, dynamic> config) {
    if (!mounted) return;
    setState(() {
      homeBannerTitle = (config['banner_title'] ?? 'آوای کویر').toString();
      homeBannerSubtitle = (config['banner_subtitle'] ?? 'موسیقی برای لحظه‌های ماندگار').toString();
      homeBannerImage = (config['banner_image'] ?? '').toString();
      homeBanners = List<Map<String, dynamic>>.from(config['banners'] ?? const []);
      if (homeBanners.isEmpty && homeBannerImage.isNotEmpty) {
        homeBanners = [{'id': 'legacy-banner', 'image_url': homeBannerImage, 'link_url': '', 'interval_seconds': 5}];
      }
      currentBannerIndex = 0;
      homeCategories = List<Map<String, dynamic>>.from(config['categories'] ?? const []);
    });
    _scheduleNextBanner();
  }

  Future<void> _loadHomeConfig() async {
    final prefs = await SharedPreferences.getInstance();
    // Show the last successful banner configuration immediately on app startup.
    final cachedConfig = prefs.getString('avk_home_config_cache');
    if (cachedConfig != null && cachedConfig.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedConfig);
        if (decoded is Map<String, dynamic>) _applyHomeConfig(decoded);
      } catch (_) {}
    }

    // Refresh in the background and keep the cache ready for the next launch.
    try {
      final config = await WordPressApiService.instance.publicHomeConfig();
      if (!mounted) return;
      _applyHomeConfig(config);
      unawaited(prefs.setString('avk_home_config_cache', jsonEncode(config)));
    } catch (_) {
      // Keep showing the last cached banners when the site is slow or offline.
    }
  }

  void _scheduleNextBanner() {
    bannerTimer?.cancel();
    if (!mounted || homeBanners.length < 2) return;
    final rawSeconds = homeBanners[currentBannerIndex]['interval_seconds'];
    final seconds = (rawSeconds is num ? rawSeconds.toInt() : int.tryParse('$rawSeconds') ?? 5).clamp(2, 60);
    bannerTimer = Timer(Duration(seconds: seconds), () {
      if (!mounted || !bannerPageController.hasClients || homeBanners.length < 2) return;
      final next = (currentBannerIndex + 1) % homeBanners.length;
      bannerPageController.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  Future<void> _openBannerLink(Map<String, dynamic> banner) async {
    final value = (banner['link_url'] ?? '').toString().trim();
    if (value.isEmpty) return;
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https'].contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    var savedFavorites = prefs.getStringList(_favoriteStorageKey);
    // Keep favorites saved by older app versions for guest users.
    if (savedFavorites == null && UserAuthService.instance.currentUser == null) {
      savedFavorites = prefs.getStringList('favorite_song_ids') ?? const <String>[];
      await prefs.setStringList(_favoriteStorageKey, savedFavorites);
    }
    if (!mounted) return;
    setState(() {
      favoriteSongIds
        ..clear()
        ..addAll(savedFavorites ?? const <String>[]);
    });
  }

  Future<void> _toggleFavorite(Song song) async {
    final wasFavorite = favoriteSongIds.contains(song.id);
    setState(() {
      if (wasFavorite) {
        favoriteSongIds.remove(song.id);
      } else {
        favoriteSongIds.add(song.id);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoriteStorageKey, favoriteSongIds.toList());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(wasFavorite ? 'از علاقه‌مندی‌ها حذف شد.' : 'به علاقه‌مندی‌ها اضافه شد.')),
    );
  }

  String get _playlistStorageKey {
    final uid = UserAuthService.instance.currentUser?.uid;
    return 'user_playlists_${uid ?? 'signed_out'}';
  }

  Future<void> _loadPlayHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_historyStorageKey) ?? const <String>[];
    final latestOnly = saved.isEmpty ? <String>[] : <String>[saved.first];
    if (saved.length != latestOnly.length) {
      await prefs.setStringList(_historyStorageKey, latestOnly);
    }
    if (!mounted) return;
    setState(() => playHistoryIds = latestOnly);
  }

  Future<void> _recordPlayHistory(Song song) async {
    // Keep only the most recently played song in the history shortcut.
    final updated = <String>[song.id];
    if (mounted) setState(() => playHistoryIds = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyStorageKey, updated);
    } catch (_) {
      // History storage must never interrupt audio playback.
    }
  }

  Future<void> _loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playlistStorageKey);
    if (!mounted) return;
    try {
      final decoded = raw == null ? <dynamic>[] : jsonDecode(raw) as List<dynamic>;
      setState(() {
        playlists = decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => playlists = []);
    }
  }

  Future<void> _savePlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playlistStorageKey, jsonEncode(playlists));
  }

  Future<void> _createPlaylist() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ساخت پلی‌لیست ابتدا وارد حساب کاربری شوید.')),
      );
      return;
    }
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ساخت پلی‌لیست جدید'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'نام پلی‌لیست'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('ساختن')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() => playlists.add({'id': id, 'name': name.trim(), 'song_ids': <String>[]}));
    await _savePlaylists();
  }

  Future<void> _addSongToPlaylist(Song song) async {
    if (UserAuthService.instance.currentUser == null) {
      setState(() {
        selectedTab = 4;
        showPlaylistsOnly = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای استفاده از پلی‌لیست شخصی، ابتدا وارد حساب شوید یا ثبت‌نام کنید.')),
      );
      return;
    }
    if (playlists.isEmpty) {
      await _createPlaylist();
      if (playlists.isEmpty) return;
    }
    final selectedId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('افزودن «${song.title}» به پلی‌لیست'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: playlists.map((playlist) => ListTile(
              title: Text(playlist['name'].toString()),
              leading: const Icon(Icons.queue_music, color: gold),
              onTap: () => Navigator.pop(dialogContext, playlist['id'].toString()),
            )).toList(),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف'))],
      ),
    );
    if (selectedId == null) return;
    setState(() {
      final playlist = playlists.firstWhere((item) => item['id'] == selectedId);
      final ids = List<String>.from(playlist['song_ids'] ?? const []);
      if (!ids.contains(song.id)) ids.add(song.id);
      playlist['song_ids'] = ids;
    });
    await _savePlaylists();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('آهنگ به پلی‌لیست اضافه شد.')));
  }

  Future<void> _renamePlaylist(Map<String, dynamic> playlist) async {
    final controller = TextEditingController(text: playlist['name']?.toString() ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تغییر نام پلی‌لیست'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'نام جدید پلی‌لیست'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('ذخیره')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;
    setState(() => playlist['name'] = name.trim());
    await _savePlaylists();
  }

  Future<void> _deletePlaylist(String id) async {
    setState(() => playlists.removeWhere((item) => item['id'] == id));
    await _savePlaylists();
  }

  List<Song> _songsFromTracks(List<MusicTrack> tracks) => tracks.map((track) => Song(
    id: track.id,
    title: track.title,
    subtitle: track.artist,
    duration: track.duration,
    audioUrl: track.audioUrl,
    coverUrl: track.coverUrl,
    playCount: track.playCount,
    lyrics: track.lyrics,
    categoryId: track.categoryId,
    keyboardPlayer: track.keyboardPlayer,
    percussionPlayer: track.percussionPlayer,
    drumsPlayer: track.drumsPlayer,
    soundEngineer: track.soundEngineer,
  )).toList(growable: false);

  Future<void> _loadCatalog() async {
    if (songs.isEmpty && mounted) setState(() => isLoadingCatalog = true);
    try {
      // Render the last successful catalog immediately; network refresh follows.
      final cachedTracks = await catalogService.fetchCachedTracks();
      if (cachedTracks.isNotEmpty && songs.isEmpty && mounted) {
        setState(() {
          songs = _songsFromTracks(cachedTracks);
          popularSongs = cachedTracks.where((track) => track.playCount > 0)
            .map((track) => _songsFromTracks([track]).first).toList(growable: false);
          isLoadingCatalog = false;
        });
      }

      final tracks = await catalogService.fetchTracks();
      if (!mounted) return;
      final popularTracks = tracks.where((track) => track.playCount > 0).toList()
        ..sort((a, b) => b.playCount.compareTo(a.playCount));
      setState(() {
        songs = _songsFromTracks(tracks);
        popularSongs = _songsFromTracks(popularTracks);
        isLoadingCatalog = false;
      });
      // Popularity is optional; never hold the home screen waiting for it.
      unawaited(_refreshPopular());
      unawaited(_checkForNewReleaseNotice(tracks));

      final savedIds = <String>{};
      for (final track in tracks) {
        final file = await downloadService.downloadedFile(track.id, track.audioUrl);
        if (file != null) savedIds.add(track.id);
      }
      if (mounted) setState(() {
        downloadedSongIds..clear()..addAll(savedIds);
      });
    } catch (_) {
      if (mounted) setState(() {
        if (songs.isEmpty) popularSongs = [];
        isLoadingCatalog = false;
      });
    }
  }

    Future<void> _checkForNewReleaseNotice(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      const key = 'avk_last_seen_release_id';
      final newestId = tracks.first.id;
      final previousId = prefs.getString(key);
      await prefs.setString(key, newestId);
      if (previousId != null && previousId.isNotEmpty && previousId != newestId && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: const Color(0xFF21190F),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: gold.withValues(alpha: .75), width: 1),
          ),
          content: const Row(
            textDirection: TextDirection.rtl,
            children: [
              Icon(Icons.music_note_rounded, color: Color(0xFFFFD477), size: 25),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'آهنگ تازه‌ای در آوای کویر منتشر شده است.',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: Color(0xFFFFE2A0), fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'مشاهده',
            textColor: Color(0xFFFFD477),
            onPressed: () {
              setState(() { selectedTab = 1; showFavoritesOnly = false; showHistoryOnly = false; showPlaylistsOnly = false; });
            },
          ),
          duration: const Duration(seconds: 5),
        ));
      }
    } catch (_) {}
  }

  Future<void> _refreshHome() async {
    await Future.wait([
      _loadCatalog(),
      _loadHomeConfig(),
      _loadFavorites(),
      _loadHomeVideos(),
    ]);
  }

  Future<void> _loadHomeVideos() async {
    try {
      final cached = await _homeVideoService.fetchCachedVideos();
      if (cached.isNotEmpty && mounted) {
        setState(() {
          _homeVideos = cached;
          _homeVideosLoading = false;
        });
      }
      final videos = await _homeVideoService.fetchVideos();
      if (!mounted) return;
      setState(() {
        _homeVideos = videos;
        _homeVideosLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _homeVideosLoading = false);
    }
  }

  Future<void> _refreshPopular() async {
    try {
      final tracks = await catalogService.fetchPopular();
      if (!mounted || tracks.isEmpty) return;
      setState(() {
        popularSongs = tracks.map((track) => Song(
          id: track.id, title: track.title, subtitle: track.artist,
          duration: track.duration, audioUrl: track.audioUrl,
          coverUrl: track.coverUrl, playCount: track.playCount,
          categoryId: track.categoryId,
        )).toList(growable: false);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    bannerTimer?.cancel();
    _equalizerController.dispose();
    bannerPageController.dispose();
    playerStateSubscription.cancel();
    authStateSubscription.cancel();
    notificationSubscription.cancel();
    catalogService.close();
    downloadService.close();
    _homeVideoService.close();
    super.dispose();
  }

  Future<void> _toggleSong(int index, {bool forceLoad = false}) async {
    final song = songs[index];
    if (song.audioUrl == null || song.audioUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فایل این آهنگ هنوز به کتابخانه برنامه اضافه نشده است.')),
      );
      return;
    }
    try {
      if (playQueueIds.isEmpty || !playQueueIds.contains(song.id)) {
        playQueueIds = songs.skip(index).map((item) => item.id).toList();
        playQueueIndex = 0;
      } else {
        playQueueIndex = playQueueIds.indexOf(song.id);
      }
      if (!forceLoad && hasActiveSong && selectedSong == index) {
        if (player.playing) {
          await player.pause();
        } else {
          // Do not wait for the entire track to finish; the full player
          // must open immediately after the user taps a song.
          unawaited(avayeKavirAudioHandler.play());
        }
        return;
      }

      final offlineFile = await downloadService.downloadedFile(song.id, song.audioUrl!);
      final mediaTag = MediaItem(
        id: 'avaye-kavir-${song.id}',
        title: song.title,
        artist: song.subtitle,
        artUri: song.coverUrl == null ? null : Uri.tryParse(song.coverUrl!),
      );
      final audioSource = offlineFile != null
          ? AudioSource.file(offlineFile.path, tag: mediaTag)
          : AudioSource.uri(Uri.parse(song.audioUrl!), tag: mediaTag);

      // Android may still be restoring the audio session immediately after
      // an APK update. Retry source preparation once before reporting failure.
      try {
        await player.setAudioSource(audioSource, preload: true);
      } catch (firstError) {
        debugPrint('AVK first audio source attempt failed: $firstError');
        try {
          await player.stop();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 350));
        await player.setAudioSource(audioSource, preload: true);
      }

      avayeKavirAudioHandler.publishMediaItem(mediaTag);
      if (mounted) setState(() { selectedSong = index; hasActiveSong = true; });

      // Start playback without awaiting the track's completion.
      // Awaiting just_audio's play() future can keep _openSong waiting,
      // leaving only the mini-player visible until playback ends.
      unawaited(avayeKavirAudioHandler.play());
      unawaited(_recordPlayHistory(song));
      unawaited(
        catalogService.recordPlay(song.id).then((_) => _refreshPopular()).catchError((_) {}),
      );
    } catch (error, stackTrace) {
      debugPrint('AVK song playback failed: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پخش آهنگ انجام نشد؛ دوباره تلاش کنید. اگر تکرار شد، خطا را برای پشتیبانی ارسال کنید.')),
        );
      }
    }
  }

  Future<void> _openSong(int index) async {
    if (hasActiveSong && selectedSong == index) {
      await _showFullPlayer();
      return;
    }

    // Open the full player immediately; prepare the selected audio source
    // in the background so network and file checks do not delay the UI.
    if (mounted) {
      setState(() {
        selectedSong = index;
        hasActiveSong = true;
      });
    }
    unawaited(_toggleSong(index, forceLoad: true));
    await _showFullPlayer();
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

  Future<void> _showEqualizer() async {
    final equalizer = avayeKavirAudioHandler.equalizer;
    try {
      final parameters = await equalizer.parameters;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: const Color(0xFF201A12),
              title: const Row(
                children: [
                  Icon(Icons.equalizer_rounded, color: gold),
                  SizedBox(width: 10),
                  Text('اکولایزر آوای کویر', style: TextStyle(color: gold, fontSize: 18)),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: gold,
                      title: const Text('فعال‌سازی اکولایزر'),
                      value: equalizer.enabled,
                      onChanged: (value) async {
                        await equalizer.setEnabled(value);
                        setDialogState(() {});
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _equalizerPreset('عادی', const [0, 0, 0, 0, 0], parameters, setDialogState),
                        _equalizerPreset('بیس قوی', const [5, 4, 1, 0, 1], parameters, setDialogState),
                        _equalizerPreset('صدای شفاف', const [-1, 1, 4, 3, 2], parameters, setDialogState),
                        _equalizerPreset('پاپ', const [2, 3, 0, 2, 3], parameters, setDialogState),
                        _equalizerPreset('کلاسیک', const [3, 2, 0, 2, 3], parameters, setDialogState),
                        _equalizerPreset('راک', const [4, 2, -1, 2, 4], parameters, setDialogState),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ...parameters.bands.map((band) {
                      final frequency = band.centerFrequency >= 1000
                          ? '${(band.centerFrequency / 1000).toStringAsFixed(1)} kHz'
                          : '${band.centerFrequency.round()} Hz';
                      return Row(
                        children: [
                          SizedBox(
                            width: 52,
                            child: Text(frequency, style: const TextStyle(color: Colors.white70, fontSize: 10)),
                          ),
                          Expanded(
                            child: Slider(
                              min: parameters.minDecibels,
                              max: parameters.maxDecibels,
                              value: band.gain.clamp(parameters.minDecibels, parameters.maxDecibels),
                              activeColor: gold,
                              inactiveColor: Colors.white24,
                              onChanged: (value) async {
                                await band.setGain(value);
                                setDialogState(() {});
                              },
                            ),
                          ),
                          SizedBox(
                            width: 38,
                            child: Text('${band.gain.toStringAsFixed(1)} dB',
                              textAlign: TextAlign.left,
                              style: const TextStyle(color: gold, fontSize: 10)),
                          ),
                        ],
                      );
                    }),
                    const Text(
                      'تغییرات مستقیماً روی صدای آهنگ در حال پخش اعمال می‌شود.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.6),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('بستن', style: TextStyle(color: gold)),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اکولایزر در این دستگاه در دسترس نیست.')),
        );
      }
    }
  }

  Widget _equalizerPreset(
    String title,
    List<double> gains,
    AndroidEqualizerParameters parameters,
    StateSetter setDialogState,
  ) {
    return OutlinedButton(
      onPressed: () async {
        for (var i = 0; i < parameters.bands.length; i++) {
          final gain = gains[i % gains.length]
              .clamp(parameters.minDecibels, parameters.maxDecibels)
              .toDouble();
          await parameters.bands[i].setGain(gain);
        }
        await avayeKavirAudioHandler.equalizer.setEnabled(true);
        setDialogState(() {});
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: gold,
        side: BorderSide(color: gold.withValues(alpha: .55)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      child: Text(title, style: const TextStyle(fontSize: 11)),
    );
  }

  Future<void> _showFullPlayer() async {
    if (!hasActiveSong || songs.isEmpty) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: const Color(0xFF100F0D),
        child: SafeArea(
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
              if (currentSong == null) return const SizedBox.shrink();
              final isFavorite = favoriteSongIds.contains(currentSong.id);
              final artSize = (MediaQuery.of(context).size.width - 64).clamp(0.0, 310.0).toDouble();
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -.45),
                          radius: 1.15,
                          colors: [const Color(0xFF49351D).withValues(alpha: .55), const Color(0xFF100F0D), const Color(0xFF080808)],
                          stops: const [0, .58, 1],
                        ),
                      ),
                    ),
                  ),
                  ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'بستن پخش‌کننده',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: gold, size: 32),
                          ),
                          const Expanded(
                            child: Column(
                              children: [
                                Text('در حال پخش', style: TextStyle(color: gold, fontSize: 15, fontWeight: FontWeight.bold)),
                                SizedBox(height: 3),
                                Text('آوای کویر', style: TextStyle(color: muted, fontSize: 11)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'صف پخش',
                            onPressed: _showPlayQueue,
                            icon: const Icon(Icons.queue_music_rounded, color: gold, size: 25),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Center(
                        child: SizedBox(
                          width: 244, height: 244,
                          child: Stack(alignment: Alignment.center, children: [
                            Container(width: 238, height: 238, decoration: BoxDecoration(shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: gold.withValues(alpha: .24), blurRadius: 38, spreadRadius: 8)])),
                            Container(width: 218, height: 218, padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(
                                colors: [Color(0xFFFFE6A3), Color(0xFF9A7137), Color(0xFFFFD978), Color(0xFF5A3D1D)],
                                begin: Alignment.topLeft, end: Alignment.bottomRight)),
                              child: ClipOval(child: currentSong.coverUrl != null && currentSong.coverUrl!.isNotEmpty
                                ? Image.network(currentSong.coverUrl!, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF241D13),
                                    child: Center(child: Icon(Icons.mic_rounded, color: gold, size: 86))))
                                : const ColoredBox(color: Color(0xFF241D13),
                                  child: Center(child: Icon(Icons.mic_rounded, color: gold, size: 86)))),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedBuilder(
                                  animation: _equalizerController,
                                  builder: (context, child) => CustomPaint(
                                    size: const Size(244, 244),
                                    painter: _CircularEqualizerPainter(_equalizerController.value),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 30),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(currentSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 7),
                                Text(currentSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xFFC0B7A7), fontSize: 14)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: isFavorite ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
                            onPressed: () => _toggleFavorite(currentSong),
                            icon: Icon(isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              color: isFavorite ? const Color(0xFFE36A65) : gold, size: 28),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        ),
                        child: Slider(
                          value: position.inSeconds.toDouble().clamp(0.0, maxSeconds),
                          max: maxSeconds,
                          activeColor: const Color(0xFFFFD77A),
                          inactiveColor: Colors.white24,
                          onChanged: duration == Duration.zero
                              ? null
                              : (value) => player.seek(Duration(seconds: value.round())),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_formatPlayerTime(position), style: const TextStyle(color: muted, fontSize: 12)),
                            Text(_formatPlayerTime(duration), style: const TextStyle(color: muted, fontSize: 12)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                        IconButton(tooltip: 'پخش تصادفی', onPressed: () async {
                          final enabled = !player.shuffleModeEnabled;
                          await player.setShuffleModeEnabled(enabled);
                          if (mounted) setState(() {});
                        }, icon: Icon(Icons.shuffle_rounded,
                          color: player.shuffleModeEnabled ? const Color(0xFFFFD77A) : gold, size: 27)),
                        IconButton(tooltip: 'آهنگ قبلی', onPressed: _playPreviousSong,
                          icon: const Icon(Icons.skip_previous_rounded, color: gold, size: 36)),
                        StreamBuilder<PlayerState>(stream: player.playerStateStream, initialData: player.playerState,
                          builder: (context, snapshot) {
                            final playing = snapshot.data?.playing ?? false;
                            return Container(decoration: BoxDecoration(shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: gold.withValues(alpha: .28), blurRadius: 24, spreadRadius: 2)]),
                              child: IconButton(tooltip: playing ? 'مکث' : 'پخش', iconSize: 72,
                                onPressed: _togglePlayback,
                                icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                                  color: const Color(0xFFFFD77A))));
                          }),
                        IconButton(tooltip: 'آهنگ بعدی', onPressed: _playNextSong,
                          icon: const Icon(Icons.skip_next_rounded, color: gold, size: 36)),
                        IconButton(tooltip: 'تکرار آهنگ', onPressed: () async {
                          final enabled = player.loopMode != LoopMode.one;
                          await player.setLoopMode(enabled ? LoopMode.one : LoopMode.off);
                          if (mounted) setState(() {});
                        }, icon: Icon(Icons.repeat_one_rounded,
                          color: player.loopMode == LoopMode.one ? const Color(0xFFFFD77A) : gold, size: 27)),
                      ]),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(child: _playerActionButton(
                            icon: Icons.queue_music_rounded,
                            label: 'صف پخش (' + playQueueIds.length.toString() + ')',
                            onTap: _showPlayQueue,
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: _playerActionButton(
                            icon: Icons.equalizer_rounded,
                            label: 'اکولایزر',
                            onTap: _showEqualizer,
                          )),
                        ],
                      ),
                      if (playQueueIds.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Container(decoration: BoxDecoration(color: const Color(0xFF17130E),
                          borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withValues(alpha: .55))),
                          child: Column(children: [
                            Padding(padding: const EdgeInsets.fromLTRB(14, 11, 14, 8),
                              child: Row(children: [
                                const Icon(Icons.queue_music_rounded, color: gold, size: 21),
                                const SizedBox(width: 8),
                                Expanded(child: Text('صف پخش (${playQueueIds.length})',
                                  style: const TextStyle(color: Color(0xFFFFE4A5), fontWeight: FontWeight.bold))),
                              ])),
                            ...playQueueIds.asMap().entries.map((entry) {
                              final queueSong = songs.where((song) => song.id == entry.value).firstOrNull;
                              if (queueSong == null) return const SizedBox.shrink();
                              final isCurrent = entry.key == playQueueIndex;
                              return InkWell(onTap: () => _playQueueAt(entry.key),
                                child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isCurrent ? const Color(0xFF3A2A14).withValues(alpha: .72) : Colors.transparent,
                                    border: Border(top: BorderSide(color: gold.withValues(alpha: .16))),
                                  ),
                                  child: Row(children: [
                                    ClipRRect(borderRadius: BorderRadius.circular(8),
                                      child: queueSong.coverUrl != null && queueSong.coverUrl!.isNotEmpty
                                        ? Image.network(queueSong.coverUrl!, width: 42, height: 42, fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const SizedBox(width: 42, height: 42,
                                            child: Icon(Icons.music_note, color: gold)))
                                        : const SizedBox(width: 42, height: 42, child: Icon(Icons.music_note, color: gold))),
                                    const SizedBox(width: 11),
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(queueSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: isCurrent ? const Color(0xFFFFD77A) : Colors.white,
                                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                                      Text(queueSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: muted, fontSize: 11)),
                                    ])),
                                    if (isCurrent) const Icon(Icons.equalizer_rounded, color: gold, size: 22),
                                  ])));
                            }),
                          ])),
                      ],
                      if (currentSong.hasCrew) ...[
                        const SizedBox(height: 14),
                        _crewCreditsCard(currentSong),
                      ],
                      if (currentSong.lyrics.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _playerActionButton(
                          icon: Icons.lyrics_outlined,
                          label: 'نمایش متن ترانه',
                          onTap: () => _showLyrics(currentSong),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _TrackCommentsSection(song: currentSong),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _crewCreditsCard(Song song) {
    final credits = <MapEntry<String, String>>[
      MapEntry('نوازنده کیبورد', song.keyboardPlayer),
      MapEntry('نوازنده پرکاشن', song.percussionPlayer),
      MapEntry('نوازنده ضرب و تمپو', song.drumsPlayer),
      MapEntry('صدابردار و تنظیم صدا', song.soundEngineer),
    ].where((item) => item.value.trim().isNotEmpty).toList(growable: false);
    if (credits.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF17130D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: gold.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.groups_rounded, color: gold, size: 20),
            SizedBox(width: 8),
            Text('عوامل و نوازندگان', style: TextStyle(
              color: gold, fontWeight: FontWeight.bold, fontSize: 15)),
          ]),
          const SizedBox(height: 10),
          ...credits.map((item) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(item.key,
                  style: const TextStyle(color: muted, fontSize: 12))),
                const SizedBox(width: 12),
                Flexible(child: Text(item.value,
                  textAlign: TextAlign.left,
                  style: const TextStyle(color: Colors.white, fontSize: 13,
                    fontWeight: FontWeight.w600))),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _playerActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          splashColor: gold.withValues(alpha: .18),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFF3B2A16), Color(0xFF17130E), Color(0xFF302111)],
              ),
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: const Color(0xFFD8B66D), width: 1.25),
              boxShadow: [BoxShadow(color: gold.withValues(alpha: .14), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: const Color(0xFFFFD77A), size: 22),
                const SizedBox(width: 12),
                Text(label, style: const TextStyle(color: Color(0xFFFFE4A5), fontSize: 16, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _playQueueAt(int queueIndex) async {
    if (queueIndex < 0 || queueIndex >= playQueueIds.length) return;
    final songId = playQueueIds[queueIndex];
    final songIndex = songs.indexWhere((song) => song.id == songId);
    if (songIndex < 0) return;
    setState(() => playQueueIndex = queueIndex);
    if (hasActiveSong && selectedSong == songIndex) {
      await player.seek(Duration.zero);
      await player.play();
    } else {
      await _toggleSong(songIndex);
    }
  }

  void _addSongToQueue(Song song) {
    if (playQueueIds.contains(song.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('این آهنگ از قبل در صف پخش قرار دارد.')),
      );
      return;
    }
    setState(() {
      if (playQueueIds.isEmpty) {
        playQueueIds.add(song.id);
        playQueueIndex = 0;
      } else {
        playQueueIds.insert((playQueueIndex + 1).clamp(0, playQueueIds.length).toInt(), song.id);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('«${song.title}» به صف پخش اضافه شد.')),
    );
  }

  Future<void> _showPlayQueue() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1812),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refreshSheet) {
          final queuedSongs = playQueueIds
              .map((id) => songs.where((song) => song.id == id).firstOrNull)
              .whereType<Song>()
              .toList();
          return SafeArea(
            child: SizedBox(
              height: 440,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.queue_music_rounded, color: gold),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text('صف پخش (${playQueueIds.length} آهنگ)',
                            style: const TextStyle(color: gold, fontSize: 17, fontWeight: FontWeight.bold)),
                        ),
                        TextButton(
                          onPressed: playQueueIds.isEmpty ? null : () {
                            setState(() {
                              playQueueIds = playQueueIndex < playQueueIds.length
                                  ? playQueueIds.sublist(playQueueIndex)
                                  : <String>[];
                              playQueueIndex = 0;
                            });
                            refreshSheet(() {});
                          },
                          child: const Text('پاک‌کردن آهنگ‌های بعدی'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 1),
                  if (queuedSongs.isEmpty)
                    const Expanded(child: Center(child: Text('صف پخش خالی است.', style: TextStyle(color: muted))))
                  else
                    Expanded(
                      child: ReorderableListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: queuedSongs.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            final currentId = playQueueIds.isNotEmpty && playQueueIndex < playQueueIds.length
                                ? playQueueIds[playQueueIndex] : null;
                            if (newIndex > oldIndex) newIndex--;
                            final moved = playQueueIds.removeAt(oldIndex);
                            playQueueIds.insert(newIndex, moved);
                            if (currentId != null) playQueueIndex = playQueueIds.indexOf(currentId).clamp(0, playQueueIds.length - 1).toInt();
                          });
                          refreshSheet(() {});
                        },
                        itemBuilder: (context, index) {
                          final song = queuedSongs[index];
                          final isCurrent = playQueueIds.indexOf(song.id) == playQueueIndex;
                          return ListTile(
                            key: ValueKey('queue-${song.id}'),
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF3A2D1C),
                              backgroundImage: song.coverUrl != null && song.coverUrl!.isNotEmpty
                                  ? NetworkImage(song.coverUrl!) : null,
                              child: song.coverUrl == null || song.coverUrl!.isEmpty
                                  ? const Icon(Icons.music_note, color: gold) : null,
                            ),
                            title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: isCurrent ? gold : Colors.white, fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal)),
                            subtitle: Text(isCurrent ? 'در حال پخش' : song.subtitle,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: muted, fontSize: 11)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'حذف از صف',
                                  onPressed: () async {
                                    final removedIndex = playQueueIds.indexOf(song.id);
                                    final wasCurrent = removedIndex == playQueueIndex;
                                    setState(() {
                                      playQueueIds.remove(song.id);
                                      if (playQueueIds.isEmpty) {
                                        playQueueIndex = 0;
                                      } else if (removedIndex < playQueueIndex) {
                                        playQueueIndex--;
                                      } else if (wasCurrent) {
                                        playQueueIndex = playQueueIndex.clamp(0, playQueueIds.length - 1).toInt();
                                      }
                                    });
                                    refreshSheet(() {});
                                    if (wasCurrent) {
                                      if (playQueueIds.isEmpty) {
                                        await player.pause();
                                        if (mounted) setState(() => hasActiveSong = false);
                                      } else {
                                        await _playQueueAt(playQueueIndex);
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.remove_circle_outline, color: Colors.white54),
                                ),
                                const Icon(Icons.drag_handle, color: muted),
                              ],
                            ),
                            onTap: () async {
                              final queueIndex = playQueueIds.indexOf(song.id);
                              await _playQueueAt(queueIndex);
                              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                            },
                          );
                        },
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          if (mounted) {
                            setState(() {
                              selectedTab = 1;
                              showFavoritesOnly = false;
                              showHistoryOnly = false;
                              showPlaylistsOnly = false;
                              selectedCategoryId = null;
                              searchQuery = '';
                            });
                          }
                        },
                        icon: const Icon(Icons.add, color: gold),
                        label: const Text('افزودن آهنگ از کتابخانه', style: TextStyle(color: gold)),
                        style: OutlinedButton.styleFrom(side: BorderSide(color: gold.withValues(alpha: .5))),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _playNextSong() async {
    if (!hasActiveSong) return;
    if (playQueueIds.isEmpty) {
      if (songs.isEmpty || selectedSong + 1 >= songs.length) return;
      await _toggleSong(selectedSong + 1);
      return;
    }
    if (playQueueIndex + 1 < playQueueIds.length) {
      await _playQueueAt(playQueueIndex + 1);
    }
  }

  Future<void> _playPreviousSong() async {
    if (!hasActiveSong) return;
    if (player.position > const Duration(seconds: 3)) {
      await player.seek(Duration.zero);
      return;
    }
    if (playQueueIndex > 0) await _playQueueAt(playQueueIndex - 1);
  }

  Future<void> _stopMiniPlayer() async {
    await player.pause();
    await player.seek(Duration.zero);
  }

  Future<void> _closeMiniPlayer() async {
    await avayeKavirAudioHandler.stop();
    if (mounted) setState(() => hasActiveSong = false);
  }

  Widget _buildMiniPlayer() {
    final currentSong = songs.isNotEmpty && selectedSong < songs.length
        ? songs[selectedSong]
        : null;
    if (currentSong == null) return const SizedBox.shrink();

    return Material(
      color: const Color(0xFF17140F),
      child: InkWell(
        onTap: _showFullPlayer,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: gold.withValues(alpha: .55))),
            gradient: const LinearGradient(
              colors: [Color(0xFF282015), Color(0xFF111111)],
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(
                      width: 43,
                      height: 43,
                      child: currentSong.coverUrl != null && currentSong.coverUrl!.isNotEmpty
                          ? Image.network(currentSong.coverUrl!, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const ColoredBox(
                                color: Color(0xFF302719),
                                child: Icon(Icons.music_note, color: gold),
                              ))
                          : const ColoredBox(
                              color: Color(0xFF302719),
                              child: Icon(Icons.music_note, color: gold),
                            ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(currentSong.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 3),
                        Text(currentSong.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 10)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'آهنگ قبلی',
                    visualDensity: VisualDensity.compact,
                    onPressed: _playPreviousSong,
                    icon: const Icon(Icons.skip_previous_rounded, color: gold, size: 25),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: player.playerStateStream,
                    initialData: player.playerState,
                    builder: (context, snapshot) {
                      final playing = snapshot.data?.playing ?? false;
                      return IconButton(
                        tooltip: playing ? 'مکث' : 'ادامه پخش',
                        visualDensity: VisualDensity.compact,
                        onPressed: _togglePlayback,
                        icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                          color: gold, size: 31),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'آهنگ بعدی',
                    visualDensity: VisualDensity.compact,
                    onPressed: _playNextSong,
                    icon: const Icon(Icons.skip_next_rounded, color: gold, size: 25),
                  ),
                  IconButton(
                    tooltip: 'توقف آهنگ',
                    visualDensity: VisualDensity.compact,
                    onPressed: _stopMiniPlayer,
                    icon: const Icon(Icons.stop_circle_outlined, color: Colors.white70, size: 23),
                  ),
                  IconButton(
                    tooltip: 'بستن و قطع پخش',
                    visualDensity: VisualDensity.compact,
                    onPressed: _closeMiniPlayer,
                    icon: const Icon(Icons.close, color: Colors.redAccent, size: 22),
                  ),
                ],
              ),
              StreamBuilder<Duration>(
                stream: player.positionStream,
                initialData: player.position,
                builder: (context, snapshot) {
                  final duration = player.duration ?? Duration.zero;
                  final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
                  final value = (snapshot.data ?? Duration.zero).inMilliseconds.toDouble().clamp(0.0, max);
                  return SizedBox(
                    height: 3,
                    child: LinearProgressIndicator(
                      value: duration.inMilliseconds > 0 ? value / max : 0,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(gold),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLyrics(Song song) async {
    final lyrics = song.lyrics.trim();
    if (lyrics.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surface,
        title: Text('متن ترانه | ${song.title}', style: const TextStyle(color: gold, fontSize: 17)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(lyrics, textAlign: TextAlign.center, style: const TextStyle(height: 2, fontSize: 15)),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))],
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
      const AccountManagerScreen(),
      const GeneralSettingsScreen(),
      _aboutPage(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop || _isExitDialogOpen) return;
          _isExitDialogOpen = true;
          showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              backgroundColor: const Color(0xFF242019),
              title: const Text('خروج از آوای کویر', style: TextStyle(color: Colors.white)),
              content: const Text('آیا می‌خواهید از برنامه خارج شوید؟', style: TextStyle(color: Colors.white70)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('ادامه استفاده'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('خروج', style: TextStyle(color: gold)),
                ),
              ],
            ),
          ).then((shouldExit) {
            _isExitDialogOpen = false;
            if (shouldExit == true) {
              player.pause();
              SystemNavigator.pop();
            }
          });
        },
        child: Scaffold(
        appBar: UserAuthService.instance.currentUser == null ? null : AppBar(
          backgroundColor: const Color(0xFF171717),
          foregroundColor: gold,
          elevation: 0,
          title: const SizedBox.shrink(),
          actions: [
            IconButton(
              tooltip: 'فعال‌سازی اعلان‌ها',
              onPressed: _enableHomeNotifications,
              icon: const Icon(Icons.notifications_none_rounded, color: gold),
            ),
            IconButton(
              tooltip: 'جستجوی آهنگ‌ها',
              onPressed: () => setState(() => selectedTab = 1),
              icon: const Icon(Icons.search, color: gold),
            ),
          ],
        ),
        drawer: UserAuthService.instance.currentUser == null ? null : Drawer(
          width: 318,
          backgroundColor: const Color(0xFF090909),
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8A642D), Color(0xFF342411), Color(0xFF090909)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    border: Border(bottom: BorderSide(color: const Color(0xFFFFD978).withValues(alpha: .75), width: 1.2)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 86,
                        height: 86,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black,
                          border: Border.all(color: gold, width: 1.5),
                          boxShadow: [BoxShadow(color: gold.withValues(alpha: .32), blurRadius: 24, spreadRadius: 2)],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/avaye_kavir_logo.jpg',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.graphic_eq, color: gold, size: 48),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text('آوای کویر', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 5),
                      const Text('موسیقی، هنر و لحظه‌های ماندگار', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
                    children: [
                      if (homeCategories.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(10, 0, 10, 8),
                          child: Text('دسته‌بندی‌ها', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                        ),
                        ...homeCategories.map((category) => ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                          leading: Container(
                            width: 46,
                            height: 46,
                            padding: const EdgeInsets.all(1.2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(13),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFE6A3), Color(0xFFB78335), Color(0xFF493016)],
                              ),
                              boxShadow: [
                                BoxShadow(color: gold.withValues(alpha: .16), blurRadius: 10, spreadRadius: 1),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: (category['image_url'] ?? '').toString().isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: category['image_url'].toString(),
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(colors: [Color(0xFF302313), Color(0xFF15110B)]),
                                      ),
                                      child: Icon(Icons.graphic_eq_rounded, color: Color(0xFFFFD978), size: 25),
                                    ),
                                  )
                                : const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(colors: [Color(0xFF302313), Color(0xFF15110B)]),
                                    ),
                                    child: Icon(Icons.graphic_eq_rounded, color: Color(0xFFFFD978), size: 25),
                                  ),
                            ),
                          ),
                          title: Text((category['name'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontSize: 13)),
                          onTap: () {
                            setState(() {
                              selectedCategoryId = (category['id'] ?? '').toString();
                              selectedTab = 1;
                              showFavoritesOnly = false;
                              showHistoryOnly = false;
                              showPlaylistsOnly = false;
                            });
                            Navigator.of(context).pop();
                          },
                        )),
                        const Divider(color: Colors.white12),
                      ],
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 0, 10, 10),
                        child: Text('منوی اصلی', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      _drawerItem(context, icon: Icons.home_rounded, title: 'صفحه اصلی', index: 0),
                      _drawerItem(context, icon: Icons.library_music_rounded, title: 'آهنگ‌ها', index: 1),
                      _drawerItem(context, icon: Icons.video_library_rounded, title: 'موزیک‌ویدئوها', index: 2),
                      const SizedBox(height: 14),
                      const Divider(color: Colors.white12),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Text('حساب کاربری و خدمات', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      _drawerItem(context, icon: Icons.person_rounded, title: 'حساب کاربری', index: 4),
                      _drawerItem(context, icon: Icons.event_available_rounded, title: 'رزرو مراسم', index: 3),
                      _drawerItem(context, icon: Icons.settings_outlined, title: 'تنظیمات عمومی', index: 6),
                      _drawerItem(context, icon: Icons.admin_panel_settings_outlined, title: 'پنل مدیریت آوای کویر', index: 5),
                      _drawerItem(context, icon: Icons.info_outline_rounded, title: 'درباره آوای کویر', index: 7),
                      const SizedBox(height: 8),
                      const Divider(color: Colors.white12),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Text('امکانات', style: TextStyle(color: gold, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.system_update_alt_rounded, color: gold),
                        title: const Text('بررسی و دریافت به‌روزرسانی', style: TextStyle(color: Colors.white, fontSize: 13)),
                        subtitle: Text('نسخه فعلی: $appVersion', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                        onTap: () {
                          Navigator.of(context).pop();
                          _openAppUpdates();
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.refresh_rounded, color: gold),
                        title: const Text('به‌روزرسانی فهرست آهنگ‌ها', style: TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () {
                          Navigator.of(context).pop();
                          _refreshHome();
                        },
                      ),
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        leading: const Icon(Icons.exit_to_app_rounded, color: gold),
                        title: const Text('خروج از برنامه', style: TextStyle(color: Colors.white, fontSize: 13)),
                        onTap: () {
                          Navigator.of(context).pop();
                          showDialog<void>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              backgroundColor: const Color(0xFF242019),
                              title: const Text('خروج از آوای کویر', style: TextStyle(color: Colors.white)),
                              content: const Text('آیا می‌خواهید از برنامه خارج شوید؟', style: TextStyle(color: Colors.white70)),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(dialogContext).pop(),
                                  child: const Text('ادامه استفاده'),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Navigator.of(dialogContext).pop();
                                    player.pause();
                                    SystemNavigator.pop();
                                  },
                                  child: const Text('خروج', style: TextStyle(color: gold)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.music_note, color: gold, size: 17),
                      const SizedBox(width: 7),
                      Text('آوای کویر', style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          child: UserAuthService.instance.currentUser == null
              ? _profilePage()
              : IndexedStack(index: selectedTab, children: pages),
        ),
        bottomNavigationBar: UserAuthService.instance.currentUser == null ? null : Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasActiveSong) _buildMiniPlayer(),
            Container(
              decoration: const BoxDecoration(
                color: Color(0xFF171717),
                border: Border(top: BorderSide(color: Color(0xFF4A3820), width: 0.8)),
              ),
              padding: const EdgeInsets.fromLTRB(5, 7, 5, 5),
              child: SafeArea(
                top: false,
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    _bottomNavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'خانه', index: 0),
                    _bottomNavItem(icon: Icons.library_music_outlined, activeIcon: Icons.library_music_rounded, label: 'آهنگ‌ها', index: 1),
                    _bottomNavItem(icon: Icons.video_library_outlined, activeIcon: Icons.video_library_rounded, label: 'ویدئو', index: 2),
                    _bottomNavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'حساب کاربری', index: 4),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _bottomNavItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
  }) {
    final selected = selectedTab == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            selectedTab = index;
            if (index == 1) {
              showPlaylistsOnly = false;
              showFavoritesOnly = false;
              showHistoryOnly = false;
              showDownloadedOnly = false;
              selectedCategoryId = null;
              searchQuery = '';
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  width: selected ? 48 : 42,
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    gradient: selected
                        ? const LinearGradient(
                            colors: [Color(0xFFE7C47A), Color(0xFFB88736)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          )
                        : null,
                    color: selected ? null : Colors.transparent,
                    border: selected
                        ? Border.all(color: const Color(0xFFFFE2A0), width: 0.8)
                        : null,
                  ),
                  child: Icon(
                    selected ? activeIcon : icon,
                    size: 23,
                    color: selected ? const Color(0xFF21170A) : const Color(0xFFE6E0D6),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? const Color(0xFFE7C47A) : Colors.white70,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _drawerItem(BuildContext context, {required IconData icon, required String title, required int index}) => Container(
    margin: const EdgeInsets.only(bottom: 7),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: selectedTab == index
          ? const LinearGradient(colors: [Color(0xFF6D4D20), Color(0xFF2C1F10)])
          : null,
      color: selectedTab == index ? null : const Color(0xFF12100D),
      border: Border.all(
        color: selectedTab == index ? const Color(0xFFFFD978) : const Color(0xFF8A6A39).withValues(alpha: .28),
      ),
    ),
    child: ListTile(
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
      leading: Icon(icon, color: selectedTab == index ? const Color(0xFFFFE3A0) : const Color(0xFFC49A55), size: 23),
      title: Text(
        title,
        style: TextStyle(
          color: selectedTab == index ? gold : Colors.white,
          fontSize: 14,
          fontWeight: selectedTab == index ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      trailing: Icon(Icons.chevron_left_rounded, color: selectedTab == index ? const Color(0xFFFFE3A0) : const Color(0xFF80663D), size: 20),
      onTap: () {
        Navigator.of(context).pop();
        setState(() => selectedTab = index);
      },
    ),
  );

  Future<void> _enableHomeNotifications() async {
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await FirebaseMessaging.instance.subscribeToTopic('avaye-kavir-new-releases');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اعلان‌های آوای کویر برای این دستگاه فعال شد.')),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اجازه اعلان‌ها از تنظیمات گوشی فعال نشده است.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فعال‌سازی اعلان‌ها انجام نشد؛ دوباره تلاش کنید.')),
      );
    }
  }

  Widget _homeLibraryShortcut({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: gold, size: 20),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFFFE2A0),
        side: BorderSide(color: gold.withValues(alpha: .65)),
        backgroundColor: const Color(0xFF17120B).withValues(alpha: .88),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  void _openLibraryShortcut({
    bool playlists = false,
    bool favorites = false,
    bool history = false,
    bool downloads = false,
  }) {
    setState(() {
      selectedTab = 1;
      showPlaylistsOnly = playlists;
      showFavoritesOnly = favorites;
      showHistoryOnly = history;
      showDownloadedOnly = downloads;
      if (!playlists) searchQuery = '';
    });
    if (playlists) _loadPlaylists();
    if (history) _loadPlayHistory();
  }

  Widget _homePage() => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: SvgPicture.asset(
          'assets/images/avaye_kavir_bronze_gold_background.svg',
          fit: BoxFit.cover,
        ),
      ),
      Container(color: Colors.black.withValues(alpha: .24)),
      RefreshIndicator(
        onRefresh: _refreshHome,
        color: gold,
        backgroundColor: surface,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(17, 14, 17, 128),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Center(
                child: Image.asset(
                  'assets/images/avaye_kavir_gold_title.png',
                  height: 104,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            if (homeBanners.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  height: 190,
                  decoration: BoxDecoration(
                    border: Border.all(color: gold.withValues(alpha: .65), width: 1.1),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .12), blurRadius: 18)],
                  ),
                  child: PageView.builder(
                    controller: bannerPageController,
                    itemCount: homeBanners.length,
                    onPageChanged: (index) {
                      setState(() => currentBannerIndex = index);
                      _scheduleNextBanner();
                    },
                    itemBuilder: (context, index) {
                      final banner = homeBanners[index];
                      final imageUrl = (banner['image_url'] ?? '').toString();
                      return InkWell(
                        onTap: () => _openBannerLink(banner),
                        child: imageUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                fadeInDuration: Duration.zero,
                                placeholder: (_, __) => const ColoredBox(color: Color(0xFF302719)),
                                errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF302719)),
                              )
                            : const ColoredBox(color: Color(0xFF302719)),
                      );
                    },
                  ),
                ),
              ),
              if (homeBanners.length > 1) ...[
                const SizedBox(height: 9),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(homeBanners.length, (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: currentBannerIndex == index ? 20 : 6,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: currentBannerIndex == index ? gold : gold.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  )),
                ),
              ],
              const SizedBox(height: 12),
            ],
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.queue_music_rounded,
                        label: 'پلی‌لیست‌های من',
                        onTap: () => _openLibraryShortcut(playlists: true),
                      )),
                      const SizedBox(width: 9),
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.favorite_rounded,
                        label: 'آهنگ‌های لایک‌شده',
                        onTap: () => _openLibraryShortcut(favorites: true),
                      )),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.history_rounded,
                        label: 'اخیراً شنیده‌شده',
                        onTap: () => _openLibraryShortcut(history: true),
                      )),
                      const SizedBox(width: 9),
                      Expanded(child: _homeLibraryShortcut(
                        icon: Icons.download_done_rounded,
                        label: 'آهنگ‌های دانلودشده',
                        onTap: () => _openLibraryShortcut(downloads: true),
                      )),
                    ],
                  ),
                ],
              ),
            ),
            if (songs.isNotEmpty) ...[
              _sectionTitle('انتخاب ویژه امروز', 'پخش آهنگ', () {
                final day = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
                _openSong(day % songs.length);
              }),
              const SizedBox(height: 9),
              _homeFeaturedCard(),
              const SizedBox(height: 24),
            ],
            if (homeCategories.isNotEmpty) ...[
              _sectionTitle('دسته‌بندی موسیقی', 'همه آهنگ‌ها', () => setState(() => selectedTab = 1)),
              const SizedBox(height: 11),
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: homeCategories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final category = homeCategories[index];
                    final name = (category['name'] ?? '').toString();
                    final image = (category['image_url'] ?? '').toString();
                    return InkWell(
                      onTap: () => setState(() {
                        selectedCategoryId = (category['id'] ?? '').toString();
                        selectedTab = 1;
                      }),
                      borderRadius: BorderRadius.circular(17),
                      child: Container(
                        width: 104,
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(17),
                          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF49351D), Color(0xFF17120B)]),
                          border: Border.all(color: gold.withValues(alpha: .52)),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: image.isNotEmpty
                                      ? CachedNetworkImage(imageUrl: image, fit: BoxFit.cover, errorWidget: (_, __, ___) => _homeSongPlaceholder())
                                      : _homeSongPlaceholder(),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFE7B2), fontSize: 11, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
            ],
            _sectionTitle('تازه‌ترین آهنگ‌ها', 'مشاهده همه', () => setState(() => selectedTab = 1)),
            const SizedBox(height: 10),
            if (isLoadingCatalog)
              const Padding(padding: EdgeInsets.all(22), child: Center(child: CircularProgressIndicator(color: gold)))
            else if (songs.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF211B13), borderRadius: BorderRadius.circular(17), border: Border.all(color: gold.withValues(alpha: .25))),
                child: const Text('هنوز آهنگی منتشر نشده است.', style: TextStyle(color: muted), textAlign: TextAlign.center),
              )
            else
              SizedBox(
                height: 190,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: songs.length < 8 ? songs.length : 8,
                  separatorBuilder: (_, __) => const SizedBox(width: 11),
                  itemBuilder: (context, index) => _homeSongCard(songs[index]),
                ),
              ),
            const SizedBox(height: 24),
            _sectionTitle('تازه‌ترین ویدئوها', 'مشاهده همه', () => setState(() => selectedTab = 2)),
            const SizedBox(height: 10),
            if (_homeVideosLoading)
              const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: gold)))
            else if (_homeVideos.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF211B13), borderRadius: BorderRadius.circular(17), border: Border.all(color: gold.withValues(alpha: .25))),
                child: const Text('هنوز ویدئویی منتشر نشده است.', style: TextStyle(color: muted), textAlign: TextAlign.center),
              )
            else
              SizedBox(
                height: 285,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _homeVideos.length < 6 ? _homeVideos.length : 6,
                  separatorBuilder: (_, __) => const SizedBox(width: 11),
                  itemBuilder: (context, index) => _homeVideoCard(_homeVideos[index]),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _homeVideoCard(MusicVideo video) => InkWell(
    onTap: () => setState(() => selectedTab = 2),
    borderRadius: BorderRadius.circular(16),
    child: Container(
      width: 150,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: gold.withValues(alpha: .28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: video.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const ColoredBox(color: Color(0xFF302719)),
                  )
                else
                  const ColoredBox(color: Color(0xFF302719)),
                const Center(
                  child: CircleAvatar(
                    backgroundColor: gold,
                    foregroundColor: Colors.black,
                    child: Icon(Icons.play_arrow_rounded, size: 27),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
            child: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.4)),
          ),
        ],
      ),
    ),
  );

  Widget _homeFeaturedCard() {
    final dayNumber = DateTime.now().difference(DateTime(2020, 1, 1)).inDays;
    final featured = songs[dayNumber % songs.length];
    final songIndex = songs.indexWhere((item) => item.id == featured.id);
    return InkWell(
      onTap: songIndex < 0 ? null : () => _openSong(songIndex),
      borderRadius: BorderRadius.circular(19),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: const Color(0xFF211B13).withValues(alpha: .96),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: gold.withValues(alpha: .42)),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: 66,
                height: 66,
                child: featured.coverUrl != null && featured.coverUrl!.isNotEmpty
                    ? Image.network(featured.coverUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _homeSongPlaceholder())
                    : _homeSongPlaceholder(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('آهنگ منتخب امروز', style: TextStyle(color: gold, fontSize: 10, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(featured.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 3),
                  Text(featured.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 10)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: gold, shape: BoxShape.circle),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 25),
            ),
          ],
        ),
      ),
    );
  }

  Widget _homeSongCard(Song song) {
    final songIndex = songs.indexWhere((item) => item.id == song.id);
    return InkWell(
      onTap: songIndex < 0 ? null : () => _openSong(songIndex),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 148,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: gold.withValues(alpha: .20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                width: double.infinity,
                height: 126,
                child: song.coverUrl != null && song.coverUrl!.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: song.coverUrl!,
                        fit: BoxFit.cover,
                        fadeInDuration: Duration.zero,
                        placeholder: (_, __) => _homeSongPlaceholder(),
                        errorWidget: (_, __, ___) => _homeSongPlaceholder(),
                      )
                    : _homeSongPlaceholder(),
              ),
            ),
            const SizedBox(height: 9),
            Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            Text(song.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _homeSongPlaceholder() => Container(
    color: const Color(0xFF3A2D1C),
    child: const Center(child: Icon(Icons.music_note_rounded, color: gold, size: 42)),
  );

  Widget _homeMenuTile(IconData icon, String title, VoidCallback onTap) =>
      Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(23),
          splashColor: gold.withValues(alpha: .16),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF302314), Color(0xFF17130E), Color(0xFF241A0D)],
              ),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: const Color(0xFFD8B66D), width: 1.35),
              boxShadow: [
                BoxShadow(color: gold.withValues(alpha: .20), blurRadius: 15, spreadRadius: 1, offset: const Offset(0, 5)),
                const BoxShadow(color: Colors.black54, blurRadius: 7, offset: Offset(0, 4)),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFE6A0), Color(0xFFC28B32), Color(0xFF8C5D1C)],
                    ),
                    border: Border.all(color: const Color(0xFFFFE7A5), width: 1),
                    boxShadow: [BoxShadow(color: gold.withValues(alpha: .28), blurRadius: 10)],
                  ),
                  child: Icon(icon, color: const Color(0xFF211608), size: 23),
                ),
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(title, textAlign: TextAlign.center, maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFFFE7B2), fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _homeQuickCard(IconData icon, String title, String subtitle, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: gold.withValues(alpha: .24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: gold, size: 28),
              const SizedBox(height: 13),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 5),
              Text(subtitle, style: const TextStyle(color: muted, fontSize: 11)),
            ],
          ),
        ),
      );

  Widget _categoryChoiceCard({
    required String title,
    required String imageUrl,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 88,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF3B2B17) : surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? gold : Colors.white12, width: selected ? 1.4 : 1),
          ),
          child: Column(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: double.infinity,
                  child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(imageUrl: imageUrl, fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const Icon(Icons.category, color: gold, size: 28))
                    : const Icon(Icons.library_music, color: gold, size: 28),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: selected ? gold : Colors.white, fontSize: 11)),
          ]),
        ),
      ),
    );
  }

  Widget _songsPage() {
    final query = searchQuery.trim().toLowerCase();
    final filteredSongs = songs.where((song) {
      final matchesQuery = song.title.toLowerCase().contains(query) ||
          song.subtitle.toLowerCase().contains(query);
      final matchesFavorite = !showFavoritesOnly || favoriteSongIds.contains(song.id);
      final matchesHistory = !showHistoryOnly || playHistoryIds.contains(song.id);
      final matchesDownloaded = !showDownloadedOnly || downloadedSongIds.contains(song.id);
      final matchesCategory = selectedCategoryId == null || song.categoryId == selectedCategoryId;
      return matchesQuery && matchesFavorite && matchesHistory && matchesDownloaded && matchesCategory;
    }).toList();
    if (showHistoryOnly) {
      filteredSongs.sort((a, b) => playHistoryIds.indexOf(a.id).compareTo(playHistoryIds.indexOf(b.id)));
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 4),
        if (homeCategories.isNotEmpty) ...[
          SizedBox(
            height: 104,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _categoryChoiceCard(title: 'همه', imageUrl: '', selected: selectedCategoryId == null,
                  onTap: () => setState(() => selectedCategoryId = null)),
                ...homeCategories.map((category) => _categoryChoiceCard(
                  title: (category['name'] ?? '').toString(),
                  imageUrl: (category['image_url'] ?? '').toString(),
                  selected: selectedCategoryId == (category['id'] ?? '').toString(),
                  onTap: () => setState(() => selectedCategoryId = (category['id'] ?? '').toString()),
                )),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (showPlaylistsOnly) ...[
          const SizedBox(height: 12),
          if (UserAuthService.instance.currentUser == null)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: gold.withValues(alpha: .30)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.lock_outline_rounded, color: gold, size: 38),
                  const SizedBox(height: 10),
                  const Text('ورود به حساب کاربری لازم است', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 7),
                  const Text(
                    'برای ساخت و مشاهده پلی‌لیست‌های شخصی، ابتدا وارد حساب شوید یا ثبت‌نام کنید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, height: 1.6),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => setState(() => selectedTab = 4),
                    icon: const Icon(Icons.person_outline),
                    label: const Text('ورود / ثبت‌نام'),
                    style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
                  ),
                ],
              ),
            )
          else ...[
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _createPlaylist,
                icon: const Icon(Icons.add),
                label: const Text('ساخت پلی‌لیست'),
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
              ),
            ),
            const SizedBox(height: 8),
            if (playlists.isEmpty)
              const Text('هنوز پلی‌لیستی نساخته‌اید.', style: TextStyle(color: muted))
            else
            ...playlists.map((playlist) {
              final ids = List<String>.from(playlist['song_ids'] ?? const []);
              final playlistSongs = songs.where((song) => ids.contains(song.id)).toList();
              return Card(
                color: surface,
                child: ExpansionTile(
                  leading: const Icon(Icons.queue_music, color: gold),
                  title: Text(playlist['name'].toString()),
                  subtitle: Text('${playlistSongs.length} آهنگ'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'تغییر نام پلی‌لیست',
                        icon: const Icon(Icons.edit_outlined, color: gold),
                        onPressed: () => _renamePlaylist(playlist),
                      ),
                      IconButton(
                        tooltip: 'حذف پلی‌لیست',
                        icon: const Icon(Icons.delete_outline, color: muted),
                        onPressed: () => _deletePlaylist(playlist['id'].toString()),
                      ),
                    ],
                  ),
                  children: playlistSongs.isEmpty
                      ? [const ListTile(title: Text('هنوز آهنگی به این پلی‌لیست اضافه نشده است.', style: TextStyle(color: muted)))]
                      : playlistSongs.map((song) => ListTile(
                          title: Text(song.title),
                          subtitle: Text(song.subtitle),
                          trailing: IconButton(
                            tooltip: 'حذف از پلی‌لیست',
                            icon: const Icon(Icons.remove_circle_outline, color: muted),
                            onPressed: () async {
                              setState(() {
                                ids.remove(song.id);
                                playlist['song_ids'] = ids;
                              });
                              await _savePlaylists();
                            },
                          ),
                          onTap: () => _openSong(songs.indexOf(song)),
                        )).toList(),
                ),
              );
            }),
          ],
        ],
        const SizedBox(height: 14),
        const SizedBox(height: 12),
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
          alignment: Alignment.centerRight,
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
          Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              showHistoryOnly ? 'هنوز آهنگی پخش نکرده‌اید.' : showFavoritesOnly ? 'هنوز آهنگی به علاقه‌مندی‌ها اضافه نکرده‌اید.' : showDownloadedOnly ? 'هنوز آهنگی دانلود نکرده‌اید.' : 'نتیجه‌ای برای جستجوی شما پیدا نشد.',
              style: const TextStyle(color: muted),
              textAlign: TextAlign.center,
            ),
          ))
        else
          ...filteredSongs.map((song) => _songTile(song, songs.indexOf(song))),
      ],
    );
  }

  Widget _aboutPage() {
    const members = [
      ('محمد صادق ناجی', 'نوازنده کیبورد', Icons.piano_rounded),
      ('میلاد اولیایی', 'خواننده', Icons.mic_rounded),
      ('علی اصغر خاکزاد', 'نوازنده پرکاشن', Icons.music_note_rounded),
      ('مهدی توکل', 'نوازنده ضرب و تمپو', Icons.album_rounded),
      ('محسن فتاحی', 'صدابردار و تنظیم صدا', Icons.graphic_eq_rounded),
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF21180D), Color(0xFF090909), Color(0xFF090909)],
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 36),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: gold.withValues(alpha: .55)),
              gradient: const LinearGradient(
                colors: [Color(0xFF59401F), Color(0xFF21180D), Color(0xFF100D09)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Column(
              children: [
                Image.asset('assets/images/avaye_kavir_logo.jpg', width: 92, height: 92, fit: BoxFit.contain),
                const SizedBox(height: 14),
                const Text('درباره آوای کویر', style: TextStyle(color: Color(0xFFFFD978), fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                const Text(
                  'آوای کویر، همراهی هنر و موسیقی؛ برای ساختن لحظه‌هایی ماندگار و خاطره‌انگیز.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, height: 1.9, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Align(
            alignment: Alignment.centerRight,
            child: Text('اعضای گروه', style: TextStyle(color: Color(0xFFFFD978), fontSize: 19, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 12),
          ...members.map((member) => Container(
            margin: const EdgeInsets.only(bottom: 11),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
            decoration: BoxDecoration(
              color: const Color(0xFF17130D),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: const Color(0xFF9B7138).withValues(alpha: .55)),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF3A2A16),
                    border: Border.all(color: gold.withValues(alpha: .7)),
                  ),
                  child: Icon(member.$3, color: gold, size: 23),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(member.$1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                      const SizedBox(height: 5),
                      Text(member.$2, style: const TextStyle(color: Color(0xFFD8B878), fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          )),
          const SizedBox(height: 10),
          const Text('آوای کویر؛ صدایی از دل کویر، برای دل‌ها', textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFD5B16C), fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _videosPage() => const VideoLibraryScreen();

  Widget _bookingPage() => const BookingScreen();

  Widget _profilePage() => UserAccountScreen(
    onOpenLibrary: (section) {
      setState(() {
        selectedTab = 1;
        selectedCategoryId = null;
        showFavoritesOnly = section == 'favorites';
        showPlaylistsOnly = section == 'playlists';
        showHistoryOnly = section == 'history';
        searchQuery = '';
      });
      if (section == 'favorites') _loadFavorites();
      if (section == 'playlists') _loadPlaylists();
      if (section == 'history') _loadPlayHistory();
    },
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

  Future<void> _shareSong(Song song) async {
    final text = '🎵 ${song.title}\n${song.subtitle}\n\nشنیدن آهنگ در آوای کویر:\n${song.audioUrl}\n\nhttps://avakv.ir';
    try {
      await Share.share(text, subject: 'آهنگ ${song.title} - آوای کویر');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اشتراک‌گذاری آهنگ انجام نشد.')),
      );
    }
  }

  Widget _songTile(Song song, int index) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .045)),
    ),
    child: Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openSong(index),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A2D1C),
                  borderRadius: BorderRadius.circular(13),
                ),
                clipBehavior: Clip.antiAlias,
                child: song.coverUrl != null && song.coverUrl!.isNotEmpty
                    ? Image.network(
                        song.coverUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(Icons.music_note, color: gold, size: 28),
                      )
                    : const Icon(Icons.music_note, color: gold, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      song.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                    if (song.duration.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        song.duration,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: muted, fontSize: 10),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Divider(height: 1, color: Color(0xFF35302A)),
        const SizedBox(height: 3),
        Row(
          textDirection: TextDirection.rtl,
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: isPlaying && selectedSong == index ? 'توقف' : 'پخش آهنگ',
              onPressed: () => _openSong(index),
              icon: Icon(
                isPlaying && selectedSong == index ? Icons.pause_circle_filled : Icons.play_circle_fill,
                color: gold,
                size: 30,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: downloadedSongIds.contains(song.id) ? 'ذخیره‌شده برای پخش آفلاین' : 'دانلود برای پخش آفلاین',
              onPressed: downloadedSongIds.contains(song.id) || downloadingSongIds.contains(song.id)
                  ? null
                  : () => _downloadSong(song),
              icon: downloadingSongIds.contains(song.id)
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: gold))
                  : Icon(
                      downloadedSongIds.contains(song.id) ? Icons.download_done : Icons.download_outlined,
                      color: downloadedSongIds.contains(song.id) ? gold : muted,
                    ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: favoriteSongIds.contains(song.id) ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
              onPressed: () => _toggleFavorite(song),
              icon: Icon(
                favoriteSongIds.contains(song.id) ? Icons.favorite : Icons.favorite_border,
                color: favoriteSongIds.contains(song.id) ? gold : muted,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'اشتراک‌گذاری آهنگ',
              onPressed: () => _shareSong(song),
              icon: const Icon(Icons.share_outlined, color: muted),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'افزودن به صف پخش',
              onPressed: () => _addSongToQueue(song),
              icon: const Icon(Icons.add_to_queue_rounded, color: gold),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'افزودن به پلی‌لیست',
              onPressed: () => _addSongToPlaylist(song),
              icon: const Icon(Icons.playlist_add, color: gold),
            ),
          ],
        ),
      ],
    ),
  );

}

class _TrackCommentsSection extends StatefulWidget {
  const _TrackCommentsSection({required this.song});

  final Song song;

  @override
  State<_TrackCommentsSection> createState() => _TrackCommentsSectionState();
}

class _TrackCommentsSectionState extends State<_TrackCommentsSection> {
  static const String _endpoint = 'https://avakv.ir/wp-json/avaye-kavir/v1/comments';
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void didUpdateWidget(covariant _TrackCommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) _loadComments();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final trackId = int.tryParse(widget.song.id);
      if (trackId == null) throw Exception('شناسه آهنگ معتبر نیست.');
      final response = await http.get(
        Uri.parse(_endpoint).replace(queryParameters: {'track_id': '$trackId'}),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200) {
        final message = decoded is Map ? (decoded['message'] ?? '').toString() : '';
        throw Exception(message.isNotEmpty ? message : 'دریافت نظرها انجام نشد.');
      }
      final items = decoded is Map && decoded['comments'] is List
          ? decoded['comments'] as List
          : const [];
      if (!mounted) return;
      setState(() {
        _comments = items.whereType<Map>().map((item) =>
          Map<String, dynamic>.from(item)).toList(growable: false);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _submitComment() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ثبت نظر ابتدا از بخش حساب کاربری وارد شوید.')),
      );
      return;
    }
    final comment = _controller.text.trim();
    if (comment.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لطفاً متن نظر را بنویسید.')),
      );
      return;
    }
    final trackId = int.tryParse(widget.song.id);
    if (trackId == null) return;

    setState(() => _sending = true);
    try {
      final token = UserAuthService.instance.sessionToken;
      if (token == null || token.isEmpty) throw Exception('اعتبار ورود دریافت نشد؛ دوباره وارد حساب شوید.');
      final response = await http.post(
        Uri.parse(_endpoint),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json; charset=utf-8',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'track_id': trackId, 'comment': comment}),
      ).timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map ? (decoded['message'] ?? '').toString() : '';
        throw Exception(message.isNotEmpty ? message : 'ثبت نظر انجام نشد.');
      }
      _controller.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نظر شما ثبت شد و پس از تأیید مدیر نمایش داده می‌شود.'),
          duration: Duration(seconds: 4),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openCommentForm() async {
    final user = UserAuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('برای ثبت نظر ابتدا از بخش حساب کاربری وارد شوید.')),
      );
      return;
    }
    _controller.clear();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF201A12),
          title: const Text('نظر شما درباره این آهنگ', style: TextStyle(color: gold)),
          content: TextField(
            controller: _controller,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textDirection: TextDirection.rtl,
            decoration: InputDecoration(
              hintText: 'متن نظر خود را بنویسید...',
              filled: true,
              fillColor: const Color(0xFF15120D),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton.icon(
              onPressed: _sending ? null : () async {
                Navigator.pop(dialogContext);
                await _submitComment();
              },
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('ارسال نظر'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF17130D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: gold.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.rate_review_outlined, color: gold, size: 21),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('نظر کاربران', style: TextStyle(
                  color: gold, fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              IconButton(
                tooltip: 'بارگذاری دوباره نظرها',
                onPressed: _loading ? null : _loadComments,
                icon: const Icon(Icons.refresh_rounded, color: gold, size: 21),
              ),
            ],
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 42,
            child: OutlinedButton.icon(
              onPressed: _sending ? null : _openCommentForm,
              icon: const Icon(Icons.edit_note_rounded, size: 20),
              label: const Text('ثبت نظر درباره این آهنگ'),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(color: gold, strokeWidth: 2),
            ))
          else if (_error != null)
            Row(
              children: [
                const Icon(Icons.info_outline, color: muted, size: 17),
                const SizedBox(width: 7),
                Expanded(child: Text(_error!, style: const TextStyle(color: muted, fontSize: 12))),
              ],
            )
          else if (_comments.isEmpty)
            const Text('هنوز نظری برای این آهنگ منتشر نشده است.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.8))
          else
            ..._comments.map((item) => Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFF211B12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: gold.withValues(alpha: .16)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text((item['name'] ?? 'کاربر آوای کویر').toString(),
                    style: const TextStyle(color: gold, fontWeight: FontWeight.w600, fontSize: 12)),
                  const SizedBox(height: 6),
                  Text((item['comment'] ?? '').toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.8)),
                ],
              ),
            )),
        ],
      ),
    );
  }
}

class Song {
  final String id;
  final String title;
  final String subtitle;
  final String duration;
  final String? audioUrl;
  final String? coverUrl;
  final int playCount;
  final String lyrics;
  final String categoryId;
  final String keyboardPlayer;
  final String percussionPlayer;
  final String drumsPlayer;
  final String soundEngineer;
  bool get hasCrew => keyboardPlayer.trim().isNotEmpty || percussionPlayer.trim().isNotEmpty || drumsPlayer.trim().isNotEmpty || soundEngineer.trim().isNotEmpty;
  const Song({required this.id, required this.title, required this.subtitle, required this.duration, this.audioUrl, this.coverUrl, this.playCount = 0, this.lyrics = '', this.categoryId = '', this.keyboardPlayer = '', this.percussionPlayer = '', this.drumsPlayer = '', this.soundEngineer = ''});
}

class _CircularEqualizerPainter extends CustomPainter {
  final double animationValue;
  const _CircularEqualizerPainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const count = 56;
    const baseRadius = 111.0;
    final paint = Paint()
      ..color = const Color(0xFFFFC94F).withValues(alpha: .95)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 - math.pi / 2;
      final wave = math.sin(animationValue * math.pi * 2 + i * .63).abs();
      final length = 4.0 + wave * 9.0;
      final inner = Offset(
        center.dx + math.cos(angle) * baseRadius,
        center.dy + math.sin(angle) * baseRadius,
      );
      final outer = Offset(
        center.dx + math.cos(angle) * (baseRadius + length),
        center.dy + math.sin(angle) * (baseRadius + length),
      );
      canvas.drawLine(inner, outer, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CircularEqualizerPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}


// Build trigger: verify startup update prompt from installed build 228.

// Build trigger: publish build 231 to verify automatic startup update detection.
