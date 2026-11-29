"""Cybernetic Faces and Alien Intelligence: raymarched heads (human, android, skull, alien) drawn as luminous
wireframes, contour scans, point clouds, liquid chrome or duotone print, over optional backdrops (contour
ripples, a wireframe floor, a synthwave horizon, an orbital ring). Same portable dialect as tools/shaderlib.py.

Everything is procedural and original. The looks take their cue from rave-flyer and 1980s vector-graphics
aesthetics in general: quad-mesh heads, horizontal scan contours, iridescent chrome, two-tone print.

The dialect has no helper functions, so the small SDF helpers below are Python functions that write inline code.
"""
from gens_3d import _norm_loop

CAT_FACES = "Cybernetic Faces"
CAT_ALIEN = "Alien Intelligence"

# ---------------------------------------------------------------- inline SDF helpers (emit code)
_n = [0]
def _v():
    _n[0] += 1
    return f"_h{_n[0]}"

def ell(p, c, r):
    """Ellipsoid (bound-scaled): centre c, radii r (tuples)."""
    m = min(r)
    return f"((length(({p}-vec3({c[0]},{c[1]},{c[2]}))/vec3({r[0]},{r[1]},{r[2]}))-1.)*{m})"

def smin(out, b, k):
    h = _v()
    return f"{{ float {h}=clamp(.5+.5*(({b})-{out})/{k},0.,1.); {out}=({b})+({out}-({b}))*{h}-{k}*{h}*(1.-{h}); }}\n"

def smax(out, b, k):
    """Smooth intersection of out with b (use b = -(shape) to carve)."""
    h = _v()
    return f"{{ float {h}=clamp(.5-.5*(({b})-{out})/{k},0.,1.); {out}=({b})+({out}-({b}))*{h}+{k}*{h}*(1.-{h}); }}\n"

def capsule(p, a, b, r):
    h = _v()
    return (f"{{ vec3 {h}a={p}-vec3({a[0]},{a[1]},{a[2]}); vec3 {h}b=vec3({b[0]-a[0]},{b[1]-a[1]},{b[2]-a[2]}); "
            f"float {h}=clamp(dot({h}a,{h}b)/dot({h}b,{h}b),0.,1.); cap=length({h}a-{h}b*{h})-({r}); }}\n")

def rbox(p, c, s, r):
    h = _v()
    return (f"{{ vec3 {h}=abs({p}-vec3({c[0]},{c[1]},{c[2]}))-vec3({s[0]},{s[1]},{s[2]}); "
            f"bx=length(max({h},vec3(0.)))+min(max({h}.x,max({h}.y,{h}.z)),0.)-{r}; }}\n")

# ---------------------------------------------------------------- the four species (write `hd`, `mt`)
# Head space: y up, the face looks towards -z (the camera). Uses q (head point) and m (mirrored x).
def human(bust):
    s = "float hd=" + ell("q", (0, .2, .1), (.72, .86, .86)) + "; float cap=0.; float bx=0.;\n"
    s += smin("hd", ell("q", (0, -.32, -.1), (.56, .6, .66)), ".3")
    s += smin("hd", ell("m", (.33, -.1, -.45), (.22, .18, .22)), ".15")
    s += smin("hd", ell("m", (.22, .25, -.64), (.2, .07, .13)), ".1")
    s += smax("hd", "-(length(m-vec3(.25,.1,-.79))-.12)", ".08")
    s += smin("hd", "(length(m-vec3(.25,.09,-.66))-.095)", ".02")
    s += capsule("q", (0, .14, -.79), (0, -.14, -.93), ".055+.03*clamp(.14-q.y,0.,.3)")
    s += smin("hd", "cap", ".08")
    s += smin("hd", ell("m", (.075, -.16, -.84), (.075, .05, .06)), ".04")
    s += smin("hd", ell("q", (0, -.33, -.8), (.19, .05, .08)), ".05")
    s += smin("hd", ell("q", (0, -.43, -.78), (.17, .055, .08)), ".05")
    s += smax("hd", "-" + ell("q", (0, -.38, -.87), (.16, .012, .07)), ".01")
    s += smin("hd", ell("q", (0, -.68, -.55), (.2, .13, .16)), ".12")
    s += smin("hd", ell("m", (.72, 0, .12), (.07, .2, .13)), ".06")
    s += capsule("q", (0, -.6, .15), (0, -1.9, .2), ".33")
    s += smin("hd", "cap", ".2")
    if bust:
        s += smin("hd", ell("q", (0, -1.85, .2), (1.45, .38, .62)), ".35")
    return s + "float mt0=0.;\n"

def male(bust):
    """Male head: broad square jaw, heavy brow ridge, larger nose, Adam's apple, thick neck, cropped hair."""
    s = "float hd=" + ell("q", (0, .2, .1), (.74, .86, .88)) + "; float cap=0.; float bx=0.;\n"
    s += smin("hd", ell("q", (0, -.36, -.08), (.62, .58, .7)), ".28")
    s += rbox("q", (0, -.68, -.42), (.2, .1, .14), ".08") + smin("hd", "bx", ".16")           # square chin
    s += smin("hd", ell("m", (.42, -.48, -.22), (.18, .2, .3)), ".18")                          # jaw angle
    s += smin("hd", ell("m", (.34, -.08, -.47), (.22, .17, .22)), ".15")                        # cheekbone
    s += smin("hd", ell("m", (.23, .27, -.66), (.24, .085, .15)), ".08")                        # brow ridge
    s += smin("hd", ell("q", (0, .25, -.7), (.12, .07, .1)), ".08")
    s += smax("hd", "-(length(m-vec3(.25,.11,-.8))-.12)", ".07")                               # eye sockets
    s += smin("hd", "(length(m-vec3(.25,.1,-.63))-.09)", ".02")
    s += smin("hd", ell("m", (.25, .155, -.68), (.11, .035, .06)), ".03")
    s += capsule("q", (0, .16, -.8), (0, -.17, -.99), ".06+.04*clamp(.16-q.y,0.,.33)")          # nose
    s += smin("hd", "cap", ".07")
    s += smin("hd", ell("m", (.085, -.19, -.9), (.085, .055, .065)), ".04")
    s += smin("hd", ell("q", (0, -.36, -.82), (.2, .04, .08)), ".05")                           # lips (thin)
    s += smin("hd", ell("q", (0, -.45, -.8), (.18, .045, .08)), ".05")
    s += smax("hd", "-" + ell("q", (0, -.405, -.89), (.17, .01, .07)), ".01")
    s += smin("hd", ell("m", (.76, .0, .12), (.075, .21, .14)), ".06")                          # ears
    s += smin("hd", ell("q", (0, .38, .1), (.77, .66, .84)), ".05")                             # cropped hair cap
    s += capsule("q", (0, -.6, .12), (0, -1.9, .18), ".42")
    s += smin("hd", "cap", ".22")
    s += smin("hd", ell("q", (0, -.95, -.32), (.07, .09, .07)), ".08")                          # Adam's apple
    if bust:
        s += smin("hd", ell("q", (0, -1.85, .2), (1.6, .42, .66)), ".38")
    return s + "float mt0=0.;\n"

def female(bust):
    """Female head: softer narrower jaw, high cheekbones, fuller lips, slim neck, hair swept back into a long fall."""
    s = "float hd=" + ell("q", (0, .22, .1), (.7, .85, .84)) + "; float cap=0.; float bx=0.;\n"
    s += smin("hd", ell("q", (0, -.3, -.12), (.5, .58, .6)), ".32")
    s += smin("hd", ell("q", (0, -.66, -.4), (.13, .1, .12)), ".15")                            # small chin
    s += smin("hd", ell("m", (.31, -.03, -.5), (.2, .14, .2)), ".15")                           # high cheekbones
    s += smin("hd", ell("m", (.22, .26, -.62), (.19, .055, .12)), ".1")
    s += smax("hd", "-(length(m-vec3(.24,.11,-.77))-.125)", ".08")
    s += smin("hd", "(length(m-vec3(.24,.1,-.6))-.095)", ".02")
    s += smin("hd", ell("m", (.24, .16, -.66), (.11, .032, .06)), ".03")
    s += capsule("q", (0, .13, -.77), (0, -.12, -.89), ".045+.025*clamp(.13-q.y,0.,.25)")
    s += smin("hd", "cap", ".07")
    s += smin("hd", ell("m", (.06, -.14, -.83), (.06, .04, .05)), ".035")
    s += smin("hd", ell("q", (0, -.31, -.79), (.17, .06, .09)), ".05")                          # full upper lip
    s += smin("hd", ell("q", (0, -.43, -.77), (.15, .07, .09)), ".05")                          # full lower lip
    s += smax("hd", "-" + ell("q", (0, -.365, -.86), (.15, .012, .07)), ".01")
    s += smin("hd", ell("m", (.68, 0, .12), (.06, .17, .11)), ".05")
    # hair: volume over the crown, swept back, falling behind the shoulders
    s += smin("hd", ell("q", (0, .3, .2), (.8, .82, .9)), ".04")
    s += smin("hd", ell("q", (0, -.55, .55), (.62, 1.1, .38)), ".3")
    s += capsule("q", (0, -.6, .1), (0, -1.9, .16), ".27")
    s += smin("hd", "cap", ".2")
    if bust:
        s += smin("hd", ell("q", (0, -1.85, .2), (1.3, .34, .58)), ".36")
    return s + "float mt0=0.;\n"

def android(bust):
    s = "float hd=" + ell("q", (0, .2, .08), (.7, .84, .84)) + "; float cap=0.; float bx=0.;\n"
    s += smin("hd", ell("q", (0, -.32, -.12), (.52, .58, .62)), ".25")
    s += smin("hd", ell("m", (.22, .24, -.64), (.2, .07, .13)), ".08")
    s += capsule("q", (0, .12, -.78), (0, -.13, -.9), ".05")
    s += smin("hd", "cap", ".07")
    s += smin("hd", ell("q", (0, -.38, -.78), (.17, .08, .08)), ".05")
    s += smin("hd", ell("q", (0, -.66, -.55), (.19, .12, .15)), ".1")
    s += capsule("q", (0, -.6, .15), (0, -1.9, .2), ".26")
    s += smin("hd", "cap", ".12")
    # neck rings (exposed mechanics)
    s += "float rg=length(vec2(length(q.xz-vec2(0.,.17))-.3,gmod(q.y+.05,.16)-.08))-.03; rg=max(rg,q.y+.55); hd=min(hd,rg);\n"
    # visor: a curved band across the eyes, glowing
    s += "float vs=abs(length(q.xz-vec2(0.,.1))-.86)-.05; vs=max(vs,abs(q.y-.1)-.09); vs=max(vs,q.z+.1);\n"
    # ear discs (headphones)
    s += "vec3 ed=m-vec3(.76,0.,.1); float ear=max(length(ed.yz)-.24,abs(ed.x)-.08); ear=min(ear,max(length(ed.yz)-.13,abs(ed.x-.07)-.04));\n"
    s += "float mt0=0.; if(vs<hd){ mt0=2.; } hd=min(hd,vs); if(ear<hd){ mt0=3.; } hd=min(hd,ear);\n"
    if bust:
        s += smin("hd", ell("q", (0, -1.85, .2), (1.4, .36, .6)), ".3")
    return s

def skull(bust):
    s = "float hd=" + ell("q", (0, .25, .12), (.72, .8, .84)) + "; float cap=0.; float bx=0.;\n"
    s += smin("hd", ell("q", (0, -.22, -.25), (.46, .42, .5)), ".25")
    s += smin("hd", ell("m", (.36, -.12, -.48), (.16, .12, .2)), ".1")
    s += smax("hd", "-(length(m-vec3(.25,.05,-.7))-.17)", ".05")
    s += smax("hd", "-" + ell("q", (0, -.17, -.82), (.07, .12, .25)), ".03")
    # jaw and teeth
    s += smin("hd", ell("q", (0, -.62, -.3), (.36, .12, .36)), ".12")
    s += "float tx=gmod(q.x+.035,.07)-.035; vec3 tq=vec3(tx,q.y+.46,q.z+.69); vec3 tb=abs(tq)-vec3(.026,.07,.045); float th=length(max(tb,vec3(0.)))+min(max(tb.x,max(tb.y,tb.z)),0.)-.008; th=max(th,abs(q.x)-.27);\n"
    s += smax("hd", "-" + ell("q", (0, -.46, -.72), (.3, .085, .12)), ".02") + "hd=min(hd,th);\n"
    s += capsule("q", (0, -.65, .2), (0, -1.9, .22), ".14+.03*sin(q.y*25.)")
    s += "hd=min(hd,cap);\n"
    if bust:
        s += smin("hd", ell("q", (0, -1.85, .2), (1.35, .3, .55)), ".3")
    return s + "float mt0=0.;\n"

def alien(bust):
    """Grey: inverted-teardrop cranium, narrow tapering face, tiny chin, huge glossy almond eyes slanting up
    towards the temples, a faint nose ridge with two nostrils, a small lipless mouth and a long thin neck."""
    s = "q*=1.12; m*=1.12;\n"
    s += "float hd=" + ell("q", (0, .42, .2), (.84, .9, .94)) + "; float cap=0.; float bx=0.;\n"
    s += smin("hd", ell("q", (0, -.22, -.16), (.46, .6, .52)), ".4")                            # tapering face
    s += smin("hd", ell("q", (0, -.8, -.34), (.1, .09, .1)), ".2")                               # tiny chin
    s += smin("hd", ell("m", (.33, -.2, -.38), (.16, .16, .2)), ".16")                           # cheekbones
    s += smin("hd", ell("m", (.22, .2, -.6), (.2, .05, .11)), ".14")                              # soft brow
    # almond eye sockets carved in, then filled with the glossy lens (pointed outer corner, raised to the temple)
    s += smin("hd", ell("m", (.25, -.05, -.36), (.34, .26, .36)), ".22")                            # eye platform
    s += "vec3 ey=m-vec3(.225,-.06,-.62); ey.xy=rot(.55)*ey.xy; ey.y=-ey.y; ey.z-=ey.x*ey.x*1.3; float al=1.-.5*clamp((ey.x/.33)*(ey.x/.33),0.,1.)+.12*clamp(-ey.x/.33,0.,1.);\n"
    s += "float sock=(length(vec3(ey.x,ey.y/max(al,.2),ey.z)/vec3(.37,.185,.2))-1.)*.15;\n"
    s += smax("hd", "-sock", ".035")
    s += "float eye=(length(vec3(ey.x,ey.y/max(al,.2)/max(BLK,.03),ey.z-.005)/vec3(.345,.165,.17))-1.)*.14*max(BLK,.03);\n"
    s += "float mt0=eye<hd+.012?1.:0.; hd=min(hd,eye);\n"
    s += capsule("q", (0, -.02, -.75), (0, -.3, -.8), ".022")                                   # nose ridge
    s += smin("hd", "cap", ".05")
    s += smax("hd", "-(length((m-vec3(.03,-.335,-.8))/vec3(1.,.6,1.))-.02)", ".01")              # nostrils
    s += smin("hd", ell("q", (0, -.55, -.63), (.1, .03, .05)), ".05")
    s += smax("hd", "-" + ell("q", (0, -.55, -.68), (.085, .006, .05)), ".008")                  # mouth slit
    s += capsule("q", (0, -.75, .1), (0, -1.95, .16), ".125+.012*sin(q.y*9.)")                  # long thin neck
    s += smin("hd", "cap", ".14")
    if bust:
        s += smin("hd", ell("q", (0, -1.95, .18), (1.05, .26, .44)), ".3")
        s += capsule("m", (.06, -1.62, -.18), (.52, -1.7, -.08), ".035") + smin("hd", "cap", ".06")   # collarbones
    return s + "hd/=1.12; q/=1.12; m/=1.12;\n"

SPECIES = [human, android, skull, alien, male, female]

# ---------------------------------------------------------------- shared head generator body
def _sdf(species_code):
    """SDF body: from point p to d / mt, with pose, variant deformations and multi-head layouts."""
    return """  vec3 q=p-vec3(0.,HY,0.);
  if(LAYOUT==1.){ float sec=6.2831/max(floor(CNT),1.); float aa=atan2(q.x,q.z)+uT*.2; aa=gmod(aa+sec*.5,sec)-sec*.5; float rr=length(q.xz); q.xz=vec2(sin(aa),cos(aa))*rr; q.z-=3.4; }
  if(LAYOUT==2.){ vec3 cc=floor((q+vec3(1.6,1.6,0.))/3.2); q.xy=gmod(q.xy+vec2(1.6),vec2(3.2))-vec2(1.6); q.y+=sin(uT*.7+cc.x*2.1+cc.y)*.25; q.xz=rot(sin(uT*.3+cc.y*1.7)*.6)*q.xz; }
  if(LAYOUT==4.){ mf=step(0.,q.x); q.x=abs(q.x)-1.38; q.xz=rot(-1.5708)*q.xz; }
  q.xz=rot(yaw)*q.xz; q.yz=rot(pitch)*q.yz; q/=sc;
  if(vr==4.){ float sl=floor(q.y*10.); float gk=step(.55,hash(vec2(sl,floor(uTime*6.)))); q.x+=(hash(vec2(sl,floor(uTime*12.)))-.5)*AMT*.5*gk; }
  vec3 qk=q; float ex=0.; vec3 cl=vec3(0.);
  if(vr==6.){ cl=floor(q*3.2); float hz=hash(cl.xy+cl.z*3.7); ex=AMT*max(0.,sin(uPhase*.3927+hz*6.2831)); q-=normalize(cl+vec3(.5))*ex*.4; }
  vec3 m=vec3(abs(q.x),q.y,q.z);
""" + species_code + """  d=hd*sc; mt=mt0;
  if(vr==5.){ d+=sin(q.x*9.+uT*2.)*sin(q.y*8.-uT*1.7)*sin(q.z*7.+uT)*.035*AMT*(1.+aud*2.)*sc; }
  if(vr==6.){ vec3 cf=abs(fract(q*3.2)-vec3(.5))-vec3(.5-.18*ex); d=max(d,(max(cf.x,max(cf.y,cf.z)))/3.2*sc); }
  if(BKD==4.){ vec3 rq=p-vec3(0.,HY+.25,0.); rq.yz=rot(.42)*rq.yz; rq.xy=rot(-.18)*rq.xy; float ring=length(vec2(length(rq.xz)-1.55,rq.y))-.035; if(ring<d){ mt=4.; } d=min(d,ring); }
"""

def _finish():
    """Colour: styles 0-12, eyes / visor materials, backdrops. Needs hit, t, hp, nrm, oq, rd, sil, gl, mtH."""
    return """
float wpx=t/(foc*uRes.y); float hw=min(wpx*(.7+LINE*2.2),(.03+LINE*.07)/DEN*sc);
float rxz=max(length(oq.xz),.05);
float gu=atan2(oq.x,-oq.z)/6.2831*DEN*2.; float gv=oq.y*DEN*.9;
if(vr==5.){ gv+=sin(oq.x*6.+uT*2.)*.25*AMT; }
float du=(.5-abs(fract(gu)-.5))*6.2831*rxz/(DEN*2.)*sc; float dv=(.5-abs(fract(gv)-.5))/(DEN*.9)*sc;
float ln=max(1.-smoothstep(hw*.5,hw*1.5,du),1.-smoothstep(hw*.5,hw*1.5,dv));
if(vr==3.){ float dg=(.5-abs(fract(gu+gv)-.5))*.7/(DEN)*sc; ln=max(ln,1.-smoothstep(hw*.5,hw*1.5,dg)); }
float pt=1.-smoothstep(hw*1.,hw*2.6,length(vec2(du,dv)));
float gc=oq.y*DEN*2.2+sin(oq.x*5.+uT*1.3)*.35+sin(uT*.7+oq.z*3.)*.2*AMT; float dc=(.5-abs(fract(gc)-.5))/(DEN*2.2)*sc;
float lc=(1.-smoothstep(hw*.4,hw*1.1,dc))*1.3;
ln*=hit; pt*=hit; lc*=hit;
float fr=pow(1.-max(dot(nrm,-rd),0.),2.5)*hit; vec3 lg=normalize(vec3(.5,.7,-.6)); float dif=max(dot(nrm,lg),0.)*hit;
float spc=pow(max(dot(reflect(rd,nrm),lg),0.),28.)*hit;
float hue=HUE+uT*CYC*.05; float dep=clamp((t-2.5)/5.,0.,1.);
vec3 cA=hsv2rgb(vec3(hue,.75,1.)); vec3 cB=hsv2rgb(vec3(hue+.5,.8,1.));
vec3 lcol=cA;
lcol=sty==1.?vec3(.78,.8,.85):lcol; lcol=sty==2.?vec3(.25,1.,.35):lcol; lcol=sty==3.?vec3(.22,.58,1.):lcol;
lcol=sty==4.?vec3(1.,.15,.85)+(vec3(.1,.95,1.)-vec3(1.,.15,.85))*clamp(.5+.5*sin(oq.y*3.+uT),0.,1.):lcol;
lcol=sty==5.?vec3(1.):lcol; lcol=sty==6.?hsv2rgb(vec3(uv.x*.5+uv.y*.4+uTime*.08,.85,1.)):lcol;
lcol=sty==7.?hsv2rgb(vec3(fr*.7+oq.y*.4-uTime*.15,.5,1.)):lcol; lcol=sty==10.?vec3(.86,.84,1.)+(cA-vec3(.86,.84,1.))*.25:lcol;
float amt=sty==9.?pt:(sty==10.?lc:ln);
vec3 col=lcol*amt*(1.-dep*.5)*(1.+uBeat*.25*AUD);
float ghost=(sty==0.||sty==2.||sty==3.||sty==4.||sty==6.||sty==10.)?1.:0.; col+=lcol*(.05+.16*dif+.45*fr)*hit*ghost;
col+=lcol*gl*GLW*.035;
if(sty==7.){ col+=lcol*fr*.6; col*=.75+.25*sin(vUv.y*uRes.y*1.2-uTime*30.); }
vec3 ref=reflect(rd,nrm);
vec3 solid=(hsv2rgb(vec3(hue,.18,.75))*(.12+.88*dif)+vec3(spc)*.8+cA*fr*.7)*hit+lcol*ln*.18;
vec3 chrome=(hsv2rgb(vec3(ref.y*.45+fr*.9+uT*.04+hue,.7,1.))*(.35+.65*smoothstep(-.4,.8,ref.y))+vec3(spc)*1.4+vec3(1.)*pow(fr,3.)*.6)*hit;
float lum=clamp(.15+.85*dif+spc*.5,0.,1.); vec2 hp2=vUv*uRes/7.; float dot1=length(fract(rot(.6)*hp2)-.5); float tone=step(dot1,sqrt(lum)*.62);
vec3 duo=(vec3(.08,.12,.55)+(vec3(1.,.48,.25)-vec3(.08,.12,.55))*tone)*hit+cB*ln*.1;
// 13 skin: soft wrapped light, pores, warm rim; 14 grain: high-contrast monochrome photo with film grain
float pore=vnoise(oq.xy*38.+oq.z*21.)*.6+vnoise(oq.yz*90.)*.4;
float wrap=clamp((dot(nrm,lg)+.35)/1.35,0.,1.);
vec3 skinB=hsv2rgb(vec3(HUE*.0+.09+(HUE-.5)*.12,.16+.1*(1.-wrap),.78));
vec3 skin=(skinB*(.16+.84*wrap)*(.9+.12*pore)+vec3(1.,.95,.9)*spc*.25+vec3(.55,.7,1.)*fr*.35)*hit;
float gry=clamp(.06+.94*pow(wrap,1.4)*(.85+.25*pore)+spc*.3,0.,1.);
float grn=hash(vUv*uRes+vec2(floor(uTime*24.)*13.1,7.));
vec3 grain=vec3(clamp(gry*hit*1.05+(grn-.5)*.28,0.,1.));
col=sty==8.?solid:col; col=sty==11.?chrome:col; col=sty==12.?duo:col; col=sty==13.?skin:col; col=sty==14.?grain:col;
// materials: eyes (alien), visor and ear discs (android), orbit ring
float eyem=step(.5,mtH)*step(mtH,1.5)*hit; float vism=step(1.5,mtH)*step(mtH,3.5)*hit; float rim=step(3.5,mtH)*hit;
vec3 ecol=hsv2rgb(vec3(hue+.33,.6,1.));
vec2 pq=oqm.xy; float pup=1.-smoothstep(.02,.05,length(pq-vec2(sin(uT*.6)*.06,cos(uT*.45)*.025)));
// glossy lens: dark, a soft reflection of the sky above, a sharp window highlight, and an inner glow (Eye Glow)
float eg=length(pq*vec2(.8,1.6)); float iris=1.-smoothstep(.04,.16,eg);
vec3 lens=vec3(.008,.01,.014)+vec3(.12,.14,.18)*smoothstep(-.1,.9,ref.y)*fr*1.6+vec3(1.)*pow(max(dot(ref,lg),0.),90.)*2.2+vec3(.5,.6,.7)*pow(max(dot(ref,normalize(vec3(-.6,.5,-.6))),0.),40.)*.5;
vec3 eyeC=(sty==8.||sty>=11.)?(lens+ecol*(iris*.4+pup*.25)*EYE):(ecol*(.25+pup*1.5)*EYE+lcol*ln*.3);
col=col+(eyeC-col)*eyem;
vec3 visC=(sty==8.||sty==11.||sty==12.)?(cB*.25+vec3(spc)*1.5+chrome*.5):(cB*(.5+.5*sin(oq.x*30.-uTime*6.))*EYE+lcol*ln);
col=col+(visC-col)*vism*(mtH<2.5?1.:.6);
col=col+((sty==11.?chrome:lcol*(1.2+uBeat*AUD))-col)*rim;
// variant 7: hologram
if(vr==7.){ float band=smoothstep(.06,0.,abs(fract(oq.y*.35-uTime*.3)-.5)-.0); col*=(.55+.45*sin(vUv.y*uRes.y*1.5))*(.8+.4*hash(vec2(floor(uTime*24.),1.))); col+=lcol*band*hit*.8; }
if(vr==4.){ col.r=col.r*(1.+.6*step(.85,hash(vec2(floor(vUv.y*40.),floor(uTime*10.))))); }
// backdrops
vec3 bg=vec3(0.);
if(BKD==1.){ float cr=sin(sil*38.-uT*3.+sin(uv.y*6.+uT)*.6); bg=(sty==10.?cA:hsv2rgb(vec3(hue+.47,.85,1.)))*smoothstep(.55,.9,cr)*exp(-sil*.45)*.9; }
if(BKD==2.||BKD==3.){ float fy=-1.35; if(rd.y<0.){ float tp=(fy-ro.y)/rd.y; vec3 fp=ro+rd*tp; vec2 gq=fp.xz+vec2(0.,uT*SPD*1.5); float pw=tp*2./(foc*uRes.y);
    vec2 gd=(vec2(.5)-abs(fract(gq*1.25)-vec2(.5)))/1.25; float gl2=max(1.-smoothstep(pw*.6,pw*1.8,gd.x),1.-smoothstep(pw*.6,pw*1.8,gd.y))*exp(-tp*.12);
    if(hit<.5||tp<t){ bg+=(BKD==3.?cB:lcol)*gl2; } }
  if(BKD==3.){ vec2 sp=uv-vec2(0.,.12); float sd=length(sp); float stripes=step(.5,fract(sp.y*22.-uT*.5))+step(.08,sp.y); bg+=(vec3(1.,.35,.6)+(vec3(1.,.85,.3)-vec3(1.,.35,.6))*clamp(sp.y*2.5+.5,0.,1.))*smoothstep(.36,.35,sd)*min(stripes,1.)*step(-.06,uv.y)*(1.-hit);
    bg+=cA*.3*exp(-abs(uv.y+.02)*14.)*(1.-hit); } }
col=col+bg*(1.-hit);
col+=lcol*.05*BGL*(1.-hit)*(1.-length(uv));
OUT(vec4(col,1.));"""

def head_gen(key, name, color, params, *, species=None, bust=False, defaults=None, layout_expr="0.", cnt_expr="1."):
    """params: list of (name, min, max, def). The body refers to them by name through `ix`."""
    ix = {p[0]: i for i, p in enumerate(params)}
    def P(n, fallback):
        return f"P({ix[n]})" if n in ix else fallback
    if species is not None:
        sp = SPECIES[species](bust)
    else:  # morph between neighbouring species (only two are evaluated)
        sp = "float hd=9.; float mt0=0.; float cap=0.; float bx=0.;\n"
        for k, f in enumerate(SPECIES):
            if layout_expr == "4." and k not in (4, 5):
                continue
            body = f(bust).replace("float hd=", f"float hd{k}=").replace("float cap=0.; float bx=0.;", "")
            body = body.replace("mt0", f"mt{k}x")
            # rename hd → hd{k} inside its own block
            body = body.replace("hd", f"hd{k}").replace(f"hd{k}{k}", f"hd{k}")
            cond = (f"(abs(sa-{k}.)<.5&&mf<.5)||(abs(sb-{k}.)<.5&&mf>.5)" if layout_expr == "4." else f"abs(sa-{k}.)<.5||abs(sb-{k}.)<.5")
            sp += f"if({cond}){{ float cap=0.; float bx=0.;\n{body}  float wk=abs(sa-{k}.)<.5?(1.-mf):mf; if(abs(sa-sb)<.5) wk=1.;\n  hd=hd>8.?hd{k}*wk:hd+hd{k}*wk; if(wk>.5) mt0=mt{k}x; }}\n"
    sdf = _sdf(sp)
    # single head: skip the empty space around it (rays that miss its bounding sphere are not marched)
    bound = ("""{ vec3 oc=ro-vec3(0.,-.45,0.); float bb=dot(oc,rd); float cc=dot(oc,oc)-7.3; float hb=bb*bb-cc;
  if(hb>0.){ t=max(0.,-bb-sqrt(hb)); tend=-bb+sqrt(hb); } else { t=99.; tend=0.; sil=sqrt(max(dot(oc,oc)-bb*bb,0.))-1.05; } }"""
             if layout_expr in ("0.", "3.") else "")
    if layout_expr == "4.":
        bound = bound_pair = """{ vec3 oc=ro-vec3(0.,-.45,0.); float bb=dot(oc,rd); float cc=dot(oc,oc)-10.2; float hb=bb*bb-cc;
  if(hb>0.){ t=max(0.,-bb-sqrt(hb)); tend=-bb+sqrt(hb); } else { t=99.; tend=0.; sil=sqrt(max(dot(oc,oc)-bb*bb,0.))-1.6; } }"""
    sub = {"HY": "-.15", "AMT": P("Effect", ".5"), "BLK": "blk", "LAYOUT": layout_expr, "CNT": cnt_expr}
    for k, v in sub.items():
        sdf = sdf.replace(k, v)
    pre = f"""vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor({P('Variant','0.')}+.5); float sty=floor({P('Style','0.')}+.5); float bkd=floor({P('Backdrop','0.')}+.5);
float aud={P('Audio','.5')}*(uLow*.8+uBeat*.3); float sc=1.+aud*.06;
float sw={P('Spin','.4')}; float yaw=RAD({P('Turn','0.')}); float pitch=RAD({P('Tilt','0.')});
yaw+=vr==1.?uT*sw:sin(uT*.4)*.35*sw; if(vr==2.) yaw+=1.5708+sin(uT*.3)*.12;
pitch+=sin(uT*.31)*.05*sw;
float blk=1.; float br={P('Blink','0.')}; if(br>.01){{ float bp=fract(uPhase/max(br,.25)); blk=1.-smoothstep(.88,.94,bp)+smoothstep(.94,1.,bp); }}
float mf=0.; float sa=0.; float sb=0.;
"""
    if layout_expr == "4.":
        pre += "sa=4.; sb=5.;\n"
    elif species is None:
        pre += f"""float mp=gmod({P('Morph','0.')}+uT*{P('Auto Morph','0.')}*.25,6.); sa=floor(mp); mf=smoothstep(.2,.8,fract(mp)); sb=gmod(sa+1.,6.); if(mf<.001) sb=sa;
"""
    if layout_expr == "3.":
        pre += f"""float kseg=max(floor({P('Segments','6.')}),1.); float ka=atan2(uv.y,uv.x)+uT*{P('Rotate','.1')}; float kr=length(uv);
float kz=gmod(log(max(kr,.001))-uT*{P('Zoom','.2')},.9); kr={P('Fractal','0.')}>.5?exp(kz)*.55:kr;
float ks=6.2831/kseg; ka=gmod(ka,ks); ka=abs(ka-ks*.5); uv=vec2(cos(ka),sin(ka))*kr; uv=vec2(uv.y,uv.x-.25);
"""
    pre += f"""float foc=1.9; vec3 ro=vec3(0.,0.,-{'6.2' if layout_expr in ('2.', '4.') else '4.4'}); vec3 rd=normalize(vec3(uv,foc));
{"foc=1.1; ro=vec3(0.,.1,0.); rd=normalize(vec3(uv,foc));" if layout_expr == "1." else ""}
float t=0.; float hit=0.; float gl=0.; float sil=9.; float mtH=0.; float tend=14.;
{bound}
for(int i=0;i<100;i++){{ if(t>tend) break; vec3 p=ro+rd*t; float d=0.; float mt=0.;
{sdf}  sil=min(sil,d); gl+=.006/(.02+abs(d));
  if(d<.0012*t){{ hit=1.; mtH=mt; break; }} t+=d*(vr==6.?.4:.8); if(t>14.) break; }}
if(hit<.5) t=max(t,14.);
vec3 hp=ro+rd*t;
"""
    nrm = _norm_loop(sdf)
    # head-space point for the grid (same pose transform, no layout repeat beyond first copy)
    post = f"""vec3 oq=hp-vec3(0.,-.15,0.);
if({layout_expr}==1.){{ float sec=6.2831/max(floor({cnt_expr}),1.); float aa=atan2(oq.x,oq.z)+uT*.2; aa=gmod(aa+sec*.5,sec)-sec*.5; float rr=length(oq.xz); oq.xz=vec2(sin(aa),cos(aa))*rr; oq.z-=3.4; }}
if({layout_expr}==2.){{ vec3 cc=floor((oq+vec3(1.6,1.6,0.))/3.2); oq.xy=gmod(oq.xy+vec2(1.6),vec2(3.2))-vec2(1.6); oq.y+=sin(uT*.7+cc.x*2.1+cc.y)*.25; oq.xz=rot(sin(uT*.3+cc.y*1.7)*.6)*oq.xz; }}
if({layout_expr}==4.){{ oq.x=abs(oq.x)-1.38; oq.xz=rot(-1.5708)*oq.xz; }}
oq.xz=rot(yaw)*oq.xz; oq.yz=rot(pitch)*oq.yz; oq/=sc;
vec3 oqm=vec3(abs(oq.x),oq.y,oq.z)*1.12-vec3(.225,-.06,-.62); oqm.xy=rot(.55)*oqm.xy; oqm.y=-oqm.y;
"""
    fin = _finish()
    fsub = {"LINE": P("Line", "1."), "DEN": P("Density", "14."), "HUE": P("Hue", ".5"), "CYC": P("Cycle", "0."),
            "GLW": P("Glow", ".5"), "AUD": P("Audio", ".5"), "EYE": P("Eye Glow", ".8"), "SPD": "1.",
            "BKD": "bkd", "BGL": "1.", "AMT": P("Effect", ".5")}
    for k, v in fsub.items():
        fin = fin.replace(k, v)
    body = pre + nrm + post + fin
    body = body.replace("BKD==4.", "bkd==4.")
    return (key, name, color, params, body)

STYLE = ("Style", 0, 14, 0)
BACK = ("Backdrop", 0, 4, 1)

FACE_GENS = [
 head_gen("wirehead", "Wireframe Head", 0x7FFFE4,
  [("Variant",0,7,0), STYLE, BACK, ("Spin",0,2,.4), ("Turn",-90,90,-25), ("Tilt",-40,40,-6),
   ("Density",4,30,14), ("Line",0,1,.4), ("Effect",0,1,.5), ("Hue",0,1,.48), ("Glow",0,1,.5), ("Audio",0,1,.5)], species=0, bust=True),
 head_gen("facemorph", "Face Morph", 0xB48CFF,
  [("Morph",0,5,0), ("Auto Morph",0,2,.5), STYLE, BACK, ("Spin",0,2,.5), ("Turn",-90,90,0),
   ("Density",4,30,14), ("Line",0,1,.4), ("Hue",0,1,.75), ("Cycle",0,1,.2), ("Glow",0,1,.5), ("Audio",0,1,.5)], species=None),
 head_gen("headorbit", "Head Orbit", 0x66C2FF,
  [("Morph",0,5,0), ("Count",2,8,5), STYLE, ("Spin",0,2,.3), ("Density",4,30,12), ("Line",0,1,.4),
   ("Hue",0,1,.55), ("Cycle",0,1,.3), ("Glow",0,1,.5), ("Audio",0,1,.5), ("Auto Morph",0,2,0)], species=None, layout_expr="1.", cnt_expr="P(1)"),
 head_gen("headfield", "Floating Heads", 0x9AF0FF,
  [("Morph",0,5,0), STYLE, ("Spin",0,2,.3), ("Density",4,30,12), ("Line",0,1,.4), ("Hue",0,1,.6),
   ("Cycle",0,1,.4), ("Glow",0,1,.5), ("Audio",0,1,.5), ("Auto Morph",0,2,.3)], species=None, layout_expr="2."),
 head_gen("robohead", "Android Head", 0xFF9A5C,
  [("Variant",0,7,0), STYLE, BACK, ("Spin",0,2,.4), ("Turn",-90,90,-20), ("Tilt",-40,40,-4),
   ("Eye Glow",0,2,1), ("Density",4,30,14), ("Effect",0,1,.5), ("Hue",0,1,.07), ("Glow",0,1,.5), ("Audio",0,1,.5)], species=1, bust=True),
 head_gen("cyberskull", "Cyber Skull", 0xE0E6F0,
  [("Variant",0,7,1), STYLE, BACK, ("Spin",0,2,.6), ("Turn",-90,90,0), ("Tilt",-40,40,-5),
   ("Density",4,30,16), ("Line",0,1,.4), ("Effect",0,1,.5), ("Hue",0,1,.33), ("Glow",0,1,.5), ("Audio",0,1,.6)], species=2),
]
FACE_GENS += [
 head_gen("malehead", "Male Head", 0x6FD8FF,
  [("Variant",0,7,0), STYLE, BACK, ("Spin",0,2,.4), ("Turn",-90,90,-28), ("Tilt",-40,40,-4),
   ("Density",4,30,15), ("Line",0,1,.4), ("Effect",0,1,.5), ("Hue",0,1,.55), ("Glow",0,1,.5), ("Audio",0,1,.5)], species=4, bust=True),
 head_gen("femalehead", "Female Head", 0xFF8FD0,
  [("Variant",0,7,0), STYLE, BACK, ("Spin",0,2,.4), ("Turn",-90,90,-30), ("Tilt",-40,40,-6),
   ("Density",4,30,15), ("Line",0,1,.4), ("Effect",0,1,.5), ("Hue",0,1,.88), ("Glow",0,1,.5), ("Audio",0,1,.5)], species=5, bust=True),
 head_gen("facetoface", "Face to Face", 0xC9A0FF,
  [("Variant",0,7,0), STYLE, BACK, ("Spin",0,2,.25), ("Turn",-60,60,0), ("Tilt",-40,40,-4),
   ("Density",4,30,14), ("Line",0,1,.4), ("Effect",0,1,.5), ("Hue",0,1,.78), ("Glow",0,1,.6), ("Audio",0,1,.5)], species=None, bust=True, layout_expr="4."),
]
FACE_GENS.append(head_gen("kaleidoface", "Kaleido Faces", 0xFF7AE0,
  [("Segments",2,12,6), ("Fractal",0,1,0), ("Zoom",-1,1,.2), ("Rotate",-1,1,.1), ("Morph",0,5,0), ("Auto Morph",0,2,.25), STYLE,
   ("Density",4,30,12), ("Hue",0,1,.85), ("Cycle",0,1,.4), ("Glow",0,1,.5), ("Audio",0,1,.5)], species=None, layout_expr="3."))

ALIEN_HEAD_GENS = [
 head_gen("greyalien", "Grey Alien", 0x9CFF8C,
  [("Variant",0,7,0), STYLE, BACK, ("Spin",0,2,.3), ("Turn",-90,90,-15), ("Tilt",-40,40,-5),
   ("Eye Glow",0,2,.6), ("Blink",0,16,4), ("Density",4,30,14), ("Hue",0,1,.33), ("Glow",0,1,.5), ("Audio",0,1,.5)], species=3, bust=True),
]
ALIEN_HEAD_GENS += [
 head_gen("alienholo", "Alien Hologram", 0x7CF7FF,
  [("Variant",0,7,7), ("Style",0,14,7), ("Backdrop",0,4,2), ("Spin",0,2,.5), ("Turn",-90,90,0), ("Tilt",-40,40,-5),
   ("Eye Glow",0,2,1.4), ("Blink",0,16,8), ("Density",4,30,18), ("Hue",0,1,.5), ("Glow",0,1,.7), ("Audio",0,1,.6)], species=3, bust=True),
 head_gen("alienchoir", "Alien Choir", 0xB6FF6A,
  [("Count",2,8,6), ("Style",0,14,0), ("Spin",0,2,.3), ("Eye Glow",0,2,1.2), ("Blink",0,16,3), ("Density",4,30,12),
   ("Line",0,1,.4), ("Hue",0,1,.36), ("Cycle",0,1,.2), ("Glow",0,1,.6), ("Audio",0,1,.6)], species=3, layout_expr="1.", cnt_expr="P(0)"),
]

