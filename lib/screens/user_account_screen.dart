import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/user_auth_service.dart';

const _accountGold = Color(0xFFFFD978);
const _accountGoldDeep = Color(0xFF9B6B2D);
const _accountBackground = Color(0xFF090909);
const _accountSurface = Color(0xFF15120D);

class UserAccountScreen extends StatefulWidget {
  final ValueChanged<String>? onOpenLibrary;

  const UserAccountScreen({super.key, this.onOpenLibrary});

  @override
  State<UserAccountScreen> createState() => _UserAccountScreenState();
}

class _UserAccountScreenState extends State<UserAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isRegisterMode = false;
  bool _isBusy = false;
  bool _obscurePassword = true;
  String? _message;
  bool _isError = false;
  String? _profileNameOverride;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _friendlyError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'email-already-in-use':
          return 'این ایمیل قبلاً ثبت شده است. وارد حساب خود شوید.';
        case 'invalid-email':
          return 'آدرس ایمیل معتبر نیست.';
        case 'weak-password':
          return 'رمز عبور ضعیف است؛ حداقل ۶ کاراکتر وارد کنید.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'ایمیل یا رمز عبور صحیح نیست.';
        case 'too-many-requests':
          return 'تعداد تلاش‌ها زیاد بوده است. کمی بعد دوباره امتحان کنید.';
        case 'network-request-failed':
          return 'اتصال اینترنت را بررسی کنید.';
      }
    }
    return 'ورود انجام نشد. لطفاً دوباره تلاش کنید.';
  }

  Future<void> _submitEmail() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isBusy = true;
      _message = null;
    });
    try {
      if (_isRegisterMode) {
        await UserAuthService.instance.registerWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
      } else {
        await UserAuthService.instance.signInWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
      if (!mounted) return;
      setState(() {
        _isError = false;
        _message = _isRegisterMode
            ? 'حساب کاربری شما با موفقیت ساخته شد.'
            : 'با موفقیت وارد حساب خود شدید.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = _friendlyError(error);
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isBusy = true;
      _message = null;
    });
    try {
      await UserAuthService.instance.signInWithGoogle();
      if (!mounted) return;
      setState(() {
        _isError = false;
        _message = 'ورود با گوگل با موفقیت انجام شد.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = _friendlyError(error);
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _editProfileName(User user) async {
    final controller = TextEditingController(text: _profileNameOverride ?? user.displayName ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _accountSurface,
        title: const Text('ویرایش نام نمایشی'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'نام و نام خانوادگی'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _accountGold, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await user.updateDisplayName(name);
      await user.reload();
      if (!mounted) return;
      setState(() {
        _profileNameOverride = name;
        _isError = false;
        _message = 'نام پروفایل با موفقیت ذخیره شد.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = 'ذخیره نام انجام نشد. دوباره تلاش کنید.';
      });
    }
  }

  Future<void> _changePassword(User user) async {
    final currentController = TextEditingController();
    final newController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _accountSurface,
        title: const Text('تغییر رمز عبور'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: currentController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'رمز عبور فعلی'),
                validator: (v) => (v == null || v.isEmpty) ? 'رمز فعلی را وارد کنید.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: newController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'رمز عبور جدید'),
                validator: (v) => (v == null || v.length < 6) ? 'حداقل ۶ کاراکتر وارد کنید.' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _accountGold, foregroundColor: Colors.black),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, [currentController.text, newController.text]);
              }
            },
            child: const Text('تغییر رمز'),
          ),
        ],
      ),
    );
    currentController.dispose();
    newController.dispose();
    if (values == null || !mounted) return;
    setState(() { _isBusy = true; _message = null; });
    try {
      final email = user.email;
      if (email == null) throw Exception('ایمیل حساب در دسترس نیست.');
      final credential = EmailAuthProvider.credential(email: email, password: values[0]);
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(values[1]);
      if (!mounted) return;
      setState(() { _isError = false; _message = 'رمز عبور با موفقیت تغییر کرد.'; });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = error is FirebaseAuthException && error.code == 'wrong-password'
            ? 'رمز عبور فعلی صحیح نیست.'
            : 'تغییر رمز انجام نشد. اطلاعات را بررسی و دوباره تلاش کنید.';
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _changeEmail(User user) async {
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _accountSurface,
        title: const Text('تغییر ایمیل حساب'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'ایمیل جدید'),
                validator: (v) => (v == null || !v.contains('@') || !v.contains('.'))
                    ? 'ایمیل معتبر وارد کنید.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'رمز عبور فعلی'),
                validator: (v) => (v == null || v.isEmpty) ? 'رمز فعلی را وارد کنید.' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _accountGold, foregroundColor: Colors.black),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, [emailController.text.trim(), passwordController.text]);
              }
            },
            child: const Text('ارسال تأیید ایمیل'),
          ),
        ],
      ),
    );
    emailController.dispose();
    passwordController.dispose();
    if (values == null || !mounted) return;
    setState(() { _isBusy = true; _message = null; });
    try {
      final email = user.email;
      if (email == null) throw Exception('ایمیل حساب در دسترس نیست.');
      final credential = EmailAuthProvider.credential(email: email, password: values[1]);
      await user.reauthenticateWithCredential(credential);
      await user.verifyBeforeUpdateEmail(values[0]);
      if (!mounted) return;
      setState(() {
        _isError = false;
        _message = 'لینک تأیید به ایمیل جدید ارسال شد. پس از تأیید، ایمیل حساب تغییر می‌کند.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = error is FirebaseAuthException && error.code == 'wrong-password'
            ? 'رمز عبور فعلی صحیح نیست.'
            : 'تغییر ایمیل انجام نشد. ممکن است این حساب با گوگل ساخته شده باشد.';
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _sendPasswordReset(User user) async {
    final email = user.email;
    if (email == null) return;
    setState(() { _isBusy = true; _message = null; });
    try {
      await UserAuthService.instance.sendPasswordResetEmail(email);
      if (!mounted) return;
      setState(() { _isError = false; _message = 'لینک بازیابی رمز به ایمیل شما ارسال شد.'; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _isError = true; _message = 'ارسال لینک بازیابی انجام نشد. دوباره تلاش کنید.'; });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _isBusy = true);
    try {
      await UserAuthService.instance.signOut();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = _friendlyError(error);
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StreamBuilder<User?>(
        stream: UserAuthService.instance.authStateChanges,
        initialData: UserAuthService.instance.currentUser,
        builder: (context, snapshot) {
          final user = snapshot.data;
          if (user != null) return _signedInView(user);
          return _signedOutView();
        },
      ),
    );
  }

  Widget _libraryAction(IconData icon, String title, String section) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: _accountGold),
      title: Text(title),
      trailing: const Icon(Icons.chevron_left, color: Colors.white54),
      onTap: () => widget.onOpenLibrary?.call(section),
    );
  }

  Widget _signedInView(User user) {
    final email = user.email ?? 'کاربر آوای کویر';
    final profileName = _profileNameOverride ?? user.displayName ?? 'نام خود را اضافه کنید';
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 36, 24, 120),
      children: [
        const SizedBox(height: 24),
        CircleAvatar(
          radius: 48,
          backgroundColor: _accountSurface,
          backgroundImage: user.photoURL == null ? null : NetworkImage(user.photoURL!),
          child: user.photoURL == null ? const Icon(Icons.account_circle_outlined, color: _accountGold, size: 76) : null,
        ),
        const SizedBox(height: 18),
        const Text('حساب کاربری شما', textAlign: TextAlign.center,
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(profileName, textAlign: TextAlign.center,
          style: const TextStyle(color: _accountGold, fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(email, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: _isBusy ? null : () => _editProfileName(user),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('ویرایش نام پروفایل'),
          style: OutlinedButton.styleFrom(foregroundColor: _accountGold,
            side: const BorderSide(color: _accountGoldDeep),
            padding: const EdgeInsets.symmetric(vertical: 13)),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _accountSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _accountGold.withValues(alpha: .42)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(children: [
                Icon(Icons.library_music_outlined, color: _accountGold),
                SizedBox(width: 10),
                Text('کتابخانه شخصی من', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 6),
              const Text('آهنگ‌های موردعلاقه و سابقه شنیدن خود را اینجا پیدا کنید.',
                style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.6)),
              const SizedBox(height: 10),
              _libraryAction(Icons.favorite_border, 'علاقه‌مندی‌ها', 'favorites'),
              const Divider(color: Colors.white12, height: 1),
              _libraryAction(Icons.queue_music, 'پلی‌لیست‌های من', 'playlists'),
              const Divider(color: Colors.white12, height: 1),
              _libraryAction(Icons.history, 'تاریخچه پخش', 'history'),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _accountSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _accountGold.withValues(alpha: .3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(children: [
                Icon(Icons.settings_outlined, color: _accountGold),
                SizedBox(width: 10),
                Text('تنظیمات حساب', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lock_outline, color: _accountGold),
                title: const Text('تغییر رمز عبور'),
                subtitle: const Text('با وارد کردن رمز فعلی'),
                onTap: _isBusy ? null : () {
                  if (user.providerData.any((p) => p.providerId == 'password')) {
                    _changePassword(user);
                  } else {
                    setState(() {
                      _isError = false;
                      _message = 'این حساب با گوگل وارد شده است و رمز آن از تنظیمات حساب گوگل مدیریت می‌شود.';
                    });
                  }
                },
              ),
              const Divider(color: Colors.white12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.email_outlined, color: _accountGold),
                title: const Text('تغییر ایمیل'),
                subtitle: const Text('ارسال لینک تأیید به ایمیل جدید'),
                onTap: _isBusy ? null : () {
                  if (user.providerData.any((p) => p.providerId == 'password')) {
                    _changeEmail(user);
                  } else {
                    setState(() {
                      _isError = false;
                      _message = 'این حساب با گوگل وارد شده است؛ ایمیل آن از تنظیمات حساب گوگل مدیریت می‌شود.';
                    });
                  }
                },
              ),
              const Divider(color: Colors.white12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.mark_email_read_outlined, color: _accountGold),
                title: const Text('بازیابی رمز عبور'),
                subtitle: const Text('ارسال لینک بازیابی به ایمیل فعلی'),
                onTap: _isBusy ? null : () => _sendPasswordReset(user),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _accountSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _accountGold.withValues(alpha: .48)),
          ),
          child: const Row(
            children: [
              Icon(Icons.verified_user_outlined, color: _accountGold),
              SizedBox(width: 12),
              Expanded(child: Text('ورود شما به حساب کاربری عادی آوای کویر فعال است.')),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_message != null) _messageView(),
        FilledButton.icon(
          onPressed: _isBusy ? null : _signOut,
          icon: const Icon(Icons.logout),
          label: Text(_isBusy ? 'لطفاً صبر کنید...' : 'خروج از حساب کاربری'),
          style: FilledButton.styleFrom(
            backgroundColor: _accountGold,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 15),
          ),
        ),
      ],
    );
  }

  Widget _signedOutView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
      children: [
        const SizedBox(height: 12),
        Container(
          height: 112,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [Color(0xFF8A642D), Color(0xFF382713), Color(0xFF171109)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            border: Border.all(color: _accountGold.withValues(alpha: .7), width: 1.2),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.account_circle_rounded, color: _accountGold, size: 58),
              SizedBox(height: 4),
              Text('AVAYE KAVIR', style: TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 3, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'به آوای کویر خوش آمدید',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'برای ساخت حساب یا ورود به حساب کاربری خود اقدام کنید.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white60, height: 1.7),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _accountSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _accountGold.withValues(alpha: .24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('ورود')),
                  ButtonSegment(value: true, label: Text('ثبت‌نام')),
                ],
                selected: {_isRegisterMode},
                onSelectionChanged: _isBusy
                    ? null
                    : (selection) => setState(() {
                          _isRegisterMode = selection.first;
                          _message = null;
                        }),
                style: SegmentedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  selectedForegroundColor: Colors.black,
                  selectedBackgroundColor: _accountGold,
                ),
              ),
              const SizedBox(height: 20),
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'ایمیل',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final email = (value ?? '').trim();
                        if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
                          return 'یک آدرس ایمیل معتبر وارد کنید.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: 'رمز عبور',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        ),
                      ),
                      validator: (value) {
                        final password = value ?? '';
                        if (password.length < 6) return 'رمز عبور باید حداقل ۶ کاراکتر باشد.';
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _isBusy ? null : _submitEmail,
                style: FilledButton.styleFrom(
                  backgroundColor: _accountGold,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                child: Text(_isBusy
                    ? 'لطفاً صبر کنید...'
                    : _isRegisterMode
                        ? 'ساخت حساب کاربری'
                        : 'ورود به حساب'),
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Expanded(child: Divider(color: Colors.white24)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text('یا', style: TextStyle(color: Colors.white54)),
                  ),
                  Expanded(child: Divider(color: Colors.white24)),
                ],
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _isBusy ? null : _signInWithGoogle,
                icon: const Icon(Icons.g_mobiledata, size: 30),
                label: const Text('ادامه با حساب گوگل'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _accountGold,
                  side: const BorderSide(color: _accountGoldDeep, width: 1.2),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              if (_message != null) ...[
                const SizedBox(height: 14),
                _messageView(),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'این بخش برای کاربران عادی است و از ورود مدیر وردپرس جداست.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white38, fontSize: 12, height: 1.6),
        ),
      ],
    );
  }

  Widget _messageView() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _isError ? Colors.red.withValues(alpha: .12) : _accountGold.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _message!,
        textAlign: TextAlign.center,
        style: TextStyle(color: _isError ? Colors.redAccent : _accountGold),
      ),
    );
  }
}
