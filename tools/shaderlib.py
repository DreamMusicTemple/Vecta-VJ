#!/usr/bin/env python3
"""Single source of truth for Vektur VJ's extended shader library.

Each shader body is written once in a portable dialect and emitted as:
  * WebGL2 GLSL (injected into web/vecta-vj.html between GENERATED markers)
  * Metal MSL   (native/Shared/Engine/Shaders.generated.metal)
  * Swift defs  (native/Shared/Model/Library.generated.swift)

Portable dialect (macros provided by both preludes):
  types vec2/vec3/vec4, vUv, uRes, uTime, uT (clip time), uPhase, uBeat, uLow, uMid,
  uHigh, uLevel, P(i) parameter i, TEX(tex, uv), SPECAT(x) / WAVEAT(x) audio,
  OUT(color) to finish, RAD(deg), atan2(y, x), gmod(x, y), rot(a) * v,
  hash(vec2), vnoise(vec2), fbm(vec2), hsv2rgb, rgb2hsv.
Rules: no helper functions inside bodies, no arrays, vector bounds for clamp/max/min
on vectors, no locals named o / in / half / and / or / not.

Run:  python3 tools/shaderlib.py
"""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gens_extra import EXTRA
from gens_3d import GENS_3D
from gens_neon import GENS_NEON, FX_NEON_SPECS
from gens_glyph2 import GENS_GLYPH2, FX_GLYPH2_SPECS
from gens_psy import GENS_PSY, FX_PSY_SPECS
from gens_dome import FX_DOME_SPECS, CAT_DOME
from gens_cyber import FACE_GENS, ALIEN_HEAD_GENS, CAT_FACES, CAT_ALIEN
from gens_alien import ALIEN_2D
from gens_ufo import UFO_GENS, CAT_UFO
from gens_geo import GEO_GENS, WORLD_GENS, CAT_GEO, CAT_WORLDS
from gens_meso import MESO_GENS, CAT_MESO
from fx_scifi import FX_SCIFI, CAT_SF_WIRE, CAT_SF_FUT, CAT_SF_ALIEN
from gens_generate import GENERATE_GENS, CAT_GENERATE
swift_unicode = lambda s: re.sub(r"(?<!\\)\\u([0-9a-fA-F]{4})", r"\\u{\1}", s)  # JSON \u00e9 -> Swift \u{00e9}
from gens_nature import NATURE_GENS, CAT_NATURE
from gens_robots import ROBOT_GENS, STUDIO_GENS, CAT_ROBOTS, CAT_STUDIO
from gens_ancient import EGYPT_GENS, AZTEC_GENS, CAT_EGYPT

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

GENS = [
 ("voronoi", "Voronoi Cells", 0x6FD3FF, [("Scale",2,20,6),("Speed",0,2,.5),("Hue",0,1,.55),("Edge",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0);
vec2 ip=floor(p), fp=fract(p);
float d1=8., d2=8., cid=0.;
for(int j=-1;j<=1;j++){ for(int i=-1;i<=1;i++){
  vec2 g=vec2(float(i),float(j)); vec2 h=vec2(hash(ip+g),hash(ip+g+vec2(5.3,1.7)));
  vec2 o2=vec2(.5)+.5*sin(vec2(uT*P(1)*2.)+6.2831*h);
  vec2 r=g+o2-fp; float d=dot(r,r);
  if(d<d1){ d2=d1; d1=d; cid=h.x; } else if(d<d2){ d2=d; }
}}
float e=smoothstep(0.,.08+P(3)*.2,sqrt(d2)-sqrt(d1));
vec3 col=hsv2rgb(vec3(P(2)+cid*.25,.65,.4+.6*e))*(e*.8+.2+uLow*.5*(1.-e));
OUT(vec4(col,1.));"""),
 ("metaballs", "Metaballs", 0xC77DFF, [("Count",2,8,5),("Size",.05,.4,.15),("Hue",0,1,.8)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float f=0.;
for(int i=0;i<8;i++){ if(float(i)>=P(0)) break; float fi=float(i);
  vec2 c=vec2(sin(uT*(.4+fi*.13)+fi*1.7),cos(uT*(.3+fi*.11)+fi*2.3))*.35;
  float r=P(1)*(1.+uLow*.6); f+=r*r/max(dot(p-c,p-c),1e-4); }
float m=smoothstep(.9,1.1,f); float rim=smoothstep(.8,1.,f)-smoothstep(1.,1.25,f);
vec3 col=hsv2rgb(vec3(P(2)+min(f,3.)*.05,.7,1.))*m*.8+vec3(rim*.6);
OUT(vec4(col,1.));"""),
 ("fractal", "Fractal Zoom", 0xFF9F43, [("Zoom",0,1,.3),("Hue",0,1,.6),("Detail",16,128,64)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float sc=3.*exp(-gmod(uT*P(0)*.6,10.));
vec2 c=vec2(-.743643887,.131825904)+p*sc;
vec2 w=vec2(0.); float n=0.;
for(int i=0;i<128;i++){ if(float(i)>=P(2)) break; w=vec2(w.x*w.x-w.y*w.y,2.*w.x*w.y)+c; if(dot(w,w)>16.) break; n+=1.; }
float t=n/P(2);
vec3 col=n>=P(2)-.5 ? vec3(0.) : hsv2rgb(vec3(P(1)+t*2.+uLow*.1,.8,sqrt(t)));
OUT(vec4(col,1.));"""),
 ("julia", "Julia Set", 0x48DBFB, [("Real",-1,1,-.7),("Imag",-1,1,.27),("Hue",0,1,.5)], """
vec2 w=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.6;
vec2 c=vec2(P(0)+.05*sin(uT*.3),P(1)+.05*cos(uT*.23)+uLow*.03);
float n=0.;
for(int i=0;i<96;i++){ w=vec2(w.x*w.x-w.y*w.y,2.*w.x*w.y)+c; if(dot(w,w)>16.) break; n+=1.; }
float t=n/96.;
OUT(vec4(hsv2rgb(vec3(P(2)+t,.7,sqrt(t)*(n<95.5?1.:0.))),1.));"""),
 ("interference", "Interference", 0x1DD1A1, [("Sources",1,6,3),("Frequency",5,60,25),("Hue",0,1,.45)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float v=0.;
for(int i=0;i<6;i++){ if(float(i)>=P(0)) break; float fi=float(i);
  vec2 c=.3*vec2(cos(fi*2.1+uT*.2),sin(fi*1.7+uT*.25)); v+=sin(length(p-c)*P(1)-uT*3.); }
v/=max(P(0),1.); float b=.5+.5*v;
OUT(vec4(hsv2rgb(vec3(P(2)+v*.15,.6,b*b*(.7+uLevel*.6))),1.));"""),
 ("warpgrid", "Warp Grid", 0xFECA57, [("Scale",2,30,10),("Twist",0,3,1),("Hue",0,1,.12)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p);
p=rot(P(1)*r*3.+uT*.3)*p; p*=1.+.3*sin(r*8.-uT*2.)*uLow;
vec2 g=floor(p*P(0)); float c=gmod(g.x+g.y,2.);
OUT(vec4(hsv2rgb(vec3(P(2)+r*.3,.5,.15+.85*c)),1.));"""),
 ("hexpulse", "Hex Pulse", 0xFF6B6B, [("Scale",3,30,10),("Hue",0,1,.95),("Pulse",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0);
vec2 s=vec2(1.,1.732); vec2 a=gmod(p,s)-s*.5, b=gmod(p-s*.5,s)-s*.5; vec2 g=dot(a,a)<dot(b,b)?a:b;
vec2 cid=p-g; float d=max(abs(g.x)*.866+abs(g.y)*.5,abs(g.y));
float wv=sin(length(cid)*.6-uT*3.)*.5+.5; float edge=1.-smoothstep(.42,.45,d);
float glow=wv*P(2)*(.5+uBeat);
OUT(vec4(hsv2rgb(vec3(P(1)+length(cid)*.02,.7,1.))*edge*(.15+glow),1.));"""),
 ("orb3d", "3D Orb", 0xFFD32A, [("Size",.3,1.5,.8),("Bumps",0,1,.4),("Hue",0,1,.08)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 ro=vec3(0.,0.,-3.); vec3 rd=normalize(vec3(p,1.5));
float t=0., hit=0.; vec3 pos=ro;
for(int i=0;i<64;i++){ pos=ro+rd*t; vec3 q=pos; q.xz=rot(uT*.5)*q.xz; q.xy=rot(uT*.3)*q.xy;
  float d=length(q)-P(0)*(1.+uLow*.25)+P(1)*.15*sin(q.x*6.+uT)*sin(q.y*6.)*sin(q.z*6.);
  if(d<.002){ hit=1.; break; } t+=d*.7; if(t>8.) break; }
vec3 col=vec3(0.);
if(hit>.5){ vec3 n=normalize(pos); float dif=max(dot(n,normalize(vec3(.6,.7,-.5))),0.);
  float rim=pow(1.-max(dot(n,-rd),0.),3.);
  col=hsv2rgb(vec3(P(2)+pos.y*.2,.6,1.))*(.15+dif)+vec3(rim*.6); }
OUT(vec4(col,1.));"""),
 ("torus3d", "3D Torus Field", 0x00D2D3, [("Twist",0,2,.5),("Speed",0,3,1),("Hue",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 ro=vec3(2.,2.,uT*P(1)); vec3 rd=normalize(vec3(p,1.)); rd.xy=rot(uT*.1*P(0))*rd.xy;
float t=0., glow=0., hit=0.;
for(int i=0;i<64;i++){ vec3 q=ro+rd*t;
  vec3 c=gmod(q+vec3(2.),vec3(4.))-vec3(2.); c.xy=rot(q.z*P(0)*.3)*c.xy;
  float d=length(vec2(length(c.xz)-.8,c.y))-.12-uLow*.05;
  glow+=.02/(.05+abs(d)); if(d<.001){ hit=1.; break; } t+=d; if(t>30.) break; }
vec3 col=hsv2rgb(vec3(P(2)+t*.02,.7,1.))*(glow*.08+hit*.6*exp(-t*.08));
OUT(vec4(col,1.));"""),
 ("terrain", "Synth Terrain", 0xF368E0, [("Height",0,2,1),("Speed",0,4,1),("Hue",0,1,.85)], """
vec2 p=vUv-.5; p.x*=uRes.x/uRes.y; vec3 col=vec3(0.);
float hz=.1;
if(p.y<hz){ float z=.3/(hz-p.y+.02); float x=p.x*z; float zz=z+uT*P(1)*2.;
  float h=fbm(vec2(x*.3,zz*.3))*P(0);
  vec2 g=abs(fract(vec2(x,zz+h))-.5); float ln=1.-smoothstep(0.,.04*z,min(g.x,g.y));
  col=hsv2rgb(vec3(P(2),.8,1.))*ln*exp(-z*.08)*(1.+uBeat*.5); }
else { float sun=1.-smoothstep(.18,.2,length(p-vec2(0.,.25))); float bands=step(.5,fract((p.y-.25)*40.));
  col=hsv2rgb(vec3(P(2)+.12,.8,1.))*sun*(p.y>.22?1.:bands)+vec3(.05,0.,.1)*(1.-p.y); }
OUT(vec4(col,1.));"""),
 ("cubes3d", "3D Cube Field", 0x54A0FF, [("Density",1,4,2),("Speed",0,3,1),("Hue",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 ro=vec3(0.,0.,uT*P(1)*2.); vec3 rd=normalize(vec3(p,1.2)); rd.xz=rot(sin(uT*.2)*.4)*rd.xz;
float t=0., hit=0.; vec3 q=ro; float sp=4./P(0);
for(int i=0;i<80;i++){ q=ro+rd*t; vec3 c=gmod(q,vec3(sp))-vec3(sp*.5); c.xy=rot(uT*.5)*c.xy;
  float bx=sp*.16*(1.+uLow*.4); float d=length(max(abs(c)-vec3(bx),vec3(0.)))-.02;
  if(d<.002){ hit=1.; break; } t+=d*.8; if(t>40.) break; }
vec3 col=hsv2rgb(vec3(P(2)+floor(q.z/sp)*.07,.6,1.))*hit*exp(-t*.06);
OUT(vec4(col,1.));"""),
 ("fire", "Fire", 0xFF5E3A, [("Height",.3,2,1),("Speed",0,3,1),("Hue",0,1,.02)], """
vec2 p=vUv; p.x*=uRes.x/uRes.y;
float n=fbm(vec2(p.x*3.,p.y*2.-uT*P(1)*1.5));
float f=clamp(n*1.6-vUv.y/P(0)*1.2+uLow*.3,0.,1.);
vec3 col=hsv2rgb(vec3(P(2)+f*.12,1.-f*.5,f*1.4));
OUT(vec4(col*f*1.5,1.));"""),
 ("nebula", "Nebula Clouds", 0x9B59B6, [("Scale",1,8,3),("Speed",0,3,1),("Hue",0,1,.7)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0); float t=uT*P(1)*.1;
vec2 q=vec2(fbm(p+vec2(t,0.)),fbm(p+vec2(5.2,1.3)-vec2(t)));
float v=fbm(p+q*2.+vec2(t*.5));
OUT(vec4(hsv2rgb(vec3(P(2)+v*.3+q.x*.2,.6,v*v*1.8*(.7+uMid*.6))),1.));"""),
 ("lissajous", "Lissajous", 0x7CFF6B, [("Ratio X",1,7,3),("Ratio Y",1,7,2),("Hue",0,1,.33)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.2; float d=10.;
for(int i=0;i<200;i++){ float s=float(i)/200.*6.2831;
  vec2 c=vec2(sin(s*floor(P(0))+uT*.7),sin(s*floor(P(1))))*(.75+uLow*.2); d=min(d,length(p-c)); }
float ln=1.-smoothstep(0.,.012,d); float glow=.006/(d+.004);
OUT(vec4(hsv2rgb(vec3(P(2),.6,1.))*(ln+glow*.3),1.));"""),
 ("polarspec", "Polar Spectrum", 0x5AD1C0, [("Radius",.1,.5,.25),("Bars",16,64,48),("Hue",0,1,.4)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float a=atan2(p.y,p.x)/6.2831+.5; float r=length(p);
float n=floor(P(1)); float i=floor(a*n); float v=SPECAT((i+.5)/n);
float bar=step(P(0),r)*step(r,P(0)+v*.35)*step(.15,fract(a*n));
float ring=1.-smoothstep(0.,.006,abs(r-P(0)+.01));
OUT(vec4(hsv2rgb(vec3(P(2)+a*.5,.7,1.))*(bar+ring*.6),1.));"""),
 ("ledmatrix", "LED Matrix", 0xFF3F34, [("Rows",8,48,24),("Hue",0,1,0),("Glow",0,2,.6)], """
vec2 g=vec2(floor(P(0)*uRes.x/uRes.y),floor(P(0))); vec2 cell=floor(vUv*g); vec2 f=fract(vUv*g)-.5;
float v=SPECAT((cell.x+.5)/g.x); float lit=step(cell.y/g.y,v);
float dt=1.-smoothstep(.25,.4,length(f));
vec3 col=hsv2rgb(vec3(P(1)+cell.y/g.y*.3,.8,1.))*dt*(lit*.9+.08)*(1.+P(2)*uBeat);
OUT(vec4(col,1.));"""),
 ("metatron", "Metatron's Cube", 0xF2B33D, [("Rotation",0,1,.2),("Hue",0,1,.12),("Glow",0,2,.8)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); p=rot(uT*P(0)*.3)*p; float dl=10., dc=10.;
for(int i=0;i<13;i++){ float fi=float(i); float ri=i==0?0.:(i<7?.22:.44); float ai=(i<7?fi:fi-6.)*1.0472;
  vec2 a=ri*vec2(cos(ai),sin(ai)); dc=min(dc,abs(length(p-a)-.11));
  for(int j=0;j<13;j++){ if(j<=i) continue; float fj=float(j); float rj=j==0?0.:(j<7?.22:.44); float aj=(j<7?fj:fj-6.)*1.0472;
    vec2 b=rj*vec2(cos(aj),sin(aj)); vec2 pa=p-a, ba=b-a; float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.); dl=min(dl,length(pa-ba*h)); } }
float v=(1.-smoothstep(0.,.004,dl))*.7+(1.-smoothstep(0.,.005,dc));
float glow=P(2)*.004/(min(dl,dc)+.003);
OUT(vec4(hsv2rgb(vec3(P(1),.5,1.))*(v+glow)*(.6+uLow*.6),1.));"""),
 ("yantra", "Yantra", 0xE84118, [("Layers",2,9,5),("Hue",0,1,.03)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float acc=0.;
for(int i=0;i<9;i++){ if(float(i)>=P(0)) break; float fi=float(i); float s=.42-fi*.04; vec2 q=p;
  float flip=gmod(fi,2.); if(flip>.5) q.y=-q.y; q.y+=(flip>.5?.015:-.015)*fi;
  float k=1.732; q.x=abs(q.x)-s; q.y=q.y+s/k;
  if(q.x+k*q.y>0.) q=vec2(q.x-k*q.y,-k*q.x-q.y)/2.;
  q.x-=clamp(q.x,-2.*s,0.); float d=-length(q)*sign(q.y);
  acc+=1.-smoothstep(0.,.005,abs(d)); }
float ring=1.-smoothstep(0.,.005,abs(length(p)-.46));
OUT(vec4(hsv2rgb(vec3(P(1)+length(p)*.4,.7,1.))*(acc+ring)*(.7+.5*uBeat),1.));"""),
 ("caustics", "Water Caustics", 0x0FB9B1, [("Scale",2,12,5),("Speed",0,3,1),("Hue",0,1,.52)], """
vec2 p=gmod(vUv*vec2(uRes.x/uRes.y,1.)*P(0)*6.2831,vec2(6.2831))-vec2(250.); vec2 ii=p; float c=1.; float t=uT*P(1)*.5+23.;
for(int n=0;n<5;n++){ float tn=t*(1.-3.5/float(n+1));
  ii=p+vec2(cos(tn-ii.x)+sin(tn+ii.y),sin(tn-ii.y)+cos(tn+ii.x));
  c+=1./length(vec2(p.x/(sin(ii.x+tn)/.005),p.y/(cos(ii.y+tn)/.005))); }
c/=5.; c=1.17-pow(c,1.4); float v=clamp(pow(abs(c),8.),0.,1.);
OUT(vec4(hsv2rgb(vec3(P(2),.6,.18+.82*v*(.8+uLow*.5))),1.));"""),
 ("aurora", "Aurora", 0x2ED573, [("Bands",1,6,3),("Speed",0,3,1),("Hue",0,1,.4)], """
vec2 p=vUv; vec3 col=vec3(0.);
for(int i=0;i<6;i++){ if(float(i)>=P(0)) break; float fi=float(i);
  float y=.55+.12*fi/P(0)+.08*fbm(vec2(p.x*2.+fi*3.,uT*P(1)*.2+fi)); float d=p.y-y;
  float a=exp(-d*d*120.)+(d>0.?exp(-d*8.)*.4:0.);
  col+=hsv2rgb(vec3(P(2)+fi*.06+p.x*.05,.7,1.))*a*(.5+uMid); }
vec2 sp=floor(vUv*uRes*.5);
col+=vec3(hash(sp)*step(.997,hash(sp+vec2(.3)))*.6);
OUT(vec4(col,1.));"""),
 ("truchet", "Truchet Flow", 0xB8C26A, [("Scale",4,30,12),("Speed",0,3,1),("Hue",0,1,.2)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0); vec2 cid=floor(p); vec2 f=fract(p)-.5;
if(hash(cid+vec2(floor(uT*P(1)*.25)))>.5) f.x=-f.x;
float d=min(abs(length(f-vec2(.5))-.5),abs(length(f+vec2(.5))-.5));
float ln=1.-smoothstep(.04,.08,d);
OUT(vec4(hsv2rgb(vec3(P(2)+hash(cid)*.1,.6,1.))*ln*(.6+uLevel*.8),1.));"""),
]

CAT_IMG = "Processors · Image"
CAT_COL = "Processors · Colour & Key"
CAT_WARP = "Processors · Warp"

FX = [
 ("edge", "Edge Detect", CAT_IMG, None, [("Strength",0,4,1.5),("Threshold",0,1,0),("Mix",0,1,1),("Colour",0,1,1)], """
vec2 px=1./uRes; vec3 w3=vec3(.333);
float tl=dot(TEX(uTex,vUv+px*vec2(-1.,1.)).rgb,w3), tc=dot(TEX(uTex,vUv+px*vec2(0.,1.)).rgb,w3), tr=dot(TEX(uTex,vUv+px*vec2(1.,1.)).rgb,w3);
float ml=dot(TEX(uTex,vUv+px*vec2(-1.,0.)).rgb,w3), mr=dot(TEX(uTex,vUv+px*vec2(1.,0.)).rgb,w3);
float bl=dot(TEX(uTex,vUv+px*vec2(-1.,-1.)).rgb,w3), bc=dot(TEX(uTex,vUv+px*vec2(0.,-1.)).rgb,w3), br=dot(TEX(uTex,vUv+px*vec2(1.,-1.)).rgb,w3);
float gx=-tl-2.*ml-bl+tr+2.*mr+br; float gy=tl+2.*tc+tr-bl-2.*bc-br;
float e=length(vec2(gx,gy))*P(0); e=max(e-P(1),0.)/(1.-P(1)+1e-3);
vec4 c=TEX(uTex,vUv); vec3 ec=mix(vec3(e),c.rgb*e*2.,P(3));
OUT(vec4(mix(c.rgb,ec,P(2)),c.a));"""),
 ("blur", "Blur", CAT_IMG, None, [("Radius",0,20,4)], """
vec2 px=P(0)/uRes; vec4 acc=vec4(0.); float w=0.;
for(int i=-3;i<=3;i++){ for(int j=-3;j<=3;j++){ vec2 o2=vec2(float(i),float(j)); float k=exp(-dot(o2,o2)/8.);
  acc+=TEX(uTex,vUv+o2*px/3.)*k; w+=k; } }
OUT(acc/w);"""),
 ("sharpen", "Sharpen", CAT_IMG, None, [("Amount",0,3,1)], """
vec2 px=1./uRes; vec4 c=TEX(uTex,vUv);
vec4 n=TEX(uTex,vUv+vec2(px.x,0.))+TEX(uTex,vUv-vec2(px.x,0.))+TEX(uTex,vUv+vec2(0.,px.y))+TEX(uTex,vUv-vec2(0.,px.y));
OUT(vec4(clamp(c.rgb+(c.rgb*4.-n.rgb)*P(0),vec3(0.),vec3(1.)),c.a));"""),
 ("emboss", "Emboss", CAT_IMG, None, [("Strength",0,4,1.5),("Angle",0,360,45),("Mix",0,1,1)], """
vec2 d=vec2(cos(RAD(P(1))),sin(RAD(P(1))))/uRes; vec4 c=TEX(uTex,vUv);
float e=dot(TEX(uTex,vUv+d).rgb-TEX(uTex,vUv-d).rgb,vec3(.333))*P(0)*4.;
OUT(vec4(mix(c.rgb,vec3(.5+e),P(2)),c.a));"""),
 ("bloom", "Bloom", CAT_IMG, None, [("Threshold",0,1,.6),("Intensity",0,3,1),("Radius",1,20,6)], """
vec4 c=TEX(uTex,vUv); vec3 acc=vec3(0.); float w=0.; vec2 px=P(2)/uRes;
for(int i=-4;i<=4;i++){ for(int j=-4;j<=4;j++){ vec2 o2=vec2(float(i),float(j)); float k=exp(-dot(o2,o2)/10.);
  vec3 s=TEX(uTex,vUv+o2*px*.5).rgb; acc+=max(s-vec3(P(0)),vec3(0.))*k; w+=k; } }
OUT(vec4(c.rgb+acc/w*P(1)*4.,c.a));"""),
 ("zoomblur", "Zoom Blur", CAT_IMG, None, [("Amount",0,.5,.15),("Center X",0,1,.5),("Center Y",0,1,.5)], """
vec2 c0=vec2(P(1),P(2)); vec4 acc=vec4(0.);
for(int i=0;i<16;i++){ float s=1.-P(0)*float(i)/15.; acc+=TEX(uTex,c0+(vUv-c0)*s); }
OUT(acc/16.);"""),
 ("dirblur", "Directional Blur", CAT_IMG, None, [("Length",0,.1,.02),("Angle",0,360,0)], """
vec2 d=vec2(cos(RAD(P(1))),sin(RAD(P(1))))*P(0); vec4 acc=vec4(0.);
for(int i=0;i<16;i++){ acc+=TEX(uTex,vUv+d*(float(i)/15.-.5)); }
OUT(acc/16.);"""),
 ("halftone", "Halftone", CAT_IMG, None, [("Dot Size",2,30,8),("Angle",0,90,45),("Mix",0,1,1)], """
float s=P(0); vec2 px=vUv*uRes; vec2 r=rot(RAD(P(1)))*px; vec2 cell=(floor(r/s)+.5)*s; vec2 back=rot(-RAD(P(1)))*cell;
vec4 src=TEX(uTex,back/uRes); float l=dot(src.rgb,vec3(.299,.587,.114)); float d=length(r-cell)/s;
float dv=1.-smoothstep(sqrt(l)*.5-.05,sqrt(l)*.5+.05,d);
vec4 c=TEX(uTex,vUv); OUT(vec4(mix(c.rgb,src.rgb*dv,P(2)),c.a));"""),
 ("dither", "Dither", CAT_IMG, None, [("Levels",2,16,4),("Scale",1,8,2)], """
vec2 q=floor(gmod(floor(vUv*uRes/P(1)),vec2(4.)));
float a1=gmod(q.x,2.), b1=gmod(q.y,2.), a2=gmod(floor(q.x/2.),2.), b2=gmod(floor(q.y/2.),2.);
float th=(4.*(2.*abs(a1-b1)+b1)+(2.*abs(a2-b2)+b2)+.5)/16.;
vec4 c=TEX(uTex,vUv); float L=P(0)-1.;
OUT(vec4(floor(c.rgb*L+vec3(th))/L,c.a));"""),
 ("toon", "Toon", CAT_IMG, None, [("Levels",2,10,4),("Edges",0,3,1)], """
vec4 c=TEX(uTex,vUv); vec3 q=floor(c.rgb*P(0)+vec3(.5))/P(0); vec2 px=1./uRes;
float e=length(TEX(uTex,vUv+vec2(px.x,0.)).rgb-TEX(uTex,vUv-vec2(px.x,0.)).rgb)+length(TEX(uTex,vUv+vec2(0.,px.y)).rgb-TEX(uTex,vUv-vec2(0.,px.y)).rgb);
OUT(vec4(q*(1.-smoothstep(.1,.3,e*P(1))),c.a));"""),
 ("grain", "Film Grain", CAT_IMG, None, [("Amount",0,1,.25),("Size",1,4,1.5)], """
vec4 c=TEX(uTex,vUv); float n=hash(floor(vUv*uRes/P(1))+vec2(fract(uTime*7.3)*100.))-.5;
OUT(vec4(c.rgb+vec3(n*P(0)*.5),c.a));"""),
 ("crt", "CRT", CAT_IMG, None, [("Density",100,1000,400),("Intensity",0,1,.4),("Curvature",0,.3,.1)], """
vec2 p=vUv-.5; p*=1.+dot(p,p)*P(2); vec2 uv=p+.5;
vec4 c=(uv.x<0.||uv.y<0.||uv.x>1.||uv.y>1.)?vec4(0.):TEX(uTex,uv);
float s=.5+.5*sin(uv.y*P(0)*3.14159); c.rgb*=1.-P(1)*(1.-s);
OUT(c);"""),
 ("trails", "Trails", CAT_IMG, "prev", [("Decay",0,.98,.85)], """
vec4 c=TEX(uTex,vUv); vec4 f=TEX(uPrev,vUv)*P(0);
OUT(max(c,f));"""),
 ("displace", "Luma Displace", CAT_IMG, None, [("Amount",0,.2,.04),("Angle",0,360,90)], """
vec4 c=TEX(uTex,vUv); float l=dot(c.rgb,vec3(.333));
vec2 d=vec2(cos(RAD(P(1))),sin(RAD(P(1))))*(l-.5)*P(0);
OUT(TEX(uTex,vUv+d));"""),
 ("threshold", "Threshold", CAT_COL, None, [("Level",0,1,.5),("Softness",0,.5,.02),("Mix",0,1,1)], """
vec4 c=TEX(uTex,vUv); float l=dot(c.rgb,vec3(.299,.587,.114));
float v=smoothstep(P(0)-P(1),P(0)+P(1)+1e-4,l);
OUT(vec4(mix(c.rgb,vec3(v),P(2)),c.a));"""),
 ("invert", "Invert", CAT_COL, None, [("Mix",0,1,1)], """
vec4 c=TEX(uTex,vUv); OUT(vec4(mix(c.rgb,vec3(1.)-c.rgb,P(0)),c.a));"""),
 ("levels", "Levels", CAT_COL, None, [("Black",0,1,0),("White",0,1,1),("Gamma",.2,3,1)], """
vec4 c=TEX(uTex,vUv);
vec3 v=clamp((c.rgb-vec3(P(0)))/max(P(1)-P(0),1e-3),vec3(0.),vec3(1.));
OUT(vec4(pow(v,vec3(1./P(2))),c.a));"""),
 ("huesat", "Hue / Saturation", CAT_COL, None, [("Hue",-.5,.5,0),("Saturation",0,2,1),("Lightness",-1,1,0)], """
vec4 c=TEX(uTex,vUv); vec3 h=rgb2hsv(c.rgb); h.x=fract(h.x+P(0)); h.y=clamp(h.y*P(1),0.,1.);
vec3 r=hsv2rgb(h); r=P(2)>0.?mix(r,vec3(1.),P(2)):r*(1.+P(2));
OUT(vec4(r,c.a));"""),
 ("chromakey", "Chroma Key", CAT_COL, None, [("Key Hue",0,1,.33),("Tolerance",0,.5,.12),("Softness",0,.3,.08),("Min Sat",0,1,.25)], """
vec4 c=TEX(uTex,vUv); vec3 h=rgb2hsv(c.rgb); float dh=abs(fract(h.x-P(0)+.5)-.5);
float key=(1.-smoothstep(P(1),P(1)+P(2)+1e-4,dh))*step(P(3),h.y)*step(.12,h.z);
OUT(vec4(c.rgb,c.a*(1.-key)));"""),
 ("duotone", "Gradient Map", CAT_COL, None, [("Shadow Hue",0,1,.7),("Highlight Hue",0,1,.1),("Mix",0,1,1)], """
vec4 c=TEX(uTex,vUv); float l=dot(c.rgb,vec3(.299,.587,.114));
vec3 g=mix(hsv2rgb(vec3(P(0),.8,.25)),hsv2rgb(vec3(P(1),.5,1.)),l);
OUT(vec4(mix(c.rgb,g,P(2)),c.a));"""),
 ("solarize", "Solarize", CAT_COL, None, [("Threshold",0,1,.5)], """
vec4 c=TEX(uTex,vUv); vec3 s=mix(c.rgb,vec3(1.)-c.rgb,step(vec3(P(0)),c.rgb));
OUT(vec4(s,c.a));"""),
 ("mono", "Monochrome", CAT_COL, None, [("Sepia",0,1,0),("Mix",0,1,1)], """
vec4 c=TEX(uTex,vUv); float l=dot(c.rgb,vec3(.299,.587,.114));
vec3 m=mix(vec3(l),vec3(l*1.07,l*.88,l*.66),P(0));
OUT(vec4(mix(c.rgb,m,P(1)),c.a));"""),
 ("channelswap", "Channel Swap", CAT_COL, None, [("Mode",0,5,1)], """
vec4 c=TEX(uTex,vUv); float m=floor(P(0)+.5); vec3 r=c.rgb;
if(m==1.) r=c.rbg; else if(m==2.) r=c.grb; else if(m==3.) r=c.gbr; else if(m==4.) r=c.brg; else if(m==5.) r=c.bgr;
OUT(vec4(r,c.a));"""),
 ("thermal", "Thermal", CAT_COL, None, [("Mix",0,1,1)], """
vec4 c=TEX(uTex,vUv); float l=dot(c.rgb,vec3(.299,.587,.114));
vec3 h=hsv2rgb(vec3(.7-l*.75,1.,smoothstep(0.,.25,l)*.8+.2));
OUT(vec4(mix(c.rgb,h,P(0)),c.a));"""),
 ("tile", "Tile", CAT_WARP, None, [("Tiles X",1,8,2),("Tiles Y",1,8,2),("Mirror",0,1,1)], """
vec2 uv=vUv*vec2(floor(P(0)),floor(P(1))); vec2 f=fract(uv);
if(P(2)>.5){ vec2 m=gmod(floor(uv),vec2(2.)); f=mix(f,vec2(1.)-f,m); }
OUT(TEX(uTex,f));"""),
 ("polar", "Polar Coordinates", CAT_WARP, None, [("Mix",0,1,1),("Twist",-2,2,0)], """
vec2 p=vUv-.5; p.x*=uRes.x/uRes.y; float r=length(p)*2.;
float a=atan2(p.y,p.x)/6.2831+.5+r*P(1)*.2;
vec2 uv=vec2(fract(a),clamp(r,0.,1.));
OUT(mix(TEX(uTex,vUv),TEX(uTex,uv),P(0)));"""),
 ("lens", "Lens", CAT_WARP, None, [("Amount",-1,1,.4)], """
vec2 p=vUv-.5; float r2=dot(p,p); vec2 uv=vec2(.5)+p*(1.+P(0)*r2*2.);
OUT((uv.x<0.||uv.y<0.||uv.x>1.||uv.y>1.)?vec4(0.):TEX(uTex,uv));"""),
 ("twirl", "Twirl", CAT_WARP, None, [("Angle",-10,10,3),("Radius",.1,1,.5)], """
vec2 p=vUv-.5; float ar=uRes.x/uRes.y; p.x*=ar; float r=length(p);
float k=max(0.,1.-r/P(1)); p=rot(P(0)*k*k)*p; p.x/=ar;
OUT(TEX(uTex,p+.5));"""),
 ("ripple", "Ripple", CAT_WARP, None, [("Amount",0,.05,.01),("Frequency",5,80,30),("Speed",0,10,3)], """
vec2 p=vUv-.5; float r=length(p)+1e-4;
vec2 uv=vUv+p/r*sin(r*P(1)-uTime*P(2))*P(0)*(1.+uLow);
OUT(TEX(uTex,uv));"""),
 ("bulge", "Bulge / Pinch", CAT_WARP, None, [("Amount",-1,1,.5),("Radius",.1,1,.4)], """
vec2 p=vUv-.5; float ar=uRes.x/uRes.y; p.x*=ar; float r=length(p);
if(r<P(1)&&r>0.) p*=pow(r/P(1),P(0));
p.x/=ar; OUT(TEX(uTex,p+.5));"""),
]


GENS += [
 ("linescape", "Linescape", 0xB4F0FF, [("Lines",8,90,44),("Mountain",0,1,.75),("Peaks",0,1,.55),("Height",0,1.5,.8),("Speed",0,3,.4),("Audio",0,1,.5),("Hue",0,1,.55),("Grid",0,1,0),("Cam Height",0,1,.35),("Shape",0,2,0),("Turn",-1,1,0),("Bank",0,1,.5)], """
// Shape: 0 mountains → 1 pyramids → 2 buildings (in-between values blend). Turn curves the flight path left / right;
// Bank leans the camera into the turn and adds a gentle helicopter sway. Cam Height raises the camera over the land.
vec2 p=vUv-.5; float ar=uRes.x/uRes.y; p.x*=ar;
float trn=P(10); float roll=P(11)*(trn*.55+sin(uT*.45)*.06+sin(uT*.23)*.03);
p=rot(roll)*p;
float camH=.18+P(8)*1.1; float hz=.22-P(8)*.12;
float N=floor(P(0)); float dz=14./N; float sc=uT*P(4)*1.5; float fr=fract(sc);
float trav=sc*dz*.4; float kk=trn*.35; float head=kk*trav;
vec2 camP=abs(kk)<1e-4?vec2(0.,trav):vec2((1.-cos(head))/kk,sin(head)/kk);
float cs=cos(head), sn=sin(head);
float th=1.6/uRes.y*(1.+uBeat*.6); vec3 col=vec3(0.); float hit=0.; float prevY=-9.;
float wM=clamp(1.-P(9),0.,1.), wP=clamp(1.-abs(P(9)-1.),0.,1.), wB=clamp(P(9)-1.,0.,1.);
for(int i=0;i<96;i++){ if(float(i)>=N) break; float fi=float(i);
  float zw=.6+(fi+1.-fr)*dz*.4; float zr=zw-.6;
  float xw=p.x*zw;
  vec2 wq=camP+vec2(xw*cs+zr*sn,-xw*sn+zr*cs);
  float flat0=.05*sin(wq.x*2.3+wq.y*1.7)*sin(wq.x*.7-wq.y*.4);
  float hm=0.;
  if(wM>0.){
    vec2 q=wq*.35; float rr=0.; float amp=.55;
    for(int o2=0;o2<4;o2++){ float nn=vnoise(q); float kq=1.-abs(nn*2.-1.); rr+=amp*kq*kq; q=q*2.07+vec2(1.7,9.2); amp*=.5; }
    float pk=pow(clamp(rr,0.,1.),1.+P(2)*2.5)*1.8;
    float massif=fbm(vec2(wq.x*.08+3.,wq.y*.08-1.));
    hm+=wM*(pk*(.5+massif)+massif*.4)*2.4; }
  if(wP>0.){
    vec2 g=wq/1.1; vec2 id=floor(g); vec2 f=fract(g)-.5; float r=hash(id+7.3);
    float py=step(.45-P(2)*.35,r)*(.25+r*.9)*max(0.,1.-2.*max(abs(f.x),abs(f.y)))*1.3;
    hm+=wP*py; }
  if(wB>0.){
    vec2 g=wq/.55; vec2 id=floor(g); vec2 f=abs(fract(g)-.5); float r=hash(id+1.9);
    float fp=step(max(f.x,f.y),.34)*step(.3-P(2)*.25,r);
    hm+=wB*fp*(.12+r*r*(.7+P(2)*1.1)); }
  float valley=mix(1.,.15+smoothstep(0.,1.2,abs(xw)),.6);
  float h=mix(flat0,hm*valley,P(1))*P(3);
  float sx=clamp(abs(p.x)/(ar*.5),0.,1.);
  h+=SPECAT(sx*.6)*P(5)*.22*exp(-fi*.25);
  float yb=hz-camH/zw; float cy=yb+h*.4/zw;
  if(p.y<cy){
    float d=cy-p.y; float fade=exp(-fi*2.2/N);
    float ln=1.-smoothstep(th*.5,th*1.5,d);
    float gx=abs(fract(wq.x*1.6)-.5)/1.6; float gl=(1.-smoothstep(0.,th*zw*1.2,gx))*P(7)*step(prevY,p.y)*step(.5,fi);
    col=hsv2rgb(vec3(P(6)+fi*.004+h*.08,.55,1.))*(max(ln,gl*.7))*fade*(1.+uBeat*.4);
    hit=1.; break; }
  prevY=cy; }
if(hit<.5){ float sky=smoothstep(hz-.05,.5,p.y); col=hsv2rgb(vec3(P(6)+.6,.6,.12))*(1.-sky)*.6; }
OUT(vec4(col,1.));"""),
 ("polytunnel", "Polygon Tunnel", 0x7CF5D6, [("Sides",3,12,6),("Speed",0,4,1),("Twist",-2,2,.3),("Hue",0,1,.48),("Glow",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float a=atan2(p.y,p.x)+uT*P(2)*.3; float n=floor(P(0)); float seg=6.2831/n;
float pr=length(p)*cos(gmod(a,seg)-seg*.5)/cos(seg*.5);
float z=.25/max(pr,1e-3)+uT*P(1); float u=a/seg;
float ring=abs(fract(z)-.5); float edge=abs(fract(u)-.5);
float rl=1.-smoothstep(0.,.06,ring); float el=1.-smoothstep(0.,.05*n/6.,edge);
float g=max(rl,el)*(.4+P(4))+ (rl*el)*1.5 + P(4)*.15/(ring*8.+.2)*rl;
float fade=smoothstep(0.,.25,pr);
vec3 col=hsv2rgb(vec3(P(3)+floor(z)*.05+uLow*.1,.75,1.))*g*fade*(1.+uBeat*.6);
OUT(vec4(col,1.));"""),
 ("wormhole", "Wormhole", 0x9C7BFF, [("Speed",0,4,1),("Turbulence",0,1,.5),("Bend",0,1,.5),("Hue",0,1,.72)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
p+=vec2(sin(uT*.7),cos(uT*.5))*.12*P(2);
float r=length(p); float a=atan2(p.y,p.x);
float z=.3/max(r,1e-3)+uT*P(0);
float tw=abs(a)/3.1416+z*.08*P(2);
float n=fbm(vec2(tw*8.,z*1.5))*(.5+P(1)); float n2=fbm(vec2(tw*16.+n*2.,z*3.-uT));
float v=pow(n2,2.)*1.8+n*.4;
vec3 col=hsv2rgb(vec3(P(3)+n*.25+z*.01,.7,1.))*v*smoothstep(0.,.35,r)*(1.+uLow*.7);
col+=vec3(1.,.9,.8)*exp(-r*18.)*(.6+uBeat);
OUT(vec4(col,1.));"""),
 ("neonrings", "Neon Ring Tunnel", 0xFF4FA3, [("Spacing",.1,1,.35),("Speed",0,4,1.2),("Thickness",0,1,.4),("Hue",0,1,.92),("Wobble",0,1,.3)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=vec3(0.);
for(int i=0;i<24;i++){ float fi=float(i);
  float z=P(0)*(fi+1.)-gmod(uT*P(1)*P(0),P(0));
  if(z<.02) continue;
  vec2 c=vec2(sin(z*2.+uT)*.08,cos(z*1.7+uT*.8)*.08)*P(4)*z;
  float rr=.12/z; float d=abs(length(p-c)-rr);
  float w=(.002+P(2)*.01)/z;
  float lv=SPECAT(fract(fi*.137));
  col+=hsv2rgb(vec3(P(3)+fi*.03,.7,1.))*(w/(d+w*.3))*.5*exp(-z*.35)*(.7+lv*1.6+uBeat*.6); }
OUT(vec4(col,1.));"""),
 ("warpspeed", "Warp Speed", 0xE8F0FF, [("Density",.2,2,1),("Speed",0,6,2),("Streak",0,1,.6),("Hue",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p); float a=atan2(p.y,p.x);
vec3 col=vec3(0.);
for(int l=0;l<3;l++){ float fl=float(l);
  float cells=floor(60.*P(0)*(1.+fl*.6)); float ca=floor((a/6.2831+.5)*cells);
  float h=hash(vec2(ca,fl*7.1)); float sp=P(1)*(.4+h);
  float zz=fract(h*9.1-uT*sp*.25+fl*.33); float rad=pow(zz,2.)*1.2;
  float len=.02+P(2)*.25*zz*(1.+uLow);
  float da=abs(fract((a/6.2831+.5)*cells)-.5)/cells*6.2831*r;
  float on=step(rad-len,r)*step(r,rad)*(1.-smoothstep(0.,.004+zz*.004,da));
  col+=hsv2rgb(vec3(P(3)+h*.15,.35,1.))*on*zz*1.6; }
col+=hsv2rgb(vec3(P(3),.6,1.))*exp(-r*7.)*(.15+uBeat*.3);
OUT(vec4(col,1.));"""),
 ("datatunnel", "Data Tunnel", 0x52FF9A, [("Speed",0,4,1),("Cells",4,32,16),("Hue",0,1,.36),("Audio",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec2 q=abs(p); float m=max(q.x,q.y); float z=.25/max(m,1e-3)+uT*P(0);
float u=(q.x>q.y)? p.y/m : p.x/m; float side=(q.x>q.y)? (p.x>0.?0.:1.) : (p.y>0.?2.:3.);
vec2 g=vec2(u*P(1)*.5,z*2.); vec2 id=floor(g); vec2 f=fract(g);
float lit=step(.75-P(3)*SPECAT(fract(id.x/P(1)+.5))*.6,hash(id+side*13.+floor(uT*2.)*.0));
float cell=(1.-smoothstep(.38,.48,max(abs(f.x-.5),abs(f.y-.5))));
float grid=1.-smoothstep(0.,.06,min(f.x,f.y));
vec3 col=hsv2rgb(vec3(P(2)+side*.04,.75,1.))*(cell*lit*.9+grid*.25)*smoothstep(.02,.2,m)*(1.+uBeat*.4);
OUT(vec4(col,1.));"""),
]

CAT_TUN = "Processors · Tunnel"
FX += [
 ("ruttetra", "Scanline Relief", CAT_IMG, None, [("Lines",16,120,60),("Height",0,.5,.15),("Thickness",.5,4,1.2),("Colour",0,1,1)], """
float N=floor(P(0)); float sp=1./N; vec3 col=vec3(0.); float th=P(2)/uRes.y;
float j0=floor(vUv.y/sp);
for(int k=0;k<40;k++){ float j=j0-float(k); if(j<0.) break; float yb=(j+.5)*sp;
  if(yb+P(1)<vUv.y-sp) break;
  vec4 s=TEX(uTex,vec2(vUv.x,yb)); float lum=dot(s.rgb,vec3(.299,.587,.114));
  float y=yb+lum*P(1); float d=abs(vUv.y-y);
  if(d<th*1.5){ col=max(col,mix(vec3(lum),s.rgb,P(3))*(1.-smoothstep(th*.5,th*1.5,d))*1.3); } }
OUT(vec4(col,1.));"""),
 ("tunnelmap", "Tunnel Map", CAT_TUN, None, [("Speed",0,4,1),("Repeat",1,8,2),("Twist",-2,2,0),("Fog",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p); float a=atan2(p.y,p.x);
float u=a/6.2831*floor(P(1))+r*P(2); float v=.3/max(r,1e-3)+uT*P(0)*.5;
vec4 c=TEX(uTex,vec2(fract(u),fract(v)));
OUT(vec4(c.rgb*mix(1.,smoothstep(0.,.45,r),P(3)),1.));"""),
 ("droste", "Droste Zoom", CAT_TUN, None, [("Speed",0,2,.5),("Scale",1.5,6,3),("Spiral",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float lr=log(max(length(p),1e-4)); float a=atan2(p.y,p.x);
float ls=log(P(1)); float k=P(2)*ls/6.2831;
float t=gmod(lr-a*k-uT*P(0)*ls*.5,ls)-ls;
vec2 q=exp(t+ls*.0)*vec2(cos(a),sin(a))*2.;
q.x/=uRes.x/uRes.y; vec2 uv=q*.5+.5;
OUT(TEX(uTex,clamp(uv,vec2(0.),vec2(1.))));"""),
 ("vortex", "Vortex Tunnel", CAT_TUN, None, [("Swirl",-6,6,2),("Pull",0,2,.6),("Speed",0,4,1)], """
vec2 p=vUv-.5; float ar=uRes.x/uRes.y; p.x*=ar; float r=length(p);
float z=fract(uT*P(2)*.2); float k=pow(r,max(.2,1.-P(1)*.4))*(1.+z*.2);
float ang=P(0)*(1.-smoothstep(0.,.7,r))+uT*P(2)*.3*(1.-r);
vec2 q=rot(ang)*normalize(p+vec2(1e-5))*k*(1./(1.+P(1)*.5*(1.-r)));
q.x/=ar; OUT(TEX(uTex,q+.5)*vec4(vec3(smoothstep(0.,.08,r)),1.));"""),
 ("aberration", "Chromatic Aberration", CAT_IMG, None, [("Amount",0,.05,.008),("Radial",0,1,1),("Angle",0,360,0),("Fringe",0,1,.5)], """
vec2 d=vUv-.5; float an=P(2)*.0174533;
vec2 dir=mix(vec2(cos(an),sin(an)),d*2.,P(1)); vec2 sh=dir*P(0);
vec4 c=TEX(uTex,vUv);
float r=TEX(uTex,vUv+sh).r; float b=TEX(uTex,vUv-sh).b;
float rm=TEX(uTex,vUv+sh*.5).r, bm=TEX(uTex,vUv-sh*.5).b;
OUT(vec4(mix(r,(r+rm)*.5,P(3)),c.g,mix(b,(b+bm)*.5,P(3)),1.));"""),
]

# System shaders used by the engine itself (not listed in the library).
CAT_XFM = "Transform & Distort"   # a built-in category: Position sits with Smooth Transform
FX.append(("position", "Position", CAT_XFM, None, [("X",-1,1,0),("Y",-1,1,0),("Z",-1,1,0),("Orbit Size",0,3,0),("Yaw",-180,180,0),("Pitch",-90,90,0),("Bank",-180,180,0),
  ("Speed",0,2,0),("Motion",0,2,0),("Range",0,180,45),("Axis",0,2,0),("Tile",0,1,0)], """
// The picture as a plane in 3D: X / Y / Z move it (Z+ toward the camera), Yaw / Pitch / Bank rotate it.
// Orbit Size is the radius of the circle it rotates around (0 = turns in place; larger = swings around a pivot behind it).
// Motion animates one rotation (Axis: 0 yaw, 1 pitch, 2 bank): 0 off, 1 loop (keeps turning at Speed),
// 2 ping-pong (swings ±Range and back). Tile repeats the picture (mirrored) instead of showing black around it.
vec2 q=vUv-.5; float ar=uRes.x/uRes.y; q.x*=ar; float D=1.5;
float tri=1.-4.*abs(fract(uT*P(7)*.25)-.5);
float mv=P(8)<.5?0.:(P(8)<1.5?uT*P(7)*90.:P(9)*tri);
float yaw=RAD(P(4)+(P(10)<.5?mv:0.)); float pit=RAD(P(5)+((P(10)>=.5&&P(10)<1.5)?mv:0.)); float bk=RAD(P(6)+(P(10)>=1.5?mv:0.));
float orb=P(3);
vec3 c=vec3(P(0)*ar,P(1),P(2)>0.?-P(2)*D*.85:-P(2)*3.)+vec3(0.,0.,orb);
vec3 ro=vec3(0.,0.,-D)-c; vec3 rd=normalize(vec3(q,D));
ro.xz=rot(-yaw)*ro.xz; rd.xz=rot(-yaw)*rd.xz;
ro.yz=rot(-pit)*ro.yz; rd.yz=rot(-pit)*rd.yz;
ro.xy=rot(-bk)*ro.xy; rd.xy=rot(-bk)*rd.xy;
vec4 col=vec4(0.,0.,0.,1.);
if(abs(rd.z)>.00001){ float t=(-orb-ro.z)/rd.z;
  if(t>0.){ vec2 lp=(ro+rd*t).xy; vec2 uv=vec2(lp.x/ar,lp.y)+.5;
    if(P(11)>.5) uv=1.-abs(1.-fract(uv*.5)*2.);
    float inside=step(0.,uv.x)*step(uv.x,1.)*step(0.,uv.y)*step(uv.y,1.);
    col=TEX(uTex,clamp(uv,vec2(0.),vec2(1.)))*inside; col.a=1.; } }
OUT(col);"""))

FX.append(("scale", "Scale", CAT_XFM, None, [("Scale",0,4,1),("Width",.25,4,1),("Height",.25,4,1),("X",-1,1,0),("Y",-1,1,0),("Beat Pulse",0,1,0),("Tile",0,2,0)], """
// Grow or shrink the clip about its centre. Scale < 1 shrinks it (the area around it is transparent, so the layers
// below show through); Scale > 1 enlarges it. Width / Height stretch one axis, X / Y move it, Beat Pulse bumps
// the size on each beat. Tile: 0 off, 1 repeat, 2 mirror-repeat to fill the frame instead of leaving it empty.
float sc=max(P(0)*(1.+P(5)*uBeat*.35),.001);
vec2 sz=vec2(sc*P(1),sc*P(2));
vec2 uv=(vUv-.5-vec2(P(3),P(4))*.5)/sz+.5;
float tl=P(6);
if(tl>.5&&tl<1.5) uv=fract(uv);
if(tl>=1.5) uv=1.-abs(1.-fract(uv*.5)*2.);
float inside=step(0.,uv.x)*step(uv.x,1.)*step(0.,uv.y)*step(uv.y,1.);
vec4 col=TEX(uTex,clamp(uv,vec2(0.),vec2(1.)));
OUT(col*inside);"""))

SYS = [
 ("text", """
int md=int(uMode+.5);
vec2 p=vUv-.5; float s=max(P(0)*(1.+P(6)*uBeat*.15),.01);
if(md==5) s*=1.+P(5)*uBeat*.6;
p/=s; float ar=P(7); if(ar>1.) p.y*=ar; else p.x/=ar;
float tm=uT*P(4);
if(md==6){ float a=sin(tm*1.3)*P(5)*1.1; float dn=1.+p.y*sin(a)*1.8; p=vec2(p.x/dn,p.y/(dn*max(cos(a),.2))); }
if(md==1){ p.y+=sin(p.x*10.+tm*5.)*.04*P(5); p.x+=sin(p.y*7.+tm*3.)*.01*P(5); }
vec2 uv=p+.5;
if(md==3) uv.x=fract(uv.x+tm*.15);
float rs=0.;
if(md==2){ float row=floor(uv.y*24.); float g=hash(vec2(row,floor(tm*10.)));
  if(g>1.-P(5)*.5) uv.x+=(hash(vec2(row,floor(tm*10.)+1.))-.5)*.25*P(5);
  rs=P(5)*.012*(1.+uBeat*2.); }
float inb=step(0.,uv.x)*step(uv.x,1.)*step(0.,uv.y)*step(uv.y,1.);
vec4 t0=TEX(uTex,uv)*inb; float fill=t0.r; float ol=t0.g;
float fr=fill; float fb=fill;
if(rs>0.){ fr=TEX(uTex,uv+vec2(rs,0.)).r*inb; fb=TEX(uTex,uv-vec2(rs,0.)).r*inb; }
float gs=0.;
if(P(3)>.001){ for(int i=0;i<16;i++){ float fi=float(i); float rr=(i<8)?.008:.022; vec2 off=vec2(cos(fi*.785+.39*float(i/8)),sin(fi*.785+.39*float(i/8)))*rr*(1.+P(3)*1.5);
  vec4 sm=TEX(uTex,uv+off); gs+=max(sm.r,sm.g); } gs/=16.; }
vec3 c1=P(1)<0.?vec3(1.):hsv2rgb(vec3(P(1),.75,1.));
vec3 c2=P(2)<0.?c1:hsv2rgb(vec3(P(2),.75,1.));
vec3 fc=mix(c2,c1,clamp(uv.y,0.,1.));
vec3 oc=mix(vec3(1.),c2,.55)*1.15;
vec3 col=vec3(fc.r*fr,fc.g*fill,fc.b*fb)+oc*ol*(1.-fill*.5)+c1*gs*P(3)*1.8;
if(md==4) col*=mix(1.,step(.35,hash(vec2(floor(tm*14.),3.))),P(5));
if(md==7){ float rv=fract(tm*.25)*1.3; col*=smoothstep(rv,rv-.05,uv.x); }
col*=1.+P(6)*uBeat*.3;
OUT(vec4(col,1.));"""),
]

GENS += EXTRA
GENS += GENS_3D
GENS += GENS_NEON
FX += [(k, n, {"COL": CAT_COL, "IMG": CAT_IMG}[c], st, ps, body) for k, n, c, st, ps, body in FX_NEON_SPECS]
GENS += GENS_GLYPH2
FX += [(k, n, {"COL": CAT_COL, "IMG": CAT_IMG, "WARP": CAT_WARP}[c], None, ps, body) for k, n, c, ps, body in FX_GLYPH2_SPECS]
GENS += GENS_PSY
FX += [(k, n, {"COL": CAT_COL, "IMG": CAT_IMG, "WARP": CAT_WARP}[c], None, ps, body) for k, n, c, ps, body in FX_PSY_SPECS]
FX += [(k, n, CAT_DOME, None, ps, body) for k, n, ps, body in FX_DOME_SPECS]
assert len(GENS) == 90 and len(FX) == 54, (len(GENS), len(FX))
# Generator families (shown under their own heading in Sources); everything earlier is listed under "Generators".
GEN_CAT = {}
def add_family(cat, gens):
    for g in gens:
        GEN_CAT[g[0]] = cat
    GENS.extend(gens)
add_family(CAT_FACES, FACE_GENS)
add_family(CAT_ALIEN, ALIEN_HEAD_GENS + ALIEN_2D)
add_family(CAT_UFO, UFO_GENS)
add_family(CAT_WORLDS, WORLD_GENS)
add_family(CAT_GEO, GEO_GENS)
add_family(CAT_MESO, MESO_GENS + AZTEC_GENS)
add_family(CAT_GENERATE, GENERATE_GENS)
# Illustrated icon families (tools/gens_illus.py): each drawing in six switchable styles
add_family(CAT_NATURE, NATURE_GENS)
add_family(CAT_ROBOTS, ROBOT_GENS)
add_family(CAT_STUDIO, STUDIO_GENS)
add_family(CAT_EGYPT, EGYPT_GENS)
GEN_FAMILIES = [CAT_GENERATE, CAT_NATURE, CAT_ROBOTS, CAT_STUDIO, CAT_FACES, CAT_ALIEN, CAT_UFO, CAT_WORLDS, CAT_GEO, CAT_MESO, CAT_EGYPT]
FX += FX_SCIFI
SF_CATS = [CAT_SF_WIRE, CAT_SF_FUT, CAT_SF_ALIEN]

def pdefs_js(params):
    return "[" + ", ".join(f"['{n}', {a}, {b}, {d}]" for n, a, b, d in params) + "]"

def js_block():
    out = ["/* GENERATED:BEGIN — tools/shaderlib.py; do not edit by hand */"]
    out.append("Object.assign(GENS, {")
    for k, name, col, params, body in GENS:
        cat = f", cat: {json.dumps(GEN_CAT[k])}" if k in GEN_CAT else ""
        out.append(f"  {k}: {{ name: {json.dumps(name)}, color: '#{col:06X}'{cat}, params: {pdefs_js(params)}, glsl: `{body}` }},")
    out.append("});")
    out.append("Object.assign(FX, {")
    for k, name, cat, state, params, body in FX:
        st = f", state: '{state}'" if state else ""
        out.append(f"  {k}: {{ name: {json.dumps(name)}, cat: {json.dumps(cat)}{st}, params: {pdefs_js(params)}, glsl: `{body}` }},")
    out.append("});")
    out.append("const SYS_GLSL = {" + ", ".join(f"{k}: `{b}`" for k, b in SYS) + "};")
    out.append(f"const GEN_FAMILIES = {json.dumps(GEN_FAMILIES)};")
    out.append(f"FX_CATS.push({json.dumps(CAT_IMG)}, {json.dumps(CAT_COL)}, {json.dumps(CAT_WARP)}, {json.dumps(CAT_TUN)}, {json.dumps(CAT_DOME)}, ...{json.dumps(SF_CATS)});")
    out.append("/* GENERATED:END */")
    return "\n".join(out)

MSL_PRELUDE = r"""// GENERATED by tools/shaderlib.py — do not edit by hand.
// Extended generators and processors, written once in a portable dialect.
#include <metal_stdlib>
using namespace metal;

namespace vjgen {
struct VOut { float4 pos [[position]]; float2 uv; };
constexpr sampler smp(address::clamp_to_edge, filter::linear);
inline float4 S(texture2d<float> t, float2 uv) { return t.sample(smp, float2(uv.x, 1.0 - uv.y)); }
inline float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
inline float3 hsv2rgb(float3 c) {
    float3 p = abs(fract(c.xxx + float3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(float3(1.0), clamp(p - 1.0, float3(0.0), float3(1.0)), float3(c.y));
}
inline float3 rgb2hsv(float3 c) {
    float4 K = float4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    float4 p = mix(float4(c.bg, K.wz), float4(c.gb, K.xy), float4(step(c.b, c.g)));
    float4 q = mix(float4(p.xyw, c.r), float4(c.r, p.yzx), float4(step(p.x, c.r)));
    float d = q.x - min(q.w, q.y); float e = 1.0e-10;
    return float3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
inline float gmod(float x, float y) { return x - y * floor(x / y); }
inline float2 gmod(float2 x, float2 y) { return x - y * floor(x / y); }
inline float3 gmod(float3 x, float3 y) { return x - y * floor(x / y); }
inline float2x2 rot(float a) { return float2x2(float2(cos(a), -sin(a)), float2(sin(a), cos(a))); }
inline float vnoise(float2 p) {
    float2 i = floor(p), f = fract(p); float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash(i), b = hash(i + float2(1, 0)), c = hash(i + float2(0, 1)), d = hash(i + float2(1, 1));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
inline float fbm(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.03 + float2(17.1, 9.2); a *= 0.5; }
    return v;
}
inline float specAt(constant float *b, float x) { float f = clamp(x, 0.0, 1.0) * 63.0; int i = int(f); return mix(b[i], b[min(i + 1, 63)], fract(f)); }
inline float waveAt(constant float *b, float x) { float f = clamp(x, 0.0, 1.0) * 255.0; int i = int(f); return mix(b[i], b[min(i + 1, 255)], fract(f)); }
} // namespace vjgen
using namespace vjgen;

#define vec2 float2
#define vec3 float3
#define vec4 float4
#define mat2 float2x2
#define vUv in.uv
#define uRes float2(U[0], U[1])
#define uTime U[2]
#define uT U[3]
#define uPhase U[4]
#define uBeat U[5]
#define uLow U[6]
#define uMid U[7]
#define uHigh U[8]
#define uLevel U[9]
#define P(i) U[13 + (i)]
#define uMode U[12]
#define TEX(t, uv) S(t, uv)
#define SPECAT(x) specAt(SPECBUF, x)
#define WAVEAT(x) waveAt(WAVEBUF, x)
#define OUT(x) return (x)
#define RAD(x) ((x) * 0.017453292)
#define GEN_ARGS VOut in [[stage_in]], constant float *U [[buffer(0)]], constant float *SPECBUF [[buffer(1)]], constant float *WAVEBUF [[buffer(2)]]
#define FX_ARGS VOut in [[stage_in]], constant float *U [[buffer(0)]], texture2d<float> uTex [[texture(0)]]
"""

def msl():
    out = [MSL_PRELUDE]
    for k, name, col, params, body in GENS:
        out.append(f"// {name}\nfragment float4 gen_{k}(GEN_ARGS) {{{body}\n}}\n")
    for k, body in SYS:
        out.append(f"// system: {k}\nfragment float4 vj_{k}(FX_ARGS) {{{body}\n}}\n")
    for k, name, cat, state, params, body in FX:
        extra = ", texture2d<float> uPrev [[texture(1)]]" if state == "prev" else ""
        out.append(f"// {name}\nfragment float4 fx_{k}(FX_ARGS{extra}) {{{body}\n}}\n")
    return "\n".join(out)

def swift():
    def pd(params):
        return "[" + ", ".join(f'.init("{n}", {float(a)}, {float(b)}, {float(d)})' for n, a, b, d in params) + "]"
    out = ["// GENERATED by tools/shaderlib.py — do not edit by hand.", "", "extension Library {"]
    out.append("    static let generatedGens: [GenDef] = [")
    for k, name, col, params, body in GENS:
        cat = f', category: {json.dumps(GEN_CAT[k])}' if k in GEN_CAT else ""
        out.append(f'        GenDef(key: "{k}", name: {json.dumps(name)}, color: 0x{col:06X}, params: {pd(params)}{cat}),')
    out.append("    ]")
    out.append(f'    static let generatedGenFamilies = {json.dumps(GEN_FAMILIES)}')
    out.append(f'    static let generatedCategories = ["{CAT_IMG}", "{CAT_COL}", "{CAT_WARP}", "{CAT_TUN}", "{CAT_DOME}"] + {json.dumps(SF_CATS)}')
    out.append("    static let generatedEffects: [FXDef] = [")
    for k, name, cat, state, params, body in FX:
        st = ".previousFrame" if state == "prev" else ".none"
        out.append(f'        FXDef(key: "{k}", name: "{name}", category: "{cat}", state: {st}, params: {pd(params)}),')
    out.append("    ]")
    out.append("}")
    return "\n".join(out) + "\n"

def main():
    web = os.path.join(ROOT, "web/vecta-vj.html")
    s = open(web).read()
    block = js_block()
    if "/* GENERATED:BEGIN" in s:
        s = re.sub(r"/\* GENERATED:BEGIN.*?/\* GENERATED:END \*/", lambda m: block, s, flags=re.S)
    else:
        anchor = "const FX_CATS = ['Transform & Distort', 'Stylize & Glitch', 'Generative & Composite'];"
        assert anchor in s
        s = s.replace(anchor, anchor + "\n" + block)
    open(web, "w").write(s)
    open(os.path.join(ROOT, "native/Shared/Engine/Shaders.generated.metal"), "w").write(msl())
    open(os.path.join(ROOT, "native/Shared/Model/Library.generated.swift"), "w").write(swift_unicode(swift()))
    print(f"generated {len(GENS)} generators, {len(FX)} processors")

if __name__ == "__main__":
    main()
