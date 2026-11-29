"""UFOs & Spacecraft: Flying Saucer, UFO Formation, Alien Craft. Raymarched, original designs, same portable
dialect as tools/shaderlib.py. Rendering styles follow the Cybernetic Faces numbering where they apply:
0 neon wireframe · 1 monochrome vector · 2 phosphor green · 3 electric blue · 4 magenta & cyan · 5 white vector ·
6 RGB chromatic · 7 holographic · 8 solid metal · 9 point cloud."""
from gens_3d import _norm_loop

CAT_UFO = "UFOs & Spacecraft"

def LCOL(fr="fr", y="oq.y"):
    """Line colour for the style index `sty` (needs hue, uv, sty)."""
    return f"""vec3 cA=hsv2rgb(vec3(hue,.75,1.)); vec3 cB=hsv2rgb(vec3(hue+.5,.8,1.)); vec3 lcol=cA;
lcol=sty==1.?vec3(.78,.8,.85):lcol; lcol=sty==2.?vec3(.25,1.,.35):lcol; lcol=sty==3.?vec3(.22,.58,1.):lcol;
lcol=sty==4.?vec3(1.,.15,.85)+(vec3(.1,.95,1.)-vec3(1.,.15,.85))*clamp(.5+.5*sin({y}*3.+uT),0.,1.):lcol;
lcol=sty==5.?vec3(1.):lcol; lcol=sty==6.?hsv2rgb(vec3(uv.x*.5+uv.y*.4+uTime*.08,.85,1.)):lcol;
lcol=sty==7.?hsv2rgb(vec3({fr}*.7+{y}*.4-uTime*.15,.5,1.)):lcol;
"""

# stars + nebula haze behind everything (needs uv, hue)
STARS = """vec3 bgc=vec3(0.); { vec2 sg=uv*90.; vec2 si=floor(sg); float sh=hash(si); vec2 sf=fract(sg)-vec2(.5)-(vec2(hash(si+vec2(1.,3.)),sh)-vec2(.5))*.6;
  bgc+=vec3(.8,.85,1.)*step(.93,sh)*smoothstep(.12,.0,length(sf))*(.5+.5*sin(uTime*2.+sh*40.));
  bgc+=hsv2rgb(vec3(hue+.6,.6,1.))*fbm(uv*2.5+vec2(uT*.01,0.))*.06; }
"""

# ---------------------------------------------------------------- saucer SDF (point s, scale 1 ≈ 1.1 radius)
SAUCER = """  { float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8);
    float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float bulb=length(s-vec3(0.,-.12,0.))-.36;
    float rimt=length(vec2(length(s.xz)-1.,s.y))-.055;
    float sd=min(min(lens,dome),min(bulb,rimt));
    float la=atan2(s.z,s.x)+uT*LSPIN; float ls=6.2831/12.; float lq=gmod(la+ls*.5,ls)-ls*.5;
    vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y+.01,length(s.xz)*sin(lq));
    float lt=length(lp)-.075;
    SAUCEREXTRA
    if(lt<sd){ smt=1.; slid=floor((la+ls*.5)/ls); } sd=min(sd,lt); sdst=sd; }
"""

def saucer(extra=""):
    return SAUCER.replace("SAUCEREXTRA", extra).replace("LSPIN", ".0")

SAUCER_GEN = ("saucer", "Flying Saucer", 0x9EF7FF,
 [("Variant",0,5,0),("Style",0,9,8),("Hover",0,1,.5),("Spin",0,3,.6),("Tilt",-30,30,8),("Lights",0,2,1),
  ("Beam",0,1,.7),("Warp",0,32,16),("Camera",-1,1,.15),("Hue",0,1,.5),("Glow",0,1,.6),("Audio",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float hue=P(9); float aud=P(11)*(uLow*.8+uBeat*.3);
float foc=1.7; vec3 ro=vec3(0.,P(8)*2.2,-4.6); vec3 rd=normalize(vec3(uv.x,uv.y-P(8)*.3,foc));
// warp event: every Warp beats the craft shoots away and comes back
float wv=P(7)>.5?fract(uPhase/P(7)):.5; float wout=pow(smoothstep(.9,1.,wv),2.)*40.; float win=pow(1.-smoothstep(0.,.12,wv),2.)*40.;
float wz=wout+win; float wy=wout*.15;
vec3 uc=vec3(sin(uT*.37)*.35*P(2),.35+sin(uT*1.1)*.18*P(2)+wy,0.); if(vr==3.||vr==2.) uc.y+=.5;
if(vr==4.){ float pv=fract(uPhase/16.); uc.z=-3.+(1.-pv)*28.; uc.y=.4; }
uc.z+=wz;
float spin=uT*P(3)*(1.+aud); float tilt=RAD(P(4))+sin(uT*.6)*.05*P(2);
float t=0.; float hit=0.; float gl=0.; float gl2=0.; float mtH=0.; float lid=0.; float ldist=9.;
for(int i=0;i<110;i++){ vec3 p=ro+rd*t; float d=9.; float smt=0.; float slid=0.; float sdst=9.;
  vec3 s=p-uc; s.xy=rot(tilt)*s.xy; s.xz=rot(spin)*s.xz; s.y-=0.;
""" + saucer("""if(vr==1.){ vec3 r1=s; r1.xy=rot(uT*.9)*r1.xy; float rg1=length(vec2(length(r1.xz)-1.6,r1.y))-.03; vec3 r2=s; r2.yz=rot(uT*1.3+1.)*r2.yz; float rg2=length(vec2(length(r2.xz)-1.85,r2.y))-.03;
      float rgs=min(rg1,rg2); if(rgs<sd){ smt=2.; } sd=min(sd,rgs); }
    if(vr==5.){ vec3 an=s; an.xz=rot(uT*2.)*an.xz; float ac=max(length(vec2(abs(an.x)-.0,an.z))-.02,abs(an.y-.7)-.2); vec3 an2=an; an2.xy=rot(.7)*an2.xy; float ac2=max(length(an2.xz)-.018,abs(an2.y-.62)-.25);
      float tip=min(length(s-vec3(0.,.92,0.))-.06,length(an2-vec3(0.,.88,0.))-.05); float ant=min(min(ac,ac2),tip); if(ant<sd){ smt=tip<min(ac,ac2)?1.:0.; } sd=min(sd,ant); }""") + """
  d=sdst; float mt=smt;
  if(vr==2.||vr==3.||vr==5.){ float hgt=vr==3.?(sin(p.x*.7+uT*.1)*sin(p.z*.6+uT*.4)*.6+fbm(p.xz*.35+vec2(0.,uT*.3))*1.6):0.;
    float gd=(p.y+2.4-hgt)*.55; if(gd<d){ mt=5.; } d=min(d,gd); }
  if(vr==4.){ vec3 pp=p-vec3(0.,.4,5.); float ring=length(vec2(length(pp.xy)-2.2,pp.z))-.12; if(ring<d){ mt=6.; } d=min(d,ring); }
  if(vr==5.){ vec3 a0=p-uc-vec3(0.,.95,0.); float arc=9.; for(int k=0;k<3;k++){ float fk=float(k); vec3 dir=normalize(vec3(sin(fk*2.1+floor(uTime*8.)),.4+.3*hash(vec2(fk,floor(uTime*8.))),cos(fk*2.1+floor(uTime*8.))));
      float hh=clamp(dot(a0,dir),0.,2.2); vec3 cp=a0-dir*hh; cp+=vec3(sin(hh*13.+uTime*40.),cos(hh*11.-uTime*37.),sin(hh*9.+uTime*31.))*.06; arc=min(arc,length(cp)); }
    gl2+=.004/(.0004+arc*arc)*(.6+aud); }
  gl+=.004/(.02+abs(d));
  if(d<.0012*t){ hit=1.; mtH=mt; lid=slid; break; } t+=d*.8; if(t>40.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop("""  vec3 s=p-uc; s.xy=rot(tilt)*s.xy; s.xz=rot(spin)*s.xz; float smt=0.; float slid=0.; float sdst=9.;
""" + saucer("""if(vr==1.){ vec3 r1=s; r1.xy=rot(uT*.9)*r1.xy; float rg1=length(vec2(length(r1.xz)-1.6,r1.y))-.03; vec3 r2=s; r2.yz=rot(uT*1.3+1.)*r2.yz; float rg2=length(vec2(length(r2.xz)-1.85,r2.y))-.03; sd=min(sd,min(rg1,rg2)); }""") + """
  d=sdst;
  if(vr==2.||vr==3.||vr==5.){ float hgt=vr==3.?(sin(p.x*.7+uT*.1)*sin(p.z*.6+uT*.4)*.6+fbm(p.xz*.35+vec2(0.,uT*.3))*1.6):0.; d=min(d,(p.y+2.4-hgt)*.55); }
  if(vr==4.){ vec3 pp=p-vec3(0.,.4,5.); d=min(d,length(vec2(length(pp.xy)-2.2,pp.z))-.12); }
""") + """
vec3 oq=hp-uc; oq.xy=rot(tilt)*oq.xy; oq.xz=rot(spin)*oq.xz;
float fr=pow(1.-max(dot(nrm,-rd),0.),2.5)*hit; vec3 lg=normalize(vec3(.4,.8,-.5)); float dif=max(dot(nrm,lg),0.)*hit;
float spc=pow(max(dot(reflect(rd,nrm),lg),0.),40.)*hit;
""" + LCOL() + STARS + """
float wpx=t/(foc*uRes.y); float hw=min(wpx*1.3,.03);
// wireframe on the hull: rings and radial ribs
float ra=atan2(oq.z,oq.x)/6.2831*24.; float rr=length(oq.xz)*9.+oq.y*6.;
float dr=(.5-abs(fract(ra)-.5))*6.2831*max(length(oq.xz),.1)/24.; float dq=(.5-abs(fract(rr)-.5))/9.;
float ln=max(1.-smoothstep(hw*.5,hw*1.5,dr),1.-smoothstep(hw*.5,hw*1.5,dq))*hit*step(mtH,.5);
float pt=(1.-smoothstep(hw,hw*2.6,length(vec2(dr,dq))))*hit*step(mtH,.5);
vec3 col=lcol*(sty==9.?pt:ln)*(1.+.3*uBeat*P(11))+lcol*(.06+.2*dif+.5*fr)*hit*step(mtH,.5)*step(sty,7.5)*(sty==9.?0.:1.);
if(sty==7.){ col*=.7+.3*sin(vUv.y*uRes.y*1.3-uTime*25.); }
vec3 env=reflect(rd,nrm); vec3 metal=(vec3(.55,.58,.62)*(.15+.7*dif)+hsv2rgb(vec3(hue+env.y*.2,.35,1.))*smoothstep(-.3,.9,env.y)*.6+vec3(spc)*1.5+cA*fr*.5)*hit;
col=sty==8.?metal*step(mtH,.5)+col*0.:col;
// lights around the rim: chase sequence, pulsing with the music
float chase=.5+.5*sin(lid*1.5708-uT*6.*P(5));
vec3 lc=hsv2rgb(vec3(hue+lid/12.,.8,1.))*(.6+1.6*chase)*P(5)*(1.+aud*2.);
col=col+(lc-col)*step(.5,mtH)*step(mtH,1.5)*hit;
col=col+(cB*(1.2+aud)-col)*step(1.5,mtH)*step(mtH,2.5)*hit;
// ground: wire grid, lit by the beam
if(mtH>4.5&&mtH<5.5&&hit>.5){ vec2 gq=hp.xz+vec2(0.,uT*(vr==3.?2.:.3)); vec2 gd=(vec2(.5)-abs(fract(gq*1.2)-vec2(.5)))/1.2; float gw=t/(foc*uRes.y)*1.2;
  float gl3=max(1.-smoothstep(gw*.5,gw*1.6,gd.x),1.-smoothstep(gw*.5,gw*1.6,gd.y))*exp(-t*.05);
  float pool=exp(-length(hp.xz-uc.xz)*.9)*P(6)*step(vr,3.5);
  col=(sty==8.?cA*.6:lcol)*gl3*(.35+1.5*pool)+vec3(1.,.95,.8)*pool*.3*(1.-step(4.5,vr)); }
if(mtH>5.5&&hit>.5){ col=cB*(1.+aud)*1.5; }
// portal interior: a swirling disc
if(vr==4.){ float tp=(5.-ro.z)/rd.z; vec3 pp=ro+rd*tp-vec3(0.,.4,5.); float pr=length(pp.xy); if(pr<2.1&&(hit<.5||tp<t)){ float sw=fbm(vec2(atan2(pp.y,pp.x)*2.+pr*3.-uT*2.,pr*4.-uT));
  col+=hsv2rgb(vec3(hue+.7+sw*.3,.8,1.))*sw*sw*1.6*smoothstep(2.1,1.6,pr); } }
// tractor beam: a cone of light under the craft (sampled along the ray)
if((vr==2.||vr==3.)&&P(6)>.01){ float bacc=0.; for(int k=0;k<28;k++){ float tk=2.+float(k)*.32; if(hit>.5&&tk>t) break; vec3 bp=ro+rd*tk-uc; float by=-bp.y; float brad=.3+by*.38;
    float inb=step(0.,by)*step(by,3.4)*smoothstep(brad,brad*.6,length(bp.xz)); bacc+=inb*(.6+.4*sin(by*14.+uT*12.))*.12; }
  col+=hsv2rgb(vec3(hue+.15,.35,1.))*bacc*P(6)*(1.+aud*1.5); }
col+=lcol*gl*P(10)*.04+cB*gl2*P(10)*.12;
col+=bgc*(1.-hit);
col+=lcol*(1.-hit)*smoothstep(.5,.0,wz/40.)*0.;
// warp streak
col+=lcol*smoothstep(.9,1.,wv)*exp(-abs(uv.x-0.)*30.)*smoothstep(-.6,.6,uv.y)*.6;
OUT(vec4(col,1.));""")

# ---------------------------------------------------------------- formation
FLEET_GEN = ("ufofleet", "UFO Formation", 0xFFE36E,
 [("Variant",0,3,0),("Style",0,9,0),("Count",2,8,6),("Speed",0,2,.6),("Spread",.5,2,1),("Wobble",0,1,.5),
  ("Lights",0,2,1),("Warp",0,32,8),("Backdrop",0,2,1),("Hue",0,1,.13),("Glow",0,1,.6),("Audio",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float hue=P(9); float aud=P(11)*(uLow*.8+uBeat*.3); float n=floor(P(2));
float foc=1.6; vec3 ro=vec3(0.,.6,-9.); vec3 rd=normalize(vec3(uv.x,uv.y-.05,foc));
float t=0.; float hit=0.; float gl=0.; float mtH=0.; float hid=0.; vec3 hc=vec3(0.);
vec3 c0=vec3(0.,-99.,0.); float hk0=hash(vec2(0.,3.7)); float on0=step(0.5,n);
{ float fk=0.; float hk=hk0; vec3 c=vec3(0.);
  if(vr<.5){ float row=floor((fk+1.)/2.); float side=gmod(fk,2.)>.5?1.:-1.; c=vec3(side*row*1.5,-row*.25,row*1.4)*P(4); }
  else if(vr<1.5){ c=vec3(sin(uT*P(3)*.7+hk*20.)*3.,sin(uT*P(3)*.5+hk*13.)*1.2+.4,cos(uT*P(3)*.6+hk*17.)*2.+2.)*P(4); }
  else if(vr<2.5){ float a=fk/n*6.2831+uT*P(3)*.5; c=vec3(cos(a)*2.6,sin(a*2.+uT)*.3+.4,sin(a)*2.6+2.)*P(4); }
  else { float lane=fk-n*.5; float ph=fract(uT*P(3)*.15+hk); float burst=smoothstep(.7,.78,ph)*8.; c=vec3((ph*2.-1.)*6.+burst*(hk>.5?1.:-1.),lane*.5+.3,1.+hk*5.); }
  float wv=P(7)>.5?fract(uPhase/P(7)+hk*.3):.5; c.z+=pow(smoothstep(.92,1.,wv),2.)*50.;
  c.y+=sin(uT*1.3+hk*9.)*.15*P(5); c0=on0>.5?c:vec3(0.,-99.,0.); }
mat2 rw0=rot(sin(uT*.8+hk0*5.)*.15*P(5)); mat2 rs0=rot(uT*(1.+hk0));
vec3 c1=vec3(0.,-99.,0.); float hk1=hash(vec2(1.,3.7)); float on1=step(1.5,n);
{ float fk=1.; float hk=hk1; vec3 c=vec3(0.);
  if(vr<.5){ float row=floor((fk+1.)/2.); float side=gmod(fk,2.)>.5?1.:-1.; c=vec3(side*row*1.5,-row*.25,row*1.4)*P(4); }
  else if(vr<1.5){ c=vec3(sin(uT*P(3)*.7+hk*20.)*3.,sin(uT*P(3)*.5+hk*13.)*1.2+.4,cos(uT*P(3)*.6+hk*17.)*2.+2.)*P(4); }
  else if(vr<2.5){ float a=fk/n*6.2831+uT*P(3)*.5; c=vec3(cos(a)*2.6,sin(a*2.+uT)*.3+.4,sin(a)*2.6+2.)*P(4); }
  else { float lane=fk-n*.5; float ph=fract(uT*P(3)*.15+hk); float burst=smoothstep(.7,.78,ph)*8.; c=vec3((ph*2.-1.)*6.+burst*(hk>.5?1.:-1.),lane*.5+.3,1.+hk*5.); }
  float wv=P(7)>.5?fract(uPhase/P(7)+hk*.3):.5; c.z+=pow(smoothstep(.92,1.,wv),2.)*50.;
  c.y+=sin(uT*1.3+hk*9.)*.15*P(5); c1=on1>.5?c:vec3(0.,-99.,0.); }
mat2 rw1=rot(sin(uT*.8+hk1*5.)*.15*P(5)); mat2 rs1=rot(uT*(1.+hk1));
vec3 c2=vec3(0.,-99.,0.); float hk2=hash(vec2(2.,3.7)); float on2=step(2.5,n);
{ float fk=2.; float hk=hk2; vec3 c=vec3(0.);
  if(vr<.5){ float row=floor((fk+1.)/2.); float side=gmod(fk,2.)>.5?1.:-1.; c=vec3(side*row*1.5,-row*.25,row*1.4)*P(4); }
  else if(vr<1.5){ c=vec3(sin(uT*P(3)*.7+hk*20.)*3.,sin(uT*P(3)*.5+hk*13.)*1.2+.4,cos(uT*P(3)*.6+hk*17.)*2.+2.)*P(4); }
  else if(vr<2.5){ float a=fk/n*6.2831+uT*P(3)*.5; c=vec3(cos(a)*2.6,sin(a*2.+uT)*.3+.4,sin(a)*2.6+2.)*P(4); }
  else { float lane=fk-n*.5; float ph=fract(uT*P(3)*.15+hk); float burst=smoothstep(.7,.78,ph)*8.; c=vec3((ph*2.-1.)*6.+burst*(hk>.5?1.:-1.),lane*.5+.3,1.+hk*5.); }
  float wv=P(7)>.5?fract(uPhase/P(7)+hk*.3):.5; c.z+=pow(smoothstep(.92,1.,wv),2.)*50.;
  c.y+=sin(uT*1.3+hk*9.)*.15*P(5); c2=on2>.5?c:vec3(0.,-99.,0.); }
mat2 rw2=rot(sin(uT*.8+hk2*5.)*.15*P(5)); mat2 rs2=rot(uT*(1.+hk2));
vec3 c3=vec3(0.,-99.,0.); float hk3=hash(vec2(3.,3.7)); float on3=step(3.5,n);
{ float fk=3.; float hk=hk3; vec3 c=vec3(0.);
  if(vr<.5){ float row=floor((fk+1.)/2.); float side=gmod(fk,2.)>.5?1.:-1.; c=vec3(side*row*1.5,-row*.25,row*1.4)*P(4); }
  else if(vr<1.5){ c=vec3(sin(uT*P(3)*.7+hk*20.)*3.,sin(uT*P(3)*.5+hk*13.)*1.2+.4,cos(uT*P(3)*.6+hk*17.)*2.+2.)*P(4); }
  else if(vr<2.5){ float a=fk/n*6.2831+uT*P(3)*.5; c=vec3(cos(a)*2.6,sin(a*2.+uT)*.3+.4,sin(a)*2.6+2.)*P(4); }
  else { float lane=fk-n*.5; float ph=fract(uT*P(3)*.15+hk); float burst=smoothstep(.7,.78,ph)*8.; c=vec3((ph*2.-1.)*6.+burst*(hk>.5?1.:-1.),lane*.5+.3,1.+hk*5.); }
  float wv=P(7)>.5?fract(uPhase/P(7)+hk*.3):.5; c.z+=pow(smoothstep(.92,1.,wv),2.)*50.;
  c.y+=sin(uT*1.3+hk*9.)*.15*P(5); c3=on3>.5?c:vec3(0.,-99.,0.); }
mat2 rw3=rot(sin(uT*.8+hk3*5.)*.15*P(5)); mat2 rs3=rot(uT*(1.+hk3));
vec3 c4=vec3(0.,-99.,0.); float hk4=hash(vec2(4.,3.7)); float on4=step(4.5,n);
{ float fk=4.; float hk=hk4; vec3 c=vec3(0.);
  if(vr<.5){ float row=floor((fk+1.)/2.); float side=gmod(fk,2.)>.5?1.:-1.; c=vec3(side*row*1.5,-row*.25,row*1.4)*P(4); }
  else if(vr<1.5){ c=vec3(sin(uT*P(3)*.7+hk*20.)*3.,sin(uT*P(3)*.5+hk*13.)*1.2+.4,cos(uT*P(3)*.6+hk*17.)*2.+2.)*P(4); }
  else if(vr<2.5){ float a=fk/n*6.2831+uT*P(3)*.5; c=vec3(cos(a)*2.6,sin(a*2.+uT)*.3+.4,sin(a)*2.6+2.)*P(4); }
  else { float lane=fk-n*.5; float ph=fract(uT*P(3)*.15+hk); float burst=smoothstep(.7,.78,ph)*8.; c=vec3((ph*2.-1.)*6.+burst*(hk>.5?1.:-1.),lane*.5+.3,1.+hk*5.); }
  float wv=P(7)>.5?fract(uPhase/P(7)+hk*.3):.5; c.z+=pow(smoothstep(.92,1.,wv),2.)*50.;
  c.y+=sin(uT*1.3+hk*9.)*.15*P(5); c4=on4>.5?c:vec3(0.,-99.,0.); }
mat2 rw4=rot(sin(uT*.8+hk4*5.)*.15*P(5)); mat2 rs4=rot(uT*(1.+hk4));
vec3 c5=vec3(0.,-99.,0.); float hk5=hash(vec2(5.,3.7)); float on5=step(5.5,n);
{ float fk=5.; float hk=hk5; vec3 c=vec3(0.);
  if(vr<.5){ float row=floor((fk+1.)/2.); float side=gmod(fk,2.)>.5?1.:-1.; c=vec3(side*row*1.5,-row*.25,row*1.4)*P(4); }
  else if(vr<1.5){ c=vec3(sin(uT*P(3)*.7+hk*20.)*3.,sin(uT*P(3)*.5+hk*13.)*1.2+.4,cos(uT*P(3)*.6+hk*17.)*2.+2.)*P(4); }
  else if(vr<2.5){ float a=fk/n*6.2831+uT*P(3)*.5; c=vec3(cos(a)*2.6,sin(a*2.+uT)*.3+.4,sin(a)*2.6+2.)*P(4); }
  else { float lane=fk-n*.5; float ph=fract(uT*P(3)*.15+hk); float burst=smoothstep(.7,.78,ph)*8.; c=vec3((ph*2.-1.)*6.+burst*(hk>.5?1.:-1.),lane*.5+.3,1.+hk*5.); }
  float wv=P(7)>.5?fract(uPhase/P(7)+hk*.3):.5; c.z+=pow(smoothstep(.92,1.,wv),2.)*50.;
  c.y+=sin(uT*1.3+hk*9.)*.15*P(5); c5=on5>.5?c:vec3(0.,-99.,0.); }
mat2 rw5=rot(sin(uT*.8+hk5*5.)*.15*P(5)); mat2 rs5=rot(uT*(1.+hk5));
vec3 c6=vec3(0.,-99.,0.); float hk6=hash(vec2(6.,3.7)); float on6=step(6.5,n);
{ float fk=6.; float hk=hk6; vec3 c=vec3(0.);
  if(vr<.5){ float row=floor((fk+1.)/2.); float side=gmod(fk,2.)>.5?1.:-1.; c=vec3(side*row*1.5,-row*.25,row*1.4)*P(4); }
  else if(vr<1.5){ c=vec3(sin(uT*P(3)*.7+hk*20.)*3.,sin(uT*P(3)*.5+hk*13.)*1.2+.4,cos(uT*P(3)*.6+hk*17.)*2.+2.)*P(4); }
  else if(vr<2.5){ float a=fk/n*6.2831+uT*P(3)*.5; c=vec3(cos(a)*2.6,sin(a*2.+uT)*.3+.4,sin(a)*2.6+2.)*P(4); }
  else { float lane=fk-n*.5; float ph=fract(uT*P(3)*.15+hk); float burst=smoothstep(.7,.78,ph)*8.; c=vec3((ph*2.-1.)*6.+burst*(hk>.5?1.:-1.),lane*.5+.3,1.+hk*5.); }
  float wv=P(7)>.5?fract(uPhase/P(7)+hk*.3):.5; c.z+=pow(smoothstep(.92,1.,wv),2.)*50.;
  c.y+=sin(uT*1.3+hk*9.)*.15*P(5); c6=on6>.5?c:vec3(0.,-99.,0.); }
mat2 rw6=rot(sin(uT*.8+hk6*5.)*.15*P(5)); mat2 rs6=rot(uT*(1.+hk6));
vec3 c7=vec3(0.,-99.,0.); float hk7=hash(vec2(7.,3.7)); float on7=step(7.5,n);
{ float fk=7.; float hk=hk7; vec3 c=vec3(0.);
  if(vr<.5){ float row=floor((fk+1.)/2.); float side=gmod(fk,2.)>.5?1.:-1.; c=vec3(side*row*1.5,-row*.25,row*1.4)*P(4); }
  else if(vr<1.5){ c=vec3(sin(uT*P(3)*.7+hk*20.)*3.,sin(uT*P(3)*.5+hk*13.)*1.2+.4,cos(uT*P(3)*.6+hk*17.)*2.+2.)*P(4); }
  else if(vr<2.5){ float a=fk/n*6.2831+uT*P(3)*.5; c=vec3(cos(a)*2.6,sin(a*2.+uT)*.3+.4,sin(a)*2.6+2.)*P(4); }
  else { float lane=fk-n*.5; float ph=fract(uT*P(3)*.15+hk); float burst=smoothstep(.7,.78,ph)*8.; c=vec3((ph*2.-1.)*6.+burst*(hk>.5?1.:-1.),lane*.5+.3,1.+hk*5.); }
  float wv=P(7)>.5?fract(uPhase/P(7)+hk*.3):.5; c.z+=pow(smoothstep(.92,1.,wv),2.)*50.;
  c.y+=sin(uT*1.3+hk*9.)*.15*P(5); c7=on7>.5?c:vec3(0.,-99.,0.); }
mat2 rw7=rot(sin(uT*.8+hk7*5.)*.15*P(5)); mat2 rs7=rot(uT*(1.+hk7));
for(int i=0;i<90;i++){ vec3 p=ro+rd*t; float d=9.; float mt=0.; float cid=0.; vec3 cpos=vec3(0.);
  { float bs=length(p-c0)-.85; if(bs>.2){ d=min(d,bs); } else {
    vec3 s=p-c0; s.xy=rw0*s.xy; s.xz=rs0*s.xz; s/=.7;
    float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8); float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float la=atan2(s.z,s.x); float ls=6.2831/8.; float lq=gmod(la+ls*.5,ls)-ls*.5; vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y,length(s.xz)*sin(lq)); float lt=length(lp)-.08;
    float sd=min(lens,dome)*.7; float ld=lt*.7;
    if(ld<d&&ld<sd){ mt=1.; cid=0.*8.+floor((la+ls*.5)/ls); cpos=c0; } else if(sd<d){ mt=0.; cid=0.; cpos=c0; }
    d=min(d,min(sd,ld)); } }
  { float bs=length(p-c1)-.85; if(bs>.2){ d=min(d,bs); } else {
    vec3 s=p-c1; s.xy=rw1*s.xy; s.xz=rs1*s.xz; s/=.7;
    float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8); float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float la=atan2(s.z,s.x); float ls=6.2831/8.; float lq=gmod(la+ls*.5,ls)-ls*.5; vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y,length(s.xz)*sin(lq)); float lt=length(lp)-.08;
    float sd=min(lens,dome)*.7; float ld=lt*.7;
    if(ld<d&&ld<sd){ mt=1.; cid=1.*8.+floor((la+ls*.5)/ls); cpos=c1; } else if(sd<d){ mt=0.; cid=1.; cpos=c1; }
    d=min(d,min(sd,ld)); } }
  { float bs=length(p-c2)-.85; if(bs>.2){ d=min(d,bs); } else {
    vec3 s=p-c2; s.xy=rw2*s.xy; s.xz=rs2*s.xz; s/=.7;
    float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8); float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float la=atan2(s.z,s.x); float ls=6.2831/8.; float lq=gmod(la+ls*.5,ls)-ls*.5; vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y,length(s.xz)*sin(lq)); float lt=length(lp)-.08;
    float sd=min(lens,dome)*.7; float ld=lt*.7;
    if(ld<d&&ld<sd){ mt=1.; cid=2.*8.+floor((la+ls*.5)/ls); cpos=c2; } else if(sd<d){ mt=0.; cid=2.; cpos=c2; }
    d=min(d,min(sd,ld)); } }
  { float bs=length(p-c3)-.85; if(bs>.2){ d=min(d,bs); } else {
    vec3 s=p-c3; s.xy=rw3*s.xy; s.xz=rs3*s.xz; s/=.7;
    float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8); float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float la=atan2(s.z,s.x); float ls=6.2831/8.; float lq=gmod(la+ls*.5,ls)-ls*.5; vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y,length(s.xz)*sin(lq)); float lt=length(lp)-.08;
    float sd=min(lens,dome)*.7; float ld=lt*.7;
    if(ld<d&&ld<sd){ mt=1.; cid=3.*8.+floor((la+ls*.5)/ls); cpos=c3; } else if(sd<d){ mt=0.; cid=3.; cpos=c3; }
    d=min(d,min(sd,ld)); } }
  { float bs=length(p-c4)-.85; if(bs>.2){ d=min(d,bs); } else {
    vec3 s=p-c4; s.xy=rw4*s.xy; s.xz=rs4*s.xz; s/=.7;
    float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8); float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float la=atan2(s.z,s.x); float ls=6.2831/8.; float lq=gmod(la+ls*.5,ls)-ls*.5; vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y,length(s.xz)*sin(lq)); float lt=length(lp)-.08;
    float sd=min(lens,dome)*.7; float ld=lt*.7;
    if(ld<d&&ld<sd){ mt=1.; cid=4.*8.+floor((la+ls*.5)/ls); cpos=c4; } else if(sd<d){ mt=0.; cid=4.; cpos=c4; }
    d=min(d,min(sd,ld)); } }
  { float bs=length(p-c5)-.85; if(bs>.2){ d=min(d,bs); } else {
    vec3 s=p-c5; s.xy=rw5*s.xy; s.xz=rs5*s.xz; s/=.7;
    float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8); float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float la=atan2(s.z,s.x); float ls=6.2831/8.; float lq=gmod(la+ls*.5,ls)-ls*.5; vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y,length(s.xz)*sin(lq)); float lt=length(lp)-.08;
    float sd=min(lens,dome)*.7; float ld=lt*.7;
    if(ld<d&&ld<sd){ mt=1.; cid=5.*8.+floor((la+ls*.5)/ls); cpos=c5; } else if(sd<d){ mt=0.; cid=5.; cpos=c5; }
    d=min(d,min(sd,ld)); } }
  { float bs=length(p-c6)-.85; if(bs>.2){ d=min(d,bs); } else {
    vec3 s=p-c6; s.xy=rw6*s.xy; s.xz=rs6*s.xz; s/=.7;
    float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8); float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float la=atan2(s.z,s.x); float ls=6.2831/8.; float lq=gmod(la+ls*.5,ls)-ls*.5; vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y,length(s.xz)*sin(lq)); float lt=length(lp)-.08;
    float sd=min(lens,dome)*.7; float ld=lt*.7;
    if(ld<d&&ld<sd){ mt=1.; cid=6.*8.+floor((la+ls*.5)/ls); cpos=c6; } else if(sd<d){ mt=0.; cid=6.; cpos=c6; }
    d=min(d,min(sd,ld)); } }
  { float bs=length(p-c7)-.85; if(bs>.2){ d=min(d,bs); } else {
    vec3 s=p-c7; s.xy=rw7*s.xy; s.xz=rs7*s.xz; s/=.7;
    float lens=max(length(s-vec3(0.,-2.6,0.))-2.8,length(s-vec3(0.,2.6,0.))-2.8); float dome=max(length(s-vec3(0.,.1,0.))-.46,-(s.y-.08));
    float la=atan2(s.z,s.x); float ls=6.2831/8.; float lq=gmod(la+ls*.5,ls)-ls*.5; vec3 lp=vec3(length(s.xz)*cos(lq)-1.,s.y,length(s.xz)*sin(lq)); float lt=length(lp)-.08;
    float sd=min(lens,dome)*.7; float ld=lt*.7;
    if(ld<d&&ld<sd){ mt=1.; cid=7.*8.+floor((la+ls*.5)/ls); cpos=c7; } else if(sd<d){ mt=0.; cid=7.; cpos=c7; }
    d=min(d,min(sd,ld)); } }
  gl+=.003/(.02+abs(d));
  if(d<.0012*t){ hit=1.; mtH=mt; hid=cid; hc=cpos; break; } t+=d*.85; if(t>60.) break; }
vec3 hp=ro+rd*t; vec3 oq=hp-hc;
float fr=0.; float dif=.6;
""" + LCOL(fr="0.") + STARS + """
float wpx=t/(foc*uRes.y); float hw=min(wpx*1.4,.03);
float ra=atan2(oq.z,oq.x)/6.2831*16.; float rr=length(oq.xz)*7.+oq.y*5.;
float dr=(.5-abs(fract(ra)-.5))*6.2831*max(length(oq.xz),.1)/16.; float dq=(.5-abs(fract(rr)-.5))/7.;
float ln=max(1.-smoothstep(hw*.5,hw*1.5,dr),1.-smoothstep(hw*.5,hw*1.5,dq))*hit*step(mtH,.5);
float pt=(1.-smoothstep(hw,hw*2.6,length(vec2(dr,dq))))*hit*step(mtH,.5);
float shade=clamp(.3+oq.y*1.2,0.,1.);
vec3 col=lcol*(sty==9.?pt:ln)+lcol*(.08+.25*shade)*hit*step(mtH,.5)*step(sty,7.5);
col=sty==8.?(vec3(.5,.53,.58)*(.2+.8*shade)+cA*.15)*hit*step(mtH,.5):col;
float chase=.5+.5*sin(hid*1.5708-uT*6.);
col=col+(hsv2rgb(vec3(hue+hid*.07,.8,1.))*(.6+1.6*chase)*P(6)*(1.+aud*2.)-col)*step(.5,mtH)*hit;
col+=lcol*gl*P(10)*.05;
float bk=floor(P(8)+.5); vec3 bg=bgc;
if(bk==1.){ vec2 sp=uv-vec2(0.,.05); float sd=length(sp); float stripes=min(step(.5,fract(sp.y*20.-uT*.4))+step(.06,sp.y),1.);
  bg+=(vec3(1.,.3,.55)+(vec3(1.,.82,.3)-vec3(1.,.3,.55))*clamp(sp.y*2.5+.5,0.,1.))*smoothstep(.3,.29,sd)*stripes*step(-.08,uv.y);
  if(rd.y<-.02){ float tp=(-1.6-ro.y)/rd.y; vec3 fp=ro+rd*tp; vec2 gq=fp.xz+vec2(0.,uT*2.); float pw=tp/(foc*uRes.y)*1.3;
    vec2 gd=(vec2(.5)-abs(fract(gq*.8)-vec2(.5)))/.8; bg=cB*max(1.-smoothstep(pw*.5,pw*1.6,gd.x),1.-smoothstep(pw*.5,pw*1.6,gd.y))*exp(-tp*.03); }
  bg+=cA*.4*exp(-abs(uv.y+.08)*18.); }
if(bk==2.){ bg+=hsv2rgb(vec3(hue+.55,.7,1.))*smoothstep(.2,-.6,uv.y)*.35; vec2 pc=uv-vec2(.45,.22); bg+=hsv2rgb(vec3(hue+.4,.5,1.))*(smoothstep(.19,.18,length(pc))*(.25+.5*fbm(pc*9.))+exp(-max(length(pc)-.19,0.)*25.)*.25); }
col+=bg*(1.-hit);
OUT(vec4(col,1.));""")

# ---------------------------------------------------------------- geometric alien craft
CRAFT_SDF = """  vec3 s=p; s.z-=fly; s.xz=rot(spin)*s.xz; s.yz=rot(tilt)*s.yz; s/=SZ; float cd=9.; float cm=0.;
  if(vr<.5){ // black triangle
    vec3 tq=s; float tri=max(max(abs(tq.y)-.09,tq.z*.5+abs(tq.x)*.866-.75),-tq.z-.75)*.9;
    vec3 c1=vec3(0.,-.1,-.75); vec3 c2=vec3(1.3,-.1,.0); float lt=min(length(s-vec3(0.,-.1,.6))-.12,min(length(vec3(abs(s.x),s.y,s.z)-vec3(.65,-.1,-.38))-.1,length(s-vec3(0.,-.1,-.05))-.14));
    cd=tri; if(lt<cd){ cm=1.; } cd=min(cd,lt); }
  else if(vr<1.5){ // octahedral probe with rings
    float oc=(abs(s.x)+abs(s.y)*.8+abs(s.z)-.85)*.55; vec3 r1=s; r1.xy=rot(uT*1.1)*r1.xy; float rg=length(vec2(length(r1.xz)-1.15,r1.y))-.035;
    vec3 r2=s; r2.yz=rot(uT*.8)*r2.yz; rg=min(rg,length(vec2(length(r2.xy)-1.3,r2.z))-.03); float core=length(s)-.2;
    cd=oc; if(rg<cd){ cm=2.; } cd=min(cd,rg); if(core<cd){ cm=1.; } cd=min(cd,core); }
  else if(vr<2.5){ // cigar mothership with light strips
    vec3 cq=s; cq.x=abs(cq.x); float cig=length(vec3(max(cq.x-1.6,0.),cq.y*1.6,cq.z*1.6))-.38; float fin=max(max(abs(s.y-.25)-.25,abs(s.z)-.03),abs(s.x+1.2)-.3);
    float strip=max(cig-.012,abs(gmod(s.x+.12,.24)-.12)-.03); cd=min(cig,fin); if(strip<cd+.01&&abs(s.y)<.1){ cm=1.; } }
  else if(vr<3.5){ // ring station
    float tor=length(vec2(length(s.xz)-1.4,s.y))-.13; float hub=length(s)-.35; vec3 sq=s; float an=atan2(sq.z,sq.x); float sg=6.2831/6.; float aq=gmod(an+sg*.5,sg)-sg*.5;
    vec2 rq=vec2(length(sq.xz)*cos(aq),length(sq.xz)*sin(aq)); float spoke=max(length(vec2(rq.y,sq.y))-.04,abs(rq.x-.85)-.55);
    float pod=length(vec3(rq.x-1.4,sq.y,rq.y))-.2; cd=min(min(tor,hub),spoke); if(pod<cd){ cm=1.; } cd=min(cd,pod); }
  else { // crystal mothership: two interlocked tetrahedra (star) with a glowing heart
    vec3 a=s; float t1=(max(max(-a.x-a.y-a.z,a.x+a.y-a.z),max(-a.x+a.y+a.z,a.x-a.y+a.z))-.6)*.577;
    float t2=(max(max(a.x+a.y+a.z,-a.x-a.y+a.z),max(a.x-a.y-a.z,-a.x+a.y-a.z))-.6)*.577; float core=length(s)-.18;
    cd=min(t1,t2); if(core<cd){ cm=1.; } cd=min(cd,core); }
  d=cd*SZ; mt=cm;
"""

CRAFT_GEN = ("aliencraft", "Alien Craft", 0xC0C8FF,
 [("Variant",0,4,0),("Style",0,9,0),("Spin",-2,2,.3),("Tilt",-60,60,20),("Lights",0,2,1),("Engines",0,1,.6),
  ("Size",.5,2,1),("Fly-by",0,2,0),("Density",4,30,12),("Hue",0,1,.62),("Glow",0,1,.6),("Audio",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float hue=P(9); float aud=P(11)*(uLow*.8+uBeat*.3);
float foc=1.8; vec3 ro=vec3(0.,0.,-5.); vec3 rd=normalize(vec3(uv,foc));
float spin=uT*P(2); float tilt=RAD(P(3))+sin(uT*.5)*.08; float fly=P(7)>.01?(fract(uT*P(7)*.05)-.5)*-30.:0.;
float t=0.; float hit=0.; float gl=0.; float mtH=0.;
for(int i=0;i<100;i++){ vec3 p=ro+rd*t; float d=9.; float mt=0.;
""" + CRAFT_SDF.replace("SZ", "P(6)") + """  gl+=.004/(.02+abs(d));
  if(d<.0012*t){ hit=1.; mtH=mt; break; } t+=d*.8; if(t>30.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(CRAFT_SDF.replace("SZ", "P(6)")) + """
vec3 oq=hp; oq.z-=fly; oq.xz=rot(spin)*oq.xz; oq.yz=rot(tilt)*oq.yz; oq/=P(6);
float fr=pow(1.-max(dot(nrm,-rd),0.),2.5)*hit; vec3 lg=normalize(vec3(.4,.8,-.5)); float dif=max(dot(nrm,lg),0.)*hit; float spc=pow(max(dot(reflect(rd,nrm),lg),0.),40.)*hit;
""" + LCOL() + STARS + """
float wpx=t/(foc*uRes.y)/P(6); float hw=min(wpx*1.3,.25/P(8));
vec3 gq3=oq*P(8)*.5; vec3 gd=(vec3(.5)-abs(fract(gq3)-vec3(.5)))/(P(8)*.5);
float ln=(1.-smoothstep(hw*.5,hw*1.5,min(min(max(gd.x,gd.y),max(gd.y,gd.z)),max(gd.x,gd.z))));
ln=max(ln,(1.-smoothstep(hw*.5,hw*1.5,min(gd.x,min(gd.y,gd.z))))*.35)*hit*step(mtH,.5);
float pt=(1.-smoothstep(hw,hw*3.,length(gd)))*hit*step(mtH,.5);
vec3 col=lcol*(sty==9.?pt:ln)+lcol*(.05+.2*dif+.6*fr)*hit*step(mtH,.5)*step(sty,7.5);
if(sty==7.){ col*=.7+.3*sin(vUv.y*uRes.y*1.3-uTime*25.); }
vec3 env=reflect(rd,nrm); vec3 metal=(vec3(.12,.13,.16)*(.2+.8*dif)+hsv2rgb(vec3(hue+env.y*.3,.4,1.))*smoothstep(-.2,1.,env.y)*.35+vec3(spc)*1.2+cA*fr*.4)*hit;
col=sty==8.?metal*step(mtH,.5)+col*0.:col;
col=col+(hsv2rgb(vec3(hue+.08+floor(uTime*2.)*0.,.7,1.))*(1.2+aud*2.+sin(uTime*4.)*.3)*P(4)-col)*step(.5,mtH)*step(mtH,1.5)*hit;
col=col+(cB*(1.+aud)-col)*step(1.5,mtH)*hit;
// engine glow behind the craft
vec2 ep=uv-vec2(0.,-.02); col+=cA*exp(-length(ep*vec2(1.,3.))*6.)*P(5)*.35*(1.+aud)*(1.-hit);
col+=lcol*gl*P(10)*.04+bgc*(1.-hit);
OUT(vec4(col,1.));""")

UFO_GENS = [SAUCER_GEN, FLEET_GEN, CRAFT_GEN]
