import 'dart:convert';
import 'package:http/http.dart' as http;
import 'user_auth_service.dart';

class AvkWalletData {
  final int balance, totalEarned, successfulReferrals, referralsRemaining;
  final int rewardPerReferral, maxReward, minimumWithdrawal, maxReferrals;
  final String referralCode;
  AvkWalletData.fromJson(Map<String,dynamic> j)
      : balance=(j['balance'] as num?)?.toInt() ?? 0,
        totalEarned=(j['total_earned'] as num?)?.toInt() ?? 0,
        successfulReferrals=(j['successful_referrals'] as num?)?.toInt() ?? 0,
        referralsRemaining=(j['referrals_remaining'] as num?)?.toInt() ?? 0,
        rewardPerReferral=(j['reward_per_referral'] as num?)?.toInt() ?? 30000,
        maxReward=(j['max_reward'] as num?)?.toInt() ?? 300000,
        minimumWithdrawal=(j['minimum_withdrawal'] as num?)?.toInt() ?? 30000,
        maxReferrals=(j['max_referrals'] as num?)?.toInt() ?? 3,
        referralCode=(j['referral_code'] ?? '').toString();
}
class AvkWalletTransaction {
  final String type, description, createdAt;
  final int amount;
  AvkWalletTransaction.fromJson(Map<String,dynamic> j)
      : type=(j['type'] ?? '').toString(),
        description=(j['description'] ?? '').toString(),
        createdAt=(j['created_at'] ?? '').toString(),
        amount=(int.tryParse((j['amount'] ?? 0).toString()) ?? 0);
}
class AvkWalletService {
  AvkWalletService._();
  static final instance=AvkWalletService._();
  static const _base='https://avakv.ir/wp-json/avaye-kavir/v1/wallet';
  Map<String,String> _headers({bool json=false}) {
    final token=UserAuthService.instance.sessionToken;
    if(token==null || token.isEmpty) throw Exception('ابتدا وارد حساب کاربری شوید.');
    return {'Accept':'application/json','Authorization':'Bearer $token',
      if(json) 'Content-Type':'application/json; charset=utf-8'};
  }
  Future<Map<String,dynamic>> _get(Uri uri) async {
    final r=await http.get(uri,headers:_headers()).timeout(const Duration(seconds:20));
    return _decode(r);
  }
  Map<String,dynamic> _decode(http.Response r) {
    dynamic d;
    try { d=jsonDecode(utf8.decode(r.bodyBytes)); } catch (_) { d={}; }
    if(r.statusCode<200 || r.statusCode>=300) {
      throw Exception(d is Map ? (d['message'] ?? 'درخواست انجام نشد.').toString() : 'درخواست انجام نشد.');
    }
    return d is Map<String,dynamic> ? d : <String,dynamic>{};
  }
  Future<AvkWalletData> getWallet() async {
    final d=await _get(Uri.parse(_base));
    if(d['wallet'] is! Map) throw Exception('اطلاعات کیف پول دریافت نشد.');
    return AvkWalletData.fromJson(Map<String,dynamic>.from(d['wallet']));
  }
  Future<List<AvkWalletTransaction>> getTransactions() async {
    final d=await _get(Uri.parse('$_base/transactions'));
    final items=d['items'];
    if(items is! List) return [];
    return items.whereType<Map>().map((e)=>AvkWalletTransaction.fromJson(Map<String,dynamic>.from(e))).toList();
  }
  Future<void> applyReferral(String code) async {
    final r=await http.post(Uri.parse('$_base/referral/apply'),headers:_headers(json:true),
      body:jsonEncode({'code':code.trim().toUpperCase()})).timeout(const Duration(seconds:20));
    final d=_decode(r);
    if(d['success']!=true) throw Exception((d['message'] ?? 'ثبت کد دعوت انجام نشد.').toString());
  }
  Future<void> requestWithdrawal({required int amount,required String cardNumber,required String cardHolder}) async {
    final r=await http.post(Uri.parse('$_base/withdraw'),headers:_headers(json:true),
      body:jsonEncode({'amount':amount,'card_number':cardNumber,'card_holder':cardHolder})).timeout(const Duration(seconds:20));
    final d=_decode(r);
    if(d['success']!=true) throw Exception((d['message'] ?? 'ثبت درخواست برداشت انجام نشد.').toString());
  }
}
