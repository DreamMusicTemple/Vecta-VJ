"""Third generator pack: 3D morphing shapes, City Flight and Snakes. Same portable dialect as tools/shaderlib.py.

Rules: no helper functions, no arrays, vector bounds for clamp/max/min on vectors, no locals named o / in / half,
no mix() with a scalar weight on vectors (written as a + (b - a) * w so Metal and GLSL read it the same).
Each raymarched source writes its distance function once (SDF strings below). The march loop and the normal
loop both run it, because the dialect has no helper functions.
"""

def _norm_loop(sdf, extra=""):
    """4-tap tetrahedral normal: runs the SDF four times in a loop (no helper functions allowed)."""
    return """vec3 nrm=vec3(0.);
for(int ni=0;ni<4;ni++){ vec3 ek=ni==0?vec3(1.,-1.,-1.):(ni==1?vec3(-1.,-1.,1.):(ni==2?vec3(-1.,1.,-1.):vec3(1.,1.,1.)));
  vec3 p=hp+ek*.0015; float d=0.; float mt=0.; """ + extra + """
""" + sdf + """
  nrm+=ek*d; }
nrm=normalize(nrm);
"""

# ---------------------------------------------------------------- shape set shared by the morphing sources
# Six shapes, blended by weights w0..w5 (computed by the caller); R = size.
# 0 Sphere · 1 Cube · 2 Octahedron · 3 Torus · 4 Cylinder · 5 Blob (rippled sphere)
_SHAPES = """
  float s0=length(p)-R;
  vec3 bq=abs(p)-vec3(R*.78); float s1=length(max(bq,vec3(0.)))+min(max(bq.x,max(bq.y,bq.z)),0.)-R*.06;
  float s2=(abs(p.x)+abs(p.y)+abs(p.z)-R*1.25)*.577;
  float s3=length(vec2(length(p.xz)-R*.78,p.y))-R*.3;
  vec2 cq=vec2(length(p.xz)-R*.68,abs(p.y)-R*.86); float s4=min(max(cq.x,cq.y),0.)+length(max(cq,vec2(0.)))-R*.04;
  float s5=(length(p)-R*.92-R*.16*sin(p.x*5./R+uT*1.3)*sin(p.y*5./R+uT*1.1)*sin(p.z*5./R)*(1.+uLow*BLOBAUD))*.6;
  d=s0*w0+s1*w1+s2*w2+s3*w3+s4*w4+s5*w5;
"""

def _direct():
    """Without Auto Morph, blend Shape A straight into Shape B (no stops at the shapes in between)."""
    out = ""
    for k in range(6):
        out += f"w{k}=auto1>.5?w{k}:(1.-P(2))*step(abs(sa-{k}.),.5)+P(2)*step(abs(sb-{k}.),.5);\n"
    return out

def _weights(s_expr):
    """Weights of the six shapes for a continuous position s in [0,6) (wraps 5 → 0)."""
    out = "float sp=" + s_expr + ";\n"
    for k in range(6):
        out += f"float e{k}=abs(sp-{k}.); e{k}=min(e{k},6.-e{k}); float w{k}=max(0.,1.-e{k});\n"
    return out

# --- Morph Shapes 3D ---------------------------------------------------------------------------
_MORPH_SDF = """  vec3 p0=p; p.xz=rot(ang)*p.xz; p.yz=rot(tilt)*p.yz; p.xz=rot(p.y*P(7))*p.xz;
""" + _SHAPES + """
  d=d+sin(p.x*12.+uT*2.)*sin(p.y*12.)*sin(p.z*12.-uT)*P(11)*.04*R;
  p=p0;
"""
MORPH = ("morph3d", "Morph Shapes 3D", 0x8CF5FF,
 [("Shape A",0,5,0),("Shape B",0,5,1),("Morph",0,1,0),("Auto Morph",0,2,.25),("Spin",0,2,.5),("Tilt",-1,1,.35),
  ("Size",.4,1.4,1),("Twist",-2,2,0),("Audio",0,1,.5),("Hue",0,1,.55),("Glow",0,1,.4),("Ripple",0,1,0)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 ro=vec3(0.,0.,-4.3); vec3 rd=normalize(vec3(uv,1.6));
float ang=uT*P(4); float tilt=P(5)*1.2;
float am=uT*P(3); float hold=floor(am)+smoothstep(.3,.7,fract(am));
float auto1=step(.001,P(3)); float sa=floor(P(0)+.5); float sb=floor(P(1)+.5);
float pos=auto1>.5?gmod(sa+hold,6.):sa+(sb-sa)*P(2);
""" + _weights("pos") + _direct() + """float R=P(6)*(.95+uLow*P(8)*.35+uBeat*P(8)*.08);
float t=0.; float hit=0.; float g=0.;
for(int i=0;i<96;i++){ vec3 p=ro+rd*t; float d=0.;
""" + _MORPH_SDF.replace("BLOBAUD","P(8)") + """
  g+=.012/(.03+abs(d)); if(d<.001){ hit=1.; break; } t+=d*.85; if(t>9.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_MORPH_SDF.replace("BLOBAUD","P(8)")) + """
vec3 lg=normalize(vec3(.6,.8,-.5)); float dif=max(dot(nrm,lg),0.); float fr=pow(1.-max(dot(nrm,-rd),0.),3.);
float spc=pow(max(dot(reflect(rd,nrm),lg),0.),24.);
vec3 base=hsv2rgb(vec3(P(9)+pos*.07+nrm.y*.08,.65,1.));
vec3 col=(base*(.15+.85*dif)+vec3(spc)*.6+hsv2rgb(vec3(P(9)+.25,.7,1.))*fr*.8)*hit;
col+=hsv2rgb(vec3(P(9)+.12,.8,1.))*g*.02*P(10)*(1.+uBeat*.6);
col+=hsv2rgb(vec3(P(9)+.5,.5,.12))*(1.-hit)*(1.-length(uv));
OUT(vec4(col,1.));""")

# --- Morph Swarm 3D: fly through a field of morphing shapes -----------------------------------
_SWARM_SDF = """  vec3 cid=floor((p+vec3(sp2*.5))/sp2);
  vec3 lp=vec3(gmod(p.x+sp2*.5,sp2)-sp2*.5,gmod(p.y+sp2*.5,sp2)-sp2*.5,gmod(p.z+sp2*.5,sp2)-sp2*.5);
  float hc=hash(cid.xy+cid.z*7.31); float an=uT*P(3)*(.5+hc)+hc*6.2831;
  lp.xz=rot(an)*lp.xz; lp.xy=rot(an*.7)*lp.xy;
  float sp=gmod(hc*6.+uT*P(1)*(.6+hc*.8),6.);
""" + "".join(f"  float e{k}=abs(sp-{k}.); e{k}=min(e{k},6.-e{k}); float w{k}=max(0.,1.-e{k});\n" for k in range(6)) + """
  float R=P(2)*sp2*.22*(1.+SPECAT(hc)*P(6)*.6);
  vec3 pk=p; p=lp;
""" + _SHAPES.replace("BLOBAUD","P(6)") + """
  p=pk; mt=hc;
"""
SWARM = ("morphswarm", "Morph Swarm 3D", 0xFF9CF2,
 [("Speed",0,3,.8),("Morph Rate",0,2,.4),("Size",.3,1.2,.8),("Spin",0,2,.6),("Spacing",1.5,5,2.6),("Hue",0,1,.85),
  ("Audio",0,1,.5),("Fog",0,1,.5),("Turn",-1,1,.2)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float sp2=P(4);
vec3 ro=vec3(sp2*.5+sin(uT*.21)*.4,sp2*.5+cos(uT*.17)*.4,uT*P(0)*1.5); vec3 rd=normalize(vec3(uv,1.3));
rd.xz=rot(sin(uT*.15)*P(8)*.6)*rd.xz; rd.xy=rot(uT*P(8)*.1)*rd.xy;
float t=0.; float hit=0.; float mtl=0.;
for(int i=0;i<110;i++){ vec3 p=ro+rd*t; float d=0.; float mt=0.;
""" + _SWARM_SDF + """
  if(d<.002){ hit=1.; mtl=mt; break; } t+=min(d*.8,sp2*.3); if(t>40.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_SWARM_SDF) + """
vec3 lg=normalize(vec3(.4,.9,-.3)); float dif=max(dot(nrm,lg),0.); float fr=pow(1.-max(dot(nrm,-rd),0.),3.);
float fog=exp(-t*(.02+P(7)*.12));
vec3 base=hsv2rgb(vec3(P(5)+mtl*.35,.7,1.));
vec3 bg=hsv2rgb(vec3(P(5)+.5,.6,.1+uLow*.05));
vec3 col=(base*(.2+.8*dif)+vec3(fr)*.5)*hit;
col=hit>.5?bg+(col-bg)*fog:bg;
OUT(vec4(col,1.));""")

# --- Supershape 3D (superformula, morphs between flower, star, cube-ish and blob forms) ---------
_SUPER_SDF = """  vec3 pk=p; p.xz=rot(ang)*p.xz; p.yz=rot(ang*.6)*p.yz;
  float rr=length(p); float th=atan2(p.y,p.x); float ph=asin(clamp(p.z/max(rr,.0001),-1.,1.));
  float c1=pow(abs(cos(mm*th*.25)),n2)+pow(abs(sin(mm*th*.25)),n3); float r1=pow(max(c1,.0001),-1./n1);
  float c2=pow(abs(cos(mm*ph*.25)),n2)+pow(abs(sin(mm*ph*.25)),n3); float r2=pow(max(c2,.0001),-1./n1);
  float sr=R*clamp(r1*r2,.15,1.8);
  d=(rr-sr)*.35;
  p=pk;
"""
SUPER = ("supershape", "Supershape 3D", 0xFFE36B,
 [("Symmetry",0,12,6),("Pinch",.2,8,.6),("Shape",.2,8,1.7),("Morph",0,2,.4),("Spin",0,2,.4),("Size",.4,1.3,.9),
  ("Audio",0,1,.5),("Hue",0,1,.12),("Glow",0,1,.4)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 ro=vec3(0.,0.,-3.2); vec3 rd=normalize(vec3(uv,1.5)); float ang=uT*P(4);
float mo=uT*P(3); float mm=P(0)+sin(mo*.7)*2.*step(.001,P(3));
float n1=max(.2,P(1)+sin(mo)*P(1)*.6*step(.001,P(3))+uLow*P(6)*1.5);
float n2=max(.2,P(2)+cos(mo*.8)*P(2)*.5*step(.001,P(3))); float n3=n2;
float R=P(5)*(1.+uBeat*P(6)*.08);
float t=0.; float hit=0.; float g=0.;
for(int i=0;i<140;i++){ vec3 p=ro+rd*t; float d=0.;
""" + _SUPER_SDF + """
  g+=.01/(.03+abs(d)); if(d<.0008){ hit=1.; break; } t+=d; if(t>8.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_SUPER_SDF) + """
vec3 lg=normalize(vec3(-.5,.8,-.6)); float dif=max(dot(nrm,lg),0.); float fr=pow(1.-max(dot(nrm,-rd),0.),2.5);
float spc=pow(max(dot(reflect(rd,nrm),lg),0.),30.);
vec3 base=hsv2rgb(vec3(P(7)+length(hp)*.25,.7,1.));
vec3 col=(base*(.12+.88*dif)+vec3(spc)*.7+hsv2rgb(vec3(P(7)+.4,.6,1.))*fr*.7)*hit;
col+=hsv2rgb(vec3(P(7)+.08,.8,1.))*g*.015*P(8)*(1.+uBeat*.5);
OUT(vec4(col,1.));""")

# --- City Flight 3D ------------------------------------------------------------------------------
# Buildings on a grid; the camera flies down a street that curves (Turn) and banks (Bank).
# Style: 0 skyscrapers · 1 pyramids · 2 mixed. Cells on the flight path are left empty so the camera never hits a wall.
_CITY_SDF = """  float cs=P(2); vec2 cc=floor(p.xz/cs); vec2 lc=p.xz-(cc+vec2(.5))*cs;
  float czc=(cc.y+.5)*cs; float pxc=P(5)*sin(czc*.035)*14.+P(5)*sin(czc*.011)*20.;
  float hr=hash(cc); float hr2=hash(cc+vec2(17.,3.));
  float hh=(.6+hr*hr*3.4)*P(1)*(1.+SPECAT(fract(hr*3.7))*P(8)*.8);
  float lane=step(abs((cc.x+.5)*cs-pxc),cs*.9);
  float bw=cs*(.26+hr2*.12);
  float sty=floor(P(3)+.5); float pyr=sty>1.5?step(.6,hr2):sty;
  vec3 bq=vec3(abs(lc.x)-bw,p.y-hh*.5,abs(lc.y)-bw); bq.y=abs(p.y-hh*.5)-hh*.5;
  float dbox=length(max(bq,vec3(0.)))+min(max(bq.x,max(bq.y,bq.z)),0.);
  float pr=max(abs(lc.x),abs(lc.y)); float ph=hh*1.25; float pw=bw*1.25;
  float dpy=max((pr*ph+p.y*pw-pw*ph)/sqrt(ph*ph+pw*pw),-p.y);
  float db=pyr>.5?dpy:dbox;
  db=lane>.5?1e3:db;
  float edge=cs*.5-max(abs(lc.x),abs(lc.y));
  mt=p.y<db?0.:(pyr>.5?2.:1.);
  d=min(db,p.y); d=min(d,edge+.06);
"""
CITY = ("cityflight", "City Flight 3D", 0x5FD1FF,
 [("Speed",0,3,1),("Height",.3,2,1),("Block",2,6,3.2),("Style",0,2,0),("Cam Height",0,1,.3),("Turn",-1,1,.4),
  ("Bank",0,1,.5),("Windows",0,1,.7),("Audio",0,1,.4),("Hue",0,1,.58),("Fog",0,1,.5),("Neon",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float z0=uT*P(0)*4.; float cs0=P(2);
float px0=P(5)*sin(z0*.035)*14.+P(5)*sin(z0*.011)*20.;
float dx=P(5)*(cos(z0*.035)*.035*14.+cos(z0*.011)*.011*20.);
float camy=.35+P(4)*P(1)*3.;
vec3 ro=vec3(px0,camy,z0); vec3 rd=normalize(vec3(uv,1.2));
rd.xy=rot(-atan(dx)*P(6)*1.2)*rd.xy;
rd.yz=rot(-.02-P(4)*.28)*rd.yz;
rd.xz=rot(-atan(dx))*rd.xz;
float t=0.; float hit=0.; float mtl=0.;
for(int i=0;i<140;i++){ vec3 p=ro+rd*t; float d=0.; float mt=0.;
""" + _CITY_SDF + """
  if(d<.002){ hit=1.; mtl=mt; break; } t+=d*.85; if(t>90.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_CITY_SDF) + """
float fog=exp(-t*(.008+P(10)*.05));
vec3 sky=hsv2rgb(vec3(P(9)+.05,.6,.08+.25*max(0.,1.-max(rd.y,0.)*3.)));
float stars=step(.997,hash(floor(rd.xy*400.)))*max(rd.y,0.)*3.;
sky+=vec3(stars);
vec2 cel=floor(hp.xz/cs0); float hb=hash(cel);
vec3 nb=abs(nrm); float fu=nb.x>nb.z?hp.z:hp.x;
float wx=step(.3,fract(fu*3.)); float wy=step(.35,fract(hp.y*4.));
float lit=step(1.-P(7),hash(vec2(floor(fu*3.),floor(hp.y*4.))+cel*13.));
float win=wx*wy*lit*(1.-nb.y)*(.7+.3*sin(uT*2.+hb*20.)*uMid);
vec3 wc=hsv2rgb(vec3(P(9)+hb*.15-.05,.45,1.));
vec3 lg=normalize(vec3(.3,.8,-.4)); float dif=max(dot(nrm,lg),0.);
vec3 body=hsv2rgb(vec3(P(9)+.55,.35,.12+.18*dif));
vec3 col=body+wc*win*(mtl>1.5?0.:1.);
float ridge=1.-smoothstep(0.,.08,abs(fract(hp.y*1.5-uT*.5)-.5)*2.-.9);
col+=hsv2rgb(vec3(P(9)+.1+hb*.2,.9,1.))*(mtl>1.5?ridge*P(11)*(.6+uBeat):0.);
float ln=min(abs(fract(hp.x/cs0)-.5),abs(fract(hp.z/cs0)-.5))*cs0;
vec3 gnd=hsv2rgb(vec3(P(9),.8,1.))*(1.-smoothstep(0.,.05,ln))*P(11)*(.5+uLow*P(8))+vec3(.015)+wc*.04*(1.-smoothstep(0.,.5,ln));
col=mtl<.5?gnd:col;
col=hit>.5?sky+(col-sky)*fog:sky;
OUT(vec4(col,1.));""")

# Skins shared by Snakes 3D and Serpent Swirl 3D. In: skin, hu (along body), hv (round body), bf0 (bead frequency),
# fr (fresnel). Out: c1, c2, sk (lit colour), em (self-lit colour).
# 0 plain · 1 bands · 2 diamond back · 3 scales · 4 beads (glowing segments) · 5 zebra · 6 zigzag glyphs · 7 neon
SKIN = """vec3 c1=hsv2rgb(vec3(P(8),.75,.85)); vec3 c2=hsv2rgb(vec3(P(9),.85,1.));
float bands=step(.5,fract(hu*2.5));
float dia=step(.55,abs(fract(hu*2.+hv*.32)-.5)+abs(fract(hu*2.-hv*.32)-.5));
float scl=smoothstep(.0,.35,length(fract(vec2(hu*14.,hv*3.+floor(hu*14.)*.5))-.5));
float bead=abs(sin(hu*bf0));
float zig=abs(fract(hu*3.+abs(fract(hv*.477)-.5)*1.6)-.5);
float zl=1.-smoothstep(.03,.07,abs(zig-.25)); float zd=1.-smoothstep(.05,.09,length(vec2(fract(hu*6.)-.5,fract(hv*1.2)-.5)));
float pat=skin<.5?0.:(skin<1.5?bands:(skin<2.5?dia:step(.5,fract(hu*1.2))*.5));
vec3 sk=c1+(c2-c1)*pat; vec3 em=vec3(0.);
sk=skin>2.5&&skin<3.5?sk*(.35+.65*scl):sk;
sk=skin>3.5&&skin<4.5?c1*.45+c2*.1:sk;
em=skin>3.5&&skin<4.5?(c2*pow(bead,2.5)*1.1+vec3(1.,.9,.6)*pow(bead,14.)*.45)*(.8+uBeat*.5):em;
sk=skin>4.5&&skin<5.5?vec3(.14)+vec3(.8)*step(.5,fract(hu*3.)):sk;
sk=skin>5.5&&skin<6.5?c1*.16:sk;
em=skin>5.5&&skin<6.5?c2*(zl*1.3+zd*.8)*(.8+uMid*.6):em;
sk=skin>6.5?c1*.08:sk;
em=skin>6.5?c2*(fr*2.2+step(.82,fract(hu*2.))*.9)*(1.+uBeat*.6):em;
"""

# --- Snakes 3D -----------------------------------------------------------------------------------
# Style: 0 Slither (ground snakes, camera above) · 1 Swim (sea serpents in open space) · 2 Coil (spiral around a
# column) · 3 Ouroboros (ring snakes). Bodies follow their own path, so the S-curves travel along the body
# like a real snake. Skin: 0 plain · 1 bands · 2 diamond back · 3 scales.
_SNAKE_SDF = """  float sty=floor(P(0)+.5); float n=floor(P(1)+.5); float sl=P(3); float sr=P(4)*.22;
  float sid=clamp(floor(p.z/2.2+.5),-floor(n*.5),floor((n-1.)*.5)); vec3 q=p; q.z-=sid*2.2;
  float hs=hash(vec2(sid,4.1)); float ph=hs*6.2831; float spd=P(2)*(.8+hs*.5);
  float u=0.; float va=0.; float rad=sr;
  if(sty<1.5||sty>3.5){
    d=1e3;
    for(int j=0;j<6;j++){ if(float(j)>=n) break; float sj=float(j)-floor((n-1.)*.5); vec3 qj=p; qj.z-=sj*2.2;
      float hj=hash(vec2(sj,4.1)); float pj=hj*6.2831; float vj=P(2)*(.8+hj*.5);
      float dj=1e3; float uj=0.; float aj=0.; float mj=1.; float rj=sr;
      if(sty<.5){
        float hx=gmod(uT*vj*1.5+hj*13.,15.)-7.5+sl*.5; float xc=clamp(qj.x,hx-sl,hx);
        float zz=sin(xc*P(5)*2.+pj)*P(6)*.6; float k=clamp((hx-xc)/sl,0.,1.);
        rj=sr*(.35+.65*sqrt(1.-k))*(1.+.35*exp(-(hx-xc)*24./sl)); rj*=1.+SPECAT(k*.7)*P(10)*.4;
        vec3 cv=vec3(xc,rj-.45,zz); dj=(length(qj-cv)-rj)*.8; uj=xc; aj=atan2(qj.y-cv.y,qj.z-cv.z);
        float ex=hx-rj*.25; float de=length(vec3(qj.x,qj.y,abs(qj.z-zz))-vec3(ex,cv.y+rj*.45,rj*.45))-rj*.16;
        mj=de<dj?2.:1.; dj=min(dj,de);
      } else if(sty<1.5){
        float hx=gmod(uT*vj*1.5+hj*13.,20.)-10.+sl*.5; float xc=clamp(qj.x,hx-sl,hx);
        float a1=P(5)*1.4; float b1=P(5)*2.; float A1=P(6)*.5; float B1=P(6)*.6; float yo=hj*1.2-.6;
        for(int it=0;it<2;it++){ vec3 c0=vec3(xc,sin(xc*a1+pj+uT)*A1+yo,cos(xc*b1+pj)*B1); vec3 tg=vec3(1.,cos(xc*a1+pj+uT)*a1*A1,-sin(xc*b1+pj)*b1*B1);
          xc=clamp(xc+dot(qj-c0,tg)/dot(tg,tg),hx-sl,hx); }
        float k=clamp((hx-xc)/sl,0.,1.);
        rj=sr*(.3+.7*sqrt(1.-k))*(1.+SPECAT(k*.7)*P(10)*.4); vec3 cv=vec3(xc,sin(xc*a1+pj+uT)*A1+yo,cos(xc*b1+pj)*B1);
        dj=(length(qj-cv)-rj)*.85; uj=xc; aj=atan2(qj.y-cv.y,qj.z-cv.z);
      } else {
        float hx=gmod(uT*vj*1.2+hj*7.,9.)-4.5+sl*.5; float xc=clamp(qj.x,hx-sl,hx);
        float a1=P(5)*.9; float b1=P(5)*.6; float A1=P(6)*.7; float B1=P(6)*1.4;
        for(int it=0;it<3;it++){ vec3 c0=vec3(xc,sin(xc*a1+pj+uT*.6)*A1,cos(xc*b1+pj)*B1); vec3 tg=vec3(1.,cos(xc*a1+pj+uT*.6)*a1*A1,-sin(xc*b1+pj)*b1*B1);
          xc=clamp(xc+dot(qj-c0,tg)/dot(tg,tg),hx-sl,hx); }
        float k=clamp((hx-xc)/sl,0.,1.);
        rj=sr*1.5*(.35+.65*sqrt(1.-k))*(1.+SPECAT(k*.7)*P(10)*.4); vec3 cv=vec3(xc,sin(xc*a1+pj+uT*.6)*A1,cos(xc*b1+pj)*B1);
        dj=(length(qj-cv)-rj)*.85; uj=xc; aj=atan2(qj.y-cv.y,qj.z-cv.z);
      }
      if(dj<d){ d=dj; u=uj; va=aj; mt=mj; rad=rj; } }
  } else if(sty<2.5){
    float cx=clamp(floor(p.x/2.+.5),-floor(n*.5),floor((n-1.)*.5)); vec3 cq=p; cq.x-=cx*2.; hs=hash(vec2(cx,9.3)); ph=hs*6.2831;
    float yc=clamp(cq.y,-sl*.5,sl*.5); float aa=yc*P(5)*3.+uT*spd*2.+ph;
    float cr=.55+P(6)*.4+sin(yc*3.+uT*2.)*.08; vec3 cv=vec3(cos(aa)*cr,yc,sin(aa)*cr);
    float k=clamp((sl*.5-yc)/sl,0.,1.); rad=sr*(.4+.6*sqrt(k))*(1.+SPECAT(k*.7)*P(10)*.4);
    d=(length(cq-cv)-rad)*.45; u=yc*2.; va=atan2(cq.y-cv.y,length(cq.xz)-cr); mt=1.;
    float pole=length(cq.xz)-.08; mt=pole<d?3.:1.; d=min(d,pole);
  } else {
    vec3 cq=q; float aa=atan2(cq.z,cq.x); float rr=.9;
    float wv=sin(aa*floor(P(5)*4.+2.)-uT*spd*3.+ph)*P(6)*.18;
    float yy=cos(aa*floor(P(5)*4.+2.)-uT*spd*3.+ph)*P(6)*.12;
    float k=gmod(aa+uT*spd*.5,6.2831)/6.2831; rad=sr*(.35+.65*k)*(1.+SPECAT(k*.7)*P(10)*.4);
    d=(length(vec2(length(cq.xz)-rr-wv,cq.y-yy))-rad)*.6; u=aa*1.4; va=atan2(cq.y-yy,length(cq.xz)-rr-wv); mt=1.;
  }
  float skn=floor(P(7)+.5); float bf=3.1416/max(sr*2.1,.02);
  d+=(skn>3.5&&skn<4.5&&mt>.5&&mt<1.5)?rad*.3*(1.-abs(sin(u*bf))):0.;
  float fl=p.y+.45+(sty>3.5?40.:(sty>.5?2.:0.)); mt=fl<d?0.:mt; d=min(d,fl);
"""
SNAKES = ("snakes3d", "Snakes 3D", 0x6BFF7A,
 [("Style",0,4,0),("Snakes",1,6,3),("Speed",0,3,1),("Length",1,8,4),("Thickness",.3,2,1),("Wiggle",.2,2,1),
  ("Swing",0,2,1),("Skin",0,7,2),("Hue",0,1,.32),("Pattern Hue",0,1,.12),("Audio",0,1,.5),("Camera",-1,1,.2)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float sty0=floor(P(0)+.5);
float ca=uT*.1*P(11)+P(11)*.8;
vec3 ro=sty0<.5?vec3(0.,2.3,-5.2):(sty0<1.5?vec3(0.,1.,-6.):(sty0<2.5?vec3(0.,.4,-5.5):(sty0<3.5?vec3(0.,2.4,-3.6):vec3(0.,.6,-6.))));
ro.xz=rot(ca)*ro.xz; vec3 ta=vec3(0.,sty0<.5?-.3:0.,0.);
vec3 fw=normalize(ta-ro); vec3 rt=normalize(cross(vec3(0.,1.,0.),fw)); vec3 up=cross(fw,rt);
vec3 rd=normalize(fw*1.5+rt*uv.x+up*uv.y);
float t=0.; float hit=0.; float mtl=0.; float hu=0.; float hv=0.;
for(int i=0;i<130;i++){ vec3 p=ro+rd*t; float d=0.; float mt=0.;
""" + _SNAKE_SDF + """
  if(d<.002){ hit=1.; mtl=mt; hu=u; hv=va; break; } t+=d; if(t>30.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_SNAKE_SDF) + """
vec3 lg=normalize(vec3(.4,.9,-.4)); float dif=max(dot(nrm,lg),0.); float fr=pow(1.-max(dot(nrm,-rd),0.),3.);
float spc=pow(max(dot(reflect(rd,nrm),lg),0.),40.);
float skin=floor(P(7)+.5); float bf0=3.1416/max(P(4)*.22*2.1,.02);
""" + SKIN + """
float belly=smoothstep(.2,-.6,nrm.y); sk=skin<3.5?sk+(vec3(.85,.8,.6)-sk)*belly*.5:sk;
vec3 col=sk*(.18+.82*dif)+vec3(spc)*.5+c2*fr*.35*(skin>3.5&&skin<4.5?0.:1.)+em;
col=mtl>1.5&&mtl<2.5?vec3(1.,.9,.2)*(1.5+uBeat*2.):col;
col=mtl>2.5?vec3(.25)*(.3+.7*dif):col;
vec2 gp=hp.xz; float chk=step(.5,fract((floor(gp.x*1.)+floor(gp.y*1.))*.5));
vec3 gnd=hsv2rgb(vec3(P(8)+.5,.3,.06+.05*chk))*(.4+.6*dif);
col=mtl<.5?gnd:col;
float fog=exp(-t*.06);
vec3 bg=hsv2rgb(vec3(P(8)+.6,.6,.04+.07*(1.-length(uv))));
col=hit>.5?bg+(col-bg)*fog:bg;
OUT(vec4(col,1.));""")

GENS_3D = [MORPH, SWARM, SUPER, CITY, SNAKES]
