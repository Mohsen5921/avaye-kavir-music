import 'dart:async';
import 'package:flutter/material.dart';
import '../data/user_auth_service.dart';

const _gold = Color(0xFFFFD978);
const _surface = Color(0xFF15120D);

class UserAccountScreen extends StatefulWidget {
  final ValueChanged<String>? onOpenLibrary;
  const UserAccountScreen({super.key, this.onOpenLibrary});
  @override
  State<UserAccountScreen> createState() => _UserAccountScreenState();
}

class _UserAccountScreenState extends State<UserAccountScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false, _busy = false, _error = false;
  int _resendSeconds = 0;
  Timer? _resendTimer;
  String? _message;

  @override
  void initState() {
    super.initState();
    UserAuthService.instance.restoreSession();
  }

  @override
  void dispose() { _resendTimer?.cancel(); _phone.dispose(); _code.dispose(); super.dispose(); }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 120);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) { timer.cancel(); return; }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _sendCode() async {
    if (_codeSent && _resendSeconds > 0) return;
    final phone = _phone.text.trim();
    if (!RegExp(r'^09[0-9]{9}$').hasMatch(phone)) {
      setState(() { _error = true; _message = 'شماره موبایل معتبر وارد کنید؛ مانند 09123456789.'; });
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      await UserAuthService.instance.requestOtp(phone);
      if (!mounted) return;
      setState(() { _codeSent = true; _error = false; _message = 'کد تأیید برای شما پیامک شد.'; });
      _startResendCountdown();
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = true; _message = e.toString().replaceFirst('Exception: ', ''); });
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() { _error = true; _message = 'کد شش‌رقمی پیامک‌شده را وارد کنید.'; });
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      await UserAuthService.instance.verifyOtp(phone: _phone.text.trim(), code: code);
      if (!mounted) return;
      setState(() { _error = false; _message = 'با موفقیت وارد حساب خود شدید.'; });
      _code.clear();
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = true; _message = e.toString().replaceFirst('Exception: ', ''); });
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await UserAuthService.instance.signOut();
    if (mounted) setState(() { _busy = false; _codeSent = false; _message = 'از حساب خارج شدید.'; });
  }

  Widget _messageBox() => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: (_error ? Colors.red : _gold).withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
    child: Text(_message!, textAlign: TextAlign.center,
      style: TextStyle(color: _error ? Colors.redAccent : _gold, height: 1.6)),
  );

  Widget _libraryAction(IconData icon, String title, String section) => ListTile(
    contentPadding: EdgeInsets.zero, leading: Icon(icon, color: _gold), title: Text(title),
    trailing: const Icon(Icons.chevron_left, color: Colors.white54),
    onTap: () => widget.onOpenLibrary?.call(section),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: StreamBuilder<AvkUser?>(
      stream: UserAuthService.instance.authStateChanges,
      initialData: UserAuthService.instance.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user != null) {
          return ListView(padding: const EdgeInsets.fromLTRB(24, 36, 24, 120), children: [
            const SizedBox(height: 20),
            const CircleAvatar(radius: 48, backgroundColor: _surface,
              child: Icon(Icons.account_circle_outlined, color: _gold, size: 76)),
            const SizedBox(height: 18),
            const Text('حساب کاربری شما', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('کاربر آوای کویر', textAlign: TextAlign.center,
              style: TextStyle(color: _gold, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(user.phone, textAlign: TextAlign.center, textDirection: TextDirection.ltr,
              style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 22),
            Container(padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _gold.withValues(alpha: .35))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('کتابخانه شخصی من', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                _libraryAction(Icons.favorite_border, 'علاقه‌مندی‌ها', 'favorites'),
                const Divider(color: Colors.white12),
                _libraryAction(Icons.queue_music, 'پلی‌لیست‌های من', 'playlists'),
                const Divider(color: Colors.white12),
                _libraryAction(Icons.history, 'تاریخچه پخش', 'history'),
              ])),
            if (_message != null) _messageBox(),
            const SizedBox(height: 18),
            FilledButton.icon(onPressed: _busy ? null : _signOut,
              icon: const Icon(Icons.logout), label: const Text('خروج از حساب کاربری'),
              style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black)),
          ]);
        }
        return ListView(padding: const EdgeInsets.fromLTRB(24, 24, 24, 120), children: [
          Container(height: 112, decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(colors: [Color(0xFF8A642D), Color(0xFF382713), Color(0xFF171109)]),
            border: Border.all(color: _gold.withValues(alpha: .7))),
            child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.account_circle_rounded, color: _gold, size: 58),
              Text('AVAYE KAVIR', style: TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 3)),
            ])),
          const SizedBox(height: 22),
          const Text('به آوای کویر خوش آمدید', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('برای ورود یا ساخت حساب، شماره موبایل خود را وارد کنید.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, height: 1.7)),
          const SizedBox(height: 24),
          Container(padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _gold.withValues(alpha: .24))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: _phone, enabled: !_codeSent && !_busy,
                keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, maxLength: 11,
                decoration: const InputDecoration(labelText: 'شماره موبایل', hintText: '09123456789',
                  prefixIcon: Icon(Icons.phone_android), border: OutlineInputBorder(), counterText: '')),
              if (_codeSent) ...[
                const SizedBox(height: 14),
                TextField(controller: _code, keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr, maxLength: 6,
                  decoration: const InputDecoration(labelText: 'کد تأیید پیامک‌شده',
                    prefixIcon: Icon(Icons.sms_outlined), border: OutlineInputBorder(), counterText: '')),
              ],
              const SizedBox(height: 18),
              FilledButton(onPressed: _busy ? null : (_codeSent ? _verify : _sendCode),
                style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15)),
                child: Text(_busy ? 'لطفاً صبر کنید...' : (_codeSent ? 'تأیید و ورود' : 'ارسال کد ورود'))),
              if (_codeSent) ...[
                TextButton(
                  onPressed: (_busy || _resendSeconds > 0) ? null : _sendCode,
                  child: Text(_resendSeconds > 0
                    ? 'ارسال مجدد کد تا ${(_resendSeconds ~/ 60).toString().padLeft(2, '0')}:${(_resendSeconds % 60).toString().padLeft(2, '0')}'
                    : 'ارسال مجدد کد'),
                ),
                TextButton(onPressed: _busy ? null : () => setState(() {
                  _resendTimer?.cancel(); _resendSeconds = 0; _codeSent = false; _code.clear(); _message = null;
                }), child: const Text('تغییر شماره موبایل')),
              ],
            ])),
          if (_message != null) _messageBox(),
          const SizedBox(height: 14),
          const Text('ورود کاربران عادی فقط با شماره موبایل و کد پیامکی انجام می‌شود.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11)),
        ]);
      },
    ),
  );
}
