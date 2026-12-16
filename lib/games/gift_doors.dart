import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../external_links.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../screens/contact_screen.dart';
import '../screens/shell.dart';
import 'door_scene.dart';

typedef GiftData = Map<String,dynamic>;

final dailyScore=ValueNotifier<GiftData?>(null);
Future<GiftData> _visit(bool show,{bool manual=false}) async {
  final id=myId;
  if(id==null){
    final date=await db.rpc('gift_today');
    return {'stage':'guest','day':date};
  }
  final state=GiftData.from(await (manual?db.rpc('manual_gift'):db.rpc('door_visit',params:{'p_show':show})).timeout(const Duration(seconds:10)) as Map);
  if(myId!=id)throw StateError('account changed');
  dailyScore.value={...state,'owner':id};
  return state;
}

bool _opening=false;

String? dailyGiftMessage(GiftData data, String? guestDay){
  if(data['stage']=='guest')return data['day']==guestDay?'dailyTomorrow':null;
  if(data['stage']=='done')return 'dailyComplete';
  return data['allowed']==true?null:'dailyTomorrow';
}

Future<void> openDailyGift(BuildContext context,{bool Function()? onHome})async{
  if(_opening)return;
  _opening=true;
  final id=myId;
  bool active()=>context.mounted && ModalRoute.of(context)?.isCurrent==true &&
    id==myId && (onHome?.call()??true);
  void info(String key){
    if(onHome==null && active()){
      ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content:Text(context.tr(key))));
    }
  }
  try{
    final prefs=await SharedPreferences.getInstance();
    if(!active())return;
    final data=await _visit(true,manual:onHome==null);
    if(!active())return;
    if(id==null)await prefs.reload();
    if(!active())return;
    final key=dailyGiftMessage(data,onHome==null?null:prefs.getString('guest_door_day'));
    if(key!=null){info(key);return;}
    if(id==null)unawaited(prefs.setString('guest_door_day',data['day'].toString()));
    if(!context.mounted)return;
    await showDialog<void>(context:context,barrierDismissible:false,builder:(_)=>GiftPanel(initial:data));
  }catch(_){
    info('error');
  }finally{_opening=false;}
}

class GiftTrigger extends StatefulWidget {
  final Widget child;
  final bool home;
  final String? account;
  const GiftTrigger({super.key,required this.child,required this.home,required this.account});
  @override
  State<GiftTrigger> createState()=>_GiftTriggerState();
}

class _GiftTriggerState extends State<GiftTrigger> with WidgetsBindingObserver{
  Timer? timer, idle;
  void schedule(){
    idle?.cancel();
    if(widget.home)idle=Timer(const Duration(seconds:20),offer);
  }
  DateTime? lastCheck;
  bool get visible=>mounted && widget.home && ModalRoute.of(context)?.isCurrent==true &&
    WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed &&
    MediaQuery.viewInsetsOf(context).bottom==0 && !Uri.base.host.startsWith('admin.');
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    schedule();
    record();
  }
  Future<void> record()async{
    if(widget.account==null)return;
    try{await _visit(false);}catch(_){}
  }
  @override
  void didUpdateWidget(GiftTrigger oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.home!=widget.home || oldWidget.account!=widget.account)schedule();
    if(!widget.home||oldWidget.account!=widget.account){timer?.cancel();timer=null;}
    if(oldWidget.account!=widget.account){
      lastCheck=null;
      record();
    }
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed){lastCheck=null;record();schedule();}
    else{idle?.cancel();timer?.cancel();timer=null;}
  }
  @override
  void dispose(){idle?.cancel();timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
  Future<void> offer() async {
    idle?.cancel();timer?.cancel();timer=null;
    if(!visible||_opening)return;
    lastCheck=DateTime.now().toUtc();
    await openDailyGift(context,onHome:()=>visible);
  }
  @override
  Widget build(BuildContext context)=>Listener(
    onPointerUp: (_){
      if(!visible||_opening)return;
      if(lastCheck!=null && DateTime.now().toUtc().difference(lastCheck!)<const Duration(minutes:5))return;
      timer??=Timer(const Duration(seconds:3),offer);
    },child:widget.child);
}

class StreakLine extends StatelessWidget{
  final GiftData state;
  const StreakLine(this.state,{super.key});
  @override
  Widget build(BuildContext context){
    final n=state['streak'] as int? ?? 0;
    final progress=n==0?0:(n-1)%30+1;
    return Padding(padding:const EdgeInsets.symmetric(horizontal:14,vertical:7),
      child:Row(children:[
        const Icon(Icons.local_fire_department_rounded,color:Color(0xffee7317)),
        const SizedBox(width:8),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(context.tr(state['bonus']==30?'dailyWon':'dailyGoal',args:{'n':'$n'}),
            style:const TextStyle(fontWeight:FontWeight.w700,fontSize:12)),
          const SizedBox(height:4),
          LinearProgressIndicator(value:progress/30,borderRadius:BorderRadius.circular(4)),
        ])),
        const SizedBox(width:10),Text('$progress/30',textDirection:TextDirection.ltr),
      ]));
  }
}

class GiftPanel extends StatefulWidget {
  final GiftData initial;
  const GiftPanel({super.key,required this.initial});
  @override
  State<GiftPanel> createState()=>_GiftPanelState();
}

class _GiftPanelState extends State<GiftPanel> with SingleTickerProviderStateMixin {
  late GiftData data=widget.initial;
  final phone=TextEditingController();
  late final animation=AnimationController(vsync:this,duration:const Duration(milliseconds:1450));
  GiftData? result;
  bool busy=false, acknowledged=false;
  String? platform, warning;
  String get stage=>data['stage'] as String;
  bool get needsNumber=>stage=='phone'||(stage=='social' && data['hasPhone']!=true);
  @override
  void dispose(){animation.dispose();phone.dispose();super.dispose();}
  Future<void> run(Future<void> Function() job) async {
    if(busy)return;
    setState((){busy=true;warning=null;});
    try{await job();}catch(_){warning='error';}
    finally{if(mounted)setState((){busy=false;});}
  }
  Future<void> refresh() async {
    if(myId==null)return;
    final first=stage=='guest';
    final next=await _visit(first,manual:first);
    if(!mounted)return;
    if(first && next['allowed']!=true){
      Navigator.pop(context);
      return;
    }
    data=next;
  }
  Future<void> verify() async {
    final number=phone.text.trim().replaceAll(RegExp(r'[ -]'),'').replaceAllMapped(
      RegExp('[٠-٩]'),(match)=>(match[0]!.codeUnitAt(0)-0x660).toString());
    if(data['hasPhone']!=true && !RegExp(r'^\+?[0-9]{8,15}$').hasMatch(number)){
      warning='doorInvalid';return;
    }
    await Repo.setMyPhone(number);
    await refresh();
  }
  Future<void> choose(int door) async {
    final uid=myId;
    final answer=GiftData.from(await db.rpc('open_gift_door',params:{
      'p_stage':stage,'p_door':door,'p_ack':acknowledged
    }).timeout(const Duration(seconds:12)) as Map);
    if(!mounted)return;
    if(uid!=myId){await refresh();return;}
    setState((){result=answer;});
    if(MediaQuery.disableAnimationsOf(context)||answer['new']!=true){
      animation.value=1;
    }else{
      await animation.forward().orCancel;
    }
  }
  void skip()=>Navigator.pop(context);
  @override
  Widget build(BuildContext context){
    String tr(String key)=>context.tr(key);
    final ready=data['ready']==true && (stage!='social'||acknowledged);
    final won=result!=null;
    final finished=stage=='done'||won;
    final title=won?(result!['new']==true?'doorWin':'doorOld'):stage=='done'?'doorAll':
      ready?'doorPick':stage=='guest'?'doorGuest':needsNumber?'doorPhone':stage=='error'?'error':'doorFollow';
    Widget action(String key,Future<void> Function() job)=>FilledButton(
      onPressed:busy?null:()=>run(job),child:Text(tr(key),textAlign:TextAlign.center));
    return Dialog(
      insetPadding:const EdgeInsets.symmetric(horizontal:14,vertical:20),
      clipBehavior:Clip.antiAlias,
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(28)),
      child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:400),
        child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          Container(width:double.infinity,padding:const EdgeInsets.fromLTRB(18,10,18,18),
            decoration:const BoxDecoration(gradient:RadialGradient(radius:1.1,colors:[Color(0xff423581),Color(0xff110e30)])),
            child:Column(children:[
              Row(children:[
                const Icon(Icons.redeem_rounded,color:Color(0xffffce65)),const SizedBox(width:8),
                Expanded(child:Text(tr('doorGame'),style:const TextStyle(color:Colors.white70,fontWeight:FontWeight.bold))),
                TextButton(onPressed:finished?()=>Navigator.pop(context):(busy?null:skip),
                  child:Text(tr(finished?'done':'skip'),style:const TextStyle(color:Colors.white))),
              ]),
              if(!ready && !won) TweenAnimationBuilder<double>(
                duration:Duration(milliseconds:MediaQuery.disableAnimationsOf(context)?0:450),
                tween:Tween(begin:0.0,end:1.0),curve:Curves.easeOutBack,
                builder:(_,v,child)=>Transform(transform:Matrix4.identity()..setEntry(3,2,.002)..rotateY((1-v)*1.4)..rotateX((1-v)*.45),
                  alignment:Alignment.center,child:child),
                child:const Icon(Icons.card_giftcard_rounded,size:68,color:Color(0xffffce65))),
              Text(tr(title),textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontSize:21,fontWeight:FontWeight.w900)),
              if(ready||won) AspectRatio(aspectRatio:330/210,child:Stack(fit:StackFit.expand,children:[
                RepaintBoundary(child:AnimatedBuilder(animation:animation,builder:(_,child)=>
                  CustomPaint(painter:DoorScene(animation.value,result?['door'] as int? ?? 0)))),
                if(!won) Row(textDirection:TextDirection.ltr,children:[
                  for(var i=1;i<=3;i++) Expanded(child:Semantics(button:true,label:context.tr('doorNumber',args:{'n':'$i'}),
                    child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:busy?null:()=>run(()=>choose(i)),
                      child:const SizedBox.expand())))
                ]),
              ])),
              if(won) AnimatedBuilder(animation:animation,builder:(_,child){
                final v=Curves.easeOut.transform(((animation.value-.7)/.3).clamp(0.0,1.0).toDouble());
                return Opacity(opacity:v,child:Transform.translate(offset:Offset(0,16*(1-v)),child:child));
              },child:Text(context.tr('doorBalance',args:{'n':"${result!['points']}",'b':"${result!['balance']}"}),
                textAlign:TextAlign.center,style:const TextStyle(color:Color(0xffffda77),fontSize:18,fontWeight:FontWeight.bold))),
            ])),
          if(busy&&!won)const LinearProgressIndicator(),
          Padding(padding:const EdgeInsets.symmetric(horizontal:18,vertical:10),child:Column(children:[
            if(stage=='guest') Text(tr('dailyGuest'),textAlign:TextAlign.center),
            if(data['streak']!=null) StreakLine(data),
            if(stage=='guest') action('doorStart',()async{
              await requireAuth(context);
              if(mounted)await refresh();
            }) else if(stage=='error') action('retry',refresh)
            else if(!ready&&!finished&&needsNumber)...[
              if(data['hasPhone']!=true) TextField(controller:phone,enabled:!busy,keyboardType:TextInputType.phone,
                textDirection:TextDirection.ltr,decoration:InputDecoration(labelText:tr('phone'))),
              Text(tr('dailyPhoneHint'),textAlign:TextAlign.center),
              action('saveChanges',verify),
            ]else if(stage=='social'&&!ready&&!won)...[
              Text(tr('doorExplain'),textAlign:TextAlign.center),
              Wrap(alignment:WrapAlignment.center,spacing:6,children:[
                for(final item in [('facebook','doorFb',Contacts.facebook),('whatsapp','dealsWhatsapp',Contacts.whatsappChannel),('telegram','dealsTelegram',Contacts.telegram)])
                  OutlinedButton(onPressed:busy?null:()=>run(()async{
                    await openExternalLink(context,item.$3,onOpened:(){platform=item.$1;});
                  }),child:Text(tr(item.$2)))
              ]),
              if(platform!=null||data['ready']==true) action('doorAck',()async{
                if(platform!=null)await Repo.claimFollow(platform!);
                await refresh();
                acknowledged=data['ready']==true;
              }),
            ],
            if(warning!=null)Text(tr(warning!),style:TextStyle(color:Theme.of(context).colorScheme.error)),
            if(finished)action('done',()async{Navigator.pop(context);}),
            TextButton.icon(icon:const Icon(Icons.support_agent,size:18),label:Text(tr('contactUs')),
              onPressed:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>const ContactScreen()))),
          ])),
        ]))),
    );
  }
}
