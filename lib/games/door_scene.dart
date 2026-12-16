import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Lightweight perspective projection. All geometry is local, no textures or WebGL plugin.
class DoorScene extends CustomPainter {
  final double t;
  final int chosen;
  const DoorScene(this.t, this.chosen);

  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width/330, size.height/210);
    const gold = Color(0xffffce65);
    const light = Color(0xfffff3bb);
    const ink = Color(0xff100e30);
    double phase(double a,double b) => Curves.easeOutCubic.transform(((t-a)/(b-a)).clamp(0.0,1.0).toDouble());
    final swing=phase(0,.38), emerge=phase(.26,.68), lift=phase(.62,.93);
    final brush=Paint();
    void poly(List<Offset> v,Color color) {
      c.drawPath(Path()..addPolygon(v,true),brush..color=color);
    }
    void rect(double x,double y,double w,double h,Color color,[double r=3]) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x,y,w,h),Radius.circular(r)),brush..color=color);
    }
    for(var i=0;i<25;i++){
      c.drawCircle(Offset((i*83%328).toDouble(),(i*37%155).toDouble()),i%3==0?1.3:.7,brush..color=light);
    }
    for(var i=1;i<=3;i++){
      final active=chosen==i;
      final x=165.0+(i-2)*106*(1-emerge);
      if(!active && emerge>.97) continue;
      c.save();
      c.translate(x,105);
      if(!active) c.scale(1-emerge);
      final base=[const Color(0xff8149ea),const Color(0xff008991),const Color(0xffd34569)][i-1];
      final deep=Color.lerp(base,ink,.52)!;
      final bright=Color.lerp(base,Colors.white,.37)!;
      c.drawOval(const Rect.fromLTWH(-50,65,100,13),brush..color=ink);
      rect(-46,-72,92,144,deep,11);
      rect(-44,-75,88,144,gold,10);
      rect(-41,-72,82,140,active?Color.lerp(ink,light,swing)!:ink,8);
      rect(-48,66,96,6,gold);
      final a=active?swing*1.47:0.0;
      Offset hinge(double u,double y,[double z=0]){
        final k=310/(310-u*math.sin(a)-z*math.cos(a));
        return Offset(-39+(u*math.cos(a)-z*math.sin(a))*k,y*k);
      }
      void panel(double l,double top,double right,double bottom,Color color){
        poly([hinge(l,top),hinge(right,top),hinge(right,bottom),hinge(l,bottom)],color);
      }
      poly([hinge(78,-68),hinge(78,-68,-5),hinge(78,65,-5),hinge(78,65)],deep);
      panel(0,-68,78,65,base);
      for(final y in [-60.0,13.0]){
        final end=y<0?3.0:56.0;
        panel(7,y,71,end,bright);
        panel(9,y+2,69,end-2,deep);
        panel(12,y+5,67,end-4,base);
      }
      if(a<1.25){
        for(var n=0;n<i;n++){
          final u=39.0+(n-(i-1)/2)*15;
          poly([hinge(u,-40),hinge(u+6,-29),hinge(u,-18),hinge(u-6,-29)],gold);
        }
      }
      c.drawCircle(hinge(66,8),6,brush..color=deep);
      c.drawCircle(hinge(66,6),5,brush..color=gold);
      c.drawCircle(hinge(65,5),2,brush..color=light);
      c.restore();
    }
    if(emerge>0){
      c.translate(165+(chosen-2)*106*(1-emerge),128+emerge*9);
      c.scale(emerge);
      c.drawOval(const Rect.fromLTWH(-72,41,144,19),brush..color=ink);
      // Cuboid faces, with a hinged lid rotating around its rear edge.
      Offset project(double x,double y,double z){
        final k=480/(480+z*.93-x*.36);
        return Offset((x*.93+z*.36)*k,(y-z*.31+x*.12)*k);
      }
      void box(double w,double h,double y,double angle,Color front,Color side,Color top){
        Offset p(double x,double v,double z){
          final d=z-32;
          return project(x,y+v*math.cos(angle)+d*math.sin(angle),32+d*math.cos(angle)-v*math.sin(angle));
        }
        poly([p(w,0,-32),p(w,0,32),p(w,h,32),p(w,h,-32)],side);
        poly([p(-w,0,-32),p(w,0,-32),p(w,h,-32),p(-w,h,-32)],front);
        poly([p(-8,0,-32),p(8,0,-32),p(8,h,-32),p(-8,h,-32)],gold);
        poly([p(-w,0,-32),p(w,0,-32),p(w,0,32),p(-w,0,32)],top);
        if(angle>0 || h<20) poly([p(-8,0,-32),p(8,0,-32),p(8,0,32),p(-8,0,32)],light);
      }
      box(46,52,-22,0,const Color(0xffe33b70),const Color(0xff991d55),ink);
      box(50,14,-35,lift*1.34,const Color(0xffff6986),const Color(0xffbc2a64),const Color(0xffff98aa));
      for(var i=0;i<14 && lift>0;i++){
        final x=math.sin(i*2.4)*lift*123;
        final y=-20-lift*(55+i%4*15);
        c.drawCircle(Offset(x,y),4*lift,brush..color=i.isEven?gold:light);
      }
      if(lift>0){
        c.translate(0,-20-62*lift);
        c.scale(lift);
        c.drawCircle(Offset.zero,23,brush..color=const Color(0xffc47b16));
        c.drawCircle(const Offset(0,-3),22,brush..color=gold);
        poly(List.generate(10,(i)=>Offset.fromDirection(i*math.pi/5-math.pi/2,i.isEven?16:7).translate(0,-3)),light);
      }
    }
    c.restore();
  }
  @override
  bool shouldRepaint(DoorScene oldDelegate)=>oldDelegate.chosen!=chosen || oldDelegate.t!=t;
}
