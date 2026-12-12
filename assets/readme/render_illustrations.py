"""Reproducible source-informed STATIC UI illustrations; not Flutter screenshots.
Requires Pillow. Run from any directory. No personal data, network or app vault.
Layout references: Build 64 lib/main.dart, editor.dart, board.dart, stationery_cover.dart,
luna_glass.dart, shared_pen_toolbar.dart. Geometry is simplified for presentation.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import math
ROOT=Path(__file__).resolve().parent
GOLD='#dcb12c'; INK='#202124'; MUTED='#686a70'; WHITE='#ffffff'; COLORS=['#dcb12c','#247b86','#b75e3c','#194393','#647fa8','#7aa28a']
FONT='/usr/share/fonts/opentype/inter/Inter-Regular.otf'; BOLD='/usr/share/fonts/opentype/inter/Inter-SemiBold.otf'
def font(n,b=False):
    try:return ImageFont.truetype(BOLD if b else FONT,max(9,int(n)))
    except OSError:return ImageFont.truetype('DejaVuSans-Bold.ttf' if b else 'DejaVuSans.ttf',max(9,int(n)))
class Canvas:
    def __init__(self,w,h,bg): self.im=Image.new('RGB',(w,h),bg);self.d=ImageDraw.Draw(self.im);self.w=w;self.h=h
    def r(self,x,y,w,h,rad=12,fill='#ffffff',outline=None,sw=1): self.d.rounded_rectangle((int(x),int(y),int(x+w),int(y+h)),radius=int(rad),fill=fill,outline=outline,width=sw)
    def t(self,x,y,s,n=20,c=INK,b=False,anchor=None):
        s=s.replace('＋','+').replace('⛶','□').replace('⌕','⚲')
        f=font(n,b)
        if any(ord(v)>255 for v in s):
            try:f=ImageFont.truetype('DejaVuSans-Bold.ttf' if b else 'DejaVuSans.ttf',max(9,int(n)))
            except OSError:pass
        self.d.text((x,y),s,font=f,fill=c,anchor=anchor)
    def l(self,points,c=INK,w=2):self.d.line(points,fill=c,width=w,joint='curve')
    def circle(self,x,y,r,fill,outline=None):self.d.ellipse((x-r,y-r,x+r,y+r),fill=fill,outline=outline)
    def pill(self,x,y,w,h,labels,dark=False):
        self.r(x,y,w,h,h/2,'#303033' if dark else '#f5f5f7','#515155' if dark else '#dedee2')
        for i,s in enumerate(labels):self.t(x+w*(i+.5)/len(labels),y+h/2,s,min(20,h*.44),'#eeeeef' if dark else INK,False,'mm')
    def save(self,p):
        p=ROOT/p;p.parent.mkdir(parents=True,exist_ok=True);self.im.save(p,'WEBP',quality=91,method=6)
def panel(c,x,y,w,h,dark=False):
    c.r(x+3,y+5,w,h,20,'#111113' if dark else '#dedee2');c.r(x,y,w,h,20,'#29292c' if dark else '#e7e7ea','#49494c' if dark else '#d4d4d8')
def book(c,x,y,w,h,title,color,board=False):
    c.r(x+5,y+6,w,h,5,'#bfc0bd');c.r(x+3,y+2,w,h,5,'#eee9d9');c.r(x,y,w,h,5,color)
    c.r(x+w-13,y,7,h,2,'#3b3934');c.r(x+8,y+8,w-30,h-16,3,None,'#e2d9b7')
    if board:
        c.r(x+15,y+22,w-42,h-49,4,'#d9c5a7');c.r(x+22,y+30,24,29,2,'#f8e7a1');c.l([(x+26,y+41),(x+41,y+41)],'#998651',1);c.r(x+w-54,y+33,25,27,2,'#f5f3e9');c.r(x+w-50,y+38,17,16,0,'#718e85')
    else:
        c.r(x+w*.17,y+h*.29,w*.65,h*.31,2,'#f4f1e6');c.t(x+w*.495,y+h*.34,'NOTEBOOK',max(7,w*.075),'#75756c',False,'mt');c.t(x+w*.495,y+h*.44,title[:15],max(8,w*.097),INK,True,'mt')
    c.t(x,y+h+10,title,max(10,min(17,w*.12)),INK if c.im.getpixel((0,0))[0]>110 else '#eeeeef',True)
def rail(c,x,y,w,h,dark=False,compact=False):
    panel(c,x,y,w,h,dark);fg='#eeeeef' if dark else INK;mut='#a3a3aa' if dark else MUTED
    c.t(x+14,y+14,'»' if compact else '‹  Library',20,fg,True)
    names=['Home','Notes','Creative boards','Recently deleted','Folders','Uncategorized','Projects','Personal','New folder']
    icons=['⌂','▤','▦','♧','', '□','□','□','＋'];yy=y+55
    for i,n in enumerate(names):
        if i==0:c.r(x+8,yy-5,w-16,35,10,'#50492c' if dark else '#e8e2cc')
        if n=='Folders':
            if not compact:c.t(x+15,yy,n,12,mut,True)
        else:
            c.t(x+19,yy,icons[i],19,GOLD if i==0 else fg)
            if not compact:c.t(x+48,yy+3,n,14,GOLD if i==0 else fg)
        yy+=37
    for i,(symbol,label) in enumerate([('☁','Synchronization'),('⛶','Editor focus'),('⚙','Settings')] if dark else [('☁','Synchronization'),('⚙','Settings')]):
        yy=y+h-37*(3-i if dark else 2-i)
        c.t(x+18,yy,symbol,19,fg)
        if not compact:c.t(x+48,yy+3,label,13,fg)
def gallery(c,x,y,w,h,cols=4,dark=False,limit=8):
    fg='#eeeeef' if dark else INK;mut='#aaaaaf' if dark else MUTED
    c.t(x,y,'Home',29,fg,True);c.t(x,y+46,'Most Frequently Opened',16,fg,True)
    titles=['Field notes','Studio plan','Reading log','Ideas','Travel journal','Sketches','Project board','Daily notes'];cw=w/cols;bw=min(130,cw*.73);bh=bw*1.35
    for i in range(min(limit,len(titles))):
        xx=x+(i%cols)*cw+(cw-bw)/2; yy=y+82+(i//cols)*(bh+58)
        if yy+bh+28>y+h:break
        book(c,xx,yy,bw,bh,titles[i],COLORS[i%len(COLORS)],i==6)
        c.t(xx,yy+bh+29,'☁  ·  ⋮',12,mut)
def handwriting(c,x,y,scale=1,color='#194393'):
    # Lettering is synthetic and only demonstrates mixed media placement.
    for k,line in enumerate(['Make space for ideas','Follow the small details','Draw the next step']):
        try:f=ImageFont.truetype('/usr/share/fonts/opentype/urw-base35/Z003-MediumItalic.otf',max(12,int(30*scale)))
        except OSError:f=font(20*scale)
        c.d.text((x,y+k*30*scale),line,font=f,fill=color)
    c.l([(x+238*scale,y+4),(x+251*scale,y+18*scale),(x+279*scale,y-16*scale)],color,max(2,int(3*scale)))

def page(c,x,y,w,h,dark=False,ink=True):
    fg='#eeeeef' if dark else INK;mut='#9fa0a7' if dark else MUTED;paper='#080809' if dark else '#fffefa'
    c.r(x+3,y+4,w,h,2,'#101011' if dark else '#dcdcdf');c.r(x,y,w,h,2,paper)
    m=w*.085;tx=x+m;ty=y+m
    c.t(tx,ty,'Field notes',w*.067,fg,True);c.t(tx,ty+w*.095,'Studio planning  /  notebook 01',w*.027,mut)
    c.t(tx,ty+w*.16,'A quieter place to think',w*.038,fg,True)
    for i,s in enumerate(['Collect the details that matter.','Sketch the idea, then put it into words.','Keep the next step simple.']):c.t(tx,ty+w*.22+i*w*.052,s,w*.029,fg)
    if ink:
        cy=ty+w*.43;c.r(tx,cy,w*.62,w*.054,3,'#655729' if dark else '#f8e7a1');c.t(tx+6,cy+3,'Ideas to explore',w*.029,fg,True);handwriting(c,tx+6,cy+w*.12,w/440,'#e4bc49' if dark else '#194393')
        z=cy+w*.36
        if z+80<y+h:c.l([(tx,z),(x+w-m,z)],'#4e4e52' if dark else '#d8d8d0',1);c.t(tx,z+10,'Next steps',w*.035,fg,True);c.t(tx,z+40,'□  Review the draft',w*.027,fg)
def header(c,w,title,dark=False,phone=False):
    fg='#eeeeef' if dark else INK;c.pill(10,12,36,36,['×' if dark else '‹'],dark);c.t(58,20,title,17 if phone else 19,fg,True);c.pill(w-158,12,72,36,['↶','↷'],dark);c.pill(w-78,12,32,36,['⋮'],dark);c.circle(w-22,30,17,GOLD);c.t(w-22,30,'✎',19,'#ffffff',True,'mm')
def pens(c,x,y,w,dark=False):
    panel(c,x,y,w,92,dark)
    for i,col in enumerate(['#242427','#194393','#7c7772','#e2bf42','#d2d5da']):
        xx=x+25+i*39;c.r(xx,y+15,16,62,5,col,'#88888c');c.r(xx+3,y+7,10,14,3,'#c5c5c7');c.d.polygon([(xx,y+77),(xx+16,y+77),(xx+8,y+87)],fill=col)
    c.circle(x+225,y+31,13,GOLD);c.t(x+225,y+31,'●',15,'#ffffff',False,'mm');c.pill(x+246,y+13,w-257,30,['▣','⌁','◇'],dark);c.pill(x+246,y+51,w-257,28,['↔','✎','＋'],dark)
def desktop(focus=False):
    c=Canvas(1440,840,'#161618');c.t(14,7,'Notes',13,'#eeeeef');c.t(1364,6,'—  □  ×',15,'#b0b0b4')
    if not focus:
        rail(c,8,32,205,800,True);panel(c,222,32,250,800,True);c.t(239,48,'Home',19,'#eeeeef',True);c.circle(251,91,17,GOLD);c.t(251,91,'+',26,INK,False,'mm');c.pill(280,74,36,35,['⌕'],True);c.t(439,49,'⋮',19,'#eeeeef');c.t(239,117,'6 documents',12,'#aaaaaf')
        for i,n in enumerate(['Field notes','Studio plan','Reading log','Ideas','Travel journal','Sketches']):
            xx=245+(i%2)*112;yy=154+(i//2)*209;book(c,xx,yy,83,119,n,COLORS[i]);c.t(xx,yy+149,'Dec 11  ·  ☁',10,'#aaaab0')
    start=0 if focus else 482;c.pill(start+10,34,36,34,['×'],True);c.t(start+54,43,'Field notes  ▾',18,'#eeeeef',True);c.pill(1265,34,88,34,['↶','↷'],True);c.pill(1360,34,64,34,['⛶','⋮'],True)
    pw=720 if focus else 725;page(c,start+(1440-start-pw)/2,88,pw,694,True,True)
    c.pill(500 if not focus else 310,786,140,36,['‹','1 / 3','›','+'],True);c.pill(646 if not focus else 457,786,765,36,['Body ▾','16 ▾','B','I','U','S','≡','☷','▤','▧','Tt'],True);return c
def tablet_library(portrait=False):
    w,h=(860,1120) if portrait else (1440,900);c=Canvas(w,h,'#efeff2');sidebar=max(200,min(300,int(w*.26)))
    for i in range(150):
        v=int(250-(250-239)*i/149);c.l([(0,i),(w,i)],(v,v,min(255,v+2)),1)
    rail(c,9,8,sidebar-18,h-16);c.pill(w-104,12,40,40,['⌕']);c.pill(w-55,12,40,40,['⋮']);gallery(c,sidebar+24,79,w-sidebar-48,h-110,3 if portrait else 4);c.circle(w-47,h-48,28,GOLD);c.t(w-47,h-48,'+',35,INK,False,'mm');return c
def tablet_editor(pad=False,style=False):
    c=Canvas(1440,900,'#efeff2');header(c,c.w,'Field notes');page(c,367,72,706,738)
    c.r(1367,100,53,220,26,'#f5f5f7','#dedee2');
    for k,label in enumerate(['⌃','2','—','3','⌄','+']):c.t(1393.5,120+k*35,label,17,INK,False,'mm')
    pens(c,520,775 if not pad else 770,402)
    if pad:
        c.r(530,365,300,86,2,None,GOLD,3);c.r(826,445,8,8,0,GOLD)
        panel(c,140,535,1160,215);c.t(164,548,'Easy Writing Pad',15,INK,True);c.pill(1148,547,125,30,['3×','4×','×']);c.r(164,590,1112,137,6,'#fffefa','#d6d6d1');handwriting(c,220,600,1.35);c.l([(195,697),(1225,697)],'#d6d6d1',1)
    if style:
        panel(c,1045,465,330,278);c.t(1067,487,'Change Style',23,INK,True);c.t(1067,530,'Stroke color',15,MUTED);[c.circle(1090+i*45,565,15,co) for i,co in enumerate(COLORS)];c.t(1067,608,'Thickness',16,INK);c.l([(1070,649),(1342,649)],'#d4d4d8',5);c.l([(1070,649),(1194,649)],GOLD,5);c.circle(1194,649,10,GOLD);c.t(1067,681,'Drag across existing ink',14,MUTED)
    return c
def phone(lib=True):
    c=Canvas(480,900,'#ffffff');
    if lib:
        c.pill(15,13,42,42,['☰']);c.pill(329,13,42,42,['☁']);c.pill(378,13,42,42,['⌕']);c.pill(429,13,42,42,['⋮']);gallery(c,20,91,440,738,2,limit=6);c.circle(240,851,29,GOLD);c.t(240,851,'+',34,INK,False,'mm')
    else:
        header(c,480,'Field notes',phone=True);page(c,20,92,440,650);c.pill(128,755,224,40,['‹','1 / 3','›','+']);c.pill(21,821,438,46,['Tt','✎','▤','▧','⌁','◇','＋'])
    return c
def board():
    c=Canvas(1440,900,'#f4f4f6');header(c,1440,'Studio board')
    for y in range(76,850,24):
        for x in range(12,1430,24):c.circle(x,y,1,'#d6d6da')
    c.l([(460,288),(560,288),(560,232),(660,232)],'#85858c',3);c.l([(815,390),(815,475),(1010,475)],'#85858c',3)
    panel(c,110,135,350,240);c.t(134,158,'Concept',24,INK,True);c.t(134,201,'A workspace for a new project.',17);c.t(134,233,'Collect references and ideas.',17);handwriting(c,143,286,.8)
    c.r(660,130,310,260,12,'#f8e7a1','#d7c57d');c.t(681,151,'Checklist',23,INK,True)
    for i,s in enumerate(['Define the theme','Gather references','Draft the layout','Review the details']):c.t(682,200+i*40,('☑  ' if i==0 else '□  ')+s,16)
    panel(c,1010,408,300,230);c.t(1031,430,'Nested board',20,INK,True);c.r(1032,470,254,122,7,'#d9c5a7');c.r(1050,486,74,80,4,'#f9ebaf');c.r(1144,487,119,78,5,'#90a7a1');c.t(1032,606,'Reference collection  ›',14,INK)
    c.pill(400,822,640,45,['Pan','Select','Pen','Lasso','Connect','＋']);panel(c,1260,75,158,112);c.r(1274,91,39,35,2,'#bdbdc3');c.r(1324,91,46,38,2,'#e5ce79');c.r(1351,139,49,28,2,'#9ba4a5');return c
def appearance():
    c=Canvas(1440,900,'#161618');panel(c,10,68,238,820,True);c.t(20,18,'‹  Settings',25,'#eeeeef',True)
    for i,s in enumerate(['Appearance','Synchronization','Storage & Backups','Performance','Input','About']):
        if i==0:c.r(20,91+i*51,216,43,10,'#52482a')
        c.t(35,103+i*51,s,17,GOLD if i==0 else '#eeeeef')
    c.t(350,100,'Appearance',33,'#eeeeef',True);yy=174
    for label,value in [('Appearance','Dark  ▾'),('AMOLED black','Off'),('Reduce transparency','Off'),('Reduce motion','Off'),('Glass material','Glass  ▾')]:
        c.t(350,yy,label,21,'#eeeeef');c.t(970,yy,value,19,'#b9b9bf',False,'rt');yy+=75
    for name,p in [('Blur intensity',.5),('Transparency',.6)]:
        c.t(350,yy,name,21,'#eeeeef');c.t(970,yy,f'{int(p*100)}%',19,'#eeeeef',False,'rt');c.l([(355,yy+46),(970,yy+46)],'#525257',5);c.l([(355,yy+46),(355+615*p,yy+46)],GOLD,5);c.circle(355+615*p,yy+46,10,GOLD);yy+=100
    c.t(350,yy,'Accent color',21,'#eeeeef');[c.circle(370+i*56,yy+53,20,col) for i,col in enumerate(COLORS)];return c
def framed(c,w,h):
    c.im.thumbnail((w,h),Image.Resampling.LANCZOS);return c.im
# Full-width platform illustrations and feature vignettes.
for p,c in [('platforms/windows-workspace.webp',desktop()),('platforms/windows-focus.webp',desktop(True)),('platforms/tablet-library.webp',tablet_library()),('platforms/tablet-portrait.webp',tablet_library(True)),('platforms/tablet-handwriting.webp',tablet_editor()),('features/creative-board.webp',board()),('features/easy-writing-pad.webp',tablet_editor(True)),('features/change-style.webp',tablet_editor(style=True)),('features/appearance.webp',appearance())]:c.save(p)
ph=Canvas(1120,1000,'#e8e8ec');ph.t(560,30,'LIBRARY  /  NOTE EDITOR',19,MUTED,True,'mt')
for i,lib in enumerate([True,False]):
    im=framed(phone(lib),440,870);x=95+i*520;ph.r(x-8,80,im.width+16,im.height+16,23,'#242427');ph.im.paste(im,(x,88))
ph.save('platforms/phone.webp')
mi=Canvas(1440,900,'#efeff2');page(mi,250,40,940,815,False,True);mi.save('features/mixed-note.webp')
hero=Canvas(1800,1000,'#171719');hero.t(95,70,'N O T E S',39,'#dcb12c',True);hero.t(95,135,'Your thoughts. Your canvas.',65,'#f6f5f2',True);hero.t(98,227,'A notebook that moves with you.',29,'#b9b9bf');hero.t(1705,94,'ANDROID  /  WINDOWS',18,'#dcb12c',True,'rt')
# Three device compositions, preserving each platform's aspect ratio.
for screen,x,y,w,h in [(desktop(),82,314,1115,651),(tablet_library(),790,508,790,440),(phone(False),1460,320,260,530)]:
    im=framed(screen,w,h);hero.r(x-10,y-10,im.width+20,im.height+20,18,'#353538','#55555b',2);hero.im.paste(im,(x,y))
hero.save('branding/hero.webp')
print('Generated 12 static source-informed illustrations.')
