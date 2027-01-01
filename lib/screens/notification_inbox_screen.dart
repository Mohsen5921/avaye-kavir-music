import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/user_auth_service.dart';

const _avkGold = Color(0xFFD6AD62);
const _avkBackground = Color(0xFF101010);
const _avkCard = Color(0xFF1B1B1B);

class AvkNotification {
  const AvkNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.createdAt,
    required this.isRead,
  });

  final int id;
  final String title;
  final String body;
  final String category;
  final String createdAt;
  final bool isRead;

  factory AvkNotification.fromJson(Map<String, dynamic> json) {
    return AvkNotification(
      id: int.tryParse((json['id'] ?? '').toString()) ?? 0,
      title: (json['title'] ?? 'اطلاعیه آوای کویر').toString(),
      body: (json['body'] ?? json['message'] ?? '').toString(),
      category: (json['category'] ?? 'general').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      isRead: json['is_read'] == true || json['read'] == true || json['is_read'] == 1,
    );
  }
}

class AvkNotificationService {
  static const _base = 'https://avakv.ir/wp-json/avaye-kavir/v1/notifications';

  Map<String, String> _headers() {
    final token = UserAuthService.instance.sessionToken;
    if (token == null || token.isEmpty) {
      throw Exception('برای مشاهده پیام‌ها ابتدا وارد حساب کاربری شوید.');
    }
    return {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Future<List<AvkNotification>> fetchNotifications() async {
    final response = await http
        .get(Uri.parse('$_base?limit=50'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    final decoded = _decode(response);
    final raw = decoded['items'] ?? decoded['notifications'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => AvkNotification.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<void> markRead(int id) async {
    final response = await http
        .post(Uri.parse('$_base/$id/read'), headers: _headers())
        .timeout(const Duration(seconds: 20));
    _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      data = <String, dynamic>{};
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = data is Map ? data['message'] : null;
      throw Exception(message?.toString() ?? 'دریافت پیام‌ها انجام نشد.');
    }
    if (data is Map<String, dynamic>) return data;
    throw Exception('پاسخ سرور برای پیام‌ها معتبر نیست.');
  }
}

class AvkNotificationInboxScreen extends StatefulWidget {
  const AvkNotificationInboxScreen({super.key});

  @override
  State<AvkNotificationInboxScreen> createState() =>
      _AvkNotificationInboxScreenState();
}

class _AvkNotificationInboxScreenState extends State<AvkNotificationInboxScreen> {
  final _service = AvkNotificationService();
  late Future<List<AvkNotification>> _future;

  @override
  void initState() {
    super.initState();
    _future = _service.fetchNotifications();
  }

  Future<void> _refresh() async {
    final next = _service.fetchNotifications();
    setState(() => _future = next);
    await next;
  }

  Future<void> _openMessage(AvkNotification item) async {
    if (!item.isRead && item.id > 0) {
      try {
        await _service.markRead(item.id);
      } catch (_) {}
    }
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _avkCard,
        title: Text(item.title, textAlign: TextAlign.right,
            style: const TextStyle(color: _avkGold, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Text(item.body, textAlign: TextAlign.right,
              style: const TextStyle(color: Colors.white, height: 1.8)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('بستن', style: TextStyle(color: _avkGold)),
          ),
        ],
      ),
    );
    if (!item.isRead) await _refresh();
  }

  String _categoryLabel(String value) {
    switch (value) {
      case 'music':
        return 'موسیقی';
      case 'video':
        return 'ویدئو';
      case 'event':
        return 'رویداد';
      case 'important':
        return 'مهم';
      default:
        return 'عمومی';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _avkBackground,
      appBar: AppBar(
        backgroundColor: _avkCard,
        foregroundColor: _avkGold,
        title: const Text('پیام‌های آوای کویر',
            style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: RefreshIndicator(
        color: _avkGold,
        backgroundColor: _avkCard,
        onRefresh: _refresh,
        child: FutureBuilder<List<AvkNotification>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: _avkGold),
              );
            }
            if (snapshot.hasError) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 110),
                  const Icon(Icons.cloud_off_rounded, color: _avkGold, size: 42),
                  const SizedBox(height: 12),
                  const Center(
                    child: Text('دریافت پیام‌ها با خطا روبه‌رو شد.',
                        style: TextStyle(color: Colors.white)),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: _refresh,
                      child: const Text('تلاش دوباره',
                          style: TextStyle(color: _avkGold)),
                    ),
                  ),
                ],
              );
            }
            final items = snapshot.data ?? const [];
            final unread = items.where((item) => !item.isRead).length;
            if (items.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 130),
                  Icon(Icons.mark_email_read_outlined, color: _avkGold, size: 48),
                  SizedBox(height: 14),
                  Center(
                    child: Text('فعلاً پیامی ندارید.',
                        style: TextStyle(color: Colors.white70, fontSize: 15)),
                  ),
                ],
              );
            }
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    unread.toString() + ' پیام خوانده‌نشده از ' + items.length.toString() + ' پیام',
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: _avkGold, fontSize: 13),
                  ),
                ),
                ...items.map((item) => Card(
                      color: _avkCard,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                        side: BorderSide(
                          color: item.isRead
                              ? Colors.white10
                              : _avkGold.withValues(alpha: .65),
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 15, vertical: 8),
                        leading: Icon(
                          item.isRead
                              ? Icons.drafts_outlined
                              : Icons.mark_email_unread_rounded,
                          color: _avkGold,
                        ),
                        title: Text(item.title,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: item.isRead
                                  ? FontWeight.normal
                                  : FontWeight.bold,
                            )),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _categoryLabel(item.category) + '  •  ' + item.createdAt,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 11),
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_left,
                            color: _avkGold),
                        onTap: () => _openMessage(item),
                      ),
                    )),
              ],
            );
          },
        ),
      ),
    );
  }
}
