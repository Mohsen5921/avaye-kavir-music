import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shamsi_date/shamsi_date.dart';
import '../data/avk_wallet_service.dart';

class AvkWalletScreen extends StatefulWidget {
  const AvkWalletScreen({super.key});
  @override State<AvkWalletScreen> createState()=>_AvkWalletScreenState();
}
class _AvkWalletScreenState extends State<AvkWalletScreen> {
  AvkWalletData? wallet;
  List<AvkWalletTransaction> transactions=[];
  bool loading=true,busy=false;
  String? error;
  final referral=TextEditingController(),amount=TextEditingController(),card=TextEditingController(),holder=TextEditingController();
  static const gold=Color(0xFFFFD978);
  @override void initState(){super.initState();_load();}
  @override void dispose(){referral.dispose();amount.dispose();card.dispose();holder.dispose();super.dispose();}
  String _money(int n)=>'${n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'),(m)=>',')} تومان';
  String _jalaliDate(String value){
    final date=DateTime.tryParse(value.trim().replaceFirst(' ','T'));
    if(date==null)return value;
    final jalali=Jalali.fromDateTime(date);
    final hour=date.hour.toString().padLeft(2,'0');
    final minute=date.minute.toString().padLeft(2,'0');
    return '${jalali.year}/${jalali.month.toString().padLeft(2,'0')}/${jalali.day.toString().padLeft(2,'0')}  $hour:$minute'.replaceAll('
  void _message(String value){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));}
  Future<void> _load() async {
    if(mounted)setState(()=>loading=true);
    try { final w=await AvkWalletService.instance.getWallet(); final t=await AvkWalletService.instance.getTransactions(); if(mounted)setState(()=>{wallet=w,transactions=t,error=null}); }
    catch(e){if(mounted)setState(()=>error=e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> _applyReferral() async {
    if(!RegExp(r'^[A-Za-z0-9]{8}$').hasMatch(referral.text.trim())){_message('کد دعوت باید ۸ حرف یا عدد باشد.');return;}
    setState(()=>busy=true);
    try{await AvkWalletService.instance.applyReferral(referral.text);referral.clear();_message('کد دعوت با موفقیت ثبت شد.');await _load();}
    catch(e){_message(e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _submitWithdrawal(BuildContext dialogContext) async {
    final value=int.tryParse(amount.text.replaceAll(',','').trim());
    final number=card.text.replaceAll(RegExp(r'\D'),'');
    if(value==null||value<(wallet?.minimumWithdrawal??30000)){_message('حداقل مبلغ برداشت ${_money(wallet?.minimumWithdrawal??30000)} است.');return;}
    if(number.length!=16||holder.text.trim().length<3){_message('شماره کارت ۱۶ رقمی و نام صاحب کارت را کامل وارد کنید.');return;}
    if(value>(wallet?.balance??0)){_message('موجودی کیف پول کافی نیست.');return;}
    setState(()=>busy=true);
    try{
      await AvkWalletService.instance.requestWithdrawal(amount:value,cardNumber:number,cardHolder:holder.text.trim());
      amount.clear();card.clear();holder.clear();
      if(dialogContext.mounted)Navigator.pop(dialogContext);
      _message('درخواست برداشت شما با موفقیت ثبت شد. مبلغ از موجودی کیف پول رزرو شده و پس از تأیید مدیریت به کارت ثبت‌شده واری خواهد شد.');
      await _load();
    }catch(e){_message(e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _withdrawDialog() async {
    await showDialog(context:context,builder:(ctx)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(
      backgroundColor:const Color(0xFF1A160F),title:const Text('درخواست برداشت',style:TextStyle(color:gold)),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('موجودی: ${_money(wallet?.balance??0)}',style:const TextStyle(color:Colors.white70)),
        const SizedBox(height:8),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مبلغ به تومان')),
        TextField(controller:card,keyboardType:TextInputType.number,maxLength:16,decoration:const InputDecoration(labelText:'شماره کارت ۱۶ رقمی',counterText:'')),
        TextField(controller:holder,decoration:const InputDecoration(labelText:'نام صاحب کارت')),
        const SizedBox(height:8),
        const Text('پس از ثبت، مبلغ از موجودی رزرو می‌شود. در صورت رد درخواست، مبلغ به کیف پول برمی‌گردد. واریز دستی است.',style:TextStyle(color:Colors.white54,fontSize:12,height:1.6)),
      ])),
      actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:busy?null:()=>_submitWithdrawal(ctx),style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:Colors.black),child:Text(busy?'در حال ثبت...':'ثبت درخواست'))],
    )));
  }
  Widget _stat(String title,String value)=>Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(14),border:Border.all(color:gold.withValues(alpha:.18))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white54,fontSize:11)),const SizedBox(height:6),Text(value,style:const TextStyle(color:gold,fontWeight:FontWeight.bold))]));
  @override Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:Scaffold(
    backgroundColor:const Color(0xFF0D0B08),appBar:AppBar(title:const Text('کیف پول و کد دعوت'),backgroundColor:const Color(0xFF0D0B08),foregroundColor:gold),
    body:loading?const Center(child:CircularProgressIndicator(color:gold)):RefreshIndicator(color:gold,onRefresh:_load,child:ListView(padding:const EdgeInsets.all(18),children:[
      if(error!=null)Padding(padding:const EdgeInsets.only(bottom:10),child:Text(error!,style:const TextStyle(color:Colors.redAccent))),
      Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF3A2B16),Color(0xFF17130D)]),border:Border.all(color:gold.withValues(alpha:.5))),child:Column(children:[
        const Text('موجودی قابل برداشت',style:TextStyle(color:Colors.white70)),
        const SizedBox(height:8),Text(_money(wallet?.balance??0),style:const TextStyle(color:gold,fontSize:27,fontWeight:FontWeight.bold)),
        const SizedBox(height:10),OutlinedButton.icon(onPressed:_withdrawDialog,icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('درخواست برداشت'),style:OutlinedButton.styleFrom(foregroundColor:gold,side:const BorderSide(color:gold))),
      ])),
      const SizedBox(height:12),Row(children:[Expanded(child:_stat('کل پاداش دریافتی',_money(wallet?.totalEarned??0))),const SizedBox(width:9),Expanded(child:_stat('دعوت موفق','${wallet?.successfulReferrals??0} از ${wallet?.maxReferrals??3}'))]),
      const SizedBox(height:16),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(17),border:Border.all(color:gold.withValues(alpha:.25))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('کد دعوت شما',style:TextStyle(color:gold,fontWeight:FontWeight.bold,fontSize:16)),
        const SizedBox(height:8),Row(children:[Expanded(child:SelectableText(wallet?.referralCode??'-',style:const TextStyle(color:Colors.white,fontSize:25,letterSpacing:3,fontWeight:FontWeight.bold))),IconButton(onPressed:()=>Clipboard.setData(ClipboardData(text:wallet?.referralCode??'')).then((_)=>_message('کد دعوت کپی شد.')),icon:const Icon(Icons.copy,color:gold))]),
        Text('هر دعوت موفق: ${_money(wallet?.rewardPerReferral??30000)}',style:const TextStyle(color:Colors.white70)),
        Text('حداکثر پاداش: ${_money(wallet?.maxReward??300000)} | ظرفیت باقی‌مانده: ${wallet?.referralsRemaining??0}',style:const TextStyle(color:gold,fontSize:12)),
        const Divider(color:Color(0xFF393126),height:24),const Text('کد دعوت دوستتان را وارد کنید',style:TextStyle(color:Colors.white)),
        const SizedBox(height:8),TextField(controller:referral,maxLength:8,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(hintText:'کد ۸ حرفی',counterText:'')),
        const SizedBox(height:8),SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:_applyReferral,style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:Colors.black),child:Text(busy?'لطفاً صبر کنید':'ثبت کد دعوت'))),
      ])),
      const SizedBox(height:20),const Text('تراکنش‌های اخیر',style:TextStyle(color:gold,fontSize:17,fontWeight:FontWeight.bold)),
      if(transactions.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('هنوز تراکنشی ثبت نشده است.',style:TextStyle(color:Colors.white54))),
      ...transactions.map((t)=>Container(margin:const EdgeInsets.only(top:8),padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(13)),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(t.description,style:const TextStyle(color:Colors.white)),const SizedBox(height:4),Text(_jalaliDate(t.createdAt),style:const TextStyle(color:Colors.white38,fontSize:11))])),Text('${t.amount>0?'+':''}${_money(t.amount)}',style:TextStyle(color:t.amount>=0?gold:Colors.orangeAccent,fontWeight:FontWeight.bold))]))),
    ])),
  ));
}
,'
  void _message(String value){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));}
  Future<void> _load() async {
    if(mounted)setState(()=>loading=true);
    try { final w=await AvkWalletService.instance.getWallet(); final t=await AvkWalletService.instance.getTransactions(); if(mounted)setState(()=>{wallet=w,transactions=t,error=null}); }
    catch(e){if(mounted)setState(()=>error=e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> _applyReferral() async {
    if(!RegExp(r'^[A-Za-z0-9]{8}$').hasMatch(referral.text.trim())){_message('کد دعوت باید ۸ حرف یا عدد باشد.');return;}
    setState(()=>busy=true);
    try{await AvkWalletService.instance.applyReferral(referral.text);referral.clear();_message('کد دعوت با موفقیت ثبت شد.');await _load();}
    catch(e){_message(e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _submitWithdrawal(BuildContext dialogContext) async {
    final value=int.tryParse(amount.text.replaceAll(',','').trim());
    final number=card.text.replaceAll(RegExp(r'\D'),'');
    if(value==null||value<(wallet?.minimumWithdrawal??30000)){_message('حداقل مبلغ برداشت ${_money(wallet?.minimumWithdrawal??30000)} است.');return;}
    if(number.length!=16||holder.text.trim().length<3){_message('شماره کارت ۱۶ رقمی و نام صاحب کارت را کامل وارد کنید.');return;}
    if(value>(wallet?.balance??0)){_message('موجودی کیف پول کافی نیست.');return;}
    setState(()=>busy=true);
    try{
      await AvkWalletService.instance.requestWithdrawal(amount:value,cardNumber:number,cardHolder:holder.text.trim());
      amount.clear();card.clear();holder.clear();
      if(dialogContext.mounted)Navigator.pop(dialogContext);
      _message('درخواست برداشت شما با موفقیت ثبت شد. مبلغ از موجودی کیف پول رزرو شده و پس از تأیید مدیریت به کارت ثبت‌شده واری خواهد شد.');
      await _load();
    }catch(e){_message(e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _withdrawDialog() async {
    await showDialog(context:context,builder:(ctx)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(
      backgroundColor:const Color(0xFF1A160F),title:const Text('درخواست برداشت',style:TextStyle(color:gold)),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('موجودی: ${_money(wallet?.balance??0)}',style:const TextStyle(color:Colors.white70)),
        const SizedBox(height:8),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مبلغ به تومان')),
        TextField(controller:card,keyboardType:TextInputType.number,maxLength:16,decoration:const InputDecoration(labelText:'شماره کارت ۱۶ رقمی',counterText:'')),
        TextField(controller:holder,decoration:const InputDecoration(labelText:'نام صاحب کارت')),
        const SizedBox(height:8),
        const Text('پس از ثبت، مبلغ از موجودی رزرو می‌شود. در صورت رد درخواست، مبلغ به کیف پول برمی‌گردد. واریز دستی است.',style:TextStyle(color:Colors.white54,fontSize:12,height:1.6)),
      ])),
      actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:busy?null:()=>_submitWithdrawal(ctx),style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:Colors.black),child:Text(busy?'در حال ثبت...':'ثبت درخواست'))],
    )));
  }
  Widget _stat(String title,String value)=>Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(14),border:Border.all(color:gold.withValues(alpha:.18))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white54,fontSize:11)),const SizedBox(height:6),Text(value,style:const TextStyle(color:gold,fontWeight:FontWeight.bold))]));
  @override Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:Scaffold(
    backgroundColor:const Color(0xFF0D0B08),appBar:AppBar(title:const Text('کیف پول و کد دعوت'),backgroundColor:const Color(0xFF0D0B08),foregroundColor:gold),
    body:loading?const Center(child:CircularProgressIndicator(color:gold)):RefreshIndicator(color:gold,onRefresh:_load,child:ListView(padding:const EdgeInsets.all(18),children:[
      if(error!=null)Padding(padding:const EdgeInsets.only(bottom:10),child:Text(error!,style:const TextStyle(color:Colors.redAccent))),
      Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF3A2B16),Color(0xFF17130D)]),border:Border.all(color:gold.withValues(alpha:.5))),child:Column(children:[
        const Text('موجودی قابل برداشت',style:TextStyle(color:Colors.white70)),
        const SizedBox(height:8),Text(_money(wallet?.balance??0),style:const TextStyle(color:gold,fontSize:27,fontWeight:FontWeight.bold)),
        const SizedBox(height:10),OutlinedButton.icon(onPressed:_withdrawDialog,icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('درخواست برداشت'),style:OutlinedButton.styleFrom(foregroundColor:gold,side:const BorderSide(color:gold))),
      ])),
      const SizedBox(height:12),Row(children:[Expanded(child:_stat('کل پاداش دریافتی',_money(wallet?.totalEarned??0))),const SizedBox(width:9),Expanded(child:_stat('دعوت موفق','${wallet?.successfulReferrals??0} از ${wallet?.maxReferrals??3}'))]),
      const SizedBox(height:16),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(17),border:Border.all(color:gold.withValues(alpha:.25))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('کد دعوت شما',style:TextStyle(color:gold,fontWeight:FontWeight.bold,fontSize:16)),
        const SizedBox(height:8),Row(children:[Expanded(child:SelectableText(wallet?.referralCode??'-',style:const TextStyle(color:Colors.white,fontSize:25,letterSpacing:3,fontWeight:FontWeight.bold))),IconButton(onPressed:()=>Clipboard.setData(ClipboardData(text:wallet?.referralCode??'')).then((_)=>_message('کد دعوت کپی شد.')),icon:const Icon(Icons.copy,color:gold))]),
        Text('هر دعوت موفق: ${_money(wallet?.rewardPerReferral??30000)}',style:const TextStyle(color:Colors.white70)),
        Text('حداکثر پاداش: ${_money(wallet?.maxReward??300000)} | ظرفیت باقی‌مانده: ${wallet?.referralsRemaining??0}',style:const TextStyle(color:gold,fontSize:12)),
        const Divider(color:Color(0xFF393126),height:24),const Text('کد دعوت دوستتان را وارد کنید',style:TextStyle(color:Colors.white)),
        const SizedBox(height:8),TextField(controller:referral,maxLength:8,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(hintText:'کد ۸ حرفی',counterText:'')),
        const SizedBox(height:8),SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:_applyReferral,style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:Colors.black),child:Text(busy?'لطفاً صبر کنید':'ثبت کد دعوت'))),
      ])),
      const SizedBox(height:20),const Text('تراکنش‌های اخیر',style:TextStyle(color:gold,fontSize:17,fontWeight:FontWeight.bold)),
      if(transactions.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('هنوز تراکنشی ثبت نشده است.',style:TextStyle(color:Colors.white54))),
      ...transactions.map((t)=>Container(margin:const EdgeInsets.only(top:8),padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(13)),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(t.description,style:const TextStyle(color:Colors.white)),const SizedBox(height:4),Text(_jalaliDate(t.createdAt),style:const TextStyle(color:Colors.white38,fontSize:11))])),Text('${t.amount>0?'+':''}${_money(t.amount)}',style:TextStyle(color:t.amount>=0?gold:Colors.orangeAccent,fontWeight:FontWeight.bold))]))),
    ])),
  ));
}
);
  }
  void _message(String value){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));}
  Future<void> _load() async {
    if(mounted)setState(()=>loading=true);
    try { final w=await AvkWalletService.instance.getWallet(); final t=await AvkWalletService.instance.getTransactions(); if(mounted)setState(()=>{wallet=w,transactions=t,error=null}); }
    catch(e){if(mounted)setState(()=>error=e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> _applyReferral() async {
    if(!RegExp(r'^[A-Za-z0-9]{8}$').hasMatch(referral.text.trim())){_message('کد دعوت باید ۸ حرف یا عدد باشد.');return;}
    setState(()=>busy=true);
    try{await AvkWalletService.instance.applyReferral(referral.text);referral.clear();_message('کد دعوت با موفقیت ثبت شد.');await _load();}
    catch(e){_message(e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _submitWithdrawal(BuildContext dialogContext) async {
    final value=int.tryParse(amount.text.replaceAll(',','').trim());
    final number=card.text.replaceAll(RegExp(r'\D'),'');
    if(value==null||value<(wallet?.minimumWithdrawal??30000)){_message('حداقل مبلغ برداشت ${_money(wallet?.minimumWithdrawal??30000)} است.');return;}
    if(number.length!=16||holder.text.trim().length<3){_message('شماره کارت ۱۶ رقمی و نام صاحب کارت را کامل وارد کنید.');return;}
    if(value>(wallet?.balance??0)){_message('موجودی کیف پول کافی نیست.');return;}
    setState(()=>busy=true);
    try{
      await AvkWalletService.instance.requestWithdrawal(amount:value,cardNumber:number,cardHolder:holder.text.trim());
      amount.clear();card.clear();holder.clear();
      if(dialogContext.mounted)Navigator.pop(dialogContext);
      _message('درخواست برداشت شما با موفقیت ثبت شد. مبلغ از موجودی کیف پول رزرو شده و پس از تأیید مدیریت به کارت ثبت‌شده واری خواهد شد.');
      await _load();
    }catch(e){_message(e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _withdrawDialog() async {
    await showDialog(context:context,builder:(ctx)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(
      backgroundColor:const Color(0xFF1A160F),title:const Text('درخواست برداشت',style:TextStyle(color:gold)),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('موجودی: ${_money(wallet?.balance??0)}',style:const TextStyle(color:Colors.white70)),
        const SizedBox(height:8),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'مبلغ به تومان')),
        TextField(controller:card,keyboardType:TextInputType.number,maxLength:16,decoration:const InputDecoration(labelText:'شماره کارت ۱۶ رقمی',counterText:'')),
        TextField(controller:holder,decoration:const InputDecoration(labelText:'نام صاحب کارت')),
        const SizedBox(height:8),
        const Text('پس از ثبت، مبلغ از موجودی رزرو می‌شود. در صورت رد درخواست، مبلغ به کیف پول برمی‌گردد. واریز دستی است.',style:TextStyle(color:Colors.white54,fontSize:12,height:1.6)),
      ])),
      actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:busy?null:()=>_submitWithdrawal(ctx),style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:Colors.black),child:Text(busy?'در حال ثبت...':'ثبت درخواست'))],
    )));
  }
  Widget _stat(String title,String value)=>Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(14),border:Border.all(color:gold.withValues(alpha:.18))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(color:Colors.white54,fontSize:11)),const SizedBox(height:6),Text(value,style:const TextStyle(color:gold,fontWeight:FontWeight.bold))]));
  @override Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:Scaffold(
    backgroundColor:const Color(0xFF0D0B08),appBar:AppBar(title:const Text('کیف پول و کد دعوت'),backgroundColor:const Color(0xFF0D0B08),foregroundColor:gold),
    body:loading?const Center(child:CircularProgressIndicator(color:gold)):RefreshIndicator(color:gold,onRefresh:_load,child:ListView(padding:const EdgeInsets.all(18),children:[
      if(error!=null)Padding(padding:const EdgeInsets.only(bottom:10),child:Text(error!,style:const TextStyle(color:Colors.redAccent))),
      Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF3A2B16),Color(0xFF17130D)]),border:Border.all(color:gold.withValues(alpha:.5))),child:Column(children:[
        const Text('موجودی قابل برداشت',style:TextStyle(color:Colors.white70)),
        const SizedBox(height:8),Text(_money(wallet?.balance??0),style:const TextStyle(color:gold,fontSize:27,fontWeight:FontWeight.bold)),
        const SizedBox(height:10),OutlinedButton.icon(onPressed:_withdrawDialog,icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('درخواست برداشت'),style:OutlinedButton.styleFrom(foregroundColor:gold,side:const BorderSide(color:gold))),
      ])),
      const SizedBox(height:12),Row(children:[Expanded(child:_stat('کل پاداش دریافتی',_money(wallet?.totalEarned??0))),const SizedBox(width:9),Expanded(child:_stat('دعوت موفق','${wallet?.successfulReferrals??0} از ${wallet?.maxReferrals??3}'))]),
      const SizedBox(height:16),Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(17),border:Border.all(color:gold.withValues(alpha:.25))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('کد دعوت شما',style:TextStyle(color:gold,fontWeight:FontWeight.bold,fontSize:16)),
        const SizedBox(height:8),Row(children:[Expanded(child:SelectableText(wallet?.referralCode??'-',style:const TextStyle(color:Colors.white,fontSize:25,letterSpacing:3,fontWeight:FontWeight.bold))),IconButton(onPressed:()=>Clipboard.setData(ClipboardData(text:wallet?.referralCode??'')).then((_)=>_message('کد دعوت کپی شد.')),icon:const Icon(Icons.copy,color:gold))]),
        Text('هر دعوت موفق: ${_money(wallet?.rewardPerReferral??30000)}',style:const TextStyle(color:Colors.white70)),
        Text('حداکثر پاداش: ${_money(wallet?.maxReward??300000)} | ظرفیت باقی‌مانده: ${wallet?.referralsRemaining??0}',style:const TextStyle(color:gold,fontSize:12)),
        const Divider(color:Color(0xFF393126),height:24),const Text('کد دعوت دوستتان را وارد کنید',style:TextStyle(color:Colors.white)),
        const SizedBox(height:8),TextField(controller:referral,maxLength:8,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(hintText:'کد ۸ حرفی',counterText:'')),
        const SizedBox(height:8),SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:_applyReferral,style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:Colors.black),child:Text(busy?'لطفاً صبر کنید':'ثبت کد دعوت'))),
      ])),
      const SizedBox(height:20),const Text('تراکنش‌های اخیر',style:TextStyle(color:gold,fontSize:17,fontWeight:FontWeight.bold)),
      if(transactions.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('هنوز تراکنشی ثبت نشده است.',style:TextStyle(color:Colors.white54))),
      ...transactions.map((t)=>Container(margin:const EdgeInsets.only(top:8),padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xFF15120D),borderRadius:BorderRadius.circular(13)),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(t.description,style:const TextStyle(color:Colors.white)),const SizedBox(height:4),Text(_jalaliDate(t.createdAt),style:const TextStyle(color:Colors.white38,fontSize:11))])),Text('${t.amount>0?'+':''}${_money(t.amount)}',style:TextStyle(color:t.amount>=0?gold:Colors.orangeAccent,fontWeight:FontWeight.bold))]))),
    ])),
  ));
}
