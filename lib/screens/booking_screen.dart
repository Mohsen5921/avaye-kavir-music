import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'user_account_screen.dart';
import '../data/wordpress_api_service.dart';

const _bookingGold = Color(0xFFD6AD62);
const _bookingPanel = Color(0xFF1B1B1B);
const _bookingMuted = Color(0xFF9A9A9A);

class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key});
  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _date;
  String _eventType = 'عروسی';
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose(); _phone.dispose(); _city.dispose(); _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context, initialDate: _date ?? now.add(const Duration(days: 7)),
      firstDate: now, lastDate: DateTime(now.year + 3),
      helpText: 'تاریخ مراسم را انتخاب کنید',
    );
    if (selected != null) setState(() => _date = selected);
  }

  String _dateText() {
    if (_date == null) return 'انتخاب تاریخ';
    return _date!.year.toString() + '/' +
      _date!.month.toString().padLeft(2, '0') + '/' +
      _date!.day.toString().padLeft(2, '0');
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_date == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لطفاً تاریخ مراسم را انتخاب کنید.')));
      return;
    }
    setState(() => _sending = true);
    try {
      final date = _date!.year.toString().padLeft(4, '0') + '-' +
        _date!.month.toString().padLeft(2, '0') + '-' +
        _date!.day.toString().padLeft(2, '0');
      await WordPressApiService.instance.createBooking(
        name: _name.text.trim(), phone: _phone.text.trim(), date: date,
        city: _city.text.trim(), eventType: _eventType, notes: _notes.text.trim(),
      );
      if (!mounted) return;
      _formKey.currentState!.reset();
      _name.clear(); _phone.clear(); _city.clear(); _notes.clear();
      setState(() { _date = null; _eventType = 'عروسی'; });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('درخواست شما ثبت شد. برای هماهنگی با شما تماس می‌گیریم.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ثبت درخواست ناموفق بود: ' + e.toString())));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label, prefixIcon: Icon(icon, color: _bookingGold),
    filled: true, fillColor: _bookingPanel,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
  );

  Widget _loginRequiredView() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 42, 20, 110),
    children: [
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF17130D),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _bookingGold.withValues(alpha: .55)),
        ),
        child: const Column(
          children: [
            Icon(Icons.event_available_rounded, color: _bookingGold, size: 66),
            SizedBox(height: 18),
            Text('رزرو اجرای آوای کویر', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
            SizedBox(height: 12),
            Text(
              'برای ثبت درخواست رزرو مراسم، ابتدا وارد حساب کاربری خود شوید یا ثبت‌نام کنید.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _bookingMuted, height: 1.8),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      SizedBox(
        height: 52,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _bookingGold, foregroundColor: Colors.black),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const UserAccountScreen()),
          ),
          icon: const Icon(Icons.login_rounded),
          label: const Text('ورود / ثبت‌نام برای رزرو'),
        ),
      ),
    ],
  );

  Widget _bookingForm() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
    children: [
      const Text('رزرو اجرای آوای کویر', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('اطلاعات مراسم را وارد کنید تا برای هماهنگی با شما تماس بگیریم.', style: TextStyle(color: _bookingMuted, height: 1.8)),
      const SizedBox(height: 20),
      Form(
        key: _formKey,
        child: Column(children: [
          TextFormField(controller: _name, decoration: _decoration('نام و نام خانوادگی', Icons.person_outline),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'نام را وارد کنید.' : null),
          const SizedBox(height: 13),
          TextFormField(controller: _phone, keyboardType: TextInputType.phone,
            decoration: _decoration('شماره تماس', Icons.phone_outlined),
            validator: (v) => (v == null || v.trim().length < 8) ? 'شماره تماس معتبر وارد کنید.' : null),
          const SizedBox(height: 13),
          TextFormField(controller: _city, decoration: _decoration('شهر و محل برگزاری', Icons.location_on_outlined)),
          const SizedBox(height: 13),
          InkWell(
            onTap: _pickDate, borderRadius: BorderRadius.circular(15),
            child: InputDecorator(decoration: _decoration('تاریخ مراسم', Icons.calendar_month_outlined), child: Text(_dateText())),
          ),
          const SizedBox(height: 13),
          DropdownButtonFormField<String>(
            value: _eventType, decoration: _decoration('نوع مراسم', Icons.celebration_outlined),
            dropdownColor: _bookingPanel,
            items: const ['عروسی', 'تولد', 'جشن خصوصی', 'همایش', 'سایر']
              .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => setState(() => _eventType = v ?? 'عروسی'),
          ),
          const SizedBox(height: 13),
          TextFormField(controller: _notes, maxLines: 4, decoration: _decoration('توضیحات تکمیلی (اختیاری)', Icons.notes)),
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, height: 52,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _bookingGold, foregroundColor: Colors.black),
              onPressed: _sending ? null : _submit,
              icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                : const Icon(Icons.send),
              label: Text(_sending ? 'در حال ثبت...' : 'ثبت درخواست رزرو'),
            ),
          ),
        ]),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    initialData: FirebaseAuth.instance.currentUser,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
        return const Center(child: CircularProgressIndicator(color: _bookingGold));
      }
      return snapshot.data == null ? _loginRequiredView() : _bookingForm();
    },
  );
}
