import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/wordpress_api_service.dart';

const _managerGold = Color(0xFFD6AD62);
const _managerPanel = Color(0xFF1B1B1B);
const _managerMuted = Color(0xFF9A9A9A);

class AccountManagerScreen extends StatefulWidget {
  const AccountManagerScreen({super.key});
  @override
  State<AccountManagerScreen> createState() => _AccountManagerScreenState();
}

class _AccountManagerScreenState extends State<AccountManagerScreen> {
  final _api = WordPressApiService.instance;
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String _managerName = 'مدیر آوای کویر';
  int _section = 0;
  List<Map<String, dynamic>> _tracks = [];
  List<Map<String, dynamic>> _videos = [];
  List<Map<String, dynamic>> _bookings = [];
  Map<String, dynamic> _statistics = {};
  List<Map<String, dynamic>> _publicReferrals = [];
  String _bannerTitle = 'آوای کویر';
  String _bannerSubtitle = 'موسیقی برای لحظه‌های ماندگار';
  String _bannerImage = '';
  List<Map<String, dynamic>> _banners = [];
  List<Map<String, dynamic>> _categories = [];

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() { _username.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _restore() async {
    await _api.restoreSession();
    if (_api.isLoggedIn) await _refresh();
    if (mounted) setState(() {});
  }

  Future<void> _login() async {
    setState(() => _busy = true);
    try {
      final result = await _api.login(_username.text.trim(), _password.text.trim());
      _managerName = (result['name'] ?? 'مدیر آوای کویر').toString();
      await _refresh();
    } catch (e) {
      if (mounted) _message('اطلاعات ورود صحیح نیست یا حساب شما دسترسی مدیریتی ندارد.');
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _busy = true);
    try {
      final tracks = await _api.adminTracks();
      final videos = await _api.adminVideos();
      final bookings = await _api.adminBookings();
      final homeConfig = await _api.adminHomeConfig();
      final statistics = await _api.adminStatistics();
      final publicReferrals = await _api.adminPublicReferrals();
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _videos = videos;
        _bookings = bookings;
        _statistics = statistics;
        _publicReferrals = List<Map<String, dynamic>>.from(publicReferrals['items'] ?? const []);
        _bannerTitle = (homeConfig['banner_title'] ?? 'آوای کویر').toString();
        _bannerSubtitle = (homeConfig['banner_subtitle'] ?? 'موسیقی برای لحظه‌های ماندگار').toString();
        _bannerImage = (homeConfig['banner_image'] ?? '').toString();
        _banners = List<Map<String, dynamic>>.from(homeConfig['banners'] ?? const []);
        if (_banners.isEmpty && _bannerImage.isNotEmpty) {
          _banners = [{'id': 'legacy-banner', 'image_url': _bannerImage, 'link_url': '', 'interval_seconds': 5}];
        }
        _categories = List<Map<String, dynamic>>.from(homeConfig['categories'] ?? const []);
      });
    } catch (e) {
      if (mounted) _message('دریافت اطلاعات ناموفق بود: ' + e.toString());
    } finally { if (mounted) setState(() => _busy = false); }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<Map<String, dynamic>?> _upload(
    List<String> extensions, {
    void Function(int sentBytes, int totalBytes)? onProgress,
    void Function(void Function() cancel)? onCancelReady,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    final Uint8List? bytes = file.bytes;
    if (bytes == null) throw Exception('خواندن فایل انتخاب‌شده ممکن نشد.');
    return _api.uploadMedia(
      bytes: bytes,
      fileName: file.name,
      onProgress: onProgress,
      onCancelReady: onCancelReady,
    );
  }

  // Audio upload supports progress, cancellation, and a copyable saved-file URL.
  Future<void> _addTrack() async {
    final title = TextEditingController();
    final artist = TextEditingController(text: 'میلاد اولیایی');
    final album = TextEditingController();
    final duration = TextEditingController();
    final lyrics = TextEditingController();
    final keyboardPlayer = TextEditingController(text: 'محمد صادق ناجی');
    final percussionPlayer = TextEditingController(text: 'علی اصغر خاکزاد');
    final drumsPlayer = TextEditingController(text: 'مهدی توکل');
    final soundEngineer = TextEditingController(text: 'محسن فتاحی');
    String? audioUrl, categoryId;
    int? coverId;
    bool uploading = false;
    bool uploadCancelled = false;
    VoidCallback? cancelUpload;
    double uploadProgress = 0;
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
        backgroundColor: _managerPanel,
        title: const Text('افزودن آهنگ'),
        content: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          _input(artist, 'نام خواننده'),
          _input(title, 'نام آهنگ', required: true),
          _input(album, 'نام آلبوم'),
          _input(duration, 'مدت آهنگ'),
          const SizedBox(height: 8),
          const Align(alignment: Alignment.centerRight, child: Text('عوامل و نوازندگان', style: TextStyle(color: _managerGold, fontWeight: FontWeight.bold))),
          const SizedBox(height: 8),
          _input(keyboardPlayer, 'نوازنده کیبورد'),
          _input(percussionPlayer, 'نوازنده پرکاشن'),
          _input(drumsPlayer, 'نوازنده ضرب و تمپو'),
          _input(soundEngineer, 'صدابردار و تنظیم صدا'),
          DropdownButtonFormField<String>(
            value: categoryId,
            decoration: const InputDecoration(labelText: 'دسته‌بندی آهنگ', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<String>(value: null, child: Text('بدون دسته‌بندی')),
              ..._categories.map((item) => DropdownMenuItem<String>(value: item['id'].toString(), child: Text(item['name'].toString()))),
            ],
            onChanged: (value) => refresh(() => categoryId = value),
          ),
          const SizedBox(height: 10),
          _input(lyrics, 'متن ترانه', multiline: true),
          if (uploading) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: uploadProgress,
              color: _managerGold,
              backgroundColor: Colors.white12,
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: Text(
                'در حال آپلود: ${(uploadProgress * 100).round()}٪',
                style: const TextStyle(color: _managerGold, fontSize: 12),
              )),
              TextButton.icon(
                onPressed: cancelUpload == null ? null : () {
                  uploadCancelled = true;
                  cancelUpload?.call();
                  refresh(() { uploading = false; uploadProgress = 0; cancelUpload = null; });
                  _message('آپلود لغو شد.');
                },
                icon: const Icon(Icons.close, size: 18),
                label: const Text('لغو آپلود'),
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              ),
            ]),
          ],
          OutlinedButton.icon(
            onPressed: uploading ? null : () async {
              refresh(() { uploading = true; uploadProgress = 0; uploadCancelled = false; cancelUpload = null; });
              try {
                final file = await _upload(
                  ['mp3','m4a','aac','wav'],
                  onProgress: (sent, total) {
                    if (ctx.mounted) refresh(() => uploadProgress = total > 0 ? (sent / total).clamp(0.0, 0.99) : 0);
                  },
                  onCancelReady: (cancel) {
                    if (ctx.mounted) refresh(() => cancelUpload = cancel);
                  },
                );
                if (file != null) refresh(() { audioUrl = (file['source_url'] ?? '').toString(); uploadProgress = 1; });
              } catch(e) { if(mounted && !uploadCancelled) _message(e.toString()); }
              finally { if (ctx.mounted) refresh(() { uploading = false; cancelUpload = null; }); }
            },
            icon: const Icon(Icons.audio_file), label: Text(audioUrl == null ? 'بارگذاری فایل آهنگ' : 'فایل صوتی انتخاب شد'),
          ),
          if (audioUrl != null && audioUrl!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: Text('آدرس فایل ذخیره‌شده', style: TextStyle(color: _managerGold, fontWeight: FontWeight.w600))),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(border: Border.all(color: _managerGold.withOpacity(.55)), borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Expanded(child: SelectableText(audioUrl!, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11, color: Colors.white70))),
                IconButton(tooltip: 'کپی آدرس', onPressed: () async { await Clipboard.setData(ClipboardData(text: audioUrl!)); if (ctx.mounted) _message('آدرس فایل کپی شد.'); }, icon: const Icon(Icons.copy, color: _managerGold)),
              ]),
            ),
          ],
          OutlinedButton.icon(
            onPressed: uploading ? null : () async {
              try { final file = await _upload(['jpg','jpeg','png','webp']); if (file != null) refresh(() => coverId = int.tryParse(file['id'].toString())); }
              catch(e) { if(mounted) _message(e.toString()); }
            },
            icon: const Icon(Icons.image), label: Text(coverId == null ? 'بارگذاری کاور آهنگ' : 'کاور انتخاب شد'),
          ),
        ]))),
        actions: [
          TextButton(onPressed: uploading ? null : () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: uploading ? null : () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      ))),
    );
    if (ok == true) {
      if (!form.currentState!.validate() || audioUrl == null || audioUrl!.isEmpty) {
        _message('نام آهنگ و فایل صوتی را انتخاب کنید.');
      } else {
        await _perform(() => _api.saveTrack(
          title: title.text, artist: artist.text, album: album.text, duration: duration.text,
          audioUrl: audioUrl!, lyrics: lyrics.text, coverMediaId: coverId, categoryId: categoryId,
          keyboardPlayer: keyboardPlayer.text, percussionPlayer: percussionPlayer.text,
          drumsPlayer: drumsPlayer.text, soundEngineer: soundEngineer.text,
        ));
      }
    }
    title.dispose(); artist.dispose(); album.dispose(); duration.dispose(); lyrics.dispose();
    keyboardPlayer.dispose(); percussionPlayer.dispose(); drumsPlayer.dispose(); soundEngineer.dispose();
  }

  Future<void> _addVideo() async {
    final title = TextEditingController();
    final description = TextEditingController();
    final duration = TextEditingController();
    String? videoUrl;
    int? coverId;
    bool uploading = false;
    bool uploadCancelled = false;
    VoidCallback? cancelUpload;
    double uploadProgress = 0;
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _managerPanel,
          title: const Text('افزودن ویدئو / ریلز'),
          content: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
            _input(title, 'عنوان ویدئو یا ریلز', required: true),
            _input(description, 'توضیحات'),
            _input(duration, 'مدت ویدئو'),
            if (uploading) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: uploadProgress, color: _managerGold, backgroundColor: Colors.white12),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Text('در حال آپلود: ${(uploadProgress * 100).round()}٪', style: const TextStyle(color: _managerGold, fontSize: 12))),
                TextButton.icon(
                  onPressed: cancelUpload == null ? null : () {
                    uploadCancelled = true;
                    cancelUpload?.call();
                    refresh(() { uploading = false; uploadProgress = 0; cancelUpload = null; });
                    _message('آپلود ویدئو لغو شد.');
                  },
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('لغو آپلود'),
                  style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                ),
              ]),
            ],
            OutlinedButton.icon(
              onPressed: uploading ? null : () async {
                refresh(() { uploading = true; uploadProgress = 0; uploadCancelled = false; cancelUpload = null; });
                try {
                  final file = await _upload(
                    ['mp4','m4v','mov','webm'],
                    onProgress: (sent, total) {
                      if (ctx.mounted) refresh(() => uploadProgress = total > 0 ? (sent / total).clamp(0.0, 0.99) : 0);
                    },
                    onCancelReady: (cancel) {
                      if (ctx.mounted) refresh(() => cancelUpload = cancel);
                    },
                  );
                  if (file != null) refresh(() {
                    videoUrl = (file['source_url'] ?? '').toString();
                    uploadProgress = 1;
                  });
                } catch(e) {
                  if (mounted && !uploadCancelled) _message(e.toString());
                } finally {
                  if (ctx.mounted) refresh(() { uploading = false; cancelUpload = null; });
                }
              },
              icon: const Icon(Icons.video_file),
              label: Text(videoUrl == null ? 'بارگذاری فایل ویدئو / ریلز' : 'فایل ویدئو انتخاب شد'),
            ),
            if (videoUrl != null && videoUrl!.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Align(alignment: Alignment.centerRight, child: Text('آدرس فایل ذخیره‌شده', style: TextStyle(color: _managerGold, fontWeight: FontWeight.w600))),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(border: Border.all(color: _managerGold.withOpacity(.55)), borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  Expanded(child: SelectableText(videoUrl!, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11, color: Colors.white70))),
                  IconButton(
                    tooltip: 'کپی آدرس',
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: videoUrl!));
                      if (ctx.mounted) _message('آدرس فایل کپی شد.');
                    },
                    icon: const Icon(Icons.copy, color: _managerGold),
                  ),
                ]),
              ),
            ],
            OutlinedButton.icon(
              onPressed: uploading ? null : () async {
                try {
                  final file = await _upload(['jpg','jpeg','png','webp']);
                  if (file != null) refresh(() => coverId = int.tryParse(file['id'].toString()));
                } catch(e) { if(mounted) _message(e.toString()); }
              },
              icon: const Icon(Icons.image),
              label: Text(coverId == null ? 'بارگذاری تصویر کاور' : 'کاور انتخاب شد'),
            ),
          ]))),
          actions: [
            TextButton(onPressed: uploading ? null : () => Navigator.pop(ctx, false), child: const Text('انصراف')),
            FilledButton(onPressed: uploading ? null : () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
          ],
        ),
      )),
    );
    if (ok == true) {
      if (!form.currentState!.validate() || videoUrl == null || videoUrl!.isEmpty) {
        _message('عنوان و فایل ویدئو را انتخاب کنید.');
      } else {
        await _perform(() => _api.saveVideo(title: title.text, description: description.text, duration: duration.text, videoUrl: videoUrl!, coverMediaId: coverId));
      }
    }
    title.dispose(); description.dispose(); duration.dispose();
  }

  Widget _input(TextEditingController controller, String label, {bool required = false, bool multiline = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: TextFormField(controller: controller, minLines: multiline ? 4 : 1, maxLines: multiline ? 10 : 1,
      validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'این فیلد الزامی است.' : null : null,
      decoration: InputDecoration(labelText: label, filled: true, fillColor: Colors.black26, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
  );

  Future<void> _perform<T>(Future<T> Function() task) async {
    setState(() => _busy = true);
    try { await task(); await _refresh(); }
    catch(e) { if(mounted) _message('عملیات انجام نشد: ' + e.toString()); }
    finally { if(mounted) setState(() => _busy = false); }
  }

  Future<void> _editTrack(Map<String, dynamic> item) async {
    final title = TextEditingController(text: (item['title'] ?? '').toString());
    final artist = TextEditingController(text: (item['artist'] ?? '').toString());
    final album = TextEditingController(text: (item['album'] ?? '').toString());
    final duration = TextEditingController(text: (item['duration'] ?? '').toString());
    final audio = TextEditingController(text: (item['audio_url'] ?? '').toString());
    final lyrics = TextEditingController(text: (item['lyrics'] ?? '').toString());
    final keyboardPlayer = TextEditingController(text: (item['keyboard_player'] ?? 'محمد صادق ناجی').toString());
    final percussionPlayer = TextEditingController(text: (item['percussion_player'] ?? 'علی اصغر خاکزاد').toString());
    final drumsPlayer = TextEditingController(text: (item['drums_player'] ?? 'مهدی توکل').toString());
    final soundEngineer = TextEditingController(text: (item['sound_engineer'] ?? 'محسن فتاحی').toString());
    final form = GlobalKey<FormState>();
    int? coverId;
    bool coverUploading = false;
    double coverUploadProgress = 0;
    String? selectedCoverUrl;
    String? categoryId = (item['category_id'] ?? '').toString().isEmpty ? null : item['category_id'].toString();
    if (!_categories.any((value) => value['id'].toString() == categoryId)) categoryId = null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
        backgroundColor: _managerPanel,
        title: const Text('ویرایش آهنگ'),
        content: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          _input(title, 'نام آهنگ', required: true),
          _input(artist, 'نام خواننده'),
          _input(album, 'نام آلبوم'),
          _input(duration, 'مدت آهنگ'),
          const SizedBox(height: 8),
          const Align(alignment: Alignment.centerRight, child: Text('عوامل و نوازندگان', style: TextStyle(color: _managerGold, fontWeight: FontWeight.bold))),
          const SizedBox(height: 8),
          _input(keyboardPlayer, 'نوازنده کیبورد'),
          _input(percussionPlayer, 'نوازنده پرکاشن'),
          _input(drumsPlayer, 'نوازنده ضرب و تمپو'),
          _input(soundEngineer, 'صدابردار و تنظیم صدا'),
          DropdownButtonFormField<String>(
            value: categoryId,
            decoration: const InputDecoration(labelText: 'دسته‌بندی آهنگ', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<String>(value: null, child: Text('بدون دسته‌بندی')),
              ..._categories.map((value) => DropdownMenuItem<String>(value: value['id'].toString(), child: Text(value['name'].toString()))),
            ],
            onChanged: (value) => refresh(() => categoryId = value),
          ),
          const SizedBox(height: 10),
          _input(audio, 'آدرس فایل صوتی', required: true),
          _input(lyrics, 'متن ترانه', multiline: true),
          if (selectedCoverUrl != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                selectedCoverUrl!,
                height: 130,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(
                  height: 60,
                  child: Center(child: Text('پیش‌نمایش کاور در دسترس نیست')),
                ),
              ),
            ),
          ],
          OutlinedButton.icon(
            onPressed: coverUploading ? null : () async {
              try {
                final picked = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
                  withData: true,
                );
                if (picked == null || picked.files.isEmpty) return;
                final selected = picked.files.single;
                final bytes = selected.bytes;
                if (bytes == null) throw Exception('خواندن تصویر انتخاب‌شده ممکن نشد.');
                refresh(() { coverUploading = true; coverUploadProgress = 0; });
                final file = await _api.uploadMedia(
                  bytes: bytes,
                  fileName: selected.name,
                  onProgress: (sent, total) {
                    if (ctx.mounted) refresh(() {
                      coverUploadProgress = total > 0 ? (sent / total).clamp(0.0, 1.0) : 0;
                    });
                  },
                );
                if (ctx.mounted) {
                  refresh(() {
                    coverId = int.tryParse(file['id'].toString());
                    selectedCoverUrl = (file['source_url'] ?? '').toString();
                    coverUploadProgress = 1;
                  });
                  if (coverId != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('کاور با موفقیت آپلود شد؛ برای ثبت نهایی ذخیره تغییرات را بزن.')),
                    );
                  } else {
                    throw Exception('سرور شناسه کاور را برنگرداند.');
                  }
                }
              } catch(e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('آپلود کاور ناموفق بود: ' + e.toString())),
                  );
                }
              } finally {
                if (ctx.mounted) refresh(() => coverUploading = false);
              }
            },
            icon: coverUploading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.image),
            label: Text(coverUploading ? 'در حال آپلود کاور...' : coverId == null ? 'تغییر کاور آهنگ' : 'کاور آپلود شد؛ تغییر دوباره'),
          ),
          if (coverUploading) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: coverUploadProgress,
              color: _managerGold,
              backgroundColor: Colors.white12,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'در حال آپلود کاور: ${(coverUploadProgress * 100).round()}٪',
                style: const TextStyle(color: _managerGold, fontSize: 12),
              ),
            ),
          ],
        ]))),
        actions: [
          TextButton(onPressed: coverUploading ? null : () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: coverUploading ? null : () => Navigator.pop(ctx, true), child: const Text('ذخیره تغییرات')),
        ],
      ))),
    );
    if (ok == true && form.currentState!.validate()) {
      await _perform(() => _api.saveTrack(
        id: item['id'].toString(), title: title.text, artist: artist.text, album: album.text,
        duration: duration.text, audioUrl: audio.text, lyrics: lyrics.text,
        coverMediaId: coverId, categoryId: categoryId,
        keyboardPlayer: keyboardPlayer.text, percussionPlayer: percussionPlayer.text,
        drumsPlayer: drumsPlayer.text, soundEngineer: soundEngineer.text,
      ));
    }
    title.dispose(); artist.dispose(); album.dispose(); duration.dispose(); audio.dispose(); lyrics.dispose();
    keyboardPlayer.dispose(); percussionPlayer.dispose(); drumsPlayer.dispose(); soundEngineer.dispose();
  }

  Future<void> _editVideo(Map<String, dynamic> item) async {
    final title = TextEditingController(text: (item['title'] ?? '').toString());
    final description = TextEditingController(text: (item['description'] ?? '').toString());
    final duration = TextEditingController(text: (item['duration'] ?? '').toString());
    final video = TextEditingController(text: (item['video_url'] ?? '').toString());
    final form = GlobalKey<FormState>();
    int? coverId;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: _managerPanel, title: const Text('ویرایش موزیک‌ویدئو'),
      content: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _input(title, 'عنوان ویدئو', required: true), _input(description, 'توضیحات'),
        _input(duration, 'مدت ویدئو'), _input(video, 'آدرس فایل ویدئو', required: true),
        OutlinedButton.icon(onPressed: () async {
          try { final file = await _upload(['jpg','jpeg','png','webp']); if (file != null) coverId = int.tryParse(file['id'].toString()); }
          catch(e) { if(mounted) _message(e.toString()); }
        }, icon: const Icon(Icons.image), label: const Text('تغییر تصویر کاور')),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره تغییرات')),
      ],
    ));
    if (ok == true) {
      if (form.currentState!.validate()) {
        await _perform(() => _api.saveVideo(id: item['id'].toString(), title: title.text,
          description: description.text, duration: duration.text, videoUrl: video.text, coverMediaId: coverId));
      }
    }
    title.dispose(); description.dispose(); duration.dispose(); video.dispose();
  }

  Future<void> _delete(String kind, Map<String, dynamic> item) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: _managerPanel, title: const Text('حذف مورد'),
      content: Text('آیا «' + (item['title'] ?? '').toString() + '» حذف شود؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (yes != true) return;
    await _perform(() async {
      if (kind == 'track') { await _api.deleteTrack(item['id'].toString()); }
      else { await _api.deleteVideo(item['id'].toString()); }
    });
  }

  Future<void> _bookingStatus(Map<String, dynamic> item, String status) async {
    await _perform(() => _api.updateBooking(item['id'].toString(), status));
  }

  Future<void> _saveHomepage() async {
    await _perform(() => _api.saveHomeConfig(
      bannerTitle: _bannerTitle,
      bannerSubtitle: _bannerSubtitle,
      bannerImage: _bannerImage,
      banners: _banners,
      categories: _categories,
    ));
    if (mounted) _message('تنظیمات صفحه اصلی ذخیره شد.');
  }

  Future<void> _editBanner([Map<String, dynamic>? existing]) async {
    final image = TextEditingController(text: (existing?['image_url'] ?? '').toString());
    final link = TextEditingController(text: (existing?['link_url'] ?? '').toString());
    final seconds = TextEditingController(text: (existing?['interval_seconds'] ?? 5).toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refreshDialog) => AlertDialog(
        backgroundColor: _managerPanel,
        title: Text(existing == null ? 'افزودن بنر' : 'ویرایش بنر'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: image, decoration: const InputDecoration(labelText: 'آدرس تصویر بنر', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                final file = await _upload(['jpg','jpeg','png','webp']);
                if (file != null) refreshDialog(() => image.text = (file['source_url'] ?? '').toString());
              } catch (e) { if (mounted) _message(e.toString()); }
            },
            icon: const Icon(Icons.image), label: const Text('انتخاب و بارگذاری تصویر'),
          ),
          const SizedBox(height: 8),
          TextFormField(controller: link, keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'لینک با لمس بنر (اختیاری)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextFormField(controller: seconds, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'مدت نمایش به ثانیه (۲ تا ۶۰)', border: OutlineInputBorder())),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      )),
    );
    if (ok == true) {
      final imageUrl = image.text.trim();
      final parsedSeconds = int.tryParse(seconds.text.trim()) ?? 5;
      if (imageUrl.isEmpty) {
        _message('ابتدا تصویر بنر را انتخاب یا آدرس آن را وارد کن.');
      } else {
        final banner = {
          'id': (existing?['id'] ?? DateTime.now().microsecondsSinceEpoch.toString()).toString(),
          'image_url': imageUrl,
          'link_url': link.text.trim(),
          'interval_seconds': parsedSeconds.clamp(2, 60),
        };
        setState(() {
          if (existing == null) {
            _banners.add(banner);
          } else {
            final index = _banners.indexWhere((item) => item['id'] == existing['id']);
            if (index >= 0) _banners[index] = banner;
          }
        });
        await _saveHomepage();
      }
    }
    image.dispose();
    link.dispose();
    seconds.dispose();
  }

  Future<void> _deleteBanner(Map<String, dynamic> item) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: _managerPanel,
      title: const Text('حذف بنر'),
      content: const Text('این بنر از اسلایدر حذف شود؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (yes != true) return;
    setState(() => _banners.removeWhere((value) => value['id'] == item['id']));
    await _saveHomepage();
  }

  Future<void> _editCategory([Map<String, dynamic>? existing]) async {
    final name = TextEditingController(text: (existing?['name'] ?? '').toString());
    final image = TextEditingController(text: (existing?['image_url'] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refreshDialog) => AlertDialog(
        backgroundColor: _managerPanel,
        title: Text(existing == null ? 'افزودن دسته‌بندی' : 'ویرایش دسته‌بندی'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          _input(name, 'نام دسته‌بندی', required: true),
          TextFormField(controller: image, readOnly: true,
            decoration: const InputDecoration(labelText: 'تصویر دسته‌بندی', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                final file = await _upload(['jpg','jpeg','png','webp']);
                if (file != null) refreshDialog(() => image.text = (file['source_url'] ?? '').toString());
              } catch (e) { if (mounted) _message(e.toString()); }
            },
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('انتخاب و بارگذاری عکس'),
          ),
          if (image.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(image.text, height: 100, width: double.infinity, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox(height: 60, child: Center(child: Text('پیش‌نمایش تصویر در دسترس نیست')))),
              ),
            ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ذخیره')),
        ],
      )),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      setState(() {
        if (existing == null) {
          _categories.add({'id': DateTime.now().microsecondsSinceEpoch.toString(), 'name': name.text.trim(), 'image_url': image.text.trim()});
        } else {
          final index = _categories.indexWhere((item) => item['id'] == existing['id']);
          if (index >= 0) _categories[index] = {'id': existing['id'], 'name': name.text.trim(), 'image_url': image.text.trim()};
        }
      });
      await _saveHomepage();
    }
    name.dispose();
    image.dispose();
  }

  Future<void> _deleteCategory(Map<String, dynamic> item) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: _managerPanel,
      title: const Text('حذف دسته‌بندی'),
      content: Text('«${item['name']}» حذف شود؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (yes != true) return;
    setState(() => _categories.removeWhere((value) => value['id'] == item['id']));
    await _saveHomepage();
  }

  @override
  Widget build(BuildContext context) {
    if (!_api.isLoggedIn) return _loginPage();
    return RefreshIndicator(
      color: _managerGold, onRefresh: _refresh,
      child: ListView(padding: const EdgeInsets.fromLTRB(18, 22, 18, 110), children: [
        Row(children: [
          const Expanded(child: Text('مدیریت آوای کویر', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh, color: _managerGold)),
          IconButton(onPressed: () async { await _api.logout(); if(mounted) setState(() {}); }, icon: const Icon(Icons.logout, color: _managerMuted)),
        ]),
        Text('خوش آمدید، ' + _managerName, style: const TextStyle(color: _managerMuted)),
        const SizedBox(height: 18),
        Wrap(spacing: 8, children: [
          _chip('آهنگ‌ها', 0), _chip('ویدئوها', 1), _chip('رزروها', 2), _chip('صفحه اصلی', 3), _chip('آمار', 4), _chip('کد دعوت عمومی', 5),
        ]),
        const SizedBox(height: 16),
        if (_busy) const LinearProgressIndicator(color: _managerGold),
        if (_section == 0) ...[
          FilledButton.icon(onPressed: _busy ? null : _addTrack, icon: const Icon(Icons.add), label: const Text('افزودن آهنگ')),
          const SizedBox(height: 10),
          ..._tracks.map((item) => _contentItem(item, 'track')),
        ] else if (_section == 1) ...[
          FilledButton.icon(onPressed: _busy ? null : _addVideo, icon: const Icon(Icons.add), label: const Text('افزودن موزیک‌ویدئو')),
          const SizedBox(height: 10),
          ..._videos.map((item) => _contentItem(item, 'video')),
        ] else if (_section == 2) ...[
          if (_bookings.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('درخواستی ثبت نشده است.', style: TextStyle(color: _managerMuted))),
          ..._bookings.map(_bookingItem),
        ] else if (_section == 3) ...[
          const Text('اسلایدر بنرهای صفحه اصلی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('برای هر بنر تصویر، لینک دلخواه و مدت نمایش جداگانه تعیین کن.',
            style: TextStyle(color: _managerMuted)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : () => _editBanner(),
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('افزودن بنر جدید'),
          ),
          const SizedBox(height: 8),
          if (_banners.isEmpty)
            const Padding(padding: EdgeInsets.all(12), child: Text('هنوز بنری ثبت نشده است.', style: TextStyle(color: _managerMuted))),
          ..._banners.asMap().entries.map((entry) {
            final item = entry.value;
            final linkText = (item['link_url'] ?? '').toString();
            return Card(
              color: _managerPanel,
              child: ListTile(
                leading: const Icon(Icons.image_outlined, color: _managerGold),
                title: Text('بنر ${entry.key + 1}'),
                subtitle: Text(
                  'مدت نمایش: ${item['interval_seconds'] ?? 5} ثانیه\\n${linkText.isEmpty ? 'بدون لینک' : linkText}',
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: Wrap(children: [
                  IconButton(onPressed: _busy ? null : () => _editBanner(item),
                    icon: const Icon(Icons.edit, color: _managerGold)),
                  IconButton(onPressed: _busy ? null : () => _deleteBanner(item),
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent)),
                ]),
              ),
            );
          }),
          const SizedBox(height: 8),
          FilledButton.icon(onPressed: _busy ? null : _saveHomepage, icon: const Icon(Icons.save), label: const Text('ذخیره تنظیمات بنرها')),
          const Divider(height: 30, color: Colors.white24),
          Row(children: [
            const Expanded(child: Text('دسته‌بندی‌ها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            IconButton(onPressed: _editCategory, icon: const Icon(Icons.add_circle, color: _managerGold)),
          ]),
          if (_categories.isEmpty) const Text('هنوز دسته‌بندی اضافه نشده است.', style: TextStyle(color: _managerMuted)),
          ..._categories.map((item) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: (item['image_url'] ?? '').toString().isNotEmpty
              ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(item['image_url'].toString(), width: 44, height: 44, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.category_outlined, color: _managerGold)))
              : const Icon(Icons.category_outlined, color: _managerGold),
            title: Text((item['name'] ?? '').toString()),
            subtitle: Text((item['image_url'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Wrap(children: [
              IconButton(onPressed: () => _editCategory(item), icon: const Icon(Icons.edit, color: _managerGold)),
              IconButton(onPressed: () => _deleteCategory(item), icon: const Icon(Icons.delete_outline, color: Colors.redAccent)),
            ]),
          )),
        ] else if (_section == 4) ...[
          const Text('آمار برنامه', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _statCard('نصب برنامه', _statistics['total_installs'], Icons.download_done_rounded)),
            const SizedBox(width: 10),
            Expanded(child: _statCard('پخش آهنگ‌ها', _statistics['total_plays'], Icons.play_circle_outline_rounded)),
          ]),
          const SizedBox(height: 18),
          const Text('آمار پخش هر آهنگ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if ((_statistics['tracks'] as List? ?? const []).isEmpty)
            const Padding(padding: EdgeInsets.all(14), child: Text('هنوز آماری ثبت نشده است.', style: TextStyle(color: _managerMuted))),
          ...List<Map<String, dynamic>>.from(_statistics['tracks'] ?? const []).map((item) => Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(color: _managerPanel, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.music_note_rounded, color: _managerGold),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((item['title'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                Text((item['artist'] ?? '').toString(), style: const TextStyle(color: _managerMuted, fontSize: 12)),
              ])),
              Text('${item['play_count'] ?? 0} پخش', style: const TextStyle(color: _managerGold, fontWeight: FontWeight.bold)),
            ]),
          )),
        ] else ...[
          const Text('کد دعوت عمومی آوای کویر', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('این کد بدون پاداش مالی است و فقط برای آمار ثبت‌نام‌ها استفاده می‌شود.', style: TextStyle(color: _managerMuted)),
          const SizedBox(height: 14),
          Card(color: _managerPanel, child: ListTile(
            title: const Text('AVAYEKVR', textDirection: TextDirection.ltr, style: TextStyle(color: _managerGold, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
            subtitle: Text('تعداد ثبت‌نام‌ها: ${_publicReferrals.length}'),
            trailing: IconButton(tooltip: 'کپی کد', icon: const Icon(Icons.copy, color: _managerGold),
              onPressed: () async { await Clipboard.setData(const ClipboardData(text: 'AVAYEKVR')); if (mounted) _message('کد عمومی کپی شد.'); }),
          )),
          const SizedBox(height: 12),
          const Text('ثبت‌نام‌کنندگان', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          if (_publicReferrals.isEmpty)
            const Padding(padding: EdgeInsets.all(18), child: Text('هنوز ثبت‌نامی با کد عمومی انجام نشده است.', style: TextStyle(color: _managerMuted))),
          ..._publicReferrals.map((item) => Card(color: _managerPanel, child: ListTile(
            leading: const Icon(Icons.person_outline, color: _managerGold),
            title: Text((item['name'] ?? 'بدون نام').toString()),
            subtitle: Text('${item['phone'] ?? ''}\\n${item['created_at'] ?? ''}'),
            isThreeLine: true,
          ))),
        ],
      ]),
    );
  }

  Widget _statCard(String title, dynamic value, IconData icon) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _managerPanel,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _managerGold.withValues(alpha: .25)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: _managerGold, size: 25),
      const SizedBox(height: 9),
      Text((value ?? 0).toString(), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: _managerGold)),
      const SizedBox(height: 3),
      Text(title, style: const TextStyle(color: _managerMuted, fontSize: 12)),
    ]),
  );

  Widget _chip(String title, int value) => ChoiceChip(
    label: Text(title), selected: _section == value,
    selectedColor: _managerGold.withValues(alpha: .25),
    onSelected: (_) => setState(() => _section = value),
  );

  Widget _contentItem(Map<String, dynamic> item, String kind) => Container(
    margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: _managerPanel, borderRadius: BorderRadius.circular(14)),
    child: Row(children: [
      const Icon(Icons.library_music, color: _managerGold), const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text((item['title'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
        Text((item['artist'] ?? item['status'] ?? '').toString(), style: const TextStyle(color: _managerMuted, fontSize: 12)),
      ])),
      IconButton(onPressed: () => kind == 'track' ? _editTrack(item) : _editVideo(item), icon: const Icon(Icons.edit_outlined, color: _managerGold)),
      IconButton(onPressed: () => _delete(kind, item), icon: const Icon(Icons.delete_outline, color: Colors.redAccent)),
    ]),
  );

  Widget _bookingItem(Map<String, dynamic> item) => Container(
    margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: _managerPanel, borderRadius: BorderRadius.circular(15)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text((item['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 5),
      Text((item['phone'] ?? '').toString() + ' • ' + (item['date'] ?? '').toString(), style: const TextStyle(color: _managerMuted)),
      Text((item['city'] ?? '').toString() + ' • ' + (item['event_type'] ?? '').toString(), style: const TextStyle(color: _managerMuted, fontSize: 12)),
      if ((item['notes'] ?? '').toString().isNotEmpty) Text(item['notes'].toString(), style: const TextStyle(color: _managerMuted)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        TextButton(onPressed: () => _bookingStatus(item, 'confirmed'), child: const Text('تأیید')),
        TextButton(onPressed: () => _bookingStatus(item, 'rejected'), child: const Text('رد درخواست')),
        Text('وضعیت: ' + (item['status'] ?? 'pending').toString(), style: const TextStyle(color: _managerGold)),
      ]),
    ]),
  );

  Widget _loginPage() => ListView(padding: const EdgeInsets.fromLTRB(22, 40, 22, 110), children: [
    const Icon(Icons.admin_panel_settings_outlined, color: _managerGold, size: 70),
    const SizedBox(height: 20),
    const Text('پنل مدیریت آوای کویر', textAlign: TextAlign.center, style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
    const SizedBox(height: 10),
    const Text('برای دسترسی به امکانات مدیریت سایت و محتوای آوای کویر، وارد حساب مدیریتی خود شوید.', textAlign: TextAlign.center, style: TextStyle(color: _managerMuted, height: 1.7)),
    const SizedBox(height: 22),
    TextField(controller: _username, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'نام کاربری مدیر', filled: true, border: OutlineInputBorder())),
    const SizedBox(height: 12),
    TextField(controller: _password, obscureText: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رمز اختصاصی برنامه', filled: true, border: OutlineInputBorder())),
    const SizedBox(height: 18),
    FilledButton(onPressed: _busy ? null : _login, child: Text(_busy ? 'در حال ورود...' : 'ورود به پنل مدیریت')),
  ]);
}
