"""Offline source-informed motion studies, not live UI or performance captures.
Uses Pillow, NumPy, CairoSVG, the committed illustration generator and logo.
No private data or network access. Updates only the named GIF assets.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import numpy as np
import cairosvg, io, math
ROOT=Path(__file__).resolve().parent
ns={'__file__':str(ROOT/'render_illustrations.py')}
exec((ROOT/'render_illustrations.py').read_text().split('# Full-width platform illustrations')[0],ns)
Canvas=ns['Canvas']; page=ns['page']; rail=ns['rail']; gallery=ns['gallery']; desktop=ns['desktop']; tablet_editor=ns['tablet_editor']; phone=ns['phone']; panel=ns['panel']; pens=ns['pens']; GOLD=ns['GOLD']; INK=ns['INK']
for f in ['branding','gifs']:(ROOT/f).mkdir(exist_ok=True)
def logo(size):return Image.open(io.BytesIO(cairosvg.svg2png(url=str(ROOT.parent/'logo.svg'),output_width=size,output_height=size))).convert('RGBA')
def fit(im,sz):
    im=im.copy();im.thumbnail(sz,Image.Resampling.LANCZOS);return im
def scene(w,h,light=False):
    c=Canvas(w,h,'#f1f0ec' if light else '#16171a');yy,xx=np.mgrid[0:h,0:w];v=np.exp(-((xx-w*.48)/(w*.70))**2-((yy-h*.63)/(h*.8))**2);base=np.array([230,229,225] if light else [17,18,21]);amp=np.array([19,18,16] if light else [23,24,29]);c.im=Image.fromarray(np.uint8(base+v[...,None]*amp));c.d=ImageDraw.Draw(c.im);return c
def device(c,screen,x,y,sz,frame=7,radius=18):
    im=fit(screen,sz);x=round(x);y=round(y);sh=Image.new('RGBA',c.im.size);d=ImageDraw.Draw(sh);d.rounded_rectangle((x-frame,y-frame+9,x+im.width+frame,y+im.height+frame+9),radius,fill=(0,0,0,105));sh=sh.filter(ImageFilter.GaussianBlur(11));c.im.paste(sh,(0,0),sh);c.r(x-frame,y-frame,im.width+2*frame,im.height+2*frame,radius,'#242528','#66666b');mask=Image.new('L',im.size);ImageDraw.Draw(mask).rounded_rectangle((0,0,im.width-1,im.height-1),max(4,radius-frame),fill=255);c.im.paste(im,(x,y),mask);return im.size
def animate(name,fn,steps=10,delay=90,hold=2000):
    frames=[fn((i/(steps-1))**2*(3-2*i/(steps-1))) for i in range(steps)];samples=Image.new('RGB',(320,540))
    for i,index in enumerate([0,steps//2,steps-1]):samples.paste(fit(frames[index],(320,180)),(0,i*180))
    palette=samples.quantize(colors=256,method=Image.Quantize.MEDIANCUT);q=[im.quantize(palette=palette,dither=Image.Dither.NONE) for im in frames];order=list(range(steps))+list(range(steps-2,0,-1));times=[hold]+[delay]*(steps-2)+[hold]+[delay]*(steps-2);path=ROOT/name
    q[0].save(path,save_all=True,append_images=[q[i] for i in order[1:]],duration=times,loop=0,optimize=True,disposal=1)
    with Image.open(path) as im:print(name,im.size,im.n_frames,path.stat().st_size,flush=True)
def tablet(p,portrait=False):
    w,h=(860,1120) if portrait else (1440,900);c=Canvas(w,h,'#efeff2')
    for y in range(150):
        v=round(250-11*y/149);c.l([(0,y),(w,y)],(v,v,v+2),1)
    expanded=round(max(200,min(300,w*.26)));width=round(expanded+(58-expanded)*p);compact=width<140;sidew=58 if compact else expanded;side=Canvas(sidew,h,'#efeff2');rail(side,5 if compact else 9,8,sidew-(10 if compact else 18),h-16,compact=compact);c.im.paste(side.im.crop((0,0,min(width,sidew),h)),(0,0));c.pill(w-106,12,40,40,['⌕']);c.pill(w-56,12,40,40,['⋮']);cols=max(1,math.ceil((w-expanded-48+16)/(224+16)));gallery(c,width+24,79,w-width-48,h-120,cols);c.circle(w-56,h-56,28,GOLD);c.t(w-56,h-56,'+',35,INK,False,'mm');return c.im
def desktop_focus(p):
    b=desktop().im;c=Canvas(1440,840,'#161618');c.im.paste(b.crop((0,0,1440,30)),(0,0));x=round(482*(1-p))
    if x:c.im.paste(b.crop((0,30,x,840)),(0,30))
    c.pill(x+10,34,36,34,['×'],True);c.t(x+54,43,'Field notes  ▾',18,'#eeeeef',True);c.pill(1265,34,88,34,['↶','↷'],True);c.pill(1360,34,64,34,['□','⋮'],True);page(c,x+(1440-x-720)/2,88,720,694,True,True);pos=x+(1440-x-900)/2;c.pill(pos,786,140,36,['‹','1 / 3','›','+'],True);c.pill(pos+146,786,754,36,['Body ▾','16 ▾','B','I','U','S','≡','☷','▤','▧','Tt'],True);return c.im
def phone_motion(p):
    a=phone(True).im;b=phone(False).im;w,h=a.size;dx=round(w*p);im=Image.new('RGB',(w,h),'white');im.paste(a,(-dx,0));im.paste(b,(w-dx,0));return im
def hero(p):
    c=scene(1200,740);ic=logo(58);c.im.paste(ic,(64,34),ic);c.t(138,39,'Notes',46,'#f5f5f2',True);c.t(1140,48,'WINDOWS  /  ANDROID',16,'#c8c8cb',True,'rt');c.t(64,114,'One space for the way you think.',38,'#f4f4f1',True);device(c,desktop_focus(p),64,192,(810,478),9,19);device(c,tablet(p),556,395,(458,300),8,22);device(c,phone_motion(p),1018,257,(141,392),7,22);c.t(78,700,'WRITE',15,GOLD,True);c.t(220,700,'DRAW',15,GOLD,True);c.t(356,700,'CREATE',15,GOLD,True);return c.im
def phone_scene(p):
    c=scene(1000,660,True);c.t(65,58,'A notebook in your pocket.',34,'#202124',True);c.t(67,110,'Capture an idea. Open a page.',21,'#696a6e');device(c,phone_motion(p),365,155,(255,475),8,24);device(c,phone(False).im,685,225,(190,356),7,23);c.t(66,250,'Your library',23,'#202124',True);c.t(66,285,'Your next thought',18,'#686a70');c.l([(68,328),(290,328)],GOLD,3);return c.im
def portrait_scene(p):
    c=scene(1100,675,True);c.t(45,34,'A notebook that adapts to you.',33,'#202124',True);device(c,tablet(p,True),68,116,(370,515),8,22);device(c,tablet_editor().im,488,211,(555,365),8,20);c.t(71,644,'Portrait',16,'#686a70');c.t(491,596,'Landscape handwriting',16,'#686a70');return c.im
def tablet_scene(p):
    c=scene(1100,665,True);c.t(42,26,'Room for every notebook.',32,'#202124',True);device(c,tablet(p),53,98,(994,546),7,20);return c.im
def pens_scene(p):
    c=scene(1080,600,True);c.t(48,30,'A pen for every thought.',34,'#202124',True);t=Canvas(500,185,'#efeff2');pens(t,23,48,450);sel=min(4,int(p*4.99));t.r(42+sel*39,47,31,100,10,None,GOLD,2);device(c,t.im.resize((860,318),Image.Resampling.LANCZOS),110,118,(860,318),7,19);colors=['#242427','#194393','#7c7772','#dcb12c','#7e8188'];n=sel;col=colors[n];c.r(82,465,916,96,18,'#fffefa','#d8d8d2');points=[(120+i*5,515+16*math.sin(i/12)) for i in range(145)];c.l(points if n!=4 else points[:73],col if n!=4 else '#194393',7 if n==3 else 4 if n==2 else 3);c.t(957,520,['Ballpoint','Fountain','Pencil','Highlighter','Eraser'][n],18,'#54565a',True,'rm');return c.im
def scroll_scene(p):
    c=Canvas(1440,840,'#161618');b=desktop().im;c.im.paste(b.crop((0,0,482,840)),(0,0));c.im.paste(b.crop((482,0,1440,83)),(482,0));c.im.paste(b.crop((482,782,1440,840)),(482,782));paper=Canvas(740,1520,'#080809');page(paper,0,0,740,745,True);paper.r(0,765,740,745,2,'#080809');paper.t(65,835,'Continued notes',34,'#eeeeef',True)
    for i,line in enumerate(['Plan the next draft','Collect reference material','Review the small details']):paper.t(67,920+i*55,'□  '+line,20,'#eeeeef')
    off=round(690*p);c.im.paste(paper.im.crop((0,off,740,off+689)),(591,88));fr=scene(1080,650);fr.t(44,30,'Stay with your train of thought.',30,'#f3f3f2',True);device(fr,c.im,43,101,(994,525),7,18);return fr.im
def appearance_scene(p):
    dark=p>.22;amoled=p>.62;bg='#000000' if amoled else '#161618' if dark else '#f5f5f7';fg='#eeeeef' if dark else '#202124';mut='#a3a3aa' if dark else '#686a70';c=Canvas(1440,900,bg);c.t(25,22,'‹  Settings',25,fg,True);panel(c,10,68,238,820,dark)
    if amoled:c.r(10,68,238,820,20,'#000000','#4b4b50')
    for i,s in enumerate(['Appearance','Synchronization','Storage & Backups','Performance','Input','About']):
        if i==0:c.r(20,91+i*51,216,43,10,'#514620' if dark else '#eee4c5')
        c.t(35,103+i*51,s,17,GOLD if i==0 and dark else fg)
    c.t(355,105,'Appearance',33,fg,True)
    for i,(label,val) in enumerate([('Appearance','Dark' if dark else 'Light'),('AMOLED black','On' if amoled else 'Off'),('Reduce transparency','Off'),('Reduce motion','Off'),('Surface material','Glass' if p>.38 else 'Frosted')]):
        y=177+i*60;c.t(355,y,label,21,fg);c.t(1015,y,val,19,mut,False,'rt')
    x,y,w,h=355,475,660,102;grad=np.zeros((h,w,3),np.uint8);a=np.array([220,177,44]);b=np.array([30,110,128]);t=np.linspace(0,1,w)[None,:,None];grad[:]=np.uint8(a*(1-t)+b*t);preview=Image.fromarray(grad);pd=ImageDraw.Draw(preview);pd.ellipse((100,-25,250,120),fill='#e5d3a1');pd.rectangle((390,0,472,102),fill='#1c416d');c.im.paste(preview,(x,y));alpha=.87-.5*p;patch=preview.crop((170,23,490,80)).filter(ImageFilter.GaussianBlur(8+14*p));base=Image.new('RGB',patch.size,bg);blend=Image.blend(patch,base,alpha);mask=Image.new('L',patch.size);ImageDraw.Draw(mask).rounded_rectangle((0,0,319,56),28,fill=255);c.im.paste(blend,(x+170,y+23),mask);c.r(x+170,y+23,320,57,28,None,'#8b8b90');c.t(x+330,y+51,'Live preview',21,fg,True,'mm')
    for i,(label,val) in enumerate([('Blur',.35+.5*p),('Transparency',.2+.7*p)]):
        yy=608+i*105;c.t(355,yy,label,21,fg);c.t(1015,yy,f'{round(val*100)}%',19,fg,False,'rt');c.l([(355,yy+49),(1015,yy+49)],'#56565b',5);c.l([(355,yy+49),(355+660*val,yy+49)],GOLD,5);c.circle(355+660*val,yy+49,10,GOLD)
    fr=scene(1080,680);fr.t(42,27,'Light. Dark. Truly black.',32,'#f4f4f1',True);device(fr,c.im,56,102,(968,557),8,20);return fr.im
def continuity_scene(p):
    c=scene(1120,620,True);c.t(49,27,'Pick up where you left off.',35,'#202124',True);device(c,desktop(True).im,55,145,(672,394),8,18);device(c,tablet_editor().im,475,301,(417,260),7,20);device(c,phone(False).im,916,187,(154,385),7,22);pos=[(260,580),(693,580),(993,580)];names=['Windows','Tablet','Phone'];active=min(2,int(p*3))
    for i,(x,y) in enumerate(pos):
        c.t(x,y,names[i],18,'#202124' if i==active else '#73757a',i==active,'mm')
        if i==active:c.l([(x-35,y+17),(x+35,y+17)],GOLD,3)
    return c.im
if __name__=='__main__':
    animate('branding/animated-hero.gif',hero,steps=10,delay=120,hold=2300)
    animate('gifs/tablet-library.gif',tablet_scene,steps=10,delay=80,hold=2000)
    animate('gifs/phone-notebook.gif',phone_scene,steps=10,delay=90,hold=2000)
    animate('gifs/tablet-portrait.gif',portrait_scene,steps=10,delay=80,hold=2000)
    animate('gifs/pen-selection.gif',pens_scene,steps=10,delay=110,hold=2000)
    animate('gifs/desktop-scroll.gif',scroll_scene,steps=12,delay=100,hold=1850)
    animate('gifs/appearance.gif',appearance_scene,steps=10,delay=180,hold=2000)
    animate('gifs/device-continuity.gif',continuity_scene,steps=10,delay=120,hold=2000)
