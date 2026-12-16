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

class GiftTrigger extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> nav;
  const GiftTrigger({super.key,required this.child,required this.nav});
  @override
  State<GiftTrigger> createState()=>_GiftTriggerState();
}

class _GiftTriggerState extends State<GiftTrigger>{
  Timer? timer;
  @override
  void dispose(){timer?.cancel();super.dispose();}
  @override
  Widget build(BuildContext context)=>Listener(
    onPointerUp: (_){
      if(Uri.base.host.startsWith('admin.')) return;
      timer??=Timer(const Duration(seconds:3),(){
        final ctx=widget.nav.currentState?.overlay?.context;
        if(ctx!=null && FocusManager.instance.primaryFocus?.context?.widget is! EditableText &&
            MediaQuery.viewInsetsOf(context).bottom==0 && WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed){
          showGiftDoors(ctx,automatic:true);
        }
      });
    },child:widget.child);
}

bool _showing=false;
bool _visited=false;
String get _skipKey=>'door_pause_${myId??"guest"}';
Future<GiftData> _read() async => myId==null ? {'stage':'guest'} :
  GiftData.from(await db.rpc('door_status').timeout(const Duration(seconds:10)) as Map);

Future<void> showGiftDoors(BuildContext context,{bool automatic=false}) async {
  if(_showing || (automatic && _visited)) return;
  _showing=true;
  _visited=true;
  try{
    final id=myId;
    if(automatic){
      final prefs=await SharedPreferences.getInstance();
      if((prefs.getInt(_skipKey)??0)>DateTime.now().millisecondsSinceEpoch) return;
    }
    GiftData data;
    try{data=await _read();}catch(_){
      if(automatic) return;
      data={'stage':'error'};
    }
    if(!context.mounted || myId!=id || (automatic && data['stage']=='done')) return;
    if(automatic && (FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>()!=null ||
        Navigator.of(context).userGestureInProgress)) return;
    await showDialog<void>(context:context,barrierDismissible:false,
      builder:(_)=>GiftPanel(initial:data));
  }finally{_showing=false;}
}

class GiftPanel extends StatefulWidget {
  final GiftData initial;
  const GiftPanel({super.key,required this.initial});
  @override
  State<GiftPanel> createState()=>_GiftPanelState();
}

class _GiftPanelState extends State<GiftPanel> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late GiftData data=widget.initial;
  final phone=TextEditingController();
  late final animation=AnimationController(vsync:this,duration:const Duration(milliseconds:1450));
  GiftData? result;
  bool busy=false, acknowledged=false, sent=false;
  String? platform, warning;
  String get stage=>data['stage'] as String;
  bool get needsNumber=>stage=='phone'||(stage=='social' && data['hasPhone']!=true);
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);animation.dispose();phone.dispose();super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed && sent && result==null && needsNumber && !busy) run(refresh);
  }
  Future<void> run(Future<void> Function() job) async {
    if(busy)return;
    setState((){busy=true;warning=null;});
    try{await job();}catch(_){warning='error';}
    finally{if(mounted)setState((){busy=false;});}
  }
  Future<void> refresh() async {
    final next=await _read();
    if(!mounted)return;
    data=next;
    if(data['ready']==true) sent=false;
  }
  Future<void> verify() async {
    final number=phone.text.trim();
    if(data['hasPhone']!=true && !RegExp(r'^\+?[0-9]{8,15}$').hasMatch(number)){
      warning='doorInvalid';return;
    }
    final wa=await Repo.whatsappNumber();
    if(wa==null){warning='doorUnavailable';return;}
    if(data['hasPhone']!=true){
      await Repo.setMyPhone(number);
      await refresh();
    }
    if(!mounted || data['ready']==true) return;
    final code=await Repo.startPhoneVerification();
    if(!mounted)return;
    final message=Uri.encodeComponent(context.tr('doorCode',args:{'n':code}));
    await openExternalLink(context,'https://wa.me/$wa?text=$message',onOpened:(){sent=true;});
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
  Future<void> skip() async {
    final key=_skipKey;
    Navigator.pop(context);
    try{
      final prefs=await SharedPreferences.getInstance();
      await prefs.setInt(key,DateTime.now().add(const Duration(days:1)).millisecondsSinceEpoch);
    }catch(_){}
  }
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
            if(stage=='guest') action('doorStart',()async{
              await requireAuth(context);
              if(mounted)await refresh();
            }) else if(stage=='error') action('retry',refresh)
            else if(!ready&&!finished&&needsNumber)...[
              if(data['hasPhone']!=true) TextField(controller:phone,enabled:!busy,keyboardType:TextInputType.phone,
                textDirection:TextDirection.ltr,decoration:InputDecoration(labelText:tr('phone'))),
              Text(tr(sent?'verifySent':'verifyPhoneHint'),textAlign:TextAlign.center),
              action('verifyPhone',verify),
              TextButton(onPressed:busy?null:()=>run(refresh),child:Text(tr('refresh'))),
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
