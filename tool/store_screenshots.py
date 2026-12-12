from PIL import Image, ImageDraw, ImageFont, ImageFilter
import sys
SRC='/home/claude/shots/store/'
W,H=1080,1920
F900='/home/claude/fonts/CairoFull-900.ttf'; F600='/home/claude/fonts/CairoFull-600.ttf'
shots=[
 ('01-home','بيع واشتري واطلب أي حاجة','في مصر ببلاش، من الناس ومن المتاجر', ('#E8590C','#FF922B')),
 ('03-mobiles','كل الأقسام في مكان واحد','موبايلات، عربيات، عقارات، شغل، دروس وأكتر', ('#364FC7','#748FFC')),
 ('04-under','قارن أسعار المتاجر','وحاجات بأقل من 100 و200 و500 جنيه', ('#2B8A3E','#69DB7C')),
 ('05-rides','مشاوير وتوصيل','ولو مستعجل افتح أوبر أو إن درايف بضغطة', ('#0B7285','#22B8CF')),
 ('06-help','ساعدني في منطقتي','تصليح، تركيب، جنينة، مشاوير، ومساعدة كبار السن', ('#1971C2','#74C0FC')),
 ('07-pets','رعاية الحيوانات','حد ياخد باله من حيوانك وأنت مسافر', ('#D9480F','#FFA94D')),
 ('08-travel','قارن أسعار السفر','طيران، أتوبيسات، قطارات وفنادق', ('#5F3DC4','#9775FA')),
 ('11-ad','كلّم البايع شات','من غير ما تدي رقمك لحد', ('#C2255C','#F06595')),
]
def hexc(h): h=h.lstrip('#'); return tuple(int(h[i:i+2],16) for i in (0,2,4))
def gradient(c1,c2):
    a,b=hexc(c1),hexc(c2)
    g=Image.new('RGB',(1,H))
    for y in range(H):
        t=y/(H-1); g.putpixel((0,y),tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3)))
    return g.resize((W,H))
def rounded(im,r):
    m=Image.new('L',im.size,0); ImageDraw.Draw(m).rounded_rectangle([0,0,im.size[0]-1,im.size[1]-1],r,fill=255)
    out=Image.new('RGBA',im.size); out.paste(im,(0,0),m); return out,m
for i,(name,title,sub,(c1,c2)) in enumerate(shots,1):
    bg=gradient(c1,c2).convert('RGBA')
    d=ImageDraw.Draw(bg)
    size=84
    while True:
        ft=ImageFont.truetype(F900,size)
        if d.textlength(title,font=ft,direction='rtl',language='ar')<=980 or size<=56: break
        size-=4
    fs=ImageFont.truetype(F600,44)
    d.text((W//2,150),title,font=ft,fill='white',anchor='mm',direction='rtl',language='ar')
    d.text((W//2,262),sub,font=fs,fill=(255,255,255,235),anchor='mm',direction='rtl',language='ar')
    shot=Image.open(SRC+name+'.png').convert('RGB')
    pw=760; ph=int(shot.size[1]*pw/shot.size[0])   # 760 x 1644
    shot=shot.resize((pw,ph),Image.LANCZOS)
    frame_pad=18
    fw,fh=pw+2*frame_pad, ph+2*frame_pad
    top=350
    x=(W-fw)//2
    # shadow
    sh=Image.new('RGBA',(W,H),(0,0,0,0)); ImageDraw.Draw(sh).rounded_rectangle([x+10,top+24,x+fw+10,top+fh+24],70,fill=(0,0,0,90))
    bg=Image.alpha_composite(bg,sh.filter(ImageFilter.GaussianBlur(22)))
    frame=Image.new('RGBA',(W,H),(0,0,0,0)); ImageDraw.Draw(frame).rounded_rectangle([x,top,x+fw,top+fh],70,fill=(20,20,24,255))
    bg=Image.alpha_composite(bg,frame)
    s,m=rounded(shot,54)
    bg.paste(s,(x+frame_pad,top+frame_pad),m)
    bg.convert('RGB').save(f'/home/claude/storeout/play-{i}.png')
print('done')
