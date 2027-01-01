import 'dart:async';
import 'dart:io';
import 'package:app_links/app_links.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:smart_auth/smart_auth.dart';
import 'package:pinput/pinput.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';
import '../data/user_auth_service.dart';
import 'wallet_screen.dart';
import '../data/avk_wallet_service.dart';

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
  Timer? _countdownTimer;
  int _remainingSeconds = 0;
  String? _message;
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _inviteLinkSubscription;
  static const _pendingInviteKey = 'avk_pending_referral_code';

  @override
  void initState() {
    super.initState();
    _listenForInviteLinks();
    _restoreAuthAndPrompt();
  }

  Future<void> _listenForInviteLinks() async {
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) await _saveInviteFromUri(initial);
      _inviteLinkSubscription = _appLinks.uriLinkStream.listen(
        (uri) => _saveInviteFromUri(uri),
        onError: (_) {},
      );
    } catch (_) {
      // Manual referral entry remains available if deep links are unavailable.
    }
  }

  Future<void> _saveInviteFromUri(Uri uri) async {
    if (uri.host.toLowerCase() != 'avakv.ir') return;
    final segments = uri.pathSegments;
    if (segments.length != 2 || segments[0] != 'i') return;
    final code = segments[1].toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{8}    await UserAuthService.instance.restoreSession();
    if (!mounted || !UserAuthService.instance.needsProfileCompletion) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && UserAuthService.instance.needsProfileCompletion) _askForName();
    });
  }

  @override
  void dispose() { _countdownTimer?.cancel(); _inviteLinkSubscription?.cancel(); _phone.dispose(); _code.dispose(); super.dispose(); }

  void _startCountdown() {
    _countdownTimer?.cancel();
    setState(() => _remainingSeconds = 120);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) { timer.cancel(); return; }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() => _remainingSeconds = 0);
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  String get _countdownText => '${(_remainingSeconds ~/ 60).toString().padLeft(2, '0')}:${(_remainingSeconds % 60).toString().padLeft(2, '0')}';

  Future<void> _listenForOtp(Future<SmartAuthResult<SmartAuthSms>> consentFuture) async {
    try {
      final result = await consentFuture;
      if (!mounted || !result.hasData) return;
      final code = result.requireData.code;
      if (code == null) return;
      final match = RegExp(r'(?<![0-9])[0-9]{6}(?![0-9])').firstMatch(code);
      if (match == null) return;
      _code.text = match.group(0)!;
      await _verify();
    } catch (_) {
      // If SMS consent is unavailable or declined, manual code entry remains available.
    }
  }

  String _friendlyNetworkMessage(Object error) {
    if (error is SocketException ||
        error is HttpException ||
        error is HandshakeException ||
        error is TimeoutException ||
        error is http.ClientException) {
      return 'اتصال اینترنت برقرار نیست. لطفاً اینترنت خود را روشن کنید و دوباره تلاش کنید.';
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _sendCode() async {
    final phone = _phone.text.trim();
    if (!RegExp(r'^09[0-9]{9}$').hasMatch(phone)) {
      setState(() { _error = true; _message = 'شماره موبایل معتبر وارد کنید؛ مانند 09123456789.'; });
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      // Start listening before asking the server to send the OTP.
      final consentFuture = SmartAuth.instance.getSmsWithUserConsentApi();
      await UserAuthService.instance.requestOtp(phone);
      if (!mounted) return;
      setState(() { _codeSent = true; _error = false; _message = 'کد تأیید برای شما پیامک شد.'; });
      _startCountdown();
      unawaited(_listenForOtp(consentFuture));
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = true; _message = _friendlyNetworkMessage(e); });
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _askForName() async {
    final firstName = TextEditingController();
    final lastName = TextEditingController();
    final prefs = await SharedPreferences.getInstance();
    final pendingReferral = prefs.getString(_pendingInviteKey);
    final referralCode = TextEditingController(text: pendingReferral ?? '');
    String? error;
    String? referralError;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refreshDialog) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: const Color(0xFF17130D),
            title: const Text('تکمیل اطلاعات حساب', style: TextStyle(color: _gold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('برای ورود به آوای کویر، نام و نام خانوادگی خود را وارد کنید.',
                    style: TextStyle(color: Colors.white70, height: 1.7)),
                const SizedBox(height: 14),
                TextField(controller: firstName, textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(labelText: 'نام', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: lastName, textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(labelText: 'نام خانوادگی', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: referralCode, textDirection: TextDirection.ltr,
                  textCapitalization: TextCapitalization.characters, maxLength: 20,
                  decoration: const InputDecoration(
                    labelText: 'کد دعوت (اختیاری)',
                    hintText: 'کد دعوت دوستتان',
                    counterText: '',
                    border: OutlineInputBorder(),
                  )),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!, style: const TextStyle(color: Colors.redAccent)),
                ],
              ],
            ),
            actions: [
              FilledButton(
                onPressed: _busy ? null : () async {
                  if (firstName.text.trim().length < 2 || lastName.text.trim().length < 2) {
                    refreshDialog(() => error = 'نام و نام خانوادگی را کامل وارد کنید.');
                    return;
                  }
                  refreshDialog(() => error = null);
                  setState(() => _busy = true);
                  try {
                    await UserAuthService.instance.completeProfile(
                      firstName: firstName.text, lastName: lastName.text,
                    );
                    final enteredReferral = referralCode.text.trim();
                    if (enteredReferral.isNotEmpty) {
                      try {
                        await AvkWalletService.instance.applyReferral(enteredReferral);
                        await prefs.remove(_pendingInviteKey);
                      } catch (e) {
                        final message = e.toString().replaceFirst('Exception: ', '');
                        refreshDialog(() => error = 'ثبت کد دعوت انجام نشد: $message');
                        return;
                      }
                    }
                    if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                  } catch (e) {
                    refreshDialog(() => error = e.toString().replaceFirst('Exception: ', ''));
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
                style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black),
                child: const Text('ثبت و ورود به برنامه'),
              ),
            ],
          ),
        ),
      ),
    );
    firstName.dispose();
    lastName.dispose();
    referralCode.dispose();
    if (saved == true && mounted) {
      setState(() {
        _error = referralError != null;
        _message = referralError == null
            ? 'اطلاعات شما ذخیره شد.'
            : 'ثبت‌نام انجام شد؛ کد دعوت ثبت نشد: $referralError';
      });
    }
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
      if (UserAuthService.instance.needsProfileCompletion) {
        setState(() => _busy = false);
        await _askForName();
        if (!mounted) return;
        if (UserAuthService.instance.currentUser == null) {
          setState(() { _error = true; _message = 'برای ورود، ثبت نام و نام خانوادگی الزامی است.'; });
          return;
        }
      }
      setState(() { _error = false; _message = 'با موفقیت وارد حساب خود شدید.'; });
      _code.clear();
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = true; _message = e.toString().replaceFirst('Exception: ', ''); });
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _shareInvite(String code) async {
    final inviteText =
        '🎶 شما را به آوای کویر دعوت می‌کنم!\n'
        'برای ثبت‌نام در برنامه، کد دعوت اختصاصی من را وارد کنید:\n'
        'کد دعوت من: $code\n'
        'لینک دعوت اختصاصی من:\nhttps://avakv.ir/i/$code';
    try {
      await Share.share(inviteText, subject: 'دعوت به آوای کویر');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اشتراک‌گذاری کد دعوت انجام نشد.')),
      );
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await UserAuthService.instance.signOut();
    if (mounted) setState(() { _busy = false; _codeSent = false; _message = 'از حساب خارج شدید.'; });
  }

  Future<void> _editName(AvkUser user) async {
    final controller = TextEditingController(text: user.name);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF17130D),
        title: const Text('ویرایش نام', style: TextStyle(color: _gold)),
        content: TextField(
          controller: controller,
          maxLength: 40,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'نام نمایشی',
            labelStyle: const TextStyle(color: _gold),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: _gold.withValues(alpha: .5))),
            focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: _gold)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black),
            child: const Text('ذخیره')),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      await UserAuthService.instance.updateProfile(name: controller.text);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نام حساب ذخیره شد.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _pickAvatar() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: false);
      if (result == null || result.files.single.path == null || !mounted) return;
      await UserAuthService.instance.uploadAvatar(result.files.single.path!);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تصویر پروفایل ذخیره شد.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Future<void> _setNotification({required bool tracks, required bool value}) async {
    try {
      await UserAuthService.instance.updateProfile(
        notifyNewTracks: tracks ? value : null,
        notifyBookings: tracks ? null : value,
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Widget _accountTile(IconData icon, String title, String subtitle, String section) =>
      Material(
        color: _surface,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: () => widget.onOpenLibrary?.call(section),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: _gold.withValues(alpha: .22)),
            ),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: _gold, size: 23),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: _gold),
            ]),
          ),
        ),
      );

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
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 120),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Row(children: [
                  Icon(Icons.account_circle_rounded, color: _gold, size: 25),
                  SizedBox(width: 9),
                  Text('پروفایل من', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: _gold)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [Color(0xFF302516), Color(0xFF17130D), Color(0xFF100E0B)],
                  ),
                  border: Border.all(color: _gold.withValues(alpha: .55)),
                  boxShadow: [BoxShadow(color: _gold.withValues(alpha: .10), blurRadius: 24, offset: const Offset(0, 10))],
                ),
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _gold, width: 1.5)),
                    child: CircleAvatar(
                      radius: 43,
                      backgroundColor: _surface,
                      backgroundImage: user.avatarUrl.isNotEmpty ? NetworkImage(user.avatarUrl) : null,
                      child: user.avatarUrl.isEmpty
                          ? const Icon(Icons.person_rounded, color: _gold, size: 54)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(user.name.isNotEmpty ? user.name : 'کاربر آوای کویر',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _gold)),
                  const SizedBox(height: 7),
                  Text(user.phone, textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white70, fontSize: 15)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: _gold.withValues(alpha: .30)),
                    ),
                    child: const Text('عضو آوای کویر', style: TextStyle(color: _gold, fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => _editName(user),
                        icon: const Icon(Icons.edit_rounded, size: 17),
                        label: const Text('ویرایش نام'),
                        style: OutlinedButton.styleFrom(foregroundColor: _gold, side: BorderSide(color: _gold.withValues(alpha: .5))),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pickAvatar,
                        icon: const Icon(Icons.add_a_photo_outlined, size: 17),
                        label: const Text('تغییر عکس'),
                        style: OutlinedButton.styleFrom(foregroundColor: _gold, side: BorderSide(color: _gold.withValues(alpha: .5))),
                      ),
                    ],
                  ),
                ]),
              ),
              const SizedBox(height: 22),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('تنظیمات حساب و اعلان‌ها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: _gold.withValues(alpha: .22)),
                ),
                child: Column(children: [
                  SwitchListTile(
                    value: user.notifyNewTracks,
                    onChanged: (value) => _setNotification(tracks: true, value: value),
                    activeColor: _gold,
                    title: const Text('اعلان آهنگ‌های تازه'),
                    subtitle: const Text('با انتشار آهنگ جدید باخبر شوید', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    secondary: const Icon(Icons.music_note_rounded, color: _gold),
                  ),
                  const Divider(height: 1, indent: 58, endIndent: 14, color: Color(0xFF393126)),
                  SwitchListTile(
                    value: user.notifyBookings,
                    onChanged: (value) => _setNotification(tracks: false, value: value),
                    activeColor: _gold,
                    title: const Text('اعلان‌های رزرو مراسم'),
                    subtitle: const Text('از تغییر وضعیت درخواست رزرو باخبر شوید', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    secondary: const Icon(Icons.event_available_rounded, color: _gold),
                  ),
                ]),
              ),
              const SizedBox(height: 22),
              Material(
                color: _surface,
                borderRadius: BorderRadius.circular(17),
                child: InkWell(
                  borderRadius: BorderRadius.circular(17),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AvkWalletScreen())),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), border: Border.all(color: _gold.withValues(alpha: .35))),
                    child: const Row(children: [
                      Icon(Icons.account_balance_wallet_rounded, color: _gold, size: 27),
                      SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('کیف پول و کد دعوت', style: TextStyle(color: _gold, fontWeight: FontWeight.bold, fontSize: 15)),
                        SizedBox(height: 4),
                        Text('مشاهده موجودی، پاداش و ثبت کد دعوت', style: TextStyle(color: Colors.white60, fontSize: 12)),
                      ])),
                      Icon(Icons.chevron_left_rounded, color: _gold),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<AvkWalletData>(
                future: AvkWalletService.instance.getWallet(),
                builder: (context, walletSnapshot) {
                  final code = walletSnapshot.data?.referralCode ?? '';
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: _gold.withValues(alpha: .42)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Row(children: [
                          Icon(Icons.card_giftcard_rounded, color: _gold, size: 24),
                          SizedBox(width: 10),
                          Expanded(child: Text('دعوت از دوستان', style: TextStyle(
                            color: _gold, fontWeight: FontWeight.bold, fontSize: 16))),
                        ]),
                        const SizedBox(height: 8),
                        const Text(
                          'این کد اختصاصی شماست. دوستانتان هنگام ثبت‌نام آن را وارد کنند.',
                          style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.7),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .24),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _gold.withValues(alpha: .25)),
                          ),
                          child: walletSnapshot.connectionState == ConnectionState.waiting
                              ? const Center(child: SizedBox(width: 20, height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: _gold)))
                              : SelectableText(
                                  code.isNotEmpty ? code : 'کد دعوت در دسترس نیست',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: _gold, fontSize: 19,
                                    fontWeight: FontWeight.bold, letterSpacing: 2),
                                ),
                        ),
                        if (walletSnapshot.hasError) ...[
                          const SizedBox(height: 8),
                          const Text('دریافت کد دعوت با خطا روبه‌رو شد. دوباره صفحه را باز کنید.',
                            style: TextStyle(color: Colors.redAccent, fontSize: 12)),
                        ],
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: code.isEmpty ? null : () => _shareInvite(code),
                          icon: const Icon(Icons.share_rounded),
                          label: const Text('اشتراک‌گذاری کد اختصاصی من'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _gold,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 22),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('کتابخانه شخصی من', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 12),
              _accountTile(Icons.favorite_rounded, 'علاقه‌مندی‌ها', 'آهنگ‌هایی که ذخیره کرده‌اید', 'favorites'),
              const SizedBox(height: 10),
              _accountTile(Icons.queue_music_rounded, 'پلی‌لیست‌های من', 'ساخت و مدیریت فهرست آهنگ‌ها', 'playlists'),
              const SizedBox(height: 10),
              _accountTile(Icons.history_rounded, 'تاریخچه پخش', 'بازگشت به آهنگ‌های شنیده‌شده', 'history'),
              if (_message != null) _messageBox(),
              const SizedBox(height: 22),
              OutlinedButton.icon(
                onPressed: _busy ? null : _signOut,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('خروج از حساب کاربری'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _gold,
                  side: BorderSide(color: _gold.withValues(alpha: .55)),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
              ),
            ],
          );
        }
        return Stack(children: [
          Positioned.fill(child: SvgPicture.asset('assets/images/avk_login_orchestra_bg.svg', fit: BoxFit.cover)),
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Colors.black.withValues(alpha: .10), const Color(0xDD080706), Colors.black])))),
          ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
            padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.viewInsetsOf(context).bottom + 150),
            children: [
          Center(child: Container(
            width: 112, height: 112,
            decoration: BoxDecoration(boxShadow: [BoxShadow(color: _gold.withValues(alpha: .22), blurRadius: 28, spreadRadius: 2)]),
            child: SvgPicture.asset('assets/images/avk_logo_transparent.svg', fit: BoxFit.contain),
          )),
          const SizedBox(height: 12),
          const Text('آوای کویر', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 29, fontWeight: FontWeight.bold, color: _gold, shadows: [Shadow(color: Color(0x99D99A43), blurRadius: 16)])),
          const SizedBox(height: 4),
          const Text('موسیقی، شور و خاطره', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.white70, letterSpacing: 1.1)),
          const SizedBox(height: 20),
          Text(_codeSent ? 'تأیید شماره همراه' : 'به آوای کویر خوش آمدید', textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 10),
          Text(_codeSent ? 'کد شش‌رقمی ارسال‌شده به شماره ${_phone.text} را وارد کنید.' : 'برای ورود یا ساخت حساب، شماره موبایل خود را وارد کنید.',
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, height: 1.8, fontSize: 14)),
          const SizedBox(height: 20),
          Container(padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
            decoration: BoxDecoration(
              color: const Color(0xB814120E),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: _gold.withValues(alpha: .48)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .45), blurRadius: 24, offset: const Offset(0, 12))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: _phone, enabled: !_codeSent && !_busy,
                keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, maxLength: 11,
                style: const TextStyle(color: Colors.white, fontSize: 18, letterSpacing: 1.1),
                decoration: InputDecoration(
                  labelText: 'شماره موبایل', hintText: '09123456789',
                  hintStyle: const TextStyle(color: Colors.white38, letterSpacing: 1),
                  labelStyle: const TextStyle(color: _gold),
                  prefixIcon: const Icon(Icons.phone_android_rounded, color: _gold),
                  filled: true, fillColor: Colors.black.withValues(alpha: .22),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide(color: _gold.withValues(alpha: .42))),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15),
                    borderSide: const BorderSide(color: _gold, width: 1.7)),
                  counterText: '')),
              if (_codeSent) ...[
                const SizedBox(height: 18),
                Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: _gold.withValues(alpha: .09), borderRadius: BorderRadius.circular(14), border: Border.all(color: _gold.withValues(alpha: .28))),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.timer_outlined, color: _gold, size: 21), const SizedBox(width: 9),
                    const Text('زمان باقی‌مانده', style: TextStyle(color: Colors.white70, fontSize: 13)), const SizedBox(width: 10),
                    Text(_countdownText, textDirection: TextDirection.ltr, style: const TextStyle(color: _gold, fontSize: 18, fontWeight: FontWeight.bold)),
                  ])),
                const SizedBox(height: 20),
                Directionality(textDirection: TextDirection.ltr, child: Pinput(
                  controller: _code, length: 6, keyboardType: TextInputType.number,
                  autofocus: true, onCompleted: (_) { if (!_busy) _verify(); },
                  defaultPinTheme: PinTheme(width: 44, height: 54,
                    textStyle: const TextStyle(fontSize: 21, color: _gold, fontWeight: FontWeight.bold),
                    decoration: BoxDecoration(border: Border.all(color: _gold.withValues(alpha: .55)), borderRadius: BorderRadius.circular(10))),
                  focusedPinTheme: PinTheme(width: 44, height: 54,
                    textStyle: const TextStyle(fontSize: 21, color: _gold, fontWeight: FontWeight.bold),
                    decoration: BoxDecoration(border: Border.all(color: _gold, width: 2), borderRadius: BorderRadius.circular(10))),
                )),
                const SizedBox(height: 12),
                const Text('کد پیامک‌شده را وارد کنید؛ با اجازه شما به‌صورت خودکار خوانده می‌شود.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.6)),
              ],
              const SizedBox(height: 18),
              FilledButton(onPressed: _busy ? null : (_codeSent ? _verify : _sendCode),
                style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15)),
                child: Text(_busy ? 'لطفاً صبر کنید...' : (_codeSent ? 'تأیید و ورود' : 'ارسال کد ورود'))),
              if (_codeSent) TextButton(onPressed: _busy ? null : () async {
                if (_remainingSeconds == 0) { _countdownTimer?.cancel(); setState(() { _codeSent = false; _code.clear(); _message = null; }); await _sendCode(); }
                else { setState(() { _codeSent = false; _code.clear(); _message = null; }); _countdownTimer?.cancel(); }
              }, child: Text(_remainingSeconds == 0 ? 'ارسال دوباره کد' : 'تغییر شماره موبایل')),
            ])),
          if (_message != null) _messageBox(),
          const SizedBox(height: 14),
          const Text('ورود کاربران عادی فقط با شماره موبایل و کد پیامکی انجام می‌شود.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11)),
          ]),
        ]);
      },
    ),
  );
}).hasMatch(code)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingInviteKey, code);
  }

  Future<void> _restoreAuthAndPrompt() async {
    await UserAuthService.instance.restoreSession();
    if (!mounted || !UserAuthService.instance.needsProfileCompletion) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && UserAuthService.instance.needsProfileCompletion) _askForName();
    });
  }

  @override
  void dispose() { _countdownTimer?.cancel(); _phone.dispose(); _code.dispose(); super.dispose(); }

  void _startCountdown() {
    _countdownTimer?.cancel();
    setState(() => _remainingSeconds = 120);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) { timer.cancel(); return; }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() => _remainingSeconds = 0);
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  String get _countdownText => '${(_remainingSeconds ~/ 60).toString().padLeft(2, '0')}:${(_remainingSeconds % 60).toString().padLeft(2, '0')}';

  Future<void> _listenForOtp(Future<SmartAuthResult<SmartAuthSms>> consentFuture) async {
    try {
      final result = await consentFuture;
      if (!mounted || !result.hasData) return;
      final code = result.requireData.code;
      if (code == null) return;
      final match = RegExp(r'(?<![0-9])[0-9]{6}(?![0-9])').firstMatch(code);
      if (match == null) return;
      _code.text = match.group(0)!;
      await _verify();
    } catch (_) {
      // If SMS consent is unavailable or declined, manual code entry remains available.
    }
  }

  String _friendlyNetworkMessage(Object error) {
    if (error is SocketException ||
        error is HttpException ||
        error is HandshakeException ||
        error is TimeoutException ||
        error is http.ClientException) {
      return 'اتصال اینترنت برقرار نیست. لطفاً اینترنت خود را روشن کنید و دوباره تلاش کنید.';
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _sendCode() async {
    final phone = _phone.text.trim();
    if (!RegExp(r'^09[0-9]{9}$').hasMatch(phone)) {
      setState(() { _error = true; _message = 'شماره موبایل معتبر وارد کنید؛ مانند 09123456789.'; });
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      // Start listening before asking the server to send the OTP.
      final consentFuture = SmartAuth.instance.getSmsWithUserConsentApi();
      await UserAuthService.instance.requestOtp(phone);
      if (!mounted) return;
      setState(() { _codeSent = true; _error = false; _message = 'کد تأیید برای شما پیامک شد.'; });
      _startCountdown();
      unawaited(_listenForOtp(consentFuture));
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = true; _message = _friendlyNetworkMessage(e); });
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _askForName() async {
    final firstName = TextEditingController();
    final lastName = TextEditingController();
    final referralCode = TextEditingController();
    String? error;
    String? referralError;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refreshDialog) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: const Color(0xFF17130D),
            title: const Text('تکمیل اطلاعات حساب', style: TextStyle(color: _gold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('برای ورود به آوای کویر، نام و نام خانوادگی خود را وارد کنید.',
                    style: TextStyle(color: Colors.white70, height: 1.7)),
                const SizedBox(height: 14),
                TextField(controller: firstName, textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(labelText: 'نام', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: lastName, textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(labelText: 'نام خانوادگی', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: referralCode, textDirection: TextDirection.ltr,
                  textCapitalization: TextCapitalization.characters, maxLength: 20,
                  decoration: const InputDecoration(
                    labelText: 'کد دعوت (اختیاری)',
                    hintText: 'کد دعوت دوستتان',
                    counterText: '',
                    border: OutlineInputBorder(),
                  )),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!, style: const TextStyle(color: Colors.redAccent)),
                ],
              ],
            ),
            actions: [
              FilledButton(
                onPressed: _busy ? null : () async {
                  if (firstName.text.trim().length < 2 || lastName.text.trim().length < 2) {
                    refreshDialog(() => error = 'نام و نام خانوادگی را کامل وارد کنید.');
                    return;
                  }
                  refreshDialog(() => error = null);
                  setState(() => _busy = true);
                  try {
                    await UserAuthService.instance.completeProfile(
                      firstName: firstName.text, lastName: lastName.text,
                    );
                    final enteredReferral = referralCode.text.trim();
                    if (enteredReferral.isNotEmpty) {
                      try {
                        await AvkWalletService.instance.applyReferral(enteredReferral);
                      } catch (e) {
                        final message = e.toString().replaceFirst('Exception: ', '');
                        refreshDialog(() => error = 'ثبت کد دعوت انجام نشد: $message');
                        return;
                      }
                    }
                    if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                  } catch (e) {
                    refreshDialog(() => error = e.toString().replaceFirst('Exception: ', ''));
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
                style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black),
                child: const Text('ثبت و ورود به برنامه'),
              ),
            ],
          ),
        ),
      ),
    );
    firstName.dispose();
    lastName.dispose();
    referralCode.dispose();
    if (saved == true && mounted) {
      setState(() {
        _error = referralError != null;
        _message = referralError == null
            ? 'اطلاعات شما ذخیره شد.'
            : 'ثبت‌نام انجام شد؛ کد دعوت ثبت نشد: $referralError';
      });
    }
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
      if (UserAuthService.instance.needsProfileCompletion) {
        setState(() => _busy = false);
        await _askForName();
        if (!mounted) return;
        if (UserAuthService.instance.currentUser == null) {
          setState(() { _error = true; _message = 'برای ورود، ثبت نام و نام خانوادگی الزامی است.'; });
          return;
        }
      }
      setState(() { _error = false; _message = 'با موفقیت وارد حساب خود شدید.'; });
      _code.clear();
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = true; _message = e.toString().replaceFirst('Exception: ', ''); });
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _shareInvite(String code) async {
    final inviteText =
        '🎶 شما را به آوای کویر دعوت می‌کنم!\n'
        'برای ثبت‌نام در برنامه، کد دعوت اختصاصی من را وارد کنید:\n'
        'کد دعوت من: $code\n'
        'https://avakv.ir';
    try {
      await Share.share(inviteText, subject: 'دعوت به آوای کویر');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اشتراک‌گذاری کد دعوت انجام نشد.')),
      );
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await UserAuthService.instance.signOut();
    if (mounted) setState(() { _busy = false; _codeSent = false; _message = 'از حساب خارج شدید.'; });
  }

  Future<void> _editName(AvkUser user) async {
    final controller = TextEditingController(text: user.name);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF17130D),
        title: const Text('ویرایش نام', style: TextStyle(color: _gold)),
        content: TextField(
          controller: controller,
          maxLength: 40,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'نام نمایشی',
            labelStyle: const TextStyle(color: _gold),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: _gold.withValues(alpha: .5))),
            focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: _gold)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black),
            child: const Text('ذخیره')),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      await UserAuthService.instance.updateProfile(name: controller.text);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نام حساب ذخیره شد.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _pickAvatar() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: false);
      if (result == null || result.files.single.path == null || !mounted) return;
      await UserAuthService.instance.uploadAvatar(result.files.single.path!);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تصویر پروفایل ذخیره شد.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Future<void> _setNotification({required bool tracks, required bool value}) async {
    try {
      await UserAuthService.instance.updateProfile(
        notifyNewTracks: tracks ? value : null,
        notifyBookings: tracks ? null : value,
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Widget _accountTile(IconData icon, String title, String subtitle, String section) =>
      Material(
        color: _surface,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: () => widget.onOpenLibrary?.call(section),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: _gold.withValues(alpha: .22)),
            ),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: _gold, size: 23),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: _gold),
            ]),
          ),
        ),
      );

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
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 120),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Row(children: [
                  Icon(Icons.account_circle_rounded, color: _gold, size: 25),
                  SizedBox(width: 9),
                  Text('پروفایل من', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: _gold)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [Color(0xFF302516), Color(0xFF17130D), Color(0xFF100E0B)],
                  ),
                  border: Border.all(color: _gold.withValues(alpha: .55)),
                  boxShadow: [BoxShadow(color: _gold.withValues(alpha: .10), blurRadius: 24, offset: const Offset(0, 10))],
                ),
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _gold, width: 1.5)),
                    child: CircleAvatar(
                      radius: 43,
                      backgroundColor: _surface,
                      backgroundImage: user.avatarUrl.isNotEmpty ? NetworkImage(user.avatarUrl) : null,
                      child: user.avatarUrl.isEmpty
                          ? const Icon(Icons.person_rounded, color: _gold, size: 54)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(user.name.isNotEmpty ? user.name : 'کاربر آوای کویر',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _gold)),
                  const SizedBox(height: 7),
                  Text(user.phone, textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white70, fontSize: 15)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: _gold.withValues(alpha: .30)),
                    ),
                    child: const Text('عضو آوای کویر', style: TextStyle(color: _gold, fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => _editName(user),
                        icon: const Icon(Icons.edit_rounded, size: 17),
                        label: const Text('ویرایش نام'),
                        style: OutlinedButton.styleFrom(foregroundColor: _gold, side: BorderSide(color: _gold.withValues(alpha: .5))),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pickAvatar,
                        icon: const Icon(Icons.add_a_photo_outlined, size: 17),
                        label: const Text('تغییر عکس'),
                        style: OutlinedButton.styleFrom(foregroundColor: _gold, side: BorderSide(color: _gold.withValues(alpha: .5))),
                      ),
                    ],
                  ),
                ]),
              ),
              const SizedBox(height: 22),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('تنظیمات حساب و اعلان‌ها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: _gold.withValues(alpha: .22)),
                ),
                child: Column(children: [
                  SwitchListTile(
                    value: user.notifyNewTracks,
                    onChanged: (value) => _setNotification(tracks: true, value: value),
                    activeColor: _gold,
                    title: const Text('اعلان آهنگ‌های تازه'),
                    subtitle: const Text('با انتشار آهنگ جدید باخبر شوید', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    secondary: const Icon(Icons.music_note_rounded, color: _gold),
                  ),
                  const Divider(height: 1, indent: 58, endIndent: 14, color: Color(0xFF393126)),
                  SwitchListTile(
                    value: user.notifyBookings,
                    onChanged: (value) => _setNotification(tracks: false, value: value),
                    activeColor: _gold,
                    title: const Text('اعلان‌های رزرو مراسم'),
                    subtitle: const Text('از تغییر وضعیت درخواست رزرو باخبر شوید', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    secondary: const Icon(Icons.event_available_rounded, color: _gold),
                  ),
                ]),
              ),
              const SizedBox(height: 22),
              Material(
                color: _surface,
                borderRadius: BorderRadius.circular(17),
                child: InkWell(
                  borderRadius: BorderRadius.circular(17),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AvkWalletScreen())),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), border: Border.all(color: _gold.withValues(alpha: .35))),
                    child: const Row(children: [
                      Icon(Icons.account_balance_wallet_rounded, color: _gold, size: 27),
                      SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('کیف پول و کد دعوت', style: TextStyle(color: _gold, fontWeight: FontWeight.bold, fontSize: 15)),
                        SizedBox(height: 4),
                        Text('مشاهده موجودی، پاداش و ثبت کد دعوت', style: TextStyle(color: Colors.white60, fontSize: 12)),
                      ])),
                      Icon(Icons.chevron_left_rounded, color: _gold),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<AvkWalletData>(
                future: AvkWalletService.instance.getWallet(),
                builder: (context, walletSnapshot) {
                  final code = walletSnapshot.data?.referralCode ?? '';
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: _gold.withValues(alpha: .42)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Row(children: [
                          Icon(Icons.card_giftcard_rounded, color: _gold, size: 24),
                          SizedBox(width: 10),
                          Expanded(child: Text('دعوت از دوستان', style: TextStyle(
                            color: _gold, fontWeight: FontWeight.bold, fontSize: 16))),
                        ]),
                        const SizedBox(height: 8),
                        const Text(
                          'این کد اختصاصی شماست. دوستانتان هنگام ثبت‌نام آن را وارد کنند.',
                          style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.7),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .24),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _gold.withValues(alpha: .25)),
                          ),
                          child: walletSnapshot.connectionState == ConnectionState.waiting
                              ? const Center(child: SizedBox(width: 20, height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: _gold)))
                              : SelectableText(
                                  code.isNotEmpty ? code : 'کد دعوت در دسترس نیست',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: _gold, fontSize: 19,
                                    fontWeight: FontWeight.bold, letterSpacing: 2),
                                ),
                        ),
                        if (walletSnapshot.hasError) ...[
                          const SizedBox(height: 8),
                          const Text('دریافت کد دعوت با خطا روبه‌رو شد. دوباره صفحه را باز کنید.',
                            style: TextStyle(color: Colors.redAccent, fontSize: 12)),
                        ],
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: code.isEmpty ? null : () => _shareInvite(code),
                          icon: const Icon(Icons.share_rounded),
                          label: const Text('اشتراک‌گذاری کد اختصاصی من'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _gold,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 22),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('کتابخانه شخصی من', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 12),
              _accountTile(Icons.favorite_rounded, 'علاقه‌مندی‌ها', 'آهنگ‌هایی که ذخیره کرده‌اید', 'favorites'),
              const SizedBox(height: 10),
              _accountTile(Icons.queue_music_rounded, 'پلی‌لیست‌های من', 'ساخت و مدیریت فهرست آهنگ‌ها', 'playlists'),
              const SizedBox(height: 10),
              _accountTile(Icons.history_rounded, 'تاریخچه پخش', 'بازگشت به آهنگ‌های شنیده‌شده', 'history'),
              if (_message != null) _messageBox(),
              const SizedBox(height: 22),
              OutlinedButton.icon(
                onPressed: _busy ? null : _signOut,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('خروج از حساب کاربری'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _gold,
                  side: BorderSide(color: _gold.withValues(alpha: .55)),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
              ),
            ],
          );
        }
        return Stack(children: [
          Positioned.fill(child: SvgPicture.asset('assets/images/avk_login_orchestra_bg.svg', fit: BoxFit.cover)),
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Colors.black.withValues(alpha: .10), const Color(0xDD080706), Colors.black])))),
          ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
            padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.viewInsetsOf(context).bottom + 150),
            children: [
          Center(child: Container(
            width: 112, height: 112,
            decoration: BoxDecoration(boxShadow: [BoxShadow(color: _gold.withValues(alpha: .22), blurRadius: 28, spreadRadius: 2)]),
            child: SvgPicture.asset('assets/images/avk_logo_transparent.svg', fit: BoxFit.contain),
          )),
          const SizedBox(height: 12),
          const Text('آوای کویر', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 29, fontWeight: FontWeight.bold, color: _gold, shadows: [Shadow(color: Color(0x99D99A43), blurRadius: 16)])),
          const SizedBox(height: 4),
          const Text('موسیقی، شور و خاطره', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.white70, letterSpacing: 1.1)),
          const SizedBox(height: 20),
          Text(_codeSent ? 'تأیید شماره همراه' : 'به آوای کویر خوش آمدید', textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 10),
          Text(_codeSent ? 'کد شش‌رقمی ارسال‌شده به شماره ${_phone.text} را وارد کنید.' : 'برای ورود یا ساخت حساب، شماره موبایل خود را وارد کنید.',
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, height: 1.8, fontSize: 14)),
          const SizedBox(height: 20),
          Container(padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
            decoration: BoxDecoration(
              color: const Color(0xB814120E),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: _gold.withValues(alpha: .48)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .45), blurRadius: 24, offset: const Offset(0, 12))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: _phone, enabled: !_codeSent && !_busy,
                keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, maxLength: 11,
                style: const TextStyle(color: Colors.white, fontSize: 18, letterSpacing: 1.1),
                decoration: InputDecoration(
                  labelText: 'شماره موبایل', hintText: '09123456789',
                  hintStyle: const TextStyle(color: Colors.white38, letterSpacing: 1),
                  labelStyle: const TextStyle(color: _gold),
                  prefixIcon: const Icon(Icons.phone_android_rounded, color: _gold),
                  filled: true, fillColor: Colors.black.withValues(alpha: .22),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide(color: _gold.withValues(alpha: .42))),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15),
                    borderSide: const BorderSide(color: _gold, width: 1.7)),
                  counterText: '')),
              if (_codeSent) ...[
                const SizedBox(height: 18),
                Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: _gold.withValues(alpha: .09), borderRadius: BorderRadius.circular(14), border: Border.all(color: _gold.withValues(alpha: .28))),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.timer_outlined, color: _gold, size: 21), const SizedBox(width: 9),
                    const Text('زمان باقی‌مانده', style: TextStyle(color: Colors.white70, fontSize: 13)), const SizedBox(width: 10),
                    Text(_countdownText, textDirection: TextDirection.ltr, style: const TextStyle(color: _gold, fontSize: 18, fontWeight: FontWeight.bold)),
                  ])),
                const SizedBox(height: 20),
                Directionality(textDirection: TextDirection.ltr, child: Pinput(
                  controller: _code, length: 6, keyboardType: TextInputType.number,
                  autofocus: true, onCompleted: (_) { if (!_busy) _verify(); },
                  defaultPinTheme: PinTheme(width: 44, height: 54,
                    textStyle: const TextStyle(fontSize: 21, color: _gold, fontWeight: FontWeight.bold),
                    decoration: BoxDecoration(border: Border.all(color: _gold.withValues(alpha: .55)), borderRadius: BorderRadius.circular(10))),
                  focusedPinTheme: PinTheme(width: 44, height: 54,
                    textStyle: const TextStyle(fontSize: 21, color: _gold, fontWeight: FontWeight.bold),
                    decoration: BoxDecoration(border: Border.all(color: _gold, width: 2), borderRadius: BorderRadius.circular(10))),
                )),
                const SizedBox(height: 12),
                const Text('کد پیامک‌شده را وارد کنید؛ با اجازه شما به‌صورت خودکار خوانده می‌شود.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.6)),
              ],
              const SizedBox(height: 18),
              FilledButton(onPressed: _busy ? null : (_codeSent ? _verify : _sendCode),
                style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15)),
                child: Text(_busy ? 'لطفاً صبر کنید...' : (_codeSent ? 'تأیید و ورود' : 'ارسال کد ورود'))),
              if (_codeSent) TextButton(onPressed: _busy ? null : () async {
                if (_remainingSeconds == 0) { _countdownTimer?.cancel(); setState(() { _codeSent = false; _code.clear(); _message = null; }); await _sendCode(); }
                else { setState(() { _codeSent = false; _code.clear(); _message = null; }); _countdownTimer?.cancel(); }
              }, child: Text(_remainingSeconds == 0 ? 'ارسال دوباره کد' : 'تغییر شماره موبایل')),
            ])),
          if (_message != null) _messageBox(),
          const SizedBox(height: 14),
          const Text('ورود کاربران عادی فقط با شماره موبایل و کد پیامکی انجام می‌شود.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11)),
          ]),
        ]);
      },
    ),
  );
}