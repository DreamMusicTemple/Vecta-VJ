"""Maya & Aztec: Mesoamerican sources in 2D and 3D — the carved sun-stone calendar, step pyramids, rain-god
and codex masks, temple friezes. Same portable dialect as tools/shaderlib.py.

All designs are procedural and original: they draw on the shared visual vocabulary of ancient Mesoamerican
art (concentric calendar rings, day-sign cartouches, sun rays, fire-serpent bands, goggle-eyed rain-god masks,
stepped-fret friezes, terraced pyramids with serpent balustrades) — ancient public-domain motifs — and do not
trace any modern illustration.

The dialect has no helper functions, so the shape helpers below are Python functions that write inline code.
"""
from gens_3d import _norm_loop

CAT_MESO = "Maya & Aztec"

# ---------------------------------------------------------------- 2D shape helpers (emit code)
def box2(p, s):
    """Signed distance of 2D point p to a box with half-size s (both code strings)."""
    return f"(length(max(abs({p})-({s}),vec2(0.)))+min(max(abs({p}).x-({s}).x,abs({p}).y-({s}).y),0.))"

def raise_(d, hgt):
    """Raise the relief to height hgt inside shape d (soft bevelled edge of width bv)."""
    return f"h=max(h,({hgt})*(1.-smoothstep(-bv,bv,{d})));\n"

def cut(d, hgt):
    """Carve a groove down to height hgt inside shape d."""
    return f"h=min(h,({hgt})+(h-({hgt}))*smoothstep(-bv,bv,{d}));\n"

# A carved glyph in a cartouche. G = local coords (about ±1), S = seed, B = base height of the cartouche.
_GLYPH = """{ vec2 gg=G; float s1=hash(vec2(S,1.7)), s2=hash(vec2(S,2.3)), s3=hash(vec2(S,3.1)), s4=hash(vec2(S,4.9));
  float fr=abs(""" + box2("gg", "vec2(.82)") + """-.0)-.11; h=max(h,(B+.07)*(1.-smoothstep(-bv,bv,fr)));
  float gd=9.;
  if(s1<.34){ gd=abs(length(gg-vec2(0.,.12))-.32)-.09; gd=min(gd,length(gg-vec2(0.,.12))-.11); }
  else if(s1<.67){ vec2 bq=gg; bq.y=gmod(bq.y+.18,.36)-.18; gd=""" + box2("bq", "vec2(.5,.07)") + """; gd=max(gd,abs(gg.y)-.5); }
  else { float ar=length(gg); float an=atan2(gg.y,gg.x); gd=abs(gmod(ar*3.2-an/6.2831,1.)-.5)/3.2-.07; gd=max(gd,ar-.62); }
  if(s2>.45){ gd=min(gd,length(vec2(abs(gg.x)-.38,gg.y+.6))-.1); }
  if(s3>.6){ gd=min(gd,""" + box2("(gg-vec2(0.,.62))", "vec2(.42,.05)") + """); }
  if(s4>.7){ gd=min(gd,length(gg-vec2(.5,.5))-.09); }
  h=max(h,(B+.06)*(1.-smoothstep(-bv,bv,gd))); }
"""

def glyph(g, seed, base):
    return _GLYPH.replace("G", g).replace("S", seed).replace("B", base)

# ---------------------------------------------------------------- Sun stone height field
# In: sp (disc space, rim radius 1), angles rA (inner rings) rB (day signs) rC (rays) rD (serpents), bv.
# Out: h (relief height 0…~.42), reg (ring region 0…6), gid (day-sign cell, −1 elsewhere).
SUN_H = """
float r=length(sp); float ang=atan2(sp.x,sp.y);
float h=.2*(1.-smoothstep(1.-bv,1.+bv,r)); float reg=6.; float gid=-1.;
// concentric raised dividers between the rings
float rd=min(min(abs(r-.245),abs(r-.42)),min(min(abs(r-.52),abs(r-.575)),min(abs(r-.725),abs(r-.985))));
h=max(h,.27*(1.-smoothstep(.011-bv,.011+bv,rd))*step(r,1.));
if(r<.243){ reg=0.;
  vec2 f=sp/.243; vec2 fm=vec2(abs(f.x),f.y);
  h=max(h,.12);
""" + raise_("(length(f/vec2(.6,.74))-1.)*.6", ".28") + """
""" + raise_("abs(length(fm-vec2(.27,.16))-.13)-.04", ".38") + raise_("length(fm-vec2(.27,.16))-.05", ".4") + """
""" + raise_(box2("(f-vec2(0.,-.02))", "vec2(.07,.16)"), ".4") + """
""" + raise_(box2("(f-vec2(0.,-.36))", "vec2(.26,.075)"), ".36") + """
  { vec2 tq=f-vec2(0.,-.36); tq.x=gmod(tq.x+.065,.13)-.065; h=min(h,.3+.06*smoothstep(-bv,bv,abs(tq.x)-.012)); }
  { vec2 tg=f-vec2(0.,-.62); float tw=.1*(1.-smoothstep(-.2,.25,-tg.y)); float td=max(abs(tg.x)-tw,abs(tg.y)-.24); h=max(h,.4*(1.-smoothstep(-bv,bv,td))); }
""" + raise_("abs(length(fm-vec2(.76,-.08))-.13)-.045", ".34") + raise_(box2("(f-vec2(0.,.62))", "vec2(.46,.07)"), ".34") + """
  { vec2 dq=f-vec2(0.,.62); dq.x=gmod(dq.x+.1,.2)-.1; h=min(h,.28+.06*smoothstep(-bv,bv,length(dq)-.035)); }
""" + raise_("abs(length(f)-.95)-.04", ".3") + """
}
else if(r<.42){ reg=1.;
  float aa=ang+rA; float sec=1.5708;
  // diagonal cartouches (the four movements) and cardinal arrows
  float aq=gmod(aa+.7854,sec)-.7854; vec2 cdq=vec2(sin(aq),cos(aq))*r-vec2(0.,.332);
  float cs=""" + box2("cdq", "vec2(.075)") + """;
  float ed=gmod(aa,sec)-.7854; vec2 eq=vec2(sin(ed),cos(ed))*r-vec2(0.,.332);
  float car=""" + box2("eq", "vec2(.078)") + """; h=max(h,.22*(1.-smoothstep(-bv,bv,car)));
  vec2 gq=eq/.078; float sd=floor(gmod(aa,6.2831)/sec);
""" + glyph("gq", "(sd+11.)", ".2") + """
  float tri=max(abs(cdq.x)-.06*(1.-clamp((cdq.y+.08)/.16,0.,1.)),abs(cdq.y)-.08); h=max(h,.3*(1.-smoothstep(-bv,bv,tri)));
  h=max(h,.26*(1.-smoothstep(-bv,bv,length(cdq-vec2(0.,-.06))-.022)));
  h=max(h,.16);
}
else if(r<.52){ reg=2.;
  float aa=ang+rB; float n=20.; float cw=6.2831/n; float ci=floor(gmod(aa,6.2831)/cw); float la=(fract(gmod(aa,6.2831)/cw)-.5);
  vec2 cq=vec2(la*cw*.47,r-.47)/.046; gid=ci;
  h=max(h,.15);
  h=max(h,.2*(1.-smoothstep(-bv,bv,(""" + box2("cq", "vec2(.98,.98)") + """)*.046)));
""" + glyph("cq", "ci", ".2") + """
}
else if(r<.575){ reg=3.;
  float aa=ang+rA; float n=48.; float cw=6.2831/n; float la=(fract(gmod(aa,6.2831)/cw)-.5); vec2 cq=vec2(la*cw*.547,r-.547);
  h=max(h,.14);
  h=max(h,.22*(1.-smoothstep(-bv,bv,abs(""" + box2("cq", "vec2(.017,.017)") + """)-.0045)));
  h=max(h,.24*(1.-smoothstep(-bv,bv,length(cq)-.006)));
}
else if(r<.725){ reg=4.;
  float aa=ang+rC; float sec=.7854; float la=gmod(aa+sec*.5,sec)-sec*.5; vec2 rq=vec2(sin(la),cos(la))*r;
  float t0=clamp((rq.y-.58)/.145,0.,1.); float ray=abs(rq.x)-.1*(1.-t0); ray=max(ray,-(rq.y-.58)); ray=max(ray,rq.y-.725);
  float lb=gmod(aa,sec)-sec*.5; vec2 sq=vec2(sin(lb),cos(lb))*r; float t1=clamp((sq.y-.58)/.1,0.,1.); float sr=max(abs(sq.x)-.045*(1.-t1),max(-(sq.y-.58),sq.y-.68));
  h=max(h,.13);
  h=max(h,.34*(1.-smoothstep(-bv,bv,ray)));
  h=max(h,.28*(1.-smoothstep(-bv,bv,abs(ray+.022)-.006)));
  h=max(h,.27*(1.-smoothstep(-bv,bv,sr)));
  { float bn=64.; float bw=6.2831/bn; float bl=(fract(gmod(aa,6.2831)/bw)-.5)*bw*.587; h=max(h,.25*(1.-smoothstep(-bv,bv,length(vec2(bl,r-.587))-.007))); }
}
else if(r<.985){ reg=5.;
  float aa=ang+rD; float n=28.; float cw=6.2831/n; float ab=gmod(aa,6.2831); float ci=floor(ab/cw); float la=(fract(ab/cw)-.5)*cw;
  vec2 sq=vec2(la*.855,r-.855);
  h=max(h,.15);
  // fire-serpent body: segments with flame tabs on the outside
  h=max(h,.26*(1.-smoothstep(-bv,bv,""" + box2("sq", "vec2(.082,.088)") + """)));
  h=min(h,.18+.08*smoothstep(-bv,bv,abs(""" + box2("sq", "vec2(.055,.058)") + """)-.008));
  h=max(h,.3*(1.-smoothstep(-bv,bv,length(sq-vec2(0.,.0))-.022)));
  { vec2 fq=vec2(abs(sq.x)-.05,sq.y-.105); float fl=max(abs(fq.x)-.03*(1.-clamp((fq.y+.02)/.06,0.,1.)),abs(fq.y)-.03); h=max(h,.28*(1.-smoothstep(-bv,bv,fl))); }
  // the two serpent heads meeting at the bottom, the date cartouche at the top
  float ap=abs(gmod(ang+3.1416,6.2831)-3.1416);
  if(ap<.3){ vec2 hq=vec2(abs(sp.x)-.13,sp.y+.855); float hh=(length(hq/vec2(1.,.8))-.13)*.8; h=max(h,.3*(1.-smoothstep(-bv,bv,hh)));
    h=min(h,.22+.08*smoothstep(-bv,bv,length(hq-vec2(-.02,.03))-.03)); h=max(h,.32*(1.-smoothstep(-bv,bv,length(hq-vec2(-.02,.03))-.012))); }
  if(abs(ang)<.16){ vec2 tq=(sp-vec2(0.,.855))/.11; h=max(h,.24*(1.-smoothstep(-bv,bv,(""" + box2("tq", "vec2(.95)") + """)*.11)));
""" + glyph("tq", "77.", ".24") + """  }
}
else { reg=6.; float bn=96.; float bw=6.2831/bn; float bl=(fract(gmod(ang,6.2831)/bw)-.5)*bw; h=max(h,.22*(1.-smoothstep(-bv,bv,length(vec2(bl,r-.993))-.006))*step(r,1.)); }
h*=step(r,1.004);
"""

_SUN_COMMON = """float sty=floor(P(0)+.5); float aud=P(9)*(uLow*.8+uBeat*.3);
float rA=uT*P(1)*.3+uT*P(2)*.12; float rB=uT*P(1)*.3-uT*P(2)*.2; float rC=uT*P(1)*.3+uT*P(2)*.28+uBeat*P(9)*.02; float rD=uT*P(1)*.3-uT*P(2)*.07;
float chase=floor(gmod(uPhase,20.));
"""

# Colour a relief point: h0, nrm (vec3), reg0, gid0, sp0, lg; writes col.
_SUN_SHADE = """
float wear=P(10);
float tx=fbm(sp0*7.)*.6+vnoise(sp0*55.)*.4; float pit=smoothstep(.62,.8,vnoise(sp0*28.+3.))*wear;
float dif=max(dot(nrm,lg),0.); float ao=.35+.65*smoothstep(.08,.34,h0);
float spc=pow(max(dot(reflect(vec3(0.,0.,-1.),nrm),lg),0.),18.);
float lum=clamp((.12+.88*dif)*ao*(1.-.25*tx*wear-.35*pit),0.,1.);
vec3 hc=hsv2rgb(vec3(P(7),.55,1.));
vec3 stone=vec3(.03,.05,.1)+(vec3(.78,.86,.98)-vec3(.03,.05,.1))*pow(lum,1.15);
stone=stone+(hc-stone)*.12*lum;
vec3 gold=(vec3(.12,.06,.01)+(vec3(1.,.8,.38)-vec3(.12,.06,.01))*lum)+vec3(1.,.9,.6)*spc*.9;
vec3 jade=(vec3(.0,.06,.04)+(vec3(.35,.95,.7)-vec3(.0,.06,.04))*lum)*(.85+.3*tx)+vec3(.8,1.,.9)*spc*.5;
float edge=clamp(length(nrm.xy)*1.6,0.,1.); float lev=smoothstep(.2,.3,h0);
vec3 neon=hsv2rgb(vec3(P(7)+reg0*.08+uT*.02,.85,1.))*edge*(1.2+aud)+hsv2rgb(vec3(P(7)+.5,.7,1.))*lev*.07;
float ink=step(.5,smoothstep(.17,.25,h0)*(.6+.4*dif)+edge*.35); vec3 inkc=vec3(ink)*(.93+.07*tx);
col=stone; col=sty==1.?gold:col; col=sty==2.?jade:col; col=sty==3.?neon:col; col=sty==4.?inkc:col;
// chase lights in the day signs, glow on the beat in the sun rays
float lit=(gid0==chase?1.:0.)*P(6); float rays=reg0==4.?1.:0.;
vec3 gc=hsv2rgb(vec3(P(7)+.08,.7,1.));
col+=gc*lit*(.35+.65*lev)*(sty==4.?0.:1.)*1.3;
col+=gc*rays*lev*uBeat*P(9)*.6*P(8);
"""

def _sun_eval(hcode):
    """Evaluate the height field three times (centre, +x, +y) for a finite-difference normal."""
    return """float h0=0.,hx=0.,hy=0.,reg0=0.,gid0=-1.;
for(int k=0;k<3;k++){ vec2 sp=sp0+(k==1?vec2(ee,0.):(k==2?vec2(0.,ee):vec2(0.)));
""" + hcode + """  if(k==0){ h0=h; reg0=reg; gid0=gid; } else if(k==1){ hx=h; } else { hy=h; } }
"""

SUNSTONE = ("sunstone", "Sun Stone", 0xA9C4E8,
 [("Style",0,4,0),("Spin",-1,1,.05),("Rings",-1,1,.25),("Light",0,2,.35),("Depth",0,2,1),("Zoom",.5,3,1),
  ("Chase",0,1,.7),("Hue",0,1,.58),("Glow",0,1,.6),("Audio",0,1,.5),("Wear",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
""" + _SUN_COMMON + """
float zm=P(5)*(1.+uBeat*P(9)*.02); vec2 sp0=uv*2.08/zm; float ee=2.08/zm/uRes.y; float bv=max(.0035,ee*1.2);
""" + _sun_eval(SUN_H) + """
vec3 nrm=normalize(vec3(-(hx-h0)/ee*P(4)*.3,-(hy-h0)/ee*P(4)*.3,1.));
float la=uT*P(3)*.6+.8; vec3 lg=normalize(vec3(cos(la)*.8,sin(la)*.8,.75));
vec3 col=vec3(0.);
""" + _SUN_SHADE + """
float out1=smoothstep(1.,1.01,length(sp0));
vec3 bg=hsv2rgb(vec3(P(7),.5,.06))*(1.-length(uv)*.8);
if(sty==3.){ bg=hsv2rgb(vec3(P(7)+.5,.8,1.))*exp(-abs(length(sp0)-1.)*14.)*.35*P(8)*(1.+aud); }
if(sty==4.){ bg=vec3(.93); }
col=col*(1.-out1)+bg*out1;
OUT(vec4(col,1.));""")

# ---------------------------------------------------------------- Sun Stone 3D: the relief as a real slab
SUNSTONE3D = ("sunstone3d", "Sun Stone 3D", 0x8FB3E0,
 [("Style",0,4,0),("Spin",-1,1,.08),("Rings",-1,1,.25),("Orbit",0,2,.3),("Tilt",-60,60,25),("Explode",0,1,0),
  ("Depth",0,2,1),("Chase",0,1,.7),("Hue",0,1,.58),("Glow",0,1,.6),("Audio",0,1,.5),("Wear",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float sty=floor(P(0)+.5); float aud=P(10)*(uLow*.8+uBeat*.3);
float rA=uT*P(1)*.3+uT*P(2)*.12; float rB=uT*P(1)*.3-uT*P(2)*.2; float rC=uT*P(1)*.3+uT*P(2)*.28; float rD=uT*P(1)*.3-uT*P(2)*.07;
float chase=floor(gmod(uPhase,20.));
float yaw=sin(uT*P(3)*.4)*.9*P(3)+uT*P(3)*.15; float tilt=RAD(P(4))+sin(uT*.23)*.08;
float ex=P(5)*(.6+.4*sin(uT*.8))+P(5)*uBeat*P(10)*.3; float dep=P(6)*.11;
vec3 ro=vec3(0.,0.,-3.2); vec3 rd=normalize(vec3(uv,1.6));
float t=0.; float hit=0.; float bv=.004; float tend=6.;
{ float bb=dot(ro,rd); float cc=dot(ro,ro)-1.4*1.4-ex*ex*.4; float hb=bb*bb-cc; if(hb>0.){ t=max(0.,-bb-sqrt(hb)); tend=-bb+sqrt(hb); } else { t=9.; tend=0.; } }
float h=0.; float reg=0.; float gid=-1.;
for(int i=0;i<64;i++){ if(t>tend) break; vec3 p=ro+rd*t; float d=0.;
  vec3 q=p; q.xz=rot(yaw)*q.xz; q.yz=rot(tilt)*q.yz; vec2 sp=vec2(-q.x,q.y);
  float rr=length(sp); float lyr=rr<.245?0.:(rr<.52?1.:(rr<.725?2.:3.)); float zo=-ex*(3.-lyr)*.12*(1.+.3*sin(uT+lyr));
""" + SUN_H + """
  float zz=q.z-zo; float top=-h*dep/.42*1.2; float slab=max(zz-.06,top-zz); d=max(slab,rr-1.)*.55;
  if(d<.0012){ hit=1.; break; } t+=max(d*1.1,.002); }
vec3 hp=ro+rd*t;
vec3 nrm=vec3(0.); float h0=0.; float reg0=0.; float gid0=-1.; vec2 sp0=vec2(0.);
for(int ni=0;ni<4;ni++){ vec3 ek=ni==0?vec3(1.,-1.,-1.):(ni==1?vec3(-1.,-1.,1.):(ni==2?vec3(-1.,1.,-1.):vec3(1.,1.,1.)));
  vec3 p=hp+ek*.002; float d=0.;
  vec3 q=p; q.xz=rot(yaw)*q.xz; q.yz=rot(tilt)*q.yz; vec2 sp=vec2(-q.x,q.y);
  float rr=length(sp); float lyr=rr<.245?0.:(rr<.52?1.:(rr<.725?2.:3.)); float zo=-ex*(3.-lyr)*.12*(1.+.3*sin(uT+lyr));
""" + SUN_H + """
  float zz=q.z-zo; float top=-h*dep/.42*1.2; float slab=max(zz-.06,top-zz); d=max(slab,rr-1.)*.55;
  nrm+=ek*d; if(ni==0){ h0=h; reg0=reg; gid0=gid; sp0=sp; } }
nrm=normalize(nrm);
vec3 lg=normalize(vec3(.6,.7,-.8)); lg.xz=rot(uT*.2)*lg.xz;
vec3 col=vec3(0.);
// reuse the 2D shading: the relief normal is the 3D normal here
float wear=P(11);
float tx=fbm(sp0*7.)*.6+vnoise(sp0*55.)*.4; float pit=smoothstep(.62,.8,vnoise(sp0*28.+3.))*wear;
float dif=max(dot(nrm,lg),0.); float ao=.35+.65*smoothstep(.08,.34,h0);
float spc=pow(max(dot(reflect(rd,nrm),lg),0.),18.); float fr=pow(1.-max(dot(nrm,-rd),0.),3.);
float lum=clamp((.1+.9*dif)*ao*(1.-.25*tx*wear-.35*pit),0.,1.);
vec3 hc=hsv2rgb(vec3(P(8),.55,1.));
vec3 stone=vec3(.03,.05,.1)+(vec3(.78,.86,.98)-vec3(.03,.05,.1))*pow(lum,1.15); stone=stone+(hc-stone)*.12*lum;
vec3 gold=(vec3(.12,.06,.01)+(vec3(1.,.8,.38)-vec3(.12,.06,.01))*lum)+vec3(1.,.9,.6)*spc*1.2;
vec3 jade=(vec3(.0,.06,.04)+(vec3(.35,.95,.7)-vec3(.0,.06,.04))*lum)*(.85+.3*tx)+vec3(.8,1.,.9)*spc*.6;
float lev=smoothstep(.2,.3,h0);
float edge=clamp((1.-abs(dot(nrm,-rd)))*2.2-.4,0.,1.)+fr;
vec3 neon=hsv2rgb(vec3(P(8)+reg0*.08+uT*.02,.85,1.))*clamp(edge,0.,1.)*(1.2+aud)+hsv2rgb(vec3(P(8)+.5,.7,1.))*lev*.1;
float ink=step(.5,lum*.9+lev*.25); vec3 inkc=vec3(ink);
col=stone; col=sty==1.?gold:col; col=sty==2.?jade:col; col=sty==3.?neon:col; col=sty==4.?inkc:col;
float lit=(gid0==chase?1.:0.)*P(7); vec3 gc=hsv2rgb(vec3(P(8)+.08,.7,1.));
col+=gc*lit*(.35+.65*lev)*1.3*(sty==4.?0.:1.); col+=gc*(reg0==4.?1.:0.)*lev*uBeat*P(10)*.6*P(9);
col*=hit;
vec3 bg=hsv2rgb(vec3(P(8),.6,.08))*(1.-length(uv)*.9); bg+=hc*exp(-length(uv)*2.5)*.12*P(9)*(1.+aud);
if(sty==4.){ bg=vec3(.92); }
col=col+bg*(1.-hit);
OUT(vec4(col,1.));""")

MESO_GENS = [SUNSTONE, SUNSTONE3D]

# ---------------------------------------------------------------- 3D helpers (emit code)
_k = [0]
def _w():
    _k[0] += 1
    return f"_m{_k[0]}"

def U(dexpr, mat):
    """Hard union of a part (with material id) into d / mt."""
    v = _w()
    return f"{{ float {v}={dexpr}; if({v}<d){{ d={v}; mt={mat}.; }} }}\n"

def rb3(p, c, s, r):
    """Rounded box distance expression."""
    return (f"(length(max(abs({p}-vec3({c[0]},{c[1]},{c[2]}))-vec3({s[0]},{s[1]},{s[2]}),vec3(0.)))"
            f"+min(max(abs({p}-vec3({c[0]},{c[1]},{c[2]})).x-{s[0]},max(abs({p}-vec3({c[0]},{c[1]},{c[2]})).y-{s[1]},abs({p}-vec3({c[0]},{c[1]},{c[2]})).z-{s[2]})),0.)-{r})")

def el3(p, c, r):
    m = min(r)
    return f"((length(({p}-vec3({c[0]},{c[1]},{c[2]}))/vec3({r[0]},{r[1]},{r[2]}))-1.)*{m})"

def cap3(p, a, b, r):
    """Capsule distance expression (radius may be an expression of the local parameter `hh`)."""
    v = _w()
    return (f"{{ vec3 {v}a={p}-vec3({a[0]},{a[1]},{a[2]}); vec3 {v}b=vec3({b[0]-a[0]},{b[1]-a[1]},{b[2]-a[2]}); "
            f"float hh=clamp(dot({v}a,{v}b)/dot({v}b,{v}b),0.,1.); cd=length({v}a-{v}b*hh)-({r}); }}\n")

# ---------------------------------------------------------------- Rain God Mask 3D
# Materials: 0 turquoise mosaic · 1 eye glow · 2 gold · 3 red · 4 bone white · 5 rope · 6 mouth glow · 7 dark stone
_MASK_SDF = """  vec3 q=p-vec3(0.,.05,0.); q.xz=rot(yaw)*q.xz; q.yz=rot(pitch)*q.yz; q.y-=sin(uT*.6)*.04*SW;
  vec3 m=vec3(abs(q.x),q.y,q.z); d=9.; mt=0.; float cd=0.;
  // face plate: a rounded block, gently domed at the front
  float fp=""" + rb3("q", (0, -.08, .05), (.5, .52, .14), ".14") + """; fp=min(fp,""" + el3("q", (0, -.1, -.02), (.62, .7, .3)) + """);
  { float sk=length(m-vec3(.29,.14,-.3))-.17; fp=max(fp,-sk); }
  { vec2 mo=vec2(q.x,q.y+.45-JAW*.06); float mc=length(max(abs(mo)-vec2(.27,.06+JAW*.07),vec2(0.)))-.03; fp=max(fp,-max(mc,abs(q.z+.2)-.3)); }
""" + U("fp", 0) + """
  // goggle rings around the eyes
""" + U("length(vec2(length((m-vec3(.29,.14,-.3)).xy)-.2,(m-vec3(.29,.14,-.3)).z))-.062", 0) + """
  // glowing eyes deep in the sockets
""" + U("length(m-vec3(.29,.14,-.18))-.13", 1) + """
  // brow band and nose
""" + U(rb3("q", (0, .3, -.27), (.44, .025, .05), ".03"), 0) + """
""" + U(rb3("q", (0, -.06, -.33), (".05+.03*clamp(-q.y-.06,0.,.25)*3.", .2, .06), ".04").replace('".05', '.05').replace('3."', '3.'), 0) + """
  { float nb=length((m-vec3(.07,-.24,-.34))/vec3(1.,.8,1.))-.065; """ + U("nb", 0).strip() + """ }
  // upper lip band, teeth row, fangs
""" + U(rb3("q", (0, -.37, -.3), (.33, .045, .06), ".035"), 0) + """
  { vec3 tq=q-vec3(0.,-.46,-.3); tq.x=gmod(tq.x+.0425,.085)-.0425; float th=""" + rb3("tq", (0, 0, 0), (.026, .038, .03), ".012") + """; th=max(th,abs(q.x)-.21); """ + U("th", 4).strip() + """ }
""" + cap3("m", (.27, -.42, -.3), (.24, -.7, -.32), ".055*(1.-hh*.9)") + U("cd", 4) + """
  // lower jaw / tongue plates (open on the beat)
  { vec3 jq=q-vec3(0.,-.62-JAW*.1,-.18); float jw=""" + rb3("jq", (0, 0, 0), (".3-.12*clamp(-jq.y*4.,0.,1.)", .1, .1), ".05") + """; """ + U("jw", 0).strip() + """
    vec3 tg=q-vec3(0.,-.86-JAW*.12,-.2); float tt=""" + rb3("tg", (0, 0, 0), (".12-.06*clamp(-tg.y*5.,0.,1.)", .1, .05), ".03") + """; tt=max(tt,-(length(vec2(abs(tg.x)-.08,tg.y+.12))-.05)); """ + U("tt", 0).strip() + """ }
""" + U("max(length(vec2(q.x*.6,q.y+.5-JAW*.03))-.13,abs(q.z+.12)-.12)", 6) + """
  // headband with gold plaques
""" + U(rb3("q", (0, .5, -.08), (.68, .085, .2), ".03"), 0) + """
  { vec3 gq=q-vec3(0.,.5,-.3); gq.x=gmod(gq.x+.105,.21)-.105; float gp=""" + rb3("gq", (0, 0, 0), (.07, .055, .02), ".01") + """; gp=max(gp,abs(q.x)-.66); """ + U("gp", 2).strip() + """ }
  // twisted rope band
  { vec3 rq=q-vec3(0.,.67,-.04); float ra=atan2(rq.y,rq.z); float rr=length(rq.yz)-.075-.018*sin(rq.x*38.+ra*2.); float rp=max(rr*.8,abs(q.x)-.66); """ + U("rp", 5).strip() + """ }
  // crown: five tall slabs, each with a gold stud
  { float ki=clamp(floor(q.x/.25+.5),-2.,2.); vec3 cq=q-vec3(ki*.25,0.,0.); float hg=.36-abs(ki)*.07; cq.xy=rot(-ki*.018)*cq.xy;
    float sl=""" + rb3("cq", (0, ".75+hg", .04), (.09, "hg", .07), ".025").replace('".75+hg"', '.75+hg').replace('"hg"', 'hg') + """; """ + U("sl", 0).strip() + """
    float st=length(cq-vec3(0.,.75+hg*1.55,-.04))-.03; """ + U("st", 2).strip() + """
    float sf=""" + rb3("cq", (0, ".75+hg", -.04), (.06, "hg*.82", .02), ".01").replace('".75+hg"', '.75+hg').replace('"hg*.82"', 'hg*.82') + """; """ + U("sf", 7).strip() + """ }
  // ear flares, red spools hanging down, gold rings
""" + U(rb3("m", (.72, -.02, .02), (.08, .3, .14), ".04"), 0) + """
""" + U("length(vec2(length((m-vec3(.82,-.08,-.04)).yz)-.08,(m-vec3(.82,-.08,-.04)).x))-.035", 2) + """
""" + cap3("m", (.84, -.12, -.06), (.84, -.52, -.1), ".055") + U("cd", 3) + """
""" + U("length(vec2(length((m-vec3(.84,-.6,-.1)).xy)-.075,(m-vec3(.84,-.6,-.1)).z))-.028", 2) + """
  // white scrolls beside the head and under the cheeks
  { vec3 sq=m-vec3(.86,.3,.04); float sa=atan2(sq.y,sq.x-.0); float sr=length(sq.xy); float sp=abs(sr-.1-.04*fract((sa+3.1416)/6.2831))-.026; sp=max(sp,abs(sq.z)-.03); sp=max(sp,-sq.x-.02); """ + U("sp*.8", 4).strip() + """ }
  { vec3 sq=m-vec3(.72,-.78,-.06); float sr=length(sq.xy); float sp=abs(sr-.09)-.026; sp=max(sp,abs(sq.z)-.03); sp=max(sp,-sq.x); """ + U("sp*.8", 4).strip() + """ }
  // feathers fanning out behind the crown
  { vec3 fq=m-vec3(.78,.78,.12); fq.xy=rot(-.5)*fq.xy; float fe=""" + el3("fq", (0, 0, 0), (.09, .3, .025)) + """; """ + U("fe", 3).strip() + """ }
"""

RAINGOD3D = ("raingod3d", "Rain God Mask 3D", 0x3FD6C8,
 [("Style",0,5,0),("Spin",0,2,.4),("Turn",-90,90,0),("Tilt",-40,40,-4),("Jaw",0,1,.4),("Eye Glow",0,2,1.2),
  ("Tiles",0,1,.7),("Hue",0,1,.0),("Glow",0,1,.6),("Audio",0,1,.6),("Backdrop",0,3,1)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float sty=floor(P(0)+.5); float aud=P(9)*(uLow*.8+uBeat*.3); float bkd=floor(P(10)+.5);
float yaw=RAD(P(2))+sin(uT*.4)*.5*P(1); float pitch=RAD(P(3))+sin(uT*.31)*.06*P(1);
float jaw=clamp(P(4)*(.3+uBeat*.9+uLow*.4),0.,1.);
vec3 ro=vec3(0.,.2,-4.6); vec3 rd=normalize(vec3(uv,1.7));
float t=0.; float hit=0.; float mtH=0.; float tend=8.; float gl=0.; float sil=9.;
{ vec3 oc=ro-vec3(0.,.2,0.); float bb=dot(oc,rd); float cc=dot(oc,oc)-1.8*1.8; float hb=bb*bb-cc; if(hb>0.){ t=max(0.,-bb-sqrt(hb)); tend=-bb+sqrt(hb); } else { t=99.; tend=0.; sil=sqrt(max(dot(oc,oc)-bb*bb,0.))-1.2; } }
for(int i=0;i<110;i++){ if(t>tend) break; vec3 p=ro+rd*t; float d=0.; float mt=0.;
""" + _MASK_SDF.replace("JAW", "jaw").replace("SW", "P(1)") + """  sil=min(sil,d); if(mt==1.||mt==6.) gl+=.01/(.02+abs(d));
  if(d<.001){ hit=1.; mtH=mt; break; } t+=d*.85; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_MASK_SDF.replace("JAW", "jaw").replace("SW", "P(1)"), "") + """
vec3 oq=hp-vec3(0.,.05,0.); oq.xz=rot(yaw)*oq.xz; oq.yz=rot(pitch)*oq.yz; oq.y-=sin(uT*.6)*.04*P(1);
vec3 lg=normalize(vec3(.5,.7,-.65)); float dif=max(dot(nrm,lg),0.); float wrap=clamp((dot(nrm,lg)+.3)/1.3,0.,1.);
float spc=pow(max(dot(reflect(rd,nrm),lg),0.),30.); float fr=pow(1.-max(dot(nrm,-rd),0.),3.);
// mosaic tiles: jittered rows of small stones with dark grout and per-tile colour
vec2 tp=oq.xy*13.+vec2(oq.z*9.,0.); float row=floor(tp.y); tp.x+=hash(vec2(row,3.))*.7; vec2 tc=floor(tp); vec2 tf=fract(tp);
float th=hash(tc+row*1.3); float grout=smoothstep(.0,.09,min(min(tf.x,1.-tf.x),min(tf.y,1.-tf.y)))*P(6)+(1.-P(6));
vec3 turq=hsv2rgb(vec3(.47+P(7)+(th-.5)*.06,.62+th*.18,.55+th*.35));
vec3 base=turq; float m0=mtH;
vec3 goldC=vec3(1.,.78,.3); vec3 redC=vec3(.78,.12,.1); vec3 boneC=vec3(.92,.9,.86); vec3 ropeC=vec3(.68,.5,.3); vec3 darkC=hsv2rgb(vec3(.55+P(7),.5,.32));
base=m0==2.?goldC:base; base=m0==3.?redC:base; base=m0==4.?boneC:base; base=m0==5.?ropeC*(.8+.3*sin(oq.x*76.)):base; base=m0==7.?darkC:base;
float tiled=(m0==0.||m0==7.)?1.:0.;
vec3 painted=base*(.18+.82*wrap)*(tiled>.5?grout:1.)+vec3(spc)*(m0==2.?1.2:.45)+hsv2rgb(vec3(.5+P(7),.4,1.))*fr*.25;
float lum=(.15+.85*wrap)*(tiled>.5?(.8+.2*grout):1.);
vec3 jade=(vec3(.02,.12,.08)+(vec3(.45,1.,.75)-vec3(.02,.12,.08))*lum)+vec3(spc)*.7; jade=m0==2.?goldC*lum+vec3(spc):jade;
vec3 gold=(vec3(.16,.08,.01)+(vec3(1.,.82,.4)-vec3(.16,.08,.01))*lum)+vec3(1.,.9,.6)*spc*1.3;
vec3 stone=(vec3(.05,.06,.08)+(vec3(.78,.8,.84)-vec3(.05,.06,.08))*lum*(.85+.25*fbm(oq.xy*9.)));
vec3 obsid=vec3(.01,.012,.02)+vec3(spc)*1.5+hsv2rgb(vec3(.75+P(7),.6,1.))*fr*.9;
float gx=abs(fract(oq.x*14.)-.5); float gy=abs(fract(oq.y*14.)-.5); float wire=1.-smoothstep(.02,.07,min(gx,gy)-.0);
vec3 neon=hsv2rgb(vec3(.5+P(7)+oq.y*.2+uT*.03,.8,1.))*(wire*(1.+aud)+fr*.8)+(m0==2.?goldC*.5:vec3(0.));
vec3 col=painted; col=sty==1.?jade:col; col=sty==2.?gold:col; col=sty==3.?stone:col; col=sty==4.?obsid:col; col=sty==5.?neon:col;
col*=hit;
// eyes and mouth glow (the eyes flicker with the music)
float flick=.75+.25*sin(uTime*23.)*sin(uTime*17.)+aud*.8;
vec3 eyeC=hsv2rgb(vec3(.74+P(7),.75,1.));
vec3 eyeL=(vec3(1.)*pow(max(dot(nrm,-rd),0.),6.)*.9+eyeC*1.4)*P(5)*flick;
col=m0==1.?eyeL*hit:col; col=m0==6.?eyeC*(.6+jaw)*P(5)*hit:col;
col+=eyeC*gl*.02*P(8)*P(5)*flick;
// backdrops: 0 none · 1 sun rays · 2 stepped fret ring · 3 smoke
vec3 bg=vec3(0.); float ra=atan2(uv.y,uv.x); float rl=length(uv);
if(bkd==1.){ bg=hsv2rgb(vec3(.08+P(7),.8,1.))*(smoothstep(.0,.6,sin(ra*12.+uT*.5))*.5+.2)*exp(-rl*1.6)*P(8)*(1.+aud); }
if(bkd==2.){ float fr2=abs(rl-.62-uBeat*.02*P(9)); float st=step(.5,fract(ra/6.2831*24.+floor(rl*20.)*.5)); bg=hsv2rgb(vec3(.47+P(7),.6,1.))*(1.-smoothstep(.0,.05,fr2))*(.4+.6*st)*P(8)*1.3; bg+=hsv2rgb(vec3(.05,.8,1.))*(1.-smoothstep(.0,.012,abs(rl-.7)))*.8; }
if(bkd==3.){ bg=hsv2rgb(vec3(.74+P(7),.5,1.))*fbm(uv*3.+vec2(0.,-uT*.2))*.35*P(8)*(1.+aud); }
col=col+bg*(1.-hit);
OUT(vec4(col,1.));""")

MESO_GENS.append(RAINGOD3D)

# ---------------------------------------------------------------- Codex Masks (2D)
def paint(d, fill, tone, glow=None):
    """Paint a filled, outlined shape. fill: colour (colour look), tone: 0 dark … 1 light (ink / sketch looks)."""
    v = _w()
    g = f"col+=({glow})*exp(-max({v},0.)*28.)*P(8)*.6;" if glow else ""
    return (f"{{ float {v}=({d})+jit; float {v}f=1.-smoothstep(-px,px,{v}); float {v}o=1.-smoothstep(lw-px,lw+px,abs({v}));\n"
            f"  vec3 {v}c=md<.5?({fill})*(.78+.3*shd):(md<1.5?vec3({tone})*(.92+.08*paperN):paper*(1.-hatch*(1.-({tone}))*.75));\n"
            f"  col=col+({v}c-col)*{v}f; col=col+(ink-col)*{v}o; {g} }}\n")

def bx(p, c, s, r="0."):
    return f"(length(max(abs({p}-vec2({c[0]},{c[1]}))-vec2({s[0]},{s[1]}),vec2(0.)))+min(max(abs({p}-vec2({c[0]},{c[1]})).x-({s[0]}),abs({p}-vec2({c[0]},{c[1]})).y-({s[1]})),0.)-{r})"

def ring(p, c, r, w):
    return f"(abs(length({p}-vec2({c[0]},{c[1]}))-{r})-{w})"

def circ(p, c, r):
    return f"(length({p}-vec2({c[0]},{c[1]}))-{r})"

def lens(p, c, w, h, a="0."):
    """Almond / lens shape (intersection of two circles), width w, height h, rotated a."""
    v = _w()
    R = f"(({w})*({w})+({h})*({h}))/(2.*({h}))"
    return f"(max(length(rot({a})*({p}-vec2({c[0]},{c[1]}))-vec2(0.,({R})-({h})))-({R}),length(rot({a})*({p}-vec2({c[0]},{c[1]}))+vec2(0.,({R})-({h})))-({R})))"

TURQ = "turq"
_CODEX = """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float look=floor(P(1)+.5); float aud=P(9)*(uLow*.8+uBeat*.3);
float md=vr==0.||vr==4.?0.:(vr==3.?2.:1.); md=look>.5?look-1.:md;
float zm=P(2)*(1.+uBeat*P(9)*.03); float sw=sin(uT*.5)*.06*P(3);
vec2 p=uv*2.55/zm; p=rot(sw)*p; p.y-=sin(uT*.7)*.02*P(3)-.1;
vec2 m=vec2(abs(p.x),p.y);
float px=2.55/zm/uRes.y*1.2; float lw=(.006+P(4)*.012)*(md>1.5?.7:1.);
float jit=md>1.5?(vnoise(p*34.+floor(uTime*6.))-.5)*.008:0.;
float shd=clamp(.65+p.y*.35-length(p)*.15,0.,1.);
float paperN=vnoise(p*120.)*.5+vnoise(p*31.)*.5;
float hatch=md>1.5?step(.5,fract((p.x+p.y)*42.)):0.;
vec3 paper=vec3(.97,.96,.93); vec3 ink=md<.5?vec3(.03,.025,.05):(md<1.5?vec3(0.):vec3(.1,.22,.55));
// palette (colour look)
vec2 tp=p*vec2(15.,17.); float row=floor(tp.y); tp.x+=hash(vec2(row,1.))*.6; vec2 tf=fract(tp); float th=hash(floor(tp)+row);
float grout=.72+.28*smoothstep(.0,.1,min(min(tf.x,1.-tf.x),min(tf.y,1.-tf.y)));
vec3 turq=hsv2rgb(vec3(.48+P(7)+(th-.5)*.05,.6+th*.2,.6+th*.35))*grout;
vec3 gold=vec3(1.,.76,.22); vec3 red=vec3(.78,.13,.1); vec3 white=vec3(.95,.93,.88); vec3 brown=vec3(.62,.42,.22);
vec3 cream=vec3(.95,.86,.62); vec3 green=vec3(.1,.66,.38); vec3 blue=vec3(.12,.6,.86); vec3 dark=vec3(.06,.05,.08);
vec3 face=vr==4.?cream:turq;
vec3 eyeG=hsv2rgb(vec3(.74+P(7),.8,1.))*(.8+.4*sin(uTime*21.)*sin(uTime*13.)+aud)*P(5);
vec3 col=md<.5?vec3(0.):(md<1.5?vec3(1.):paper);
if(md<.5){ col=hsv2rgb(vec3(.05+P(7),.6,.12))*(1.-length(uv)*.9); float ra=atan2(uv.y,uv.x); col+=hsv2rgb(vec3(.08+P(7),.8,1.))*smoothstep(.2,.9,sin(ra*10.+uT*.4))*.12*exp(-length(uv)*1.5)*P(8)*(1.+aud); }
float jaw=clamp(P(6)*(uBeat*.8+uLow*.3),0.,1.)*.08;
if(vr==0.){
""" + paint("max(" + lens("rot(-.55)*(m-vec2(.66,.95))", ("0.", "0."), ".09", ".34", "1.5708") + ",-p.y+.45)", "red", ".0")
CODEX_RAIN = (
  paint(lens("rot(-.55)*(m-vec2(.66,.95))", ("0.", "0."), ".045", ".25", "1.5708"), "vec3(1.,.55,.15)", "1.") +
  paint("max(abs(length(m-vec2(.95,.3))-.11)-.035,-(m.x-.92))", "white", "1.") +
  paint("max(abs(length(m-vec2(.62,-.98))-.1)-.032,-(m.x-.58))", "white", "1.") +
  """  { float ki=clamp(floor(p.x/.24+.5),-2.,2.); vec2 cq=p-vec2(ki*.24,0.); float hg=.29-abs(ki)*.05;
""" + paint(bx("cq", ("0.", ".62+hg"), (".1", "hg"), ".02"), "turq", "1.") +
        paint(bx("cq", ("0.", ".6+hg"), (".05", "hg-.08"), ".01"), "hsv2rgb(vec3(.58,.5,.45))", ".0") +
        paint(circ("cq", ("0.", ".62+hg*1.75"), ".035"), "gold", "1.") + """  }
""" + paint(bx("p", ("0.", ".66"), (".66", ".055"), ".04"), "brown*(.8+.3*step(.5,fract((p.x-p.y)*14.)))", "1.") +
  paint(bx("m", (".72", "-.02"), (".09", ".3"), ".04"), "turq", "1.") +
  paint(bx("m", (".86", "-.33"), (".05", ".22"), ".05"), "red", ".0") +
  paint(ring("m", (".86", "-.62"), ".07", ".026"), "gold", "1.") +
  paint(bx("p", ("0.", ".5"), (".7", ".085"), ".02"), "turq", "1.") +
  """  { vec2 gq=p-vec2(0.,.5); gq.x=gmod(gq.x+.1,.2)-.1;
""" + paint("max(" + bx("gq", ("0.", "0."), (".065", ".05"), ".008") + ",abs(p.x)-.66)", "gold", "1.") + """  }
""" + paint(bx("p", ("0.", "-.08"), (".52", ".5"), ".13"), "turq", "1.") +
  paint(ring("m", (".29", ".12"), ".19", ".055"), "turq*1.15", "1.") +
  paint(circ("m", (".29", ".12"), ".135"), "dark", ".0", "eyeG") +
  """  { float eg=length(m-vec2(.29,.12)); col+=eyeG*(1.-smoothstep(.0,.13,eg))*1.3+vec3(1.)*(1.-smoothstep(.0,.03,length(m-vec2(.25,.17))))*.8*P(5); }
""" + paint(bx("p", ("0.", ".33"), (".46", ".03"), ".02"), "turq*1.1", "1.") +
  paint(bx("p", ("0.", "-.06"), (".05+.08*clamp(-.06-p.y,0.,.25)", ".2"), ".03"), "turq*1.1", "1.") +
  paint(bx("p", ("0.", "-.47-jaw"), (".27", ".07+jaw"), ".03"), "dark", ".0", "eyeG*.6") +
  """  { vec2 tq=p-vec2(0.,-.45); tq.x=gmod(tq.x+.0425,.085)-.0425;
""" + paint("max(" + bx("tq", ("0.", "0."), (".028", ".035"), ".01") + ",abs(p.x)-.2)", "white", "1.") + """  }
""" + paint("max(abs(m.x-.25+(m.y+.42)*.12)-.035*clamp((m.y+.72)/.3,0.,1.),abs(m.y+.57)-.15)", "white", "1.") +
  paint(bx("p", ("0.", "-.37"), (".33", ".045"), ".03"), "turq*1.1", "1.") +
  paint(bx("p", ("0.", "-.66-jaw*2."), (".3-.12*clamp((-.62-p.y+jaw*2.)*5.,0.,1.)", ".07"), ".04"), "turq", "1.") +
  paint(bx("p", ("0.", "-.86-jaw*2."), (".12-.05*clamp((-.84-p.y+jaw*2.)*6.,0.,1.)", ".1"), ".03"), "turq", "1.") +
  "}\n")

CODEX_EMBLEM = ("""else if(vr==1.){
  float ra=atan2(p.x,p.y); float rl=length(p);
""" + paint(circ("p", ("0.", "0."), ".98"), "dark", ".0") +
  paint(circ("p", ("0.", "0."), ".9"), "white", "1.") +
  """  { float bl=gmod(ra+.2244,.4488)-.2244; vec2 bq=vec2(sin(bl),cos(bl))*rl; float blade=max(abs(bq.x)-.07*(1.-clamp((bq.y-.62)/.3,0.,1.))-.01,abs(bq.y-.76)-.14); blade=max(blade,abs(ra)-2.2);
""" + paint("blade", "gold", ".0") + """  }
""" + paint("max(" + circ("p", ("0.", ".66"), ".09") + ",-(" + circ("p", ("0.", ".63"), ".045") + "))", "red", ".0") +
  paint(lens("(p-vec2(0.,.78))", ("0.", "0."), ".06", ".11", "1.5708"), "gold", ".0") +
  paint(ring("m", (".66", "-.08"), ".12", ".04"), "gold", ".0") +
  paint(circ("m", (".66", "-.08"), ".045"), "dark", ".0") +
  paint(bx("p", ("0.", "-.04"), (".46", ".5"), ".2"), "white", "1.") +
  paint(bx("p", ("0.", ".43"), (".5", ".07"), ".02"), "white", "1.") +
  """  { vec2 sq=p-vec2(0.,.43); sq.x=gmod(sq.x+.08,.16)-.08;
""" + paint("max(" + bx("sq", ("0.", "0."), (".035", ".03"), "0.") + ",abs(p.x)-.48)", "dark", ".0") + """  }
""" + paint("max(abs(length(m-vec2(.2,.14))-.17)-.025,-(m.y-.14))", "dark", ".0") +
  paint(lens("(m-vec2(.21,.1))", ("0.", "0."), ".16", ".075", ".12"), "white", "1.") +
  paint(circ("m", (".21", ".1"), ".055"), "dark", ".0") +
  paint(bx("p", ("0.", "-.04"), (".045+.09*clamp((-.1-p.y)*3.,0.,1.)", ".2"), ".02"), "white", "1.") +
  paint(bx("p", ("0.", "-.36-jaw"), (".2", ".055+jaw"), ".05"), "dark", ".0") +
  paint(bx("p", ("0.", "-.36-jaw"), (".15", ".012"), ".01"), "white", "1.") +
  paint("max(abs(length(m-vec2(.38,-.38))-.07)-.022,-(m.x-.38))", "dark", ".0") +
  paint(bx("p", ("0.", "-.68"), (".14", ".06"), ".04"), "white", "1.") +
  "}\n")

CODEX_WARRIOR = ("""else if(vr==2.){
""" + paint(bx("m", (".64", "-.3"), (".13", ".55"), ".04"), "white", "1.") +
  """  { vec2 sq=m-vec2(.64,-.3); sq.y=gmod(sq.y+.09,.18)-.09;
""" + paint("max(abs(" + bx("sq", ("0.", "0."), (".08", ".06"), ".01") + ")-.012,abs(m.y+.3)-.53)", "dark", ".0") + """  }
""" + paint(lens("rot(-.3)*(m-vec2(.42,1.05))", ("0.", "0."), ".05", ".2", "1.5708"), "white", "1.") +
  paint(circ("p", ("0.", "1.07"), ".13"), "white", "1.") +
  paint(circ("m", (".05", "1.09"), ".035"), "dark", ".0") +
  paint(bx("p", ("0.", ".66"), (".56", ".24"), ".04"), "white", "1.") +
  """  { vec2 fq=p-vec2(0.,.66); vec2 cl=floor(fq/.16); vec2 ff=fract(fq/.16)-.5; float stp=max(abs(ff.x),abs(ff.y)); float fret=abs(stp-.32)-.07; fret=max(fret,-(max(ff.x,-ff.y)-.0)); fret=max(fret,max(abs(fq.x)-.5,abs(fq.y)-.18)*6.);
""" + paint("fret*.16", "dark", ".0") + """  }
""" + paint(bx("p", ("0.", ".38"), (".55", ".05"), ".01"), "dark", ".0") +
  paint(ring("m", (".56", "-.05"), ".11", ".035"), "white", "1.") +
  paint(bx("p", ("0.", "-.05"), (".44", ".5"), ".25"), "white", "1.") +
  paint(bx("m", (".2", ".22"), (".16", ".025"), ".02"), "dark", ".0") +
  paint(lens("(m-vec2(.2,.09))", ("0.", "0."), ".15", ".07", "-.1"), "white", "1.") +
  paint(circ("m", (".2", ".085"), ".05"), "dark", ".0") +
  paint("max(" + lens("(m-vec2(.2,-.1))", ("0.", "0."), ".13", ".04", ".3") + ",m.x-.3)", "dark", ".0") +
  paint(bx("p", ("0.", "-.08"), (".05+.08*clamp((-.05-p.y)*3.,0.,1.)", ".18"), ".04"), "white", "1.") +
  paint(bx("p", ("0.", "-.36-jaw"), (".2", ".09+jaw"), ".07"), "dark", ".0") +
  """  { vec2 tq=p-vec2(0.,-.33-jaw*.5); tq.x=gmod(tq.x+.035,.07)-.035;
""" + paint("max(" + bx("tq", ("0.", "0."), (".022", ".03"), ".006") + ",abs(p.x)-.16)", "white", "1.") + """  }
""" + paint(bx("p", ("0.", "-.82"), (".42", ".1"), ".03"), "white", "1.") +
  """  { vec2 cq=p-vec2(0.,-.82); cq.x=gmod(cq.x+.07,.14)-.07;
""" + paint("max(" + bx("cq", ("0.", "0."), (".04", ".05"), ".0") + ",abs(p.x)-.38)", "dark", ".0") + """  }
""" + paint(circ("p", ("0.", "-.68"), ".055"), "dark", ".0") +
  "}\n")

CODEX_SKULL = ("""else if(vr==3.){
  float ra=atan2(p.x,p.y-.2); float rl=length(p-vec2(0.,.2));
  { float bl=gmod(ra+.2618,.5236)-.2618; vec2 bq=vec2(sin(bl),cos(bl))*rl;
""" + paint("max(" + lens("(bq-vec2(0.,.78))", ("0.", "0."), ".12", ".24", "1.5708") + ",abs(ra)-1.75)", "green", ".0") + """  }
""" + paint(circ("p", ("0.", ".88"), ".12"), "white", "1.") +
  paint(circ("p", ("0.", ".88"), ".05"), "dark", ".0") +
  paint(lens("(p-vec2(0.,1.06))", ("0.", "0."), ".06", ".12", "1.5708"), "white", "1.") +
  paint(bx("m", (".58", ".05"), (".2", ".52"), ".06"), "white", "1.") +
  paint(ring("m", (".58", ".22"), ".07", ".02"), "white", "1.") +
  paint(circ("m", (".58", ".22"), ".035"), "dark", ".0") +
  """  { vec2 dq=m-vec2(.58,-.1); dq.y=gmod(dq.y+.06,.12)-.06; dq.x=gmod(dq.x+.06,.12)-.06;
""" + paint("max(" + circ("dq", ("0.", "0."), ".02") + ",max(abs(m.x-.58)-.13,abs(m.y+.2)-.2))", "dark", ".0") + """  }
""" + paint("max(abs(length(m-vec2(.86,-.28))-.12)-.035,-(m.x-.86))", "white", "1.") +
  paint(bx("p", ("0.", ".05"), (".32", ".55"), ".1"), "white", "1.") +
  paint(bx("p", ("0.", ".52"), (".34", ".06"), ".02"), "white", "1.") +
  paint(circ("m", (".14", ".18"), ".11"), "dark", ".0") +
  paint(circ("m", (".12", ".21"), ".03"), "white", "1.") +
  paint("max(abs(p.x)-.06*clamp((.05-p.y)/.14,0.,1.),abs(p.y+.02)-.08)", "dark", ".0") +
  paint(bx("p", ("0.", "-.27-jaw"), (".2", ".12+jaw"), ".03"), "dark", ".0") +
  """  { vec2 tq=p-vec2(0.,-.27-jaw); tq.x=gmod(tq.x+.04,.08)-.04; tq.y=gmod(tq.y+.06,.12)-.06;
""" + paint("max(" + bx("tq", ("0.", "0."), (".026", ".04"), ".008") + ",max(abs(p.x)-.18,abs(p.y+.27+jaw)-.1-jaw))", "white", "1.") + """  }
""" + paint(ring("p", ("0.", "-.78"), ".14", ".045"), "white", "1.") +
  paint(circ("p", ("0.", "-.78"), ".05"), "dark", ".0") +
  "}\n")

CODEX_FEATHER = ("""else {
  float ra=atan2(p.x,p.y-.35); float rl=length(p-vec2(0.,.35));
  { float fn=11.; float fw=2.6/fn; float fi=floor((ra+1.3)/fw); float fl=(ra+1.3)-(fi+.5)*fw; vec2 fq=vec2(sin(fl),cos(fl))*rl;
    float fe=max(abs(fq.x)-.09*(1.-clamp((fq.y-.85)/.2,0.,1.)),abs(fq.y-.62)-.42); fe=max(fe,abs(ra)-1.3);
    float hk=gmod(fi,4.); vec3 fc=hk==0.?green:(hk==1.?red:(hk==2.?blue:gold));
""" + paint("fe", "fc*(.8+.25*step(.5,fract(fq.y*8.)))", "hk==1.?0.:1.") + """  }
""" + paint(bx("m", (".64", "-.12"), (".14", ".45"), ".04"), "gold", "1.") +
  """  { vec2 sq=m-vec2(.64,-.12); float sl=abs(fract(sq.x*14.)-.5);
""" + paint("max(sl*.07-.01,max(abs(sq.x)-.12,abs(sq.y)-.42))", "green", ".0") + """  }
""" + paint(lens("rot(.6)*(m-vec2(.86,-.62))", ("0.", "0."), ".05", ".2", "1.5708"), "green", ".0") +
  paint(bx("p", ("0.", ".4"), (".56", ".09"), ".02"), "red", ".0") +
  """  { vec2 sq=p-vec2(0.,.4); sq.x=gmod(sq.x+.09,.18)-.09;
""" + paint("max(" + bx("sq", ("0.", "0."), (".045", ".04"), "0.") + ",abs(p.x)-.52)", "white", "1.") + """  }
""" + paint(bx("p", ("0.", "-.1"), (".46", ".42"), ".08"), "cream", "1.") +
  paint(ring("m", (".22", ".08"), ".14", ".045"), "red", ".0") +
  paint(circ("m", (".22", ".08"), ".095"), "dark", ".0") +
  paint(bx("p", ("0.", ".27"), (".42", ".03"), ".02"), "red", ".0") +
  paint("max(abs(p.x)-.1*clamp((.15-p.y)/.3,0.,1.)-.02,abs(p.y+.02)-.17)", "vec3(1.,.55,.15)", "1.") +
  paint(bx("p", ("0.", "-.36-jaw"), (".24", ".08+jaw"), ".03"), "red", ".0") +
  paint(bx("p", ("0.", "-.36-jaw"), (".2", ".04+jaw"), ".01"), "dark", ".0") +
  """  { vec2 tq=p-vec2(0.,-.36-jaw); tq.x=gmod(tq.x+.04,.08)-.04;
""" + paint("max(" + bx("tq", ("0.", "0."), (".026", ".03"), ".006") + ",abs(p.x)-.18)", "white", "1.") + """  }
""" + paint(bx("p", ("0.", "-.68"), (".18", ".12"), ".04"), "green", ".0") +
  paint(bx("p", ("0.", "-.68"), (".05", ".09"), ".02"), "gold", "1.") +
  "}\n")

CODEXMASK = ("codexmask", "Codex Masks", 0x40D0C0,
 [("Variant",0,4,0),("Look",0,3,0),("Zoom",.4,2.5,1),("Sway",0,1,.4),("Line",0,1,.4),("Eye Glow",0,2,1.2),
  ("Jaw",0,1,.6),("Hue",0,1,0),("Glow",0,1,.6),("Audio",0,1,.6)],
 _CODEX + CODEX_RAIN + CODEX_EMBLEM + CODEX_WARRIOR + CODEX_SKULL + CODEX_FEATHER + """
if(md>1.5){ col*=.97+.03*paperN; }
OUT(vec4(col,1.));""")

MESO_GENS.append(CODEXMASK)

# ---------------------------------------------------------------- Step Pyramid 3D
# Materials: 0 terraces · 1 stairs · 2 balustrades · 3 temple · 4 serpent heads
_PYR_SDF = """  vec3 q=p; float fa=max(abs(q.x),abs(q.z)); float fb=abs(q.x)>abs(q.z)?q.z:q.x; d=9.; mt=0.;
  { float k=clamp(floor(q.y/.1),0.,8.);
    for(int j=-1;j<=1;j++){ float kk=clamp(k+float(j),0.,8.); float w=1.-kk*.075; float y0=kk*.1;
      float wy=w-clamp(q.y-y0,0.,.1)*.22; float dd=max(fa-wy,max(y0-q.y,q.y-y0-.1)); d=min(d,dd); } }
  { float yr=(1.18-fa)*1.125; float yst=(floor(clamp(yr,0.,.9)/.025)+1.)*.025; float st=max(max(q.y-min(yst,.9),fa-1.18),max(abs(fb)-.115,-q.y)); if(st<d){ d=st; mt=1.; }
    float bl=max(max(abs(abs(fb)-.14)-.024,q.y-min(yr+.045,.95)),max(fa-1.2,-q.y)); if(bl<d){ d=bl; mt=2.; }
    vec3 sh=vec3(fa-1.23,q.y-.055,abs(fb)-.14); float hd=(length(sh/vec3(.075,.055,.05))-1.)*.05; if(hd<d){ d=hd; mt=4.; } }
  { float tb=max(fa-.25,max(.9-q.y,q.y-1.17)); float dr=max(max(abs(fa-.25)-.04,abs(abs(fb)-.0)-.045),max(q.y-1.06,.9-q.y)); dr=min(dr,max(max(abs(fa-.25)-.04,abs(abs(fb)-.13)-.035),max(q.y-1.03,.9-q.y)));
    tb=max(tb,-dr); float cr=max(fa-.28,abs(q.y-1.19)-.025); tb=min(tb,cr); float rf=max(fa-.22+(q.y-1.21)*.6,max(1.21-q.y,q.y-1.29)); tb=min(tb,rf);
    if(tb<d){ d=tb; mt=3.; } }
"""

STEPPYRAMID = ("steppyramid", "Step Pyramid 3D", 0xE8C77A,
 [("Style",0,4,0),("Orbit",-1,1,.15),("Turn",-180,180,35),("Height",-.2,2,.35),("Distance",2,7,4.2),("Sun",0,1,.55),
  ("Beams",0,1,.5),("Chase",0,1,.6),("Hue",0,1,.0),("Glow",0,1,.6),("Audio",0,1,.5),("Clouds",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float sty=floor(P(0)+.5); float aud=P(10)*(uLow*.8+uBeat*.3);
float yaw=RAD(P(2))+uT*P(1)*.25; float dist=P(4)*(1.-uBeat*P(10)*.01);
vec3 ro=vec3(sin(yaw)*dist,.35+P(3)*1.4,-cos(yaw)*dist); vec3 ta=vec3(0.,.52,0.);
vec3 fw=normalize(ta-ro); vec3 rt=normalize(vec3(fw.z,0.,-fw.x)); vec3 up=cross(fw,rt); vec3 rd=normalize(fw*1.8+rt*uv.x+up*uv.y);
// the sun: low in the west for the equinox serpent; time of day otherwise
float sa=sty==3.?.3:P(5)*2.8+.15; vec3 lg=normalize(vec3(cos(sa)*.9,sin(sa)*.75+.06,-.55)); lg.xz=rot(-RAD(P(2))*.5)*lg.xz;
float t=0.; float hit=0.; float mtH=0.; float tend=dist+3.;
{ vec3 oc=ro-vec3(0.,.5,0.); float bb=dot(oc,rd); float cc=dot(oc,oc)-1.9*1.9; float hb=bb*bb-cc; if(hb>0.){ t=max(0.,-bb-sqrt(hb)); tend=-bb+sqrt(hb); } else { t=99.; tend=0.; } }
for(int i=0;i<120;i++){ if(t>tend) break; vec3 p=ro+rd*t; float d=0.; float mt=0.;
""" + _PYR_SDF + """  if(d<.0006*t){ hit=1.; mtH=mt; break; } t+=d*.6; }
float tg=rd.y<0.?-ro.y/rd.y:99.; float onG=(hit<.5||tg<t)&&tg<60.?1.:0.;
if(onG>.5){ t=tg; }
vec3 hp=ro+rd*t;
vec3 nrm=vec3(0.,1.,0.);
if(onG<.5&&hit>.5){
""" + _norm_loop(_PYR_SDF).replace("vec3 nrm=vec3(0.);", "nrm=vec3(0.);") + """}
// soft shadow towards the sun
float shw=1.;
if(hit>.5||onG>.5){ float st=.01; for(int i=0;i<32;i++){ vec3 p=hp+nrm*.003+lg*st; float d=0.; float mt=0.;
""" + _PYR_SDF + """    shw=min(shw,14.*d/st); st+=clamp(d,.01,.12); if(shw<.02||st>3.) break; } shw=clamp(shw,0.,1.); }
float dif=max(dot(nrm,lg),0.)*shw; float amb=.35+.25*nrm.y;
vec3 skyT=vec3(.18,.42,.85); vec3 skyH=vec3(.68,.82,.95); vec3 sunC=vec3(1.,.96,.88);
if(sty==1.||sty==3.){ skyT=vec3(.22,.12,.38); skyH=vec3(1.,.55,.3); sunC=vec3(1.,.7,.42); }
if(sty==2.){ skyT=vec3(.01,.0,.04); skyH=hsv2rgb(vec3(.78+P(8),.8,.25)); sunC=vec3(.3,.35,.6); }
if(sty==4.){ skyT=vec3(.05,.03,.02); skyH=vec3(.55,.36,.1); sunC=vec3(1.,.82,.5); }
// stone: limestone with weathering; terrace panels; stairs lighter
vec3 oq=hp; float fa=max(abs(oq.x),abs(oq.z)); float fb=abs(oq.x)>abs(oq.z)?oq.z:oq.x;
float fy=fract(oq.y/.1); float lvl=floor(oq.y/.1);
float pan=max(1.-smoothstep(.0,.02,abs(fract(fb*3.6+.5)-.5)-.36),1.-smoothstep(.0,.06,abs(fy-.5)-.3))*step(abs(nrm.y),.5)*(mtH==0.?1.:0.);
float wn=fbm(oq.xz*7.+oq.y*5.)*.5+vnoise(vec2(fb,oq.y)*90.)*.25;
vec3 stone=vec3(.78,.74,.66)*(.75+.35*wn); stone=mtH==1.?vec3(.84,.8,.72)*(.8+.3*wn):stone; stone=mtH==3.?vec3(.72,.68,.6)*(.8+.3*wn):stone;
stone*=1.-pan*.28; stone=sty==4.?vec3(1.,.78,.35)*(.6+.5*wn):stone;
vec3 col=stone*(sunC*dif*1.15+skyT*amb*.45+skyH*.12);
if(sty==4.){ col+=vec3(1.,.9,.6)*pow(max(dot(reflect(rd,nrm),lg),0.),24.)*shw; }
// night neon: glowing edges along every terrace, the beat lights one level after another
float edge=(1.-smoothstep(.0,.06,min(fy,1.-fy)))*step(abs(nrm.y),.6)+(1.-smoothstep(.0,.012,abs(abs(oq.x)-abs(oq.z))))*step(oq.y,.9)*(mtH==0.?1.:0.);
edge=max(edge,(mtH==2.?1.:0.)*.7); edge=max(edge,(1.-smoothstep(.0,.02,abs(abs(fb)-.115)))*(mtH==1.?1.:0.));
float lit=lvl==floor(gmod(uPhase,9.))?1.:0.;
vec3 nc=hsv2rgb(vec3(P(8)+.55+lvl*.04+uT*.02,.85,1.));
if(sty==2.){ col=col*.25+nc*edge*(1.+aud)*P(9)*1.4+nc*lit*P(7)*.5*(1.-step(.5,abs(nrm.y))); }
else { col+=hsv2rgb(vec3(P(8)+.1,.6,1.))*lit*P(7)*.25*edge*aud; }
col*=hit;
// ground: grass (or a neon grid at night) with the pyramid's shadow
vec3 gp=ro+rd*tg;
vec3 grass=vec3(.25,.42,.14)*(.7+.5*fbm(gp.xz*3.))+vec3(.2,.16,.08)*smoothstep(1.3,1.5,length(gp.xz))*0.;
float plaza=1.-smoothstep(1.35,1.55,max(abs(gp.x),abs(gp.z))); grass=grass+(vec3(.66,.58,.44)-grass)*plaza*.0;
vec3 gcol=grass*(sunC*shw*max(lg.y,0.)*1.3+skyT*.35);
if(sty==2.){ vec2 gg=abs(fract(gp.xz*2.)-.5); float gl=1.-smoothstep(.0,.03*tg*.3,min(gg.x,gg.y)); gcol=nc*gl*exp(-tg*.12)*.7*P(9)+vec3(.0,.0,.02); }
if(sty==4.){ gcol=vec3(.18,.12,.05)*shw; }
gcol=gcol+(skyH-gcol)*clamp((tg-6.)/22.,0.,1.);
col=onG>.5?gcol:col;
// sky with clouds and the sun disc; stars at night
vec3 sky=skyH+(skyT-skyH)*clamp(rd.y*2.,0.,1.);
float cl=fbm(rd.xz/max(rd.y,.05)*.8+vec2(uT*.02,0.)); sky=sky+(vec3(1.)*(sty==1.||sty==3.?vec3(1.,.7,.6):vec3(1.))-sky)*smoothstep(.45,.8,cl)*P(11)*clamp(rd.y*4.,0.,1.)*(sty==2.?.1:.8);
sky+=sunC*pow(max(dot(rd,lg),0.),300.)*4.+sunC*pow(max(dot(rd,lg),0.),8.)*.25;
if(sty==2.){ vec2 sg=rd.xz/max(rd.y,.05)*30.; sky+=vec3(1.)*step(.985,hash(floor(sg)))*clamp(rd.y*3.,0.,1.); }
// jungle tree line on the horizon
float tl=.03+.025*fbm(vec2(atan2(rd.x,rd.z)*8.,0.))-rd.y; vec3 tc=sty==2.?vec3(.0,.01,.02):vec3(.1,.2,.08)*(sty==1.||sty==3.?.45:1.);
sky=rd.y<.06?sky+(tc-sky)*smoothstep(-.005,.005,tl):sky;
col=(hit<.5&&onG<.5)?sky:col;
// light beams from the temple on the beat
{ vec3 bo=vec3(0.,1.3,0.); vec2 w=ro.xz-bo.xz; vec2 r2=rd.xz; float bt=-dot(w,r2)/max(dot(r2,r2),.0001); vec3 cp=ro+rd*bt; float bd=length(cp.xz);
  float bm=(bt>0.&&cp.y>1.25&&(hit<.5||bt<t+.5))?exp(-bd*bd*900.)*exp(-(cp.y-1.25)*.25):0.;
  col+=hsv2rgb(vec3(P(8)+.55,.6,1.))*bm*P(6)*(.25+uBeat*1.2*P(10))*1.5*P(9); }
OUT(vec4(col,1.));""")

# ---------------------------------------------------------------- Pyramid 2D (elevation)
PYRAMID2D = ("pyramid2d", "Pyramid Glyph", 0xF2A65A,
 [("Style",0,3,0),("Sun",0,1,.6),("Rays",0,1,.6),("Speed",0,2,.5),("Chase",0,1,.7),("Zoom",.5,2,1),
  ("Hue",0,1,.0),("Glow",0,1,.7),("Audio",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float sty=floor(P(0)+.5); float aud=P(8)*(uLow*.8+uBeat*.3);
vec2 p=uv/P(5)+vec2(0.,.22); float px=1.5/uRes.y/P(5);
// pyramid silhouette: nine sloped terraces, a stairway, a temple
float yy=p.y+.3; float k=clamp(floor(yy/.06),0.,8.); float w=.6-k*.045-clamp(yy-k*.06,0.,.06)*.25;
float pyr=max(abs(p.x)-w,max(-yy,yy-.54));
float tmp=max(abs(p.x)-.15,max(.54-yy,yy-.7)); float door=max(abs(p.x)-.03,max(.54-yy,yy-.64)); door=min(door,max(abs(abs(p.x)-.085)-.02,max(.54-yy,yy-.62)));
float roof=max(abs(p.x)-.17,abs(yy-.715)-.015);
float stair=max(abs(p.x)-.07,max(-yy,yy-.54)); float bal=max(abs(abs(p.x)-.085)-.014,max(-yy,yy-.56));
float body=min(min(pyr,tmp),roof); body=min(body,bal);
float edge=abs(body); float sedge=abs(fract(yy/.015)-.5)*.015;
float lvl=floor(yy/.06); float lit=lvl==floor(gmod(uPhase,9.))?1.:0.;
vec3 hc=hsv2rgb(vec3(P(6)+.06,.85,1.)); vec3 hc2=hsv2rgb(vec3(P(6)+.55,.8,1.));
vec3 col=vec3(0.);
// sky and the sun disc with rays
vec2 sp=p-vec2(0.,.5); float sd=length(sp); float ra=atan2(sp.y,sp.x);
float rays=smoothstep(.3,.9,sin(ra*16.+uT*P(3)*.6))*exp(-sd*1.4)*P(2)*(1.+aud);
if(sty==0.){ col=vec3(.01,.0,.03)+hc2*exp(-sd*2.)*.15; col+=hc*rays*.3*P(7); col+=hc*(1.-smoothstep(.0,px*2.,abs(sd-.2*P(1)-.05)-.004))*1.2;
  col=col*(1.-step(body,0.))+hc2*.05*step(body,0.); col+=hc2*(1.-smoothstep(px*.5,px*2.5,edge))*1.4*P(7)*(1.+aud*.5);
  col+=hc*(1.-smoothstep(.0,px*2.,sedge))*step(stair,0.)*.8;
  col+=hc*lit*P(4)*step(pyr,0.)*(.25+.75*(1.-smoothstep(.0,.01,min(fract(yy/.06),1.-fract(yy/.06))*.06)));
  col*=1.-step(door,0.)*.8; }
else if(sty==1.){ vec3 sk=vec3(.98,.55,.28)+(vec3(.28,.1,.38)-vec3(.98,.55,.28))*clamp(p.y*1.4+.2,0.,1.);
  col=sk+vec3(1.,.9,.6)*(1.-smoothstep(.0,px*2.,sd-.2*P(1)-.05))*.9+vec3(1.,.8,.5)*rays*.2;
  col+=vec3(1.,.6,.3)*exp(-abs(yy)*8.)*.3; col=col+(vec3(.06,.02,.06)-col)*(1.-smoothstep(-px,px,body));
  col+=vec3(1.,.5,.2)*lit*P(4)*step(pyr,0.)*.3*aud; }
else if(sty==2.){ col=vec3(.93,.86,.68)*(.9+.1*vnoise(p*80.));
  vec3 fill=vec3(.82,.36,.18); fill=step(stair,0.)>.5?vec3(.95,.82,.5):fill; fill=step(tmp,0.)>.5?vec3(.15,.6,.6):fill; fill=step(bal,0.)>.5?vec3(.12,.5,.55):fill;
  col=col+(fill-col)*(1.-smoothstep(-px,px,body));
  col=col+(vec3(.08)-col)*(1.-smoothstep(px*.5,px*2.,edge));
  col+=vec3(.05,.0,.0)*0.; col=col+(vec3(.95,.75,.2)-col)*(1.-smoothstep(-px,px,sd-.12*P(1)-.03))*step(body,0.)*0.;
  col=col+(vec3(.9,.3,.1)-col)*(1.-smoothstep(-px,px,sd-.22*P(1)-.03))*(1.-step(body,0.));
  col=col+(vec3(.08)-col)*(1.-smoothstep(px*.5,px*2.,abs(sd-.22*P(1)-.03)))*(1.-step(body,0.));
  col=col+(vec3(1.,.9,.3)-col)*lit*P(4)*step(pyr,0.)*(1.-step(stair,0.))*.5; }
else { col=vec3(1.)*(.95+.05*vnoise(p*90.)); col=col+(vec3(0.)-col)*(1.-smoothstep(-px,px,body));
  col=col+(vec3(1.)-col)*(1.-smoothstep(.0,px*2.,sedge))*step(stair,0.);
  col=col+(vec3(1.)-col)*(1.-smoothstep(.0,px*1.5,abs(fract(yy/.06)-.04)*.06))*step(pyr,0.)*step(.0,-stair);
  col=col+(vec3(0.)-col)*(1.-smoothstep(px*.5,px*2.,abs(sd-.2*P(1)-.05)-.006))*(1.-step(body,0.));
  col=col+(vec3(0.)-col)*smoothstep(.55,.95,sin(ra*16.+uT*P(3)*.6))*step(.36,sd)*step(sd,.62)*(1.-step(body,0.))*P(2); }
// ground: a scrolling perspective grid
if(yy<0.){ float gz=.06/max(-yy,.002); vec2 gq=vec2(p.x*gz,gz+uT*P(3)); vec2 gg=abs(fract(gq)-.5); float gl=1.-smoothstep(.0,.04*gz*.4,min(gg.x,gg.y));
  vec3 gc=sty==0.?hc2*gl*exp(-gz*.15)*P(7)*(1.+aud):(sty==1.?vec3(.15,.04,.08)+vec3(1.,.5,.3)*gl*exp(-gz*.2)*.4:(sty==2.?vec3(.55,.42,.25)*(.9+.1*gl):vec3(1.)-vec3(1.)*gl*exp(-gz*.15)));
  col=gc; }
OUT(vec4(col,1.));""")

# ---------------------------------------------------------------- Temple Frieze (2D relief bands)
def _seg(c, a, b):
    return (f"length(({c})-vec2({a[0]},{a[1]})-vec2({b[0]-a[0]},{b[1]-a[1]})*clamp(dot(({c})-vec2({a[0]},{a[1]}),vec2({b[0]-a[0]},{b[1]-a[1]}))"
            f"/{(b[0]-a[0])**2+(b[1]-a[1])**2:.4f},0.,1.))")

def _poly(c, pts):
    s = "min(" * (len(pts) - 2) + _seg(c, pts[0], pts[1])
    for a, b in zip(pts[1:], pts[2:]):
        s += "," + _seg(c, a, b) + ")"
    return s

_FRET = [(0, .1), (.2, .1), (.2, .3), (.4, .3), (.4, .5), (.6, .5), (.6, .9), (.92, .9), (.92, .38), (.76, .38), (.76, .68)]
_FRET2 = [(1. - x, 1. - y) for x, y in _FRET]

FRIEZE_H = """
float bh=.2; float bi=floor(fp.y/bh); float bv2=fract(fp.y/bh); float dir=gmod(bi,2.)*2.-1.;
float h=.1;
vec2 c=vec2(fract((fp.x+uT*SCR*dir*.15)/bh),bv2); float ci=floor((fp.x+uT*SCR*dir*.15)/bh);
float sep=min(bv2,1.-bv2)*bh; h=max(h,.3*(1.-smoothstep(.012-bv,.012+bv,sep)));
float kind=gmod(bi,4.);
if(kind==0.){ vec2 cc=vec2(c.x,(c.y-.5)/.82+.5); float dd=min(""" + _poly("cc", _FRET) + "," + _poly("cc", _FRET2) + """)-.065; h=max(h,.26*(1.-smoothstep(-bv,bv,dd*bh))); }
else if(kind==1.){ float zz=abs(fract(c.x*2.)-.5)*2.; float zl=abs(c.y-(.2+.6*zz))*.7-.08; float zl2=abs(c.y-(.2+.6*zz)-.0)*.7-.03; h=max(h,.25*(1.-smoothstep(-bv,bv,zl*bh))); h=min(h,.16+.09*smoothstep(-bv,bv,zl2*bh));
  vec2 dq=vec2(fract(c.x*2.+.5)-.5,c.y-.5); h=max(h,.24*(1.-smoothstep(-bv,bv,(length(dq*vec2(1.,1.6))-.06)*bh))*step(.65,zz)); }
else if(kind==2.){ vec2 dq=c-vec2(.5); float rr=length(dq); h=max(h,.27*(1.-smoothstep(-bv,bv,(abs(rr-.28)-.06)*bh))); h=max(h,.27*(1.-smoothstep(-bv,bv,(rr-.09)*bh)));
  vec2 eq=vec2(abs(dq.x)-.5,dq.y); h=max(h,.22*(1.-smoothstep(-bv,bv,(length(eq)-.07)*bh))); gidx=ci; }
else { vec2 wq=fract(c*vec2(2.,2.)); float cb=gmod(floor(c.x*2.)+floor(c.y*2.),2.); float bar=cb<.5?abs(wq.y-.5)-.32:abs(wq.x-.5)-.32; float gap=cb<.5?abs(wq.x-.5)-.42:abs(wq.y-.5)-.42;
  h=max(h,.24*(1.-smoothstep(-bv,bv,max(bar,gap)*bh*.5))); }
"""

TEMPLEFRIEZE = ("templefrieze", "Temple Frieze", 0xD9B26B,
 [("Style",0,4,0),("Scroll",-2,2,.5),("Scale",.4,3,1),("Light",0,2,.35),("Depth",0,2,1),("Chase",0,1,.6),
  ("Hue",0,1,.05),("Glow",0,1,.6),("Audio",0,1,.5),("Tilt",-1,1,0)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float sty=floor(P(0)+.5); float aud=P(8)*(uLow*.8+uBeat*.3);
vec2 bp=uv; bp.y+=bp.x*P(9)*.4; float sc=P(2)*1.2; vec2 fp0=bp*sc+vec2(0.,.5); float ee=sc/uRes.y; float bv=max(.0015,ee*1.2);
float h0=0.,hx=0.,hy=0.,g0=-1.;
for(int k=0;k<3;k++){ vec2 fp=fp0+(k==1?vec2(ee,0.):(k==2?vec2(0.,ee):vec2(0.))); float gidx=-1.;
""" + FRIEZE_H.replace("SCR", "P(1)") + """  if(k==0){ h0=h; g0=gidx; } else if(k==1){ hx=h; } else { hy=h; } }
vec3 nrm=normalize(vec3(-(hx-h0)/ee*P(4)*.06,-(hy-h0)/ee*P(4)*.06,1.));
float la=uT*P(3)*.6+.8; vec3 lg=normalize(vec3(cos(la)*.8,sin(la)*.8,.7));
float dif=max(dot(nrm,lg),0.); float ao=.4+.6*smoothstep(.1,.26,h0); float tx=fbm(fp0*9.)*.6+vnoise(fp0*70.)*.4;
float lum=clamp((.12+.88*dif)*ao*(.85+.2*tx),0.,1.); float lev=smoothstep(.15,.24,h0);
float spc=pow(max(dot(reflect(vec3(0.,0.,-1.),nrm),lg),0.),18.);
vec3 hc=hsv2rgb(vec3(P(6),.6,1.));
vec3 stone=vec3(.06,.05,.04)+(vec3(.9,.8,.62)-vec3(.06,.05,.04))*lum; stone=stone+(hc-stone)*.1*lum;
vec3 gold=(vec3(.12,.06,.01)+(vec3(1.,.8,.38)-vec3(.12,.06,.01))*lum)+vec3(1.,.9,.6)*spc;
float edge=clamp(length(nrm.xy)*3.,0.,1.); float bi=floor((fp0.y)/.2);
vec3 neon=hsv2rgb(vec3(P(6)+bi*.12+uT*.03,.85,1.))*edge*(1.2+aud);
vec3 pal=gmod(bi,3.)==0.?vec3(.78,.18,.12):(gmod(bi,3.)==1.?vec3(.1,.55,.55):vec3(.9,.66,.2));
vec3 painted=(vec3(.95,.88,.7)+(pal-vec3(.95,.88,.7))*lev)*(.8+.25*dif); painted=painted+(vec3(.05)-painted)*clamp(edge*1.5-.3,0.,1.);
vec3 jade=(vec3(.0,.06,.04)+(vec3(.35,.95,.7)-vec3(.0,.06,.04))*lum)+vec3(.8,1.,.9)*spc*.5;
vec3 col=stone; col=sty==1.?gold:col; col=sty==2.?neon:col; col=sty==3.?painted:col; col=sty==4.?jade:col;
float lit=g0>-.5&&gmod(g0,8.)==gmod(floor(uPhase),8.)?1.:0.;
col+=hsv2rgb(vec3(P(6)+.1,.7,1.))*lit*lev*P(5)*(.6+aud)*P(7);
OUT(vec4(col,1.));""")

MESO_GENS += [STEPPYRAMID, PYRAMID2D, TEMPLEFRIEZE]
