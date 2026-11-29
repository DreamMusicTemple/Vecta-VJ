"""Fourth pack: neon glyph worlds. Stepped-cross blocks, glyph floors, iridescent drips, teardrop lamps,
wireframe cities and beaded serpents, plus three effects (Thin Film, Tilt Shift, Wire Mesh).
Original shaders in the same portable dialect as tools/shaderlib.py (see the rules there and in gens_3d.py).
"""
from gens_3d import _norm_loop, SKIN

# ================================================================ Chakana Field 3D
# Cells hold: 0 stepped-cross (chakana) blocks · 1 diamond pyramids · 2 lamp pillars with glowing bulbs · 3 flat glyph tiles.
_CHAK_SDF = """  vec2 ci=floor(p.xz); vec2 lc=p.xz-(ci+vec2(.5)); vec2 a2=abs(lc);
  float hr=hash(ci); float hr2=hash(ci+vec2(7.1,3.3)); float hr3=hash(ci+vec2(1.7,9.1));
  float on=step(1.-P(2),hr);
  float kind=hr2<P(3)?0.:(hr2<P(3)+(1.-P(3))*.35?1.:(hr2<P(3)+(1.-P(3))*.35+(1.-P(3))*.35*P(11)*2.?2.:3.));
  float hh=(.12+hr3*.88)*P(1)*(1.+SPECAT(hr)*P(10)*.9);
  float s=.44;
  float k0=max(a2.x-s,a2.y-s*.34); float k1=max(a2.x-s*.67,a2.y-s*.67); float k2=max(a2.x-s*.34,a2.y-s);
  float d2=min(k0,min(k1,k2));
  vec2 w=vec2(d2,abs(p.y-hh*.5)-hh*.5); float dch=min(max(w.x,w.y),0.)+length(max(w,vec2(0.)));
  float pr=(a2.x+a2.y)*.7071; float pw=s*.85; float ph=hh*1.5+.2;
  float dpy=max((pr*ph+p.y*pw-pw*ph)/sqrt(ph*ph+pw*pw),-p.y);
  float stem=max(length(lc)-.025,abs(p.y-hh*.5)-hh*.5);
  vec3 bp=vec3(lc.x,p.y-hh-.13,lc.y); float bulb=length(vec3(bp.x,bp.y*(bp.y>0.?.55:1.),bp.z))-.12;
  float dlp=min(stem,bulb);
  float dft=max(d2,abs(p.y-.025)-.025);
  float db=kind<.5?dch:(kind<1.5?dpy:(kind<2.5?dlp:dft));
  db=on>.5?db:1e3;
  mt=p.y<db?0.:(kind<.5?1.:(kind<1.5?2.:(kind<2.5?(bulb<stem?4.:3.):1.)));
  cd=kind<1.5?(kind<.5?d2:pr-pw):d2;
  d=min(db,p.y); d=min(d,(.5-max(a2.x,a2.y))+.04);
"""
CHAKANA = ("chakana", "Chakana Field 3D", 0x3D7BFF,
 [("Speed",0,3,.6),("Height",.2,2,.8),("Density",0,1,.7),("Crosses",0,1,.5),("Lines",2,20,9),("Glow",0,1,.6),
  ("Hue",0,1,.6),("Spread",0,1,.5),("Cam Height",0,1,.45),("View",-1,1,.15),("Audio",0,1,.5),("Lamps",0,1,.5)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 ro=vec3(sin(uT*.07)*3.,1.6+P(8)*5.,uT*P(0)*1.2); vec3 rd=normalize(vec3(uv,1.3));
rd.yz=rot(-(.45+P(8)*.55))*rd.yz; rd.xz=rot(P(9)*3.1416+sin(uT*.05)*.2)*rd.xz;
float t=0.; float hit=0.; float mtl=0.; float hcd=0.; float g=0.;
for(int i=0;i<130;i++){ vec3 p=ro+rd*t; float d=0.; float mt=0.; float cd=0.;
""" + _CHAK_SDF + """
  g+=mt>3.5?.006/(.008+abs(d)):0.;
  if(d<.002){ hit=1.; mtl=mt; hcd=cd; break; } t+=d*.8; if(t>40.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_CHAK_SDF, "float cd=0.;") + """
float hb=hash(floor(hp.xz)); float pal=P(6)-hb*P(7)*.22;
vec3 lg=normalize(vec3(.3,.9,-.3)); float dif=max(dot(nrm,lg),0.);
float bnd=abs(fract(-hcd*P(4))-.5)*2.; float ln=smoothstep(.62,.9,bnd); float idx=floor(-hcd*P(4));
vec3 ncol=hsv2rgb(vec3(pal+idx*P(7)*.07,.85,1.));
vec3 top=ncol*ln*(1.2+P(5)*1.5)+hsv2rgb(vec3(pal+.05,.7,.12));
float sv=abs(fract(hp.y*P(4)*.6)-.5)*2.; vec3 side=hsv2rgb(vec3(pal+.08,.8,.1+.2*dif))+ncol*smoothstep(.75,.95,sv)*.35;
vec3 col=nrm.y>.6?top:side;
col=mtl>1.5&&mtl<2.5?hsv2rgb(vec3(pal+.12+hp.y*.2,.6,.2+.8*dif))+ncol*smoothstep(.7,.95,abs(fract(hp.y*5.)-.5)*2.)*.8:col;
col=mtl>2.5&&mtl<3.5?vec3(.15,.18,.25)*(.3+.7*dif):col;
float hg=clamp((hp.y-floor(hp.y))*1.,0.,1.);
col=mtl>3.5?(hsv2rgb(vec3(pal+.15+nrm.y*.15,.75,1.))*1.6+vec3(1.)*pow(max(dot(nrm,-rd),0.),6.))*(1.+uBeat*.5):col;
vec2 gf=fract(hp.xz*2.)-.5; float gd=1.-smoothstep(.03,.06,length(gf));
float gdi=1.-smoothstep(.01,.03,abs(abs(gf.x)+abs(gf.y)-.35));
vec3 gnd=hsv2rgb(vec3(P(6)+.05,.8,1.))*(gd*.35+gdi*.18)*P(5)+vec3(.006,.008,.02);
col=mtl<.5?gnd:col;
float fog=exp(-t*.06);
vec3 bg=hsv2rgb(vec3(P(6)+.05,.8,.03));
col=hit>.5?bg+(col-bg)*fog:bg;
col+=hsv2rgb(vec3(P(6)+.2,.7,1.))*g*.03*P(5)*P(11)*2.;
OUT(vec4(col,1.));""")

# ================================================================ Glyph Carpet (2D, perspective)
GLYPH = ("glyphcarpet", "Glyph Carpet", 0x7A5CFF,
 [("Speed",0,3,.5),("Scale",1,12,4),("Tilt",0,1,.7),("Mirror",0,1,1),("Glow",0,2,1),("Hue",0,1,.66),
  ("Spread",0,1,.5),("Density",0,1,.8),("Audio",0,1,.5),("Spin",-1,1,0)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float tl=P(2); float hz=.48;
float yy=hz-uv.y; float z=1./max(1.-tl+tl*max(yy,.0005)/hz,.002);
vec2 p=vec2(uv.x,uv.y*(1.-tl)+tl*hz)*z;
p=rot(uT*P(9)*.2)*p;
p.x=P(3)>.5?abs(p.x):p.x;
p*=P(1); p.y+=uT*P(0);
vec2 cl=floor(p); vec2 f=fract(p)-.5; float hr=hash(cl); float hr2=hash(cl+vec2(4.,9.));
float kind=floor(hr*6.);
float v=0.;
float k0=max(abs(f.x)-.44,abs(f.y)-.15); float k1=max(abs(f.x)-.3,abs(f.y)-.3); float k2=max(abs(f.x)-.15,abs(f.y)-.44);
float chak=min(k0,min(k1,k2));
v=kind<.5?(abs(f.x)+abs(f.y))*5.:v;
v=kind>.5&&kind<1.5?-chak*9.:v;
v=kind>1.5&&kind<2.5?f.y*4.+abs(f.x)*4.:v;
v=kind>2.5&&kind<3.5?length(f)*7.:v;
v=kind>3.5&&kind<4.5?max(abs(f.x),abs(f.y))*7.:v;
float ln=smoothstep(.62,.95,abs(fract(v)-.5)*2.);
ln=kind>4.5?1.-smoothstep(.06,.1,length(fract(f*3.+.5)-.5)):ln;
ln=kind>.5&&kind<1.5?ln*step(chak,0.):ln;
ln=kind<.5?ln*step(abs(f.x)+abs(f.y),.5):ln;
ln=kind>2.5&&kind<3.5?ln*step(length(f),.48):ln;
float on=step(1.-P(7),hr2);
float edge=1.-smoothstep(.0,.03,.5-max(abs(f.x),abs(f.y)));
vec3 c=hsv2rgb(vec3(P(5)+hr*P(6)*.45+floor(v)*.03*P(6),.8,1.));
float br=(ln*on+edge*.12)*P(4)*(1.+SPECAT(hr)*P(8)*1.5+uBeat*P(8)*.4);
float fog=tl>0.?exp(-max(z-1.,0.)*.12):1.;
vec3 col=c*br*fog;
col+=hsv2rgb(vec3(P(5)+.1,.8,.08))*(1.-fog)*step(0.,yy);
col=tl>.01&&yy<0.?hsv2rgb(vec3(P(5)+.08,.7,.06))*exp(uv.y*-6.+hz*6.):col;
OUT(vec4(col,1.));""")

# ================================================================ Neon Drips (iridescent liquid)
def _drips(q, lscale, xoff):
    return f"""  for(int i=0;i<16;i++){{ if(float(i)>=n) break; float fi=float(i); float h=hash(vec2(fi,3.7+{xoff}));
    float x=(fi+.5+(h-.5)*.6)/n*ar+{xoff}*.11; float w=(.022+.03*hash(vec2(fi,8.1+{xoff})))*(1.+uLow*P(8)*.6);
    float L=(.12+.5*(.5+.5*sin(uT*P(2)*(.35+h*.6)+h*20.)))*P(1)*{lscale};
    float tip=1.-L; x+=sin({q}.y*8.*P(3)+uT*1.3+h*9.)*.012*P(3);
    float yy=clamp({q}.y,tip,1.06); float rr=w*(.75+.65*smoothstep(tip+.1,tip,yy));
    acc+=exp(-(length(vec2({q}.x-x,{q}.y-yy))-rr)*k);
    float fy=fract(uT*P(2)*.4+h*3.); float dy=tip-.03-fy*1.3;
    acc+=exp(-(length(vec2({q}.x-x,({q}.y-dy)*.8))-w*.75)*k)*step(fy,.85)*step({lscale}*.5,1.); }}
"""
DRIPS = ("neondrips", "Neon Drips", 0x4F7BFF,
 [("Drips",3,16,9),("Length",0,1.4,.8),("Speed",0,2,.5),("Wobble",0,2,.6),("Film",0,4,1.6),("Hue",0,1,.6),
  ("Chrome",0,1,.7),("Floor",0,1,.5),("Audio",0,1,.5),("Glow",0,1,.5)],
 """float ar=uRes.x/uRes.y; vec2 p0=vec2(vUv.x*ar,vUv.y); float n=floor(P(0)); float k=40.;
vec3 Fv=vec3(0.);
for(int e=0;e<3;e++){ vec2 q=p0+(e==1?vec2(.003,0.):(e==2?vec2(0.,.003):vec2(0.))); float acc=0.;
""" + _drips("q", "1.", "0.") + """
  acc+=exp(-((1.-q.y)-.05-.03*sin(q.x*9.+uT)-.02*sin(q.x*23.-uT*1.3))*k);
  vec2 q2=vec2(q.x,1.-q.y);
""" + _drips("q2", "P(7)", "1.") + """
  acc+=exp(-((1.-q2.y)-.02-.04*P(7)-.02*sin(q2.x*7.-uT*.7))*k)*step(.001,P(7));
  float F=-log(max(acc,1e-6))/k;
  Fv=e==0?vec3(F,Fv.y,Fv.z):(e==1?vec3(Fv.x,F,Fv.z):vec3(Fv.x,Fv.y,F)); }
float h0=sqrt(clamp(-Fv.x*30.,0.,1.)); float h1=sqrt(clamp(-Fv.y*30.,0.,1.)); float h2=sqrt(clamp(-Fv.z*30.,0.,1.));
vec3 nr=normalize(vec3(-(h1-h0)/.003*.02,-(h2-h0)/.003*.02,1.));
float ph=P(4)*(nr.x*.7+nr.y*.9)+h0*.6*P(4)+P(5)+uT*.04+fbm(p0*2.5+vec2(uT*.08,-uT*.05))*P(4)*.6;
vec3 film=vec3(.5)+vec3(.5)*cos(6.2831*(vec3(ph)+vec3(0.,.33,.67)));
vec3 base=hsv2rgb(vec3(P(5)+.02,.85,.35));
float spc=pow(max(dot(nr,normalize(vec3(-.4,.6,.7))),0.),30.)*P(6)*1.6;
float rim=1.-nr.z;
vec3 liq=base*(.4+.6*h0)+film*(.25+rim*1.4)+vec3(spc);
float inside=smoothstep(.002,-.002,Fv.x);
vec3 glow=hsv2rgb(vec3(P(5)+.05,.7,1.))*exp(-max(Fv.x,0.)*40.)*P(9)*.35;
vec3 col=liq*inside+glow*(1.-inside);
OUT(vec4(col*(1.+uBeat*.15),1.));""")

# ================================================================ Spirit Lamps (teardrop flames, depth blur)
LAMPS = ("spiritlamps", "Spirit Lamps", 0xFFB23D,
 [("Lamps",.5,4,1.6),("Layers",1,6,4),("Speed",0,2,.3),("Focus",0,1,.7),("Blur",0,1,.5),("Size",.5,2,1),
  ("Flame",0,2,1),("Hue",0,1,.6),("Orbs",0,1,.5),("Audio",0,1,.5),("Sway",0,1,.5),("Stems",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=hsv2rgb(vec3(P(7)+.05,.8,.02+.03*(1.-length(uv))));
float nl=floor(P(1)); float md=floor(P(6)+.5);
for(int L=0;L<6;L++){ if(float(L)>=nl) break; float fl=float(L); float dep=(fl+1.)/nl;
  float sc=.45+dep*1.4; vec2 q=uv*(1.6/sc)/P(5); q.x+=uT*P(2)*.25*sc+fl*7.31; q.y+=.15*(1.-dep);
  float bl=abs(dep-P(3))*P(4)*.3+.006;
  float cw=1./P(0); float cx=floor(q.x/cw); float h=hash(vec2(cx,fl)); float h2=hash(vec2(cx,fl+5.));
  float lx=q.x-(cx+.5)*cw-(h-.5)*cw*.5;
  float by=-.45+h2*.6; float sw=sin(uT*.8+h*20.)*.04*P(10);
  float r=(.05+.05*h)*(1.+SPECAT(h)*P(9)*.6+uBeat*P(9)*.12);
  vec2 bq=vec2(lx-sw*clamp((q.y-by)/(r*3.),0.,1.),q.y-by);
  float ty=clamp(bq.y/(r*3.2),0.,1.); float rr=r*pow(1.-ty,1.4);
  float dt=bq.y<0.?length(bq)-r:max(abs(bq.x)-rr,bq.y-r*3.2);
  float on=step(.2,h);
  float a=smoothstep(bl,-bl,dt)*on;
  float gy=clamp((bq.y+r)/(r*4.2),0.,1.);
  vec3 fire=clamp(vec3(1.,1.15-gy*1.1,1.-gy*2.6),vec3(0.),vec3(1.));
  vec3 rainbow=hsv2rgb(vec3(gy*.85+P(7)+h*.1,.9,1.));
  vec3 neon=hsv2rgb(vec3(P(7)+h*.2,.75,1.));
  vec3 fc=md<.5?fire:(md<1.5?rainbow:neon);
  fc+=vec3(1.)*exp(-length(bq+vec2(0.,r*.25))/r*2.2)*.7;
  float ds=max(abs(bq.x)-.006*sc,bq.y+r*.8)*step(bq.y,-r*.8)+step(-r*.8,bq.y)*1.;
  float a2=smoothstep(bl+.003,-bl,ds)*on*P(11)*.6*smoothstep(-1.1,-.3,bq.y);
  float glow=exp(-max(dt,0.)/(r*1.6+bl))*.22*on;
  float dim=.35+.65*dep;
  col=col*(1.-a*.9)+fc*a*dim*1.2+fc*glow*dim*(1.-a)+hsv2rgb(vec3(P(7)+.5,.4,.4))*a2*dim*(1.-a);
  vec2 op=vec2(q.x-(cx+.5)*cw+(h2-.5)*cw*.7,q.y-(-.2+h*.9)+sin(uT*.5+h2*9.)*.05);
  float a3=smoothstep(bl,-bl,length(op)-.025*sc)*step(1.-P(8),h2);
  col=col*(1.-a3)+hsv2rgb(vec3(P(7)+h2*.6,.6,1.))*a3*dim*1.3; }
OUT(vec4(col,1.));""")

# ================================================================ Wire City 3D (wireframe city, warping ground)
def _box(name, hx, hy, hz, cy):
    return f"vec3 {name}q=vec3(abs(lc.x)-{hx},abs(p.y-{cy})-{hy},abs(lc.y)-{hz}); float {name}=length(max({name}q,vec3(0.)))+min(max({name}q.x,max({name}q.y,{name}q.z)),0.);\n"
_WIRE_SDF = """  float cs=P(2); vec2 cc=floor(p.xz/cs); vec2 lc=p.xz-(cc+vec2(.5))*cs;
  float czc=(cc.y+.5)*cs; float pxc=P(9)*sin(czc*.035)*14.;
  float hr=hash(cc); float hr2=hash(cc+vec2(17.,3.));
  float hh=(.6+hr*hr*3.4)*P(1)*(1.+SPECAT(fract(hr*3.7))*P(11)*.8);
  float lane=step(abs((cc.x+.5)*cs-pxc),cs*.9);
  float bw=cs*(.24+hr2*.12);
  float sty=floor(P(3)+.5); float kd=sty>2.5?floor(hr2*3.):sty;
  float gy=P(5)*.5*sin(p.x*.22+uT*.7)*cos(p.z*.17-uT*.45);
""" + _box("b1", "bw", "(hh+2.)*.5", "bw", "(hh-2.)*.5") + _box("b2", "bw*.68", "(hh*1.35+2.)*.5", "bw*.68", "(hh*1.35-2.)*.5") + _box("b3", "bw*.36", "(hh*1.7+2.)*.5", "bw*.36", "(hh*1.7-2.)*.5") + """
  float zig=min(b1,min(b2,b3));
  float pr=max(abs(lc.x),abs(lc.y)); float ph=hh*1.4; float pw=bw*1.2;
  float dpy=max((pr*ph+p.y*pw-pw*ph)/sqrt(ph*ph+pw*pw),-p.y-2.);
  float db=kd<.5?b1:(kd<1.5?zig:dpy);
  db=lane>.5?1e3:db;
  float dg=(p.y-gy+.3)*.8;
  mt=dg<db?0.:1.;
  d=min(db,dg); d=min(d,(cs*.5-pr)+.06);
"""
WIRE = ("wirecity", "Wire City 3D", 0x3DFFA8,
 [("Speed",0,3,.8),("Height",.3,2,1),("Block",2,6,3.2),("Style",0,3,3),("Mesh",2,16,6),("Warp",0,1,.5),
  ("Colour",0,2,0),("Hue",0,1,.42),("Cam Height",0,1,.45),("Turn",-1,1,.3),("Glitch",0,1,.3),("Audio",0,1,.4)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float gs=floor(uv.y*22.); float gt=floor(uT*8.); float gk=step(1.-P(10)*.35-uBeat*P(10)*.3,hash(vec2(gs,gt)));
uv.x+=(hash(vec2(gs,gt+1.))-.5)*.25*gk*P(10);
float z0=uT*P(0)*4.; float px0=P(9)*sin(z0*.035)*14.; float dx=P(9)*cos(z0*.035)*.035*14.;
vec3 ro=vec3(px0,.6+P(8)*P(1)*4.,z0); vec3 rd=normalize(vec3(uv,1.15));
rd.yz=rot(-.1-P(8)*.4)*rd.yz; rd.xz=rot(-atan(dx))*rd.xz;
float t=0.; float hit=0.; float mtl=0.;
for(int i=0;i<140;i++){ vec3 p=ro+rd*t; float d=0.; float mt=0.;
""" + _WIRE_SDF + """
  if(d<.002){ hit=1.; mtl=mt; break; } t+=d*.85; if(t>80.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_WIRE_SDF) + """
vec3 an=abs(nrm); vec2 fc=an.y>.5?vec2(hp.xz):(an.x>.5?vec2(hp.zy):vec2(hp.xy));
float m=P(4); float wd=.05+t*.004;
vec2 e=abs(fract(fc*m/P(2)*1.6+.5)-.5)*2.;
float wl=1.-smoothstep(0.,wd*2.,min(e.x,e.y));
float md=floor(P(6)+.5);
vec3 wc=md<.5?hsv2rgb(vec3(P(7),.75,1.)):(md<1.5?vec3(.92):hsv2rgb(vec3(P(7)+hp.y*.08+uT*.05+hp.z*.01,.7,1.)));
vec3 face=wc*.05*(.4+.6*max(dot(nrm,normalize(vec3(.3,.8,-.4))),0.));
vec3 col=face+wc*wl*(mtl<.5?.8:1.2)*(1.+uBeat*.3);
float fog=exp(-t*.025);
col=hit>.5?col*fog:vec3(0.);
col+=wc*.04*(1.-fog)*hit;
OUT(vec4(col,1.));""")

# ================================================================ Serpent Swirl 3D (beaded serpents round a glyph tunnel)
_SWIRL_SDF = """  float n=floor(P(0)+.5); d=1e3; u=0.; va=0.;
  for(int j=0;j<6;j++){ if(float(j)>=n) break; float fj=float(j); float hj=hash(vec2(fj,5.5));
    float sgn=step(.5,hj)*2.-1.;
    float a=fj*6.2831/n+p.z*P(3)*.35*sgn+uT*(.25+hj*.3)*sgn;
    float R=P(2)*(1.+.22*sin(p.z*.45*P(10)+hj*9.+uT));
    vec2 c=vec2(cos(a),sin(a))*R;
    float rr=P(4)*.2*(1.+SPECAT(fract(p.z*.05+hj))*P(9)*.5);
    float dj=(length(p.xy-c)-rr)*.55;
    if(dj<d){ d=dj; u=p.z*.8+fj*3.; va=atan2(p.y-c.y,p.x-c.x); mt=1.+fj*.01; } }
  float skn=floor(P(6)+.5); float bf=3.1416/max(P(4)*.2*2.1,.02);
  d+=skn>3.5&&skn<4.5?P(4)*.2*.3*(1.-abs(sin(u*bf))):0.;
  float wall=(3.4+P(2)*.5)-length(p.xy); mt=wall<d?0.:mt; d=min(d,wall);
"""
SWIRL = ("serpentswirl", "Serpent Swirl 3D", 0xFF6A2B,
 [("Serpents",1,6,3),("Speed",0,3,1),("Radius",.4,2,1.1),("Twist",0,2,.8),("Thickness",.3,2,1),("Wobble",0,1,.5),
  ("Skin",0,7,4),("Glyphs",0,1,.6),("Hue",0,1,.0),("Pattern Hue",0,1,.08),("Audio",0,1,.5),("Turn",0,2,.5)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 ro=vec3(sin(uT*.3)*.3,cos(uT*.23)*.3,uT*P(1)*2.); vec3 rd=normalize(vec3(uv,1.));
rd.xy=rot(uT*.12*P(11))*rd.xy;
float t=0.; float hit=0.; float mtl=0.; float hu=0.; float hv=0.; float g=0.;
for(int i=0;i<120;i++){ vec3 p=ro+rd*t; float d=0.; float mt=0.; float u=0.; float va=0.;
""" + _SWIRL_SDF + """
  g+=mt>.5?.004/(.01+abs(d)):0.;
  if(d<.002){ hit=1.; mtl=mt; hu=u; hv=va; break; } t+=d; if(t>30.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_SWIRL_SDF, "float u=0.; float va=0.;") + """
vec3 lg=normalize(vec3(.4,.6,-.7)); float dif=max(dot(nrm,lg),0.); float fr=pow(1.-max(dot(nrm,-rd),0.),3.);
float spc=pow(max(dot(reflect(rd,nrm),lg),0.),40.);
float skin=floor(P(6)+.5); float bf0=3.1416/max(P(4)*.2*2.1,.02);
""" + SKIN.replace("P(8)", "P(8)").replace("P(9)", "P(9)") + """
vec3 col=sk*(.18+.82*dif)+vec3(spc)*.5+c2*fr*.3*(skin>3.5&&skin<4.5?0.:1.)+em;
float wa=atan2(hp.y,hp.x)/6.2831*16.; vec2 wf=vec2(fract(wa)-.5,fract(hp.z*.6)-.5); vec2 wid=vec2(floor(wa),floor(hp.z*.6));
float wk0=max(abs(wf.x)-.42,abs(wf.y)-.14); float wk1=max(abs(wf.x)-.28,abs(wf.y)-.28); float wk2=max(abs(wf.x)-.14,abs(wf.y)-.42);
float wch=min(wk0,min(wk1,wk2)); float wln=smoothstep(.6,.92,abs(fract(-wch*8.)-.5)*2.)*step(wch,0.)*step(.45,hash(wid));
vec3 wallc=hsv2rgb(vec3(P(8)+.6+hash(wid)*.2,.8,1.))*wln*P(7)*(.6+SPECAT(hash(wid))*P(10))+vec3(.01,.012,.03);
col=mtl<.5?wallc:col;
float fog=exp(-t*.07);
col=hit>.5?col*fog:vec3(0.);
col+=hsv2rgb(vec3(P(9),.8,1.))*g*.02;
OUT(vec4(col,1.));""")

GENS_NEON = [CHAKANA, GLYPH, DRIPS, LAMPS, WIRE, SWIRL]

# ================================================================ Effects
FX_NEON_SPECS = [
 ("thinfilm", "Thin Film", "COL", None, [("Bands",.5,6,2),("Speed",0,2,.3),("Hue",0,1,.6),("Mix",0,1,1),("Keep Darks",0,1,.9),("Chrome",0,1,.5)], """
vec4 c=TEX(uTex,vUv); float l=dot(c.rgb,vec3(.299,.587,.114));
vec2 px=1./uRes; float gx=dot(TEX(uTex,vUv+vec2(px.x*2.,0.)).rgb-TEX(uTex,vUv-vec2(px.x*2.,0.)).rgb,vec3(.333));
float gy=dot(TEX(uTex,vUv+vec2(0.,px.y*2.)).rgb-TEX(uTex,vUv-vec2(0.,px.y*2.)).rgb,vec3(.333));
float ph=l*P(0)+(gx+gy)*P(0)+uT*P(1)*.2+P(2);
vec3 film=vec3(.5)+vec3(.5)*cos(6.2831*(vec3(ph)+vec3(0.,.33,.67)));
vec3 fc=film*(.25+.95*l)+vec3(1.)*pow(l,6.)*P(5)*1.2;
fc*=1.-P(4)*(1.-smoothstep(.02,.25,l));
OUT(vec4(c.rgb+(fc-c.rgb)*P(3),c.a));"""),
 ("tiltshift", "Tilt Shift", "IMG", None, [("Focus",0,1,.5),("Band",0,.6,.15),("Blur",0,30,12),("Bokeh",0,3,1.2),("Angle",-90,90,0)], """
vec2 dir=vec2(-sin(RAD(P(4))),cos(RAD(P(4)))); float dd=abs(dot(vUv-vec2(.5),dir)+.5-P(0));
float amt=smoothstep(P(1),P(1)+.25,dd); vec4 c=TEX(uTex,vUv);
vec3 acc=vec3(0.); float w=0.; vec2 px=P(2)*amt/uRes;
for(int i=0;i<32;i++){ float fi=float(i); float r=sqrt((fi+.5)/32.); float a=fi*2.39996;
  vec3 s=TEX(uTex,vUv+vec2(cos(a),sin(a))*r*px).rgb; float lw=1.+pow(max(max(s.r,s.g),s.b),4.)*P(3)*6.;
  acc+=s*lw; w+=lw; }
vec3 b=acc/w;
OUT(vec4(c.rgb+(b-c.rgb)*clamp(amt*2.,0.,1.),c.a));"""),
 ("wiremesh", "Wire Mesh", "IMG", None, [("Lines",8,90,36),("Height",0,.3,.08),("Thickness",.5,4,1.2),("Colour",0,2,0),("Hue",0,1,.42),("Mix",0,1,.15)], """
float n=P(0); vec4 c=TEX(uTex,vUv); float best=0.;
for(int k=-1;k<=1;k++){ float yk=(floor(vUv.y*n)+float(k)+.5)/n; vec4 sk=TEX(uTex,vec2(vUv.x,yk)); float lk=dot(sk.rgb,vec3(.333));
  float d=abs(vUv.y-(yk+lk*P(1)))*uRes.y; best=max(best,1.-smoothstep(0.,P(2),d)); }
for(int k=-1;k<=1;k++){ float xk=(floor(vUv.x*n*uRes.x/uRes.y)+float(k)+.5)/(n*uRes.x/uRes.y); vec4 sk=TEX(uTex,vec2(xk,vUv.y)); float lk=dot(sk.rgb,vec3(.333));
  float d=abs(vUv.x-(xk+lk*P(1)*.5))*uRes.x; best=max(best,1.-smoothstep(0.,P(2),d)); }
float md=floor(P(3)+.5); float l=dot(c.rgb,vec3(.333));
vec3 lc=md<.5?hsv2rgb(vec3(P(4),.75,1.)):(md<1.5?c.rgb*1.6+vec3(.1):vec3(.95));
vec3 col=c.rgb*P(5)+lc*best*(.35+l*1.2);
OUT(vec4(col,c.a));"""),
]
