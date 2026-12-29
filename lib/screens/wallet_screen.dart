import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/avk_wallet_service.dart';

class AvkWalletScreen extends StatefulWidget { const AvkWalletScreen({super.key}); @override State<AvkWalletScreen> createState()=>_AvkWalletScreenState(); }
class _AvkWalletScreenState extends State<AvkWalletScreen> {
  AvkWalletData? wallet; bool loading=true; String? error;
  final referral=TextEditingController();
  static const gold=Color(0xFFFFD978);
  @override void initState(){super.initState();refresh();}
  @override void dispose(){referral.dispose();super.dispose();}
  Future<void> refresh() async {
    setState(()=>loading=true);
    try { final w=await AvkWalletService.instance.getWallet(); if(mounted)setState(()=>wallet=w); }
    catch(e){if(mounted)setState(()=>error=e.toString().replaceFirst('Exception: ',''));}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> apply() async {
    try { await AvkWalletService.instance.applyReferral(referral.text); referral.clear(); if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('کد دعوت ثبت شد.'))); await refresh(); }
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Exception: ',''))));}
  }
  @override Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:Scaffold(
    backgroundColor:const Color(0xFF0D0B08),
    appBar:AppBar(title:const Text('کیف پول و کد دعوت'),backgroundColor:const Color(0xFF0D0B08),foregroundColor:gold),
    body:loading?const Center(child:CircularProgressIndicator(color:gold)):ListView(padding:const EdgeInsets.all(20),children:[
      if(error!=null)Text(error!,style:const TextStyle(color:Colors.redAccent)),
      Card(color:const Color(0xFF21190F),child:Padding(padding:const EdgeInsets.all(20),child:Column(children:[
        const Text('موجودی کیف پول',style:TextStyle(color:Colors.white70)),
        Text('${wallet?.balance??0} تومان',style:const TextStyle(color:gold,fontSize:26,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        const Text('برداشت با ثبت درخواست و تأیید دستی مدیر انجام می‌شود.',style:TextStyle(color:Colors.white54)),
      ]))),
      const SizedBox(height:16),
      const Text('کد دعوت شما',style:TextStyle(color:gold,fontSize:16)),
      Row(children:[Expanded(child:SelectableText(wallet?.referralCode??'-',style:const TextStyle(color:Colors.white,fontSize:24,letterSpacing:3))),IconButton(onPressed:()=>Clipboard.setData(ClipboardData(text:wallet?.referralCode??'')),icon:const Icon(Icons.copy,color:gold))]),
      Text('هر دعوت موفق ۳۰٬۰۰۰ تومان؛ حداکثر ۱۰ دعوت و ۳۰۰٬۰۰۰ تومان.',style:const TextStyle(color:Colors.white70)),
      Text('دعوت موفق: ${wallet?.successfulReferrals??0} از ۱۰',style:const TextStyle(color:gold)),
      const SizedBox(height:20),
      TextField(controller:referral,maxLength:8,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(labelText:'کد دعوت دوستتان',counterText:'')),
      FilledButton(onPressed:apply,style:FilledButton.styleFrom(backgroundColor:gold,foregroundColor:Colors.black),child:const Text('ثبت کد دعوت')),
      TextButton(onPressed:refresh,child:const Text('به‌روزرسانی کیف پول')),
    ]),
  ));
}