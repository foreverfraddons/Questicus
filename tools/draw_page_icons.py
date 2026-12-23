# Draws the page pictures Questicus/Media/p_portal.tga (Dungeons) and p_farm.tga (Farming). Our own art.
# Run: python3 tools/draw_page_icons.py  (needs Pillow, numpy, cairocffi)
import os
import cairocffi as C, math, random, numpy as np
from PIL import Image, ImageFilter
N=512
def surf(): s=C.ImageSurface(C.FORMAT_ARGB32,N,N); return s,C.Context(s)
def img(s):
    a=np.frombuffer(bytes(s.get_data()),np.uint8).reshape(N,N,4)
    return Image.fromarray(a[:,:,[2,1,0,3]].copy(),"RGBA")
def hexc(h): return tuple(int(h[i:i+2],16)/255 for i in (0,2,4))
random.seed(4)
# ---- the instance portal
s,c=surf()
g=C.RadialGradient(256,270,40,256,270,360); g.add_color_stop_rgb(0,*hexc("2a3a5c")); g.add_color_stop_rgb(1,*hexc("0c0e16")); c.set_source(g); c.paint()
# floor
g=C.LinearGradient(0,430,0,512); g.add_color_stop_rgb(0,*hexc("3a4a6a")); g.add_color_stop_rgb(1,*hexc("151a26")); c.set_source(g); c.rectangle(0,440,512,72); c.fill()
def arch(r,top): # outline of an arch of half width r
    c.new_path(); c.move_to(256-r,460); c.line_to(256-r,230); c.arc(256,230,r,math.pi,0); c.line_to(256+r,460); c.close_path()
arch(218,0); c.set_source_rgb(*hexc("57534e")); c.fill()
# blocks
def block(p):
    k=random.uniform(.85,1.15); c.new_path(); c.move_to(*p[0]); [c.line_to(*q) for q in p[1:]]; c.close_path()
    c.set_source_rgb(.47*k,.44*k,.40*k); c.fill_preserve(); c.set_source_rgb(.12,.11,.1); c.set_line_width(7); c.stroke()
    c.move_to(*p[0]); c.line_to(*p[1]); c.set_source_rgba(1,.97,.88,.28); c.set_line_width(5); c.stroke()
R,r=218,150
for i in range(9):
    a,b=math.pi+math.pi*i/9,math.pi+math.pi*(i+1)/9; P=lambda q,t:(256+q*math.cos(t),230+q*math.sin(t))
    block([P(R,a),P(R,(a+b)/2),P(R,b),P(r,b),P(r,a)])
for i in range(3):
    y0,y1=230+i*77,230+(i+1)*77
    block([(256-R,y0),(256-r,y0),(256-r,y1),(256-R,y1)]); block([(256+r,y0),(256+R,y0),(256+R,y1),(256+r,y1)])
base=img(s)
yy,xx=np.mgrid[0:N,0:N].astype(np.float32); dx=(xx-256)/1.0; dy=(yy-285)/1.18
d=np.hypot(dx,dy); th=np.arctan2(dy,dx)
sw=.5+.5*np.cos(3*th+d/19.0); sw=sw**1.8
sw2=.5+.5*np.cos(5*th+d/12.0+1.3); v=np.clip(.75*sw+.25*sw2,0,1)
core=np.exp(-(d/58)**2); edge=np.clip(d/165,0,1)
lo=np.array([22,34,120.]); mid=np.array([60,130,245.]); hi=np.array([190,235,255.])
t=v[...,None]*(1-.25*edge[...,None])
col=np.where(t<.55,lo+(mid-lo)*(t/.55),mid+(hi-mid)*((t-.55)/.45)); col=col*(1-core[...,None])+np.array([240,250,255.])*core[...,None]
s2,c2=surf(); c=c2; arch(147,0); c.set_source_rgb(1,1,1); c.fill(); m=img(s2).split()[3]
port=Image.fromarray(np.dstack([np.clip(col,0,255).astype(np.uint8),np.full((N,N),255,np.uint8)]),"RGBA")
glow=Image.new("RGBA",(N,N),(90,160,255,0)); glow.putalpha(m.filter(ImageFilter.GaussianBlur(26)).point(lambda v:int(v*.55)))
out=Image.alpha_composite(base,glow); out.paste(port,(0,0),m.filter(ImageFilter.GaussianBlur(1.5)))
portal=out
# ---- the field
s,c=surf()
g=C.LinearGradient(0,0,0,230); g.add_color_stop_rgb(0,*hexc("3f8fd6")); g.add_color_stop_rgb(1,*hexc("f8dfa0")); c.set_source(g); c.paint()
g=C.RadialGradient(368,120,20,368,120,170); g.add_color_stop_rgba(0,1,.95,.7,.95); g.add_color_stop_rgba(.3,1,.9,.55,.5); g.add_color_stop_rgba(1,1,.9,.5,0); c.set_source(g); c.paint()
c.arc(368,120,44,0,7); c.set_source_rgb(1,.96,.72); c.fill()
c.move_to(0,205); c.curve_to(120,130,230,170,300,205); c.curve_to(380,160,450,165,512,195); c.line_to(512,260); c.line_to(0,260); c.close_path(); c.set_source_rgb(*hexc("4f8a3c")); c.fill()
c.move_to(0,222); c.curve_to(150,190,350,200,512,220); c.line_to(512,270); c.line_to(0,270); c.close_path(); c.set_source_rgb(*hexc("37702f")); c.fill()
# rows running to a point on the horizon
vx,vy=250,215
c.rectangle(0,232,512,280); c.clip()
c.set_source_rgb(*hexc("6b4322")); c.paint()
k=0
for i in range(-9,10):
    x0,x1=250+i*92-30,250+i*92+30
    c.move_to(vx+i*3-1,vy); c.line_to(x0,540); c.line_to(x1,540); c.line_to(vx+i*3+1,vy); c.close_path()
    g=C.LinearGradient(0,232,0,512); g.add_color_stop_rgb(0,*hexc("c9b04a")); g.add_color_stop_rgb(.45,*hexc("f0b92e")); g.add_color_stop_rgb(1,*hexc("ffd34d")); c.set_source(g); c.fill()
    # leaves along the row
    y=240
    while y<540:
        f=(y-vy)/(540-vy); cx=vx+i*3+(250+i*92-vx-i*3)*f; q=34*f
        for sg in (-1,1):
            c.move_to(cx,y+q*.5); c.curve_to(cx+sg*q*.4,y,cx+sg*q*.9,y-q*.2,cx+sg*q*1.05,y-q*.8); c.curve_to(cx+sg*q*.4,y-q*.5,cx,y-q*.2,cx,y+q*.5); c.set_source_rgb(*(hexc("5aa63a") if sg<0 else hexc("3d8a2c"))); c.fill()
        y+=max(5,30*f)
c.reset_clip()
# an ear of wheat in front, left and right
def ear(x,y,h,lean):
    tip=(x+lean,y-h); c.move_to(x,y); c.curve_to(x,y-h*.5,x+lean*.4,y-h*.8,*tip); c.set_source_rgb(*hexc("a87a1e")); c.set_line_width(13); c.stroke()
    for j in range(7):
        t=.42+j*.095; px=x+lean*t*t; py=y-h*t
        for sg in (-1,1):
            c.save(); c.translate(px+sg*15,py); c.rotate(sg*.5+lean/h*.8); c.scale(14,27); c.arc(0,0,1,0,2*math.pi); c.restore()
            c.set_source_rgb(*hexc("ffd65c" if sg>0 else "f1b52f")); c.fill_preserve(); c.set_source_rgb(*hexc("8a5a10")); c.set_line_width(5); c.stroke()
    c.save(); c.translate(tip[0],tip[1]-12); c.rotate(lean/h); c.scale(13,30); c.arc(0,0,1,0,7); c.restore(); c.set_source_rgb(*hexc("ffe07a")); c.fill_preserve(); c.set_source_rgb(*hexc("8a5a10")); c.set_line_width(5); c.stroke()
ear(96,530,400,34); ear(40,540,310,-14); 
field=img(s)
O=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","Questicus","Media","")
for n,im in (("p_portal",portal),("p_farm",field)):
    im=im.convert("RGBA").resize((128,128),Image.LANCZOS); im.putalpha(255); im.save(O+n+".tga")
