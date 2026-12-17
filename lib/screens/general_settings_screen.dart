import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const _settingsGold = Color(0xFFD6AD62);
const _settingsPanel = Color(0xFF1B1B1B);
const _settingsMuted = Color(0xFF9A9A9A);

class GeneralSettingsScreen extends StatefulWidget {
  const GeneralSettingsScreen({super.key});

  @override
  State<GeneralSettingsScreen> createState() => _GeneralSettingsScreenState();
}

class _GeneralSettingsScreenState extends State<GeneralSettingsScreen> {
  String _version = 'در حال دریافت...';
  bool _showReels = true;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = '${info.version} (ساخت ${info.buildNumber})');
    } catch (_) {
      if (mounted) setState(() => _version = 'نامشخص');
    }
  }

  Future<void> _openWhatsApp() async {
    final uri = Uri.parse('https://wa.me/989134251914');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      _message('باز کردن واتساپ ممکن نشد.');
    }
  }

  Future<void> _openEmail() async {
    final uri = Uri(
      scheme: 'mailto',
      path: 'fattahi3659@gmail.com',
      query: 'subject=${Uri.encodeComponent('درخواست پشتیبانی آوای کویر')}',
    );
    if (!await launchUrl(uri)) _message('برنامه ایمیل روی گوشی پیدا نشد.');
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _clearCache() async {
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      await CachedNetworkImage.evictFromCache('');
      _message('حافظه موقت تصاویر پاک‌سازی شد.');
    } catch (_) {
      _message('پاک‌سازی حافظه موقت انجام نشد.');
    }
  }

  Future<void> _shareApp() async {
    await Share.share('اپلیکیشن آوای کویر\nhttps://avakv.ir');
  }

  Future<void> _showInfo(String title, String message) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF242019),
        title: Text(title, style: const TextStyle(color: _settingsGold)),
        content: Text(message, style: const TextStyle(color: Colors.white70, height: 1.7)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('متوجه شدم')),
        ],
      ),
    );
  }

  Future<void> _signOut() async {
    try {
      await FirebaseAuth.instance.signOut();
      _message('از حساب کاربری خارج شدید.');
    } catch (_) {
      _message('خروج از حساب انجام نشد. دوباره تلاش کنید.');
    }
  }

  Widget _item({
    required IconData icon,
    required String title,
    String? value,
    VoidCallback? onTap,
    bool danger = false,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      leading: Icon(icon, color: danger ? Colors.redAccent : _settingsGold, size: 23),
      title: Text(title, style: TextStyle(color: danger ? Colors.redAccent : Colors.white, fontSize: 15)),
      trailing: value == null
          ? const Icon(Icons.chevron_left, color: Colors.white38)
          : Text(value, style: const TextStyle(color: _settingsMuted, fontSize: 12)),
      onTap: onTap,
    );
  }

  Widget _section(List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: _settingsPanel,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(children: children),
  );

  @override
  Widget build(BuildContext context) {
    final signedIn = FirebaseAuth.instance.currentUser != null;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
        children: [
          _section([
            _item(icon: Icons.headset_mic_outlined, title: 'درخواست پشتیبانی از طریق واتساپ', onTap: _openWhatsApp),
            const Divider(height: 1, color: Colors.white10, indent: 16, endIndent: 16),
            _item(icon: Icons.email_outlined, title: 'درخواست پشتیبانی از طریق ایمیل', onTap: _openEmail),
          ]),
          _section([
            _item(
              icon: Icons.high_quality_outlined,
              title: 'کیفیت پخش',
              value: 'کیفیت اصلی آهنگ',
              onTap: () => _showInfo('کیفیت پخش', 'در حال حاضر آهنگ‌ها با همان کیفیتی پخش می‌شوند که روی سرور آوای کویر منتشر شده‌اند. انتخاب کیفیت‌های جداگانه هنوز از سمت سرور پشتیبانی نمی‌شود.'),
            ),
            const Divider(height: 1, color: Colors.white10, indent: 16, endIndent: 16),
            _item(
              icon: Icons.download_outlined,
              title: 'کیفیت دانلود',
              value: 'کیفیت اصلی آهنگ',
              onTap: () => _showInfo('کیفیت دانلود', 'فایل آهنگ با کیفیت اصلی منتشرشده روی سرور دانلود می‌شود.'),
            ),
            const Divider(height: 1, color: Colors.white10, indent: 16, endIndent: 16),
            _item(
              icon: Icons.movie_outlined,
              title: 'نمایش Reel در پلیر',
              value: 'در دسترس نیست',
              onTap: () => _showInfo('نمایش Reel در پلیر', 'قابلیت Reel هنوز در نسخه فعلی پلیر پیاده‌سازی نشده است.'),
            ),
          ]),
          _section([
            _item(
              icon: Icons.workspace_premium_outlined,
              title: 'حساب ویژه رایگان',
              value: 'اطلاعات',
              onTap: () => _showInfo('حساب ویژه رایگان', 'فعال‌سازی حساب ویژه نیازمند اتصال به سامانه اشتراک‌های سایت است. در حال حاضر این سرویس به برنامه متصل نیست.'),
            ),
            const Divider(height: 1, color: Colors.white10, indent: 16, endIndent: 16),
            _item(
              icon: Icons.devices_outlined,
              title: 'مدیریت دستگاه‌های فعال',
              value: 'اطلاعات',
              onTap: () => _showInfo('مدیریت دستگاه‌های فعال', 'برای نمایش و مدیریت دستگاه‌های متصل، باید قابلیت مدیریت نشست‌ها در سرور حساب کاربری فعال شود.'),
            ),
            const Divider(height: 1, color: Colors.white10, indent: 16, endIndent: 16),
            _item(icon: Icons.info_outline, title: 'درباره آوای کویر', value: _version, onTap: () => _showInfo('درباره آوای کویر', 'اپلیکیشن موسیقی آوای کویر\nنسخه: $_version\nوب‌سایت: avakv.ir')),
            const Divider(height: 1, color: Colors.white10, indent: 16, endIndent: 16),
            _item(icon: Icons.share_outlined, title: 'ارسال اپلیکیشن', onTap: _shareApp),
          ]),
          _section([
            _item(icon: Icons.cleaning_services_outlined, title: 'پاک کردن حافظه کش', onTap: _clearCache),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Text(
                'با این کار حافظه موقت تصاویر پاک می‌شود؛ آهنگ‌های دانلودشده و پلی‌لیست‌های شما حذف نمی‌شوند.',
                textAlign: TextAlign.right,
                style: TextStyle(color: _settingsMuted, height: 1.7, fontSize: 12),
              ),
            ),
          ]),
          if (signedIn)
            _section([
              _item(icon: Icons.logout, title: 'خروج از حساب کاربری', danger: true, onTap: _signOut),
            ]),
        ],
      ),
    );
  }
}
