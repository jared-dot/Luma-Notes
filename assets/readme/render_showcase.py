"""Offline product illustrations and reconstructed demonstrations (not app recordings).
Requires Pillow, CairoSVG, FFmpeg. Uses the committed source-informed illustrations
and original assets/logo.svg. No private documents or network access.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import io, subprocess, math
import numpy as np
import cairosvg
ROOT=Path(__file__).resolve().parent
ns={'__file__':str(ROOT/'render_illustrations.py')}
exec((ROOT/'render_illustrations.py').read_text().split('# Full-width platform illustrations')[0],ns)
Canvas=ns['Canvas']; desktop=ns['desktop']; tablet_library=ns['tablet_library']; tablet_editor=ns['tablet_editor']; phone=ns['phone']; rail=ns['rail']; gallery=ns['gallery']; board=ns['board']; appearance=ns['appearance']; page=ns['page']; GOLD=ns['GOLD']
for folder in ['branding','gifs','videos']: (ROOT/folder).mkdir(exist_ok=True)
def fit(im,sz):
    im=im.copy();im.thumbnail(sz,Image.Resampling.LANCZOS);return im

def logo(size):return Image.open(io.BytesIO(cairosvg.svg2png(url=str(ROOT.parent/'logo.svg'),output_width=size,output_height=size))).convert('RGBA')
# A stable page moves as the desktop navigation panes collapse; no artificial FPS claim.
base=desktop().im; focus=desktop(True).im

def desktop_step(p):
    c=Canvas(1440,840,'#161618');c.im.paste(base.crop((0,0,1440,30)),(0,0));x=round(482*(1-p))
    if x:c.im.paste(base.crop((0,30,x,840)),(0,30))
    c.pill(x+10,34,36,34,['×'],True);c.t(x+54,43,'Field notes  ▾',18,'#eeeeef',True);c.pill(1265,34,88,34,['↶','↷'],True);c.pill(1360,34,64,34,['□','⋮'],True)
    page(c,x+(1440-x-720)/2,88,720,694,True,True)
    pos=x+(1440-x-900)/2;c.pill(pos,786,140,36,['‹','1 / 3','›','+'],True);c.pill(pos+146,786,754,36,['Body ▾','16 ▾','B','I','U','S','≡','☷','▤','▧','Tt'],True);return c.im

def tablet_step(p):
    w=round(300-242*p);c=Canvas(1440,900,'#efeff2')
    for y in range(150):
        v=round(250-11*y/149);c.l([(0,y),(1440,y)],(v,v,v+2),1)
    # Render complete rail before clipping, as the actual pane does.
    side=Canvas(300,900,'#efeff2');rail(side,9,8,282,884,compact=False)
    if p>.5:
        side=Canvas(58,900,'#efeff2');rail(side,5,8,48,884,compact=True)
    c.im.paste(side.im.crop((0,0,min(w,side.w),900)),(0,0));c.pill(1336,12,40,40,['⌕']);c.pill(1385,12,40,40,['⋮']);gallery(c,w+24,79,1440-w-48,790,4);c.circle(1393,852,28,GOLD);c.t(1393,852,'+',35,'#202124',False,'mm');return c.im

editor=tablet_editor().im; pad=tablet_editor(pad=True).im; style=tablet_editor(style=True).im
for rel,im in [('platforms/tablet-handwriting.webp',editor),('features/easy-writing-pad.webp',pad),('features/change-style.webp',style)]:
    f=ROOT/rel;f.parent.mkdir(exist_ok=True);im.save(f,'WEBP',quality=91,method=6)

def reveal_ink(p):
    im=editor.copy();box=(425,500,1025,660);d=ImageDraw.Draw(im);d.rectangle(box,fill='#fffefa');end=box[0]+round((box[2]-box[0])*p)
    if end>box[0]:im.paste(editor.crop((box[0],box[1],end,box[3])),(box[0],box[1]));return im
    return im

def popup(p,kind):
    im=editor.copy();b=pad if kind=='pad' else style;box=(130,530,1310,755) if kind=='pad' else (1035,455,1385,755)
    if kind=='style' and p>0:
        arr=np.array(im);region=arr[490:665,425:1045];mask=(region[:,:,2].astype(int)-region[:,:,0].astype(int)>25)&(region[:,:,0]<130);region[mask]=[32,120,127];im=Image.fromarray(arr)
    if p>0:
        patch=b.crop(box);h=max(1,round(patch.height*p));patch=patch.resize((patch.width,h),Image.Resampling.LANCZOS);im.paste(patch,(box[0],box[3]-h))
        if kind=='pad' and p>.5:im.paste(b.crop((520,350,842,458)),(520,350))
    return im

boardbase=board().im

def board_step(p):
    im=boardbase.copy();box=(0,76,1440,795);content=boardbase.crop(box);cd=ImageDraw.Draw(content);cd.rectangle((1250,0,1439,122),fill='#f4f4f6');
    for yy in range(0,123,24):
        for xx in range(1250,1440,24):cd.ellipse((xx,yy,xx+2,yy+2),fill='#d6d6da')
    dx=round(100*p);dy=round(34*p);fill=Image.new('RGB',content.size,'#f4f4f6');d=ImageDraw.Draw(fill)
    for y in range(0,fill.height,24):
        for x in range(0,fill.width,24):d.ellipse((x,y,x+2,y+2),fill='#d6d6da')
    fill.paste(content,(-dx,dy));im.paste(fill,(0,76));im.paste(boardbase.crop((1250,76,1440,198)),(1250,76));return im

def appearance_step(p):
    c=appearance();c.d.rectangle((348,630,1000,714),fill='#161618');c.t(350,649,'Transparency',21,'#eeeeef');v=.35+.4*p;c.t(970,649,f'{int(v*100)}%',19,'#eeeeef',False,'rt');c.l([(355,695),(970,695)],'#525257',5);c.l([(355,695),(355+615*v,695)],GOLD,5);c.circle(355+615*v,695,10,GOLD);return c.im

DEMOS=[('desktop-focus','Focus on the page',desktop_step),('tablet-library','Make room for your notebooks',tablet_step),('typing-and-ink','Words and handwriting together',reveal_ink),('change-style','Make your mark',lambda p:popup(p,'style')),('easy-writing-pad','A closer look at handwriting',lambda p:popup(p,'pad')),('creative-board','Think beyond the page',board_step),('appearance','Make Notes yours',appearance_step)]
hero=Canvas(1600,900,'#171719');ic=logo(78);hero.im.paste(ic,(82,56),ic);hero.t(178,63,'Notes',56,'#f4f3ef',True);hero.t(82,154,'Your thoughts. Your canvas. Your way.',48,'#f4f3ef',True);hero.t(85,219,'Writing, handwriting and creative thinking across your devices.',24,'#bcbcc2');hero.t(1518,82,'ANDROID  /  WINDOWS',17,GOLD,True,'rt')
for im,x,y,sz in [(base,72,310,(1030,555)),(tablet_library().im,713,495,(690,360)),(phone(False).im,1328,329,(213,450))]:
    im=fit(im,sz);hero.r(x-8,y-8,im.width+16,im.height+16,18,'#353538','#55555b',2);hero.im.paste(im,(x,y))
hero.t(82,875,'Source-informed interface illustrations',15,'#bcbcc2');hero.save('branding/hero.webp')
def framed(im,title,size):
    c=Canvas(*size,'#171719');c.t(24,16,title,25 if size[0]<1000 else 32,'#f4f3ef',True);c.t(size[0]-24,20,'NOTES',16,GOLD,True,'rt');im=fit(im,(size[0]-38,size[1]-94));c.im.paste(im,((size[0]-im.width)//2,53));c.t(24,size[1]-24,'Reconstructed illustration · not a live recording',13,'#bcbcc2');return c.im
# Precompute 9 ease steps; 0.32 s transitions are represented as an illustration,
# not a frame-by-frame capture. GIFs use holds to keep files lightweight.
cache={}
for name,title,fn in DEMOS:
    steps=[fn((i/8)**2*(3-2*(i/8))) for i in range(9)];cache[name]=steps
    frames=[framed(im,title,(880,560)) for im in steps];palette=frames[0].quantize(colors=256,method=Image.Quantize.MEDIANCUT)
    q=[im.quantize(palette=palette,dither=Image.Dither.NONE) for im in frames];order=[0,1,2,3,4,5,6,7,8,7,6,5,4,3,2,1,0];times=[1300]+[40]*7+[2800]+[40]*7+[1300]
    q[0].save(ROOT/'gifs'/f'{name}.gif',save_all=True,append_images=[q[i] for i in order[1:]],duration=times,loop=0,optimize=True,disposal=1);print(name,flush=True)
# 42 second 1280x720 silent H.264 tour with source-reconstructed transitions.
scenes=[('A beautiful space for your ideas',None,4),('One notebook. Three experiences.',None,4),('A spacious desktop workspace','desktop-focus',5),('Your digital notebook','tablet-library',4),('Write the way you think','typing-and-ink',4),('Make your mark','change-style',4),('Write with precision','easy-writing-pad',4),('Think beyond the page','creative-board',4),('Make Notes yours','appearance',4),('Find Notes on GitHub Releases',None,5)]
W,H,FPS=1280,720,24;out=ROOT/'videos'/'notes-product-tour.mp4'
proc=subprocess.Popen(['ffmpeg','-hide_banner','-loglevel','error','-y','-f','rawvideo','-pixel_format','rgb24','-video_size',f'{W}x{H}','-framerate',str(FPS),'-i','-','-an','-c:v','libx264','-preset','veryfast','-crf','24','-pix_fmt','yuv420p','-movflags','+faststart',str(out)],stdin=subprocess.PIPE)
try:
    for title,key,seconds in scenes:
        images=cache[key] if key else [hero.im];frames=[framed(im,title,(W,H)).tobytes() for im in images]
        for i in range(seconds*FPS):
            t=i/FPS;ix=min(8,max(0,round((t-1)/.32*8))) if key else 0;proc.stdin.write(frames[ix])
        print('video:',title,flush=True)
finally:proc.stdin.close()
if proc.wait():raise SystemExit('FFmpeg failed')
print(out,out.stat().st_size,flush=True)
