import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/games/gift_doors.dart';
import 'package:qetaatak/games/door_scene.dart';

void main() {
  test('manual and automatic entry share a daily limit',(){
    const guest={'stage':'guest','day':'2026-12-17'};
    expect(dailyGiftMessage(guest,'2026-12-16'),isNull);
    expect(dailyGiftMessage(guest,'2026-12-17'),'dailyTomorrow');
    expect(dailyGiftMessage({'stage':'phone','allowed':false},null),'dailyTomorrow');
    expect(dailyGiftMessage({'stage':'phone','allowed':true},null),isNull);
    expect(dailyGiftMessage({'stage':'done','allowed':false},null),'dailyComplete');
  });
  testWidgets('small screen: guest, profile phone, follow and three doors', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320,568));
    addTearDown(()=>tester.binding.setSurfaceSize(null));
    final controller=AppController();
    SharedPreferences.setMockInitialValues({});
    for(final stage in ['guest','phone','social','welcome','done']){
      await tester.pumpWidget(AppState(controller:controller,child:MaterialApp(home:Scaffold(
        body:GiftPanel(key:ValueKey(stage),initial:{'stage':stage,'ready':stage=='welcome','hasPhone':stage=='social'})))));
      await tester.pumpAndSettle();
      expect(find.text('تواصل معانا'),findsOneWidget);
      if(stage!='done')expect(find.text('تخطّي'),findsOneWidget);
      if(stage=='phone'){
        expect(find.text('احفظ التعديلات'),findsOneWidget);
        expect(find.textContaining('أكّد رقمك'),findsNothing);
      }
      if(stage=='welcome'){
        for(int n=1;n<=3;n++) {
          expect(find.bySemanticsLabel('الباب رقم $n'),findsOneWidget);
        }
      }
      await controller.setLocale(const Locale('en'));
      await tester.pumpAndSettle();
      expect(find.text('Contact us'), findsOneWidget);
      await controller.setLocale(const Locale('ar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(),isNull);
    }
  });
  testWidgets('daily progress resets after each bonus cycle',(tester)async{
    for(final n in [1,29,30,31,60]){
      await tester.pumpWidget(AppState(controller:AppController(),child:MaterialApp(home:Scaffold(
        body:StreakLine({'streak':n,'bonus':n%30==0?30:0})))));
      expect(find.text('${n%30==0?30:n%30}/30'),findsOneWidget);
      expect(find.textContaining('ضفنا'),n%30==0?findsOneWidget:findsNothing);
    }
  });
  testWidgets('all perspective animation phases paint on a small canvas',(tester)async{
    for(final t in [0.0,.2,.5,.8,1.0]){
      await tester.pumpWidget(Center(child:CustomPaint(size:const Size(260,165),painter:DoorScene(t,2))));
      expect(tester.takeException(),isNull);
    }
  });
}
