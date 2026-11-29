"""Fifth pack: more neon glyph worlds. Original shaders built from generic motifs (symmetry totems, an eye,
bulb arches, branching coral, circuit boards, liquid chrome, comet streaks, floating stepped crosses) plus four
effects (Star Glints, Liquid Chrome, Grid Warp, Luma Bokeh). Same portable dialect as tools/shaderlib.py.
"""
from gens_3d import _norm_loop

# ================================================================ Glyph Totem (2D, mirror-symmetric stacked bands)
TOTEM = ("glyphtotem", "Glyph Totem", 0x8A6BFF,
 [("Speed",0,2,.25),("Rows",6,40,18),("Width",.1,1,.6),("Glow",0,2,1),("Hue",0,1,.66),("Spread",0,1,.4),
  ("Accents",0,1,.3),("Detail",2,16,7),("Audio",0,1,.5),("Mirror",0,1,1)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float x=P(9)>.5?abs(uv.x):uv.x+.5*uRes.x/uRes.y;
float yy=uv.y+uT*P(0)*.3; float rs=P(1); float r=floor(yy*rs); float f=fract(yy*rs);
float hr=hash(vec2(r,1.)); float hr2=hash(vec2(r,7.)); float hr3=hash(vec2(r,13.));
float kd=floor(hr*6.); float fq=P(7)*(.6+hr2*.8); float wd=P(2)*(.25+.75*hr3)*(.8+uLow*P(8)*.3);
float tri=abs(fract(x*fq)-.5)*2.;
float v=0.;
v=kd<.5?1.-smoothstep(.06,.13,abs(f-.15-tri*.7)):v;
vec2 dq=vec2(fract(x*fq)-.5,f-.5); float dm=abs(dq.x)+abs(dq.y);
v=kd>.5&&kd<1.5?max(1.-smoothstep(.02,.06,abs(dm-.38)),step(dm,.14)):v;
float rg=length(vec2((fract(x*fq*.5)-.5)*2.,(f-.5)*2.));
v=kd>1.5&&kd<2.5?(1.-smoothstep(.06,.14,abs(fract(rg*2.5)-.5)))*step(rg,1.):v;
float st=floor(fract(x*fq*.5)*4.)/4.;
v=kd>2.5&&kd<3.5?1.-smoothstep(.06,.12,abs(f-.15-st*.7)):v;
v=kd>3.5&&kd<4.5?1.-smoothstep(.05,.12,abs(fract(f*2.+tri*1.2)-.5)):v;
vec2 pq=vec2((fract(x*fq*.5)-.5)*2.,f); float pd=length(vec2(pq.x,(pq.y-.72)*.5))-.16*(1.+SPECAT(hr2)*P(8)*.4);
float stm=(1.-smoothstep(.03,.07,abs(pq.x)))*step(.12,pq.y)*step(pq.y,.7);
v=kd>4.5?max(smoothstep(.02,-.02,pd),stm*.5):v;
float mask=step(x,wd*(P(9)>.5?1.:2.*uRes.x/uRes.y));
float warm=step(1.-P(6),hr3);
vec3 c=warm>.5?hsv2rgb(vec3(.02+hr2*.12,.85,1.)):hsv2rgb(vec3(P(4)+hr2*P(5)*.4-.1*P(5),.75,1.));
c=kd>4.5?hsv2rgb(vec3(hr2*.9,.75,1.))+vec3(.6)*smoothstep(.0,-.12,length(pq-vec2(-.05,.78))-.0):c;
float br=v*mask*P(3)*(.6+SPECAT(hr)*P(8)*1.4+uBeat*P(8)*.3);
vec3 col=c*br+hsv2rgb(vec3(P(4)+.05,.8,.03));
col+=hsv2rgb(vec3(P(4)+.1,.6,1.))*exp(-abs(uv.x)*40.)*.25*P(3)*step(.5,P(9))*(.5+.5*sin(yy*30.-uT*3.));
OUT(vec4(col,1.));""")

# ================================================================ Third Eye (2D)
EYE = ("thirdeye", "Third Eye", 0xFF5A2B,
 [("Size",.3,1.5,.8),("Blink",0,1,.3),("Look",0,1,.5),("Iris Hue",0,1,.05),("Frame Hue",0,1,.62),("Flames",0,1,.7),
  ("Frames",0,1,.6),("Glow",0,2,1),("Spin",0,1,.2),("Audio",0,1,.5)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec2 p=uv/P(0);
float bt=uT*(.3+P(1)*1.2); float bl=P(1)>.001?smoothstep(.0,.06,abs(fract(bt)-.5)-.42):1.; bl=1.-(1.-bl)*.95;
float R=.42; float cy=.27*bl+.0001;
float eye=max(length(p-vec2(0.,-R+cy))-R,length(p-vec2(0.,R-cy))-R);
vec2 lk=vec2(sin(uT*.7)*.09,cos(uT*.53)*.04)*P(2);
float ir=length(p-lk); float pr=.07*(1.+uBeat*P(9)*.5+uLow*P(9)*.3);
vec3 irc=hsv2rgb(vec3(P(3)+ir*.6-uT*.05,.9,1.))*(.6+.4*sin(ir*80.-uT*3.));
irc=ir<.2?irc:vec3(1.,.97,.92)*(.8+.2*smoothstep(.0,-.1,eye));
irc=ir<pr?vec3(0.):irc;
irc+=vec3(1.)*smoothstep(.025,0.,length(p-lk-vec2(.045,.045)))*.9;
float ins=smoothstep(.006,-.006,eye);
vec3 col=irc*ins;
float lid=1.-smoothstep(.0,.02,abs(eye)); vec3 lc=hsv2rgb(vec3(P(3)+.08,.9,1.));
col+=lc*lid*1.3;
float ang=atan2(p.y,p.x); float fl=0.;
float nf=13.; float fa=(floor((ang/3.1416*.5+.5)*nf)+.5)/nf*6.2831-3.1416; vec2 fd=vec2(cos(fa),sin(fa));
vec2 fq=vec2(dot(p,vec2(-fd.y,fd.x)),dot(p,fd)-.45-abs(cos(fa))*.0);
fq.x+=sin(fq.y*14.-uT*5.+fa*3.)*.02;
float tl=.22*(1.+SPECAT(fract(fa))*P(9)*.8); float ty=clamp(fq.y/tl,0.,1.);
float fw=.035*pow(1.-ty,1.2)*step(0.,fq.y)+.035*step(fq.y,0.)*step(-.03,fq.y);
fl=(1.-smoothstep(fw-.006,fw+.006,abs(fq.x)))*step(fq.y,tl)*step(-.03,fq.y)*step(.0,fd.y+.25);
vec3 flc=vec3(1.,1.-ty*.75,.3-ty*.3);
col+=flc*fl*P(5)*(1.-ins);
vec2 fp=rot(uT*P(8)*.3)*p; float sq=max(abs(fp.x),abs(fp.y)); float ring=fract(sq*7.-uT*.2);
float fr=(1.-smoothstep(.06,.14,abs(ring-.5)))*step(.62,sq)*P(6);
col+=hsv2rgb(vec3(P(4)+floor(sq*7.)*.04,.8,1.))*fr*(1.-fl)*.8;
col+=lc*exp(-max(eye,0.)*12.)*.25*P(7);
col*=P(7)*.5+.5;
OUT(vec4(col,1.));""")

# ================================================================ Lantern Arch (2D fan of bulbs on stems)
ARCH = ("lanternarch", "Lantern Arch", 0xFFE14D,
 [("Stems",3,24,11),("Spread",.3,3,2.2),("Height",.3,1.2,.75),("Curl",-1,1,.3),("Bulb",.3,2,1),("Hue",0,1,.6),
  ("Stem Hue",0,1,.12),("Sway",0,1,.5),("Audio",0,1,.5),("Glow",0,2,1),("Rings",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec2 base=vec2(0.,-.55);
vec3 col=hsv2rgb(vec3(P(5)+.05,.8,.025));
float n=floor(P(0));
for(int i=0;i<24;i++){ if(float(i)>=n) break; float fi=float(i); float hi=hash(vec2(fi,2.));
  float a=(n>1.?fi/(n-1.)-.5:0.)*P(1)+sin(uT*1.1+fi*.7)*.08*P(7);
  vec2 dr=vec2(sin(a),cos(a)); vec2 pp=vec2(dr.y,-dr.x);
  float H=P(2)*(.85+.3*hi)*(1.+SPECAT(fi/max(n,1.))*P(8)*.35);
  vec2 q=uv-base; float s=clamp(dot(q,dr)/H,0.,1.);
  vec2 cp=dr*s*H+pp*P(3)*s*s*H*.5*sign(a+.0001);
  float dw=length(q-cp); float sw=.008*(1.-s*.5);
  vec3 sc=hsv2rgb(vec3(P(6)-s*.1,.9,1.))*(.5+.5*s);
  col+=sc*(1.-smoothstep(sw,sw+.004,dw))*1.2;
  col+=sc*exp(-dw*60.)*.15*P(9);
  vec2 tip=dr*H+pp*P(3)*H*.5*sign(a+.0001);
  float br=.035*P(4)*(1.+uBeat*P(8)*.3); float db=length(uv-base-tip);
  vec3 bc=hsv2rgb(vec3(P(5)+hi*.15,.6,1.));
  col+=vec3(1.)*(1.-smoothstep(br*.6,br,db));
  col+=bc*(1.-smoothstep(br,br*1.25,db))*step(br*.6,db)*1.2;
  col+=bc*exp(-max(db-br,0.)*25.)*.25*P(9); }
float rr=length(uv-base-vec2(0.,.2)); float ring=(1.-smoothstep(.05,.12,abs(fract(rr*14.-uT*.6)-.5)))*step(rr,.16)*P(10);
col+=hsv2rgb(vec3(P(5)+floor(rr*14.)*.12,.8,1.))*ring;
OUT(vec4(col,1.));""")

# ================================================================ Neon Coral (2D branching tendrils, IFS fold)
CORAL = ("neoncoral", "Neon Coral", 0x3DFFE0,
 [("Corals",1,8,4),("Angle",.1,1,.45),("Levels",2,8,6),("Sway",0,1,.5),("Thickness",.3,2,1),("Hue",0,1,.48),
  ("Tip Hue",0,1,.1),("Glow",0,2,1),("Audio",0,1,.5),("Depth",0,1,.5)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=hsv2rgb(vec3(P(5)+.1,.8,.02));
float nc=floor(P(0)); float ar=uRes.x/uRes.y; float cw=ar/nc;
for(int c=0;c<8;c++){ if(float(c)>=nc) break; float fc=float(c); float hc=hash(vec2(fc,4.));
  float dep=.55+.45*hash(vec2(fc,9.)); dep=1.-(1.-dep)*P(9);
  vec2 q=(uv-vec2(-ar*.5+cw*(fc+.5)+(hc-.5)*cw*.4,-.5))/(dep*.9);
  float L=.22; float sc=1.; float d=1e3; float tipd=1e3; float lv=floor(P(2));
  for(int k=0;k<8;k++){ if(float(k)>=lv) break; float fk=float(k);
    float ds=length(q-vec2(0.,clamp(q.y,0.,L)))/sc; d=min(d,ds-.007*P(4)*(1.-fk/lv*.6));
    q.y-=L; q.x=abs(q.x);
    float an=P(1)*(.8+.4*hash(vec2(fc,fk)))+sin(uT*.9+fk+fc*2.)*.12*P(3)+uLow*P(8)*.1;
    q=rot(-an)*q; q*=1.35; sc*=1.35; }
  tipd=length(q)/sc;
  float blur=(1.-dep)*.02+.002;
  vec3 cc=hsv2rgb(vec3(P(5)+hc*.15,.75,1.))*dep;
  col+=cc*(1.-smoothstep(.004,.004+blur,d))*1.1+cc*exp(-max(d,0.)/(.02+blur))*.12*P(7);
  vec3 tc=hsv2rgb(vec3(P(6)+hc*.1,.8,1.));
  float tr=.008*(1.+uBeat*P(8)*.8);
  col+=(vec3(1.)*.6+tc)*(1.-smoothstep(tr,tr+blur,tipd))*dep+tc*exp(-max(tipd,0.)*120.)*.4*P(7); }
OUT(vec4(col,1.));""")

# ================================================================ Circuit Flight 3D
_CIRC_SDF = """  float cs=3.; vec2 cc=floor(p.xz/cs); vec2 lc=p.xz-(cc+vec2(.5))*cs; float hc=hash(cc+vec2(3.,1.));
  float on=step(1.-P(1),hc); float cw=cs*(.18+.2*hash(cc+vec2(9.,2.))); float cl=cs*(.18+.22*hash(cc+vec2(5.,7.)));
  float ch=(.12+.35*hash(cc+vec2(2.,8.)))*P(2)*(1.+SPECAT(hc)*P(11)*1.2);
  float gy=P(5)*.4*sin(p.x*.18+uT*.5)*cos(p.z*.14-uT*.3);
  vec3 bq=vec3(abs(lc.x)-cw,abs(p.y-gy-ch*.5)-ch*.5,abs(lc.y)-cl);
  float db=length(max(bq,vec3(0.)))+min(max(bq.x,max(bq.y,bq.z)),0.);
  db=on>.5?db:1e3;
  float dg=(p.y-gy)*.85;
  mt=dg<db?0.:1.;
  d=min(db,dg); d=min(d,(cs*.5-max(abs(lc.x),abs(lc.y)))+.06);
"""
CIRCUIT = ("circuitflight", "Circuit Flight 3D", 0x3DFF8E,
 [("Speed",0,3,.7),("Chips",0,1,.45),("Height",.2,2,1),("Traces",0,1,.7),("Pulse",0,3,1),("Warp",0,1,.3),
  ("Colour",0,2,0),("Hue",0,1,.42),("Cam Height",0,1,.5),("Turn",-1,1,.2),("Mesh",0,1,.3),("Audio",0,1,.5)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float z0=uT*P(0)*2.5; vec3 ro=vec3(sin(z0*.03)*6.*P(9),1.+P(8)*4.,z0); vec3 rd=normalize(vec3(uv,1.2));
rd.yz=rot(-.35-P(8)*.45)*rd.yz; rd.xz=rot(-cos(z0*.03)*.18*P(9)*6.)*rd.xz;
float t=0.; float hit=0.; float mtl=0.;
for(int i=0;i<120;i++){ vec3 p=ro+rd*t; float d=0.; float mt=0.;
""" + _CIRC_SDF + """
  if(d<.002){ hit=1.; mtl=mt; break; } t+=d*.85; if(t>60.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_CIRC_SDF) + """
float md=floor(P(6)+.5);
vec3 wc=md<.5?hsv2rgb(vec3(P(7),.7,1.)):(md<1.5?vec3(.9):hsv2rgb(vec3(P(7)+hp.x*.03+hp.z*.02+uT*.05,.75,1.)));
float gs=.5; vec2 gc=floor(hp.xz/gs); vec2 gf=fract(hp.xz/gs)-.5; float hg=hash(gc);
float hz=step(.5,hg); float tr=step(1.-P(3),hash(gc+vec2(11.,4.)));
float lnx=1.-smoothstep(.03,.07,abs(gf.y)); float lnz=1.-smoothstep(.03,.07,abs(gf.x));
float line=(hz>.5?lnx:lnz)*tr;
float pad=(1.-smoothstep(.11,.15,length(gf)))*step(.82,hash(gc+vec2(1.,1.)));
float padr=(1.-smoothstep(.02,.05,abs(length(gf)-.17)))*step(.82,hash(gc+vec2(1.,1.)));
float pl=fract((hz>.5?hp.x:hp.z)*.25-uT*P(4)*.5+hg); float pulse=smoothstep(.85,1.,pl)*line;
vec2 mf=abs(fract(hp.xz*2.)-.5); float mesh=(1.-smoothstep(0.,.04+t*.002,min(mf.x,mf.y)))*P(10);
vec3 gcol=wc*(line*.55+pad*.8+padr*.9+pulse*1.8+mesh*.25)+wc*.02;
vec3 an=abs(nrm); vec2 fc=an.y>.5?vec2(hp.xz):(an.x>.5?vec2(hp.zy):vec2(hp.xy));
vec2 fe=abs(fract(fc*4.)-.5); float fl=1.-smoothstep(0.,.05+t*.002,min(fe.x,fe.y));
vec2 cc2=floor(hp.xz/3.); vec2 lc2=hp.xz-(cc2+vec2(.5))*3.;
float topr=(1.-smoothstep(.02,.05,abs(max(abs(lc2.x),abs(lc2.y))*.0+length(lc2)-.25)))*step(.6,an.y);
float pins=step(.6,fract(fc.x*6.))*step(hp.y,.12+P(5)*.4)*(1.-an.y);
vec3 ccol=wc*(.06+fl*.5+topr*1.2+pins*.6)*(1.+uBeat*.3);
vec3 col=mtl<.5?gcol:ccol;
float fog=exp(-t*.045);
col=hit>.5?col*fog:vec3(0.);
OUT(vec4(col,1.));""")

# ================================================================ Chrome Flow (2D liquid chrome)
CHROME = ("chromeflow", "Chrome Flow", 0xC9D6FF,
 [("Speed",0,2,.4),("Scale",.5,6,2),("Warp",0,3,1.4),("Bands",1,8,3),("Tint Hue",0,1,.6),("Tint",0,1,.6),
  ("Iridescence",0,1,.3),("Audio",0,1,.5)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(1); float tt=uT*P(0)*.3;
vec3 hv=vec3(0.);
for(int e=0;e<3;e++){ vec2 q=uv+(e==1?vec2(.03,0.):(e==2?vec2(0.,.03):vec2(0.)));
  q+=vec2(sin(q.y*1.5+tt),cos(q.x*1.3-tt))*.5*P(2); q+=vec2(sin(q.y*2.1-tt*.7),cos(q.x*1.9+tt*.5))*.3*P(2);
  float h=(sin(q.x*1.2)+sin(q.y*1.4)+sin((q.x+q.y)*.9+tt))/3.*(1.+uLow*P(7)*.4);
  hv=e==0?vec3(h,hv.y,hv.z):(e==1?vec3(hv.x,h,hv.z):vec3(hv.x,hv.y,h)); }
vec3 nr=normalize(vec3(-(hv.y-hv.x)/.03*.7,-(hv.z-hv.x)/.03*.7,1.));
vec3 rf=reflect(vec3(0.,0.,-1.),nr);
float ev=rf.y*.5+.5; float bands=fract(ev*P(3)+hv.x*.5);
vec3 env=vec3(.03)+vec3(.95)*smoothstep(.45,.5,bands)*(1.-smoothstep(.85,.9,bands))+vec3(.3)*smoothstep(.0,.3,bands)*(1.-smoothstep(.3,.45,bands));
vec3 tint=hsv2rgb(vec3(P(4)+rf.x*.1,.8,1.));
env=env+(env*tint-env)*P(5);
vec3 film=vec3(.5)+vec3(.5)*cos(6.2831*(vec3(hv.x*3.+rf.x+uT*.05)+vec3(0.,.33,.67)));
env=env+(env*film*1.6-env)*P(6);
env+=vec3(1.)*pow(max(dot(nr,normalize(vec3(-.3,.5,.8))),0.),60.)*.8;
OUT(vec4(env*(1.+uBeat*P(7)*.15),1.));""")

# ================================================================ Comet Rain (2D falling light streaks)
COMET = ("cometrain", "Comet Rain", 0x5FB8FF,
 [("Count",4,40,18),("Speed",0,3,1),("Length",.05,1,.4),("Head",.3,2,1),("Hue",0,1,.58),("Spread",0,1,.6),
  ("Angle",-90,90,0),("Glow",0,2,1),("Audio",0,1,.5),("Orbs",0,1,.5)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); uv=rot(RAD(P(6)))*uv; vec3 col=hsv2rgb(vec3(P(4)+.1,.8,.02));
float n=floor(P(0)); float ar=uRes.x/uRes.y*1.4;
for(int i=0;i<40;i++){ if(float(i)>=n) break; float fi=float(i); float h=hash(vec2(fi,3.)); float h2=hash(vec2(fi,8.));
  float x=(h-.5)*ar; float sp=P(1)*(.3+h2*.9)*(1.+uLow*P(8)*.5);
  float y=.7-fract(uT*sp*.25+h2*7.)*1.5; float L=P(2)*(.5+h)*.8;
  float dx=abs(uv.x-x); float ty=uv.y-y;
  float tail=step(0.,ty)*step(ty,L)*(1.-ty/L);
  float w=.005+.005*h2;
  vec3 c=hsv2rgb(vec3(P(4)+(h-.5)*P(5)*.6+ty*.3,.8,1.));
  col+=c*pow(tail,1.5)*(1.-smoothstep(w,w*2.5,dx))*1.8*P(7)+c*pow(tail,2.)*exp(-dx*90.)*.35*P(7);
  float hd=length(vec2(dx,ty))-.012*P(3)*(1.+uBeat*P(8)*.4);
  col+=vec3(1.)*(1.-smoothstep(0.,.004,hd))+c*exp(-max(hd,0.)*60.)*.5*P(7);
  vec2 op=vec2(uv.x-((h2-.5)*ar),uv.y-(fract(h*5.+uT*.02)-.5)*1.2);
  float ob=step(1.-P(9),hash(vec2(fi,12.)));
  col+=hsv2rgb(vec3(P(4)+h*.5,.7,1.))*(1.-smoothstep(.015,.03,length(op)))*ob*.7; }
OUT(vec4(col,1.));""")

# ================================================================ Chakana Float 3D (floating stepped-cross slabs)
_FLOAT_SDF = """  float sp=P(1); vec3 ci=floor(p/sp+vec3(.5)); vec3 lp=vec3(gmod(p.x+sp*.5,sp)-sp*.5,gmod(p.y+sp*.5,sp)-sp*.5,gmod(p.z+sp*.5,sp)-sp*.5);
  float hc=hash(ci.xy+ci.z*3.17); float on=step(.35,hc);
  float an=uT*P(3)*(.4+hc)+hc*6.28; lp.xy=rot(an)*lp.xy; lp.yz=rot(an*.6+hc*3.)*lp.yz;
  lp+=vec3(sin(uT*.5+hc*9.),cos(uT*.4+hc*7.),0.)*sp*.08;
  float s=P(2)*sp*.3*(1.+SPECAT(hc)*P(8)*.5); vec2 a2=abs(lp.xz);
  float k0=max(a2.x-s,a2.y-s*.34); float k1=max(a2.x-s*.67,a2.y-s*.67); float k2=max(a2.x-s*.34,a2.y-s);
  float d2=min(k0,min(k1,k2));
  vec2 w=vec2(d2,abs(lp.y)-s*.12); float ds=min(max(w.x,w.y),0.)+length(max(w,vec2(0.)));
  d=on>.5?ds:sp*.4; mt=hc; cd=d2/max(s,.001);
  d=min(d,sp*.45);
"""
FLOAT = ("chakanafloat", "Chakana Float 3D", 0x4D8BFF,
 [("Speed",0,3,1),("Spacing",1.5,5,2.6),("Size",.4,1.4,1),("Spin",0,2,.5),("Lines",2,16,6),("Hue",0,1,.6),
  ("Spread",0,1,.5),("Fog",0,1,.5),("Audio",0,1,.5),("Glow",0,2,1)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 ro=vec3(sin(uT*.1)*.5,cos(uT*.13)*.5,uT*P(0)*1.5); vec3 rd=normalize(vec3(uv,1.2)); rd.xy=rot(uT*.05)*rd.xy;
float t=0.; float hit=0.; float mtl=0.; float hcd=0.;
for(int i=0;i<110;i++){ vec3 p=ro+rd*t; float d=0.; float mt=0.; float cd=0.;
""" + _FLOAT_SDF + """
  if(d<.002){ hit=1.; mtl=mt; hcd=cd; break; } t+=d*.8; if(t>40.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_FLOAT_SDF, "float cd=0.;") + """
float pal=P(5)-mtl*P(6)*.25; float bnd=abs(fract(-hcd*P(4))-.5)*2.; float ln=smoothstep(.6,.9,bnd);
vec3 nc=hsv2rgb(vec3(pal+floor(-hcd*P(4))*P(6)*.07,.85,1.));
float face=step(hcd,-.04);
vec3 col=face>.5?nc*ln*(.9+P(9)*.8)+hsv2rgb(vec3(pal,.8,.1)):hsv2rgb(vec3(pal+.1,.8,.45))*(.4+.6*max(dot(nrm,normalize(vec3(.3,.8,-.4))),0.))+nc*.6;
col*=1.+uBeat*.3;
float fog=exp(-t*(.03+P(7)*.12));
vec3 bg=hsv2rgb(vec3(P(5)+.05,.8,.03));
col=hit>.5?bg+(col-bg)*fog:bg;
OUT(vec4(col,1.));""")


# ================================================================ Iso Mosaic (2D isometric neon board, mirror-symmetric)
MOSAIC = ("isomosaic", "Iso Mosaic", 0x2D6BFF,
 [("Speed",0,2,.3),("Scale",2,14,4),("Mirror",0,1,1),("Outlines",0,1,.6),("Glyphs",0,1,.6),("Pins",0,1,.5),
  ("Rings",0,1,.4),("Tendrils",0,24,12),("Hue",0,1,.62),("Spread",0,1,.6),("Audio",0,1,.5),("Sparks",0,1,.4)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec2 sp=uv; sp.x=P(2)>.5?abs(sp.x):sp.x;
vec2 b=sp*P(1); b.y+=uT*P(0);
vec2 iv=vec2(b.y*2.+b.x,b.y*2.-b.x); vec2 cl=floor(iv); vec2 f=fract(iv)-.5;
vec2 ls=vec2((f.x-f.y)*.5,(f.x+f.y)*.25);
float h1=hash(cl); float h2=hash(cl+vec2(3.1,7.7)); float h3=hash(cl+vec2(9.4,1.3)); float kd=floor(h1*7.);
float on=step(1.-P(4),h2);
float dd=max(abs(f.x),abs(f.y));
vec3 col=vec3(.035+.03*h3,.04+.03*h3,.06+.04*h3)*(1.-smoothstep(.44,.5,dd)*.6);
col+=vec3(.42,.45,.55)*(1.-smoothstep(.0,.025,abs(dd-.43)))*P(3)*(kd>5.5?1.:.55);
col+=vec3(.3,.32,.4)*(1.-smoothstep(.0,.02,abs(dd-.3)))*P(3)*step(5.5,kd);
vec3 gc=hsv2rgb(vec3(P(8)+(h3-.5)*P(9)*.35,.85,1.)); float pul=1.+SPECAT(h1)*P(10)*1.2+uBeat*P(10)*.3;
vec2 a2=abs(f);
float k0=max(a2.x-.38,a2.y-.13); float k1=max(a2.x-.25,a2.y-.25); float k2=max(a2.x-.13,a2.y-.38); float chk=min(k0,min(k1,k2));
float chl=smoothstep(.55,.9,abs(fract(-chk*10.)-.5)*2.)*step(chk,0.);
float zz=1.-smoothstep(.03,.07,abs(f.y-(abs(fract(f.x*3.)-.5)-.25)*.8));
zz*=step(abs(f.x),.4);
float chev=(1.-smoothstep(.04,.08,abs(fract((f.x+f.y)*3.+abs(f.x-f.y)*2.)-.5)-.3))*step(dd,.36);
float dots=(1.-smoothstep(.04,.07,length(fract(f*4.+.5)-.5)))*step(dd,.38);
float g=0.;
g=kd<.5?chl:g; g=kd>.5&&kd<1.5?zz:g; g=kd>3.5&&kd<4.5?chev:g; g=kd>4.5&&kd<5.5?dots*.5:g;
col+=gc*g*on*pul*1.3;
float rr=length(ls); float rg=(1.-smoothstep(.15,.3,abs(fract(rr*28.-uT*.8)-.5)*2.-.4))*step(rr,.16);
vec3 rc=hsv2rgb(vec3(floor(rr*28.)*.23+h2,.85,1.));
col+=rc*rg*step(1.5,kd)*step(kd,2.5)*step(1.-P(6),h2)*pul;
for(int k=0;k<3;k++){ float fk=float(k)-1.; vec2 bp=vec2(fk*.12,-.02+fk*.03); float ph=.08+.07*hash(cl+vec2(fk,5.));
  float bob=sin(uT*2.+h1*9.+fk)*.008*P(10);
  float stem=(1.-smoothstep(.003,.007,abs(ls.x-bp.x)))*step(bp.y,ls.y)*step(ls.y,bp.y+ph);
  vec2 bc=vec2(bp.x,bp.y+ph+.025+bob); float bd=length(ls-bc)-.028*(1.+SPECAT(h3)*P(10)*.4);
  vec3 bcol=hsv2rgb(vec3(fract(h3*3.+fk*.37),.8,1.));
  bcol=bcol+vec3(.9)*smoothstep(.02,0.,length(ls-bc-vec2(-.008,.01)));
  float pin=step(2.5,kd)*step(kd,3.5)*step(1.-P(5),h2);
  col=col+(vec3(.35)*stem*(1.-step(bd,0.)))*pin;
  col=bd<0.&&pin>.5?bcol:col; col+=bcol*exp(-max(bd,0.)*80.)*.2*pin; }
float sx=min(abs(ls.x-ls.y*2.),abs(ls.x+ls.y*2.)); float spk=(1.-smoothstep(.004,.009,sx))*step(length(ls),.035)*step(1.-P(11)*.25,h3);
col+=vec3(1.,.55,.15)*spk*1.5;
vec2 tp=vec2(sp.x,uv.y-.05); float nt=floor(P(7));
for(int i=0;i<24;i++){ if(float(i)>=nt) break; float fi=float(i); float hi=hash(vec2(fi,21.)); float hj=hash(vec2(fi,33.));
  float a0=-.6+hi*2.4; float cu=(hj-.5)*3.; float R=(.25+.35*hash(vec2(fi,44.)))*(.85+.15*sin(uT*.8+fi))*(1.+uLow*P(10)*.15);
  float s=clamp(length(tp)/R,0.,1.); float aa=a0+cu*s; vec2 tg=vec2(cos(aa),sin(aa))*R*s;
  float dw=length(tp-tg); float wdt=.003+.009*s;
  float warm=step(.7,hj);
  vec3 tc=warm>.5?vec3(1.,1.-s*.6,.2*(1.-s))+vec3(0.,0.,0.):hsv2rgb(vec3(P(8)-.02,.9,1.))+(vec3(1.)-hsv2rgb(vec3(P(8)-.02,.9,1.)))*s*s;
  float body=(1.-smoothstep(wdt,wdt+.003,dw))*step(.15,s);
  col=col*(1.-body)+tc*body*(.5+.5*s)*1.3;
  vec2 hd=vec2(cos(a0+cu),sin(a0+cu))*R; float hdd=length(tp-hd)-.014;
  col+=vec3(1.)*(1.-smoothstep(0.,.004,hdd))+tc*exp(-max(hdd,0.)*50.)*.35; }
OUT(vec4(col,1.));""")

GENS_GLYPH2 = [TOTEM, EYE, ARCH, CORAL, CIRCUIT, CHROME, COMET, FLOAT, MOSAIC]

FX_GLYPH2_SPECS = [
 ("starglints", "Star Glints", "IMG", [("Threshold",0,1,.7),("Length",4,80,30),("Strength",0,3,1.2),("Points",2,4,2),("Angle",0,90,45),("Tint",0,1,0)], """
vec4 c=TEX(uTex,vUv); vec3 acc=vec3(0.); float np=floor(P(3)+.5);
for(int k=0;k<4;k++){ if(float(k)>=np) break; float a=RAD(P(4))+float(k)*3.1416/np; vec2 dr=vec2(cos(a),sin(a))*P(1)/uRes/12.;
  for(int i=1;i<=12;i++){ float fi=float(i); float fall=1.-fi/13.;
    vec3 s1=TEX(uTex,vUv+dr*fi).rgb; vec3 s2=TEX(uTex,vUv-dr*fi).rgb;
    float w1=max(dot(s1,vec3(.333))-P(0),0.); float w2=max(dot(s2,vec3(.333))-P(0),0.);
    acc+=(s1*w1+s2*w2)*fall*fall; } }
vec3 g=acc*P(2)*.5; g=g+(vec3(dot(g,vec3(.333)))-g)*P(5);
OUT(vec4(c.rgb+g,c.a));"""),
 ("liquidchrome", "Liquid Chrome", "COL", [("Depth",0,4,1.5),("Bands",1,8,3),("Tint Hue",0,1,.6),("Tint",0,1,.5),("Mix",0,1,1),("Speed",0,2,.2)], """
vec4 c=TEX(uTex,vUv); vec2 px=2./uRes;
float l0=dot(c.rgb,vec3(.333)); float lx=dot(TEX(uTex,vUv+vec2(px.x,0.)).rgb,vec3(.333)); float ly=dot(TEX(uTex,vUv+vec2(0.,px.y)).rgb,vec3(.333));
vec3 nr=normalize(vec3(-(lx-l0)*P(0)*20.,-(ly-l0)*P(0)*20.,1.));
vec3 rf=reflect(vec3(0.,0.,-1.),nr); float b=fract((rf.y*.5+.5)*P(1)+l0*.6+uT*P(5)*.1);
vec3 env=vec3(.04)+vec3(.95)*smoothstep(.45,.5,b)*(1.-smoothstep(.85,.9,b))+vec3(.35)*smoothstep(0.,.3,b)*(1.-smoothstep(.3,.45,b));
vec3 tn=hsv2rgb(vec3(P(2)+rf.x*.1,.8,1.)); env=env+(env*tn-env)*P(3);
env*=smoothstep(.0,.12,l0);
OUT(vec4(c.rgb+(env-c.rgb)*P(4),c.a));"""),
 ("gridwarp", "Grid Warp", "WARP", [("Warp",0,1,.4),("Bulge",-1,1,.4),("Speed",0,2,.5),("Lines",0,60,24),("Line Glow",0,2,.8),("Hue",0,1,.85)], """
vec2 q=vUv-.5; float r=length(q*vec2(uRes.x/uRes.y,1.));
vec2 w=q*(1.-P(1)*.5*exp(-r*r*6.))+vec2(sin(q.y*9.+uT*P(2)*2.),cos(q.x*7.-uT*P(2)*1.6))*.04*P(0)+vec2(sin((q.x+q.y)*14.+uT*P(2)*3.),0.)*.015*P(0);
vec2 uv2=w+.5; vec4 c=TEX(uTex,clamp(uv2,vec2(0.),vec2(1.)));
vec2 g=abs(fract(uv2*vec2(P(3)*uRes.x/uRes.y,P(3)))-.5); float ln=(1.-smoothstep(0.,.06,min(g.x,g.y)))*step(.5,P(3));
vec3 lc=hsv2rgb(vec3(P(5)+uv2.y*.3+uT*.03,.75,1.));
OUT(vec4(c.rgb+lc*ln*P(4)*.6,c.a));"""),
 ("lumabokeh", "Luma Bokeh", "IMG", [("Blur",0,30,12),("Far",0,1,0),("Focus",0,1,.6),("Bokeh",0,3,1.2)], """
vec4 c=TEX(uTex,vUv); float l=dot(c.rgb,vec3(.333)); float dep=P(1)>.5?l:1.-l;
float amt=clamp(abs(dep-(1.-P(2)))*1.6,0.,1.);
vec3 acc=vec3(0.); float wt=0.; vec2 px=P(0)*amt/uRes;
for(int i=0;i<28;i++){ float fi=float(i); float r=sqrt((fi+.5)/28.); float a=fi*2.39996;
  vec3 s=TEX(uTex,vUv+vec2(cos(a),sin(a))*r*px).rgb; float lw=1.+pow(max(max(s.r,s.g),s.b),4.)*P(3)*6.;
  acc+=s*lw; wt+=lw; }
OUT(vec4(acc/wt,c.a));"""),
]
