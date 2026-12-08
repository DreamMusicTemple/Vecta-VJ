"""Illustrated icon engine: 2D signed-distance drawings rendered in switchable art styles.

Shared by the Nature & Animals, Robots & Mechs, Retro Future & Studio, Ancient Egypt and Aztec icon families.
Each generator is a set of hand-built drawings (its Variants); every drawing is a painter's list of parts
(filled shapes, ink strokes, painted details) written as inline signed-distance code. The same drawing is
then rendered in one of six styles:

  0 Cartoon      flat colour, thick ink outline, soft drop shadow
  1 Illustrated  shaded colour with engraved hatching on aged paper, ornamental frame
  2 Wireframe    blueprint hologram: glowing outlines and contour lines on a navy grid
  3 Neon         coloured neon tubes on black
  4 Gold         gold relief with jewel inlays on black
  5 Woodcut      two-tone block print, indigo on cream

Tiles (1-4) lays the drawings out as a sticker sheet, each cell showing the next Variant (and, with
Mix Styles on, a different style). All drawings are original and procedural.

Same portable dialect as tools/shaderlib.py: no helper functions in bodies, so the shape helpers below are
Python functions that write inline code.
"""

STYLE_NAMES = ["Cartoon", "Illustrated", "Wireframe", "Neon", "Gold", "Woodcut"]

def f(x):
    """Float literal (strings are passed through as code)."""
    if isinstance(x, str):
        return f"({x})"
    s = repr(round(float(x), 4))
    if "e" in s:
        s = f"{float(x):.5f}"
    s = s if "." in s else s + "."
    return f"({s})" if s.startswith("-") else s

def v2(x, y):
    return f"vec2({f(x)},{f(y)})"

def col(h):
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return f"vec3({f(r)},{f(g)},{f(b)})"

# ---------------------------------------------------------------- distance expressions (point expr q)
def C(q, x, y, r):
    return f"(length({q}-{v2(x, y)})-{f(r)})"

def E(q, x, y, rx, ry, a=0):
    """Ellipse (approximate distance), optionally rotated by a radians."""
    qq = f"({q}-{v2(x, y)})" if not a else f"(rot({f(a)})*({q}-{v2(x, y)}))"
    m = f"min({f(rx)},{f(ry)})" if isinstance(rx, str) or isinstance(ry, str) else f(min(rx, ry))
    return f"((length({qq}/{v2(rx, ry)})-1.)*{m})"

def B(q, x, y, hx, hy, r=0, a=0):
    """Rounded box centred (x, y), half size (hx, hy), corner radius r, rotated by a."""
    qq = f"({q}-{v2(x, y)})" if not a else f"(rot({f(a)})*({q}-{v2(x, y)}))"
    hh = v2(max(hx - r, 0.0001), max(hy - r, 0.0001))
    return (f"(length(max(abs({qq})-{hh},vec2(0.)))+min(max(abs({qq}).x-{f(max(hx - r, 1e-4))},"
            f"abs({qq}).y-{f(max(hy - r, 1e-4))}),0.)-{f(r)})")

def S(q, ax, ay, bx, by, r):
    """Capsule / thick segment."""
    pa = f"({q}-{v2(ax, ay)})"
    ba = v2(bx - ax, by - ay)
    L2 = (bx - ax) ** 2 + (by - ay) ** 2 or 1e-6
    return f"(length({pa}-{ba}*clamp(dot({pa},{ba})/{f(L2)},0.,1.))-{f(r)})"

def T(q, ax, ay, bx, by, r1, r2):
    """Tapered capsule: radius r1 at a, r2 at b (approximate)."""
    pa = f"({q}-{v2(ax, ay)})"
    ba = v2(bx - ax, by - ay)
    L2 = (bx - ax) ** 2 + (by - ay) ** 2 or 1e-6
    h = f"clamp(dot({pa},{ba})/{f(L2)},0.,1.)"
    return f"(length({pa}-{ba}*{h})-mix({f(r1)},{f(r2)},{h}))"

def LEAF(q, ax, ay, bx, by, w, bulge=0.0):
    """Leaf / petal from a (stem) to b (tip): width w at the middle. bulge>0 moves the widest point toward a."""
    pa = f"({q}-{v2(ax, ay)})"
    ba = v2(bx - ax, by - ay)
    L2 = (bx - ax) ** 2 + (by - ay) ** 2 or 1e-6
    h = f"clamp(dot({pa},{ba})/{f(L2)},0.,1.)"
    hb = f"pow({h},{f(1 - bulge * .6)})" if bulge else h
    return f"(length({pa}-{ba}*{h})-{f(w)}*sin(3.14159*{hb}))"

def RING(q, x, y, r, w):
    return f"(abs(length({q}-{v2(x, y)})-{f(r)})-{f(w)})"

def ARC(q, x, y, r, w, a0, a1):
    """Arc of radius r and half-width w between angles a0..a1 (radians, within -pi..pi)."""
    qq = f"({q}-{v2(x, y)})"
    an = f"clamp(atan2({qq}.y,{qq}.x),{f(a0)},{f(a1)})"
    return f"(length({qq}-{f(r)}*vec2(cos({an}),sin({an})))-{f(w)})"

def TRI(q, ax, ay, bx, by, cx, cy):
    """Triangle (exact distance) as one expression via three half-planes and corner distances (approx outside)."""
    # signed: max of edge half-planes (inside negative); good enough with our small AA
    def edge(px, py, qx, qy):
        nx, ny = qy - py, -(qx - px)
        L = (nx * nx + ny * ny) ** .5 or 1e-6
        nx, ny = nx / L, ny / L
        # orient outward: centroid must be on negative side
        gx, gy = (ax + bx + cx) / 3, (ay + by + cy) / 3
        if (gx - px) * nx + (gy - py) * ny > 0:
            nx, ny = -nx, -ny
        return f"dot({q}-{v2(px, py)},{v2(nx, ny)})"
    return f"max(max({edge(ax, ay, bx, by)},{edge(bx, by, cx, cy)}),{edge(cx, cy, ax, ay)})"

def POLY(q, pts):
    """Convex polygon (points counter- or clockwise) via half-planes."""
    gx = sum(p[0] for p in pts) / len(pts)
    gy = sum(p[1] for p in pts) / len(pts)
    es = []
    for i in range(len(pts)):
        px, py = pts[i]
        qx, qy = pts[(i + 1) % len(pts)]
        nx, ny = qy - py, -(qx - px)
        L = (nx * nx + ny * ny) ** .5 or 1e-6
        nx, ny = nx / L, ny / L
        if (gx - px) * nx + (gy - py) * ny > 0:
            nx, ny = -nx, -ny
        es.append(f"dot({q}-{v2(px, py)},{v2(nx, ny)})")
    s = es[0]
    for e in es[1:]:
        s = f"max({s},{e})"
    return s

def U(*ds):
    s = ds[0]
    for d in ds[1:]:
        s = f"min({s},{d})"
    return s

def SUB(a, b):
    return f"max({a},-({b}))"

def I(*ds):
    s = ds[0]
    for d in ds[1:]:
        s = f"max({s},{d})"
    return s

def SM(a, b, k=.05):
    """Smooth union (exponential), clamped so far points stay finite."""
    return f"(-{f(k)}*log(exp(-clamp({a},-2.,2.)/{f(k)})+exp(-clamp({b},-2.,2.)/{f(k)})))"

def SHELL(d, w):
    return f"(abs({d})-{f(w)})"

# ---------------------------------------------------------------- domain repetition helpers (pre-code)
def arcrep(cx, cy, rx, ry, a0, a1, n, var="fq", idx="fk"):
    """Pre-code: n items evenly spaced on an elliptical arc (angles a0..a1, radians). Gives the point in the
    nearest item's frame (`var`) and that item's index (`idx`, 0..n-1)."""
    import math
    am = (a0 + a1) / 2
    st = (a1 - a0) / max(n - 1, 1)
    h = (a1 - a0) / 2
    return (f"vec2 ev=(p-{v2(cx, cy)})/{v2(rx, ry)}; ev=rot({f(am)})*ev; float ea=atan2(ev.y,ev.x); "
            f"float {idx}=clamp(floor((ea+{f(h)})/{f(st)}+.5),0.,{f(n - 1)}); float eak={f(a0)}+{idx}*{f(st)}; "
            f"vec2 {var}=p-{v2(cx, cy)}-{v2(rx, ry)}*vec2(cos(eak),sin(eak));")

def pick(idx, colors):
    """Code choosing a colour by index (cycling)."""
    n = len(colors)
    expr = col(colors[-1])
    for k in range(n - 2, -1, -1):
        expr = f"(gmod({idx},{f(n)})<{f(k + .5)}?{col(colors[k])}:{expr})"
    return expr

def petals(var, n, rot="0."):
    """Pre-code: fold `var` into n petal sectors; result in q (petal along +x)."""
    sec = 6.28318 / n
    return (f"float pan=atan2({var}.y,{var}.x)+{rot}; pan=gmod(pan+{f(sec * .5)},{f(sec)})-{f(sec * .5)}; "
            f"vec2 q=length({var})*vec2(cos(pan),sin(pan));")

# ---------------------------------------------------------------- drawing builder
def _q(q, pre):
    return "" if "vec2 q=" in pre else f"vec2 q={q};"

class Fig:
    """One drawing. Parts are painted in order: later parts cover earlier ones."""
    def __init__(self, pre=""):
        self.lines = [pre] if pre else []

    def code(self, s):
        self.lines.append(s)
        return self

    def fill(self, d, c, q="p", pre="", lwk=1.0):
        """Filled shape with outline (counts for shading and silhouette); lwk scales its outline width."""
        self.lines.append(f"{{ {pre} {_q(q, pre)} float d=clamp({d},-4.,4.); vec3 pc={c}; float lwl=lw*{f(lwk)}; FILL }}")
        return self

    def paint(self, d, c, q="p", pre=""):
        """Coloured detail with no outline (stripes, spots, highlights); keeps the shading of what it lies on."""
        self.lines.append(f"{{ {pre} {_q(q, pre)} float d=clamp({d},-4.,4.); vec3 pc={c}; PAINT }}")
        return self

    def ink(self, d, q="p", pre="", c="fc"):
        """Ink stroke: d should already be a thin shape (e.g. SHELL or a thin capsule). Colour c is used by Neon/Gold."""
        self.lines.append(f"{{ {pre} {_q(q, pre)} float d=clamp({d},-4.,4.); vec3 pc={c}; INK }}")
        return self

    def glow(self, d, c, q="p", pre="", k=1.0):
        k = k if isinstance(k, str) else f(k)
        """Emissive light (eyes, LEDs, beams): drawn bright in every style."""
        self.lines.append(f"{{ {pre} {_q(q, pre)} float d=clamp({d},-4.,4.); vec3 pc={c}; float gk={k}; GLOWP }}")
        return self

    def spark(self, d, c, q="p", pre="", k=1.0):
        """Emissive dots with no halo and no silhouette (stars, sparks)."""
        k = k if isinstance(k, str) else f(k)
        self.lines.append(f"{{ {pre} {_q(q, pre)} float d=clamp({d},-4.,4.); vec3 pc={c}; float gk={k}; SPARK }}")
        return self

    def build(self):
        return "\n".join(self.lines)

_ACC = {
    "FILL": "float cv=clamp(.5-d/aa,0.,1.); float eg=1.-smoothstep(lwl-aa,lwl+aa,abs(d)); "
            "fc=mix(fc,pc,cv); dz=mix(dz,-d,cv); ink=max(ink*(1.-cv),eg); ic=mix(ic,pc,eg); wd*=1.-cv; sd=min(sd,d); em*=1.-cv;",
    "PAINT": "float cv=clamp(.5-d/aa,0.,1.)*clamp(.5-sd/aa,0.,1.); float eg=1.-smoothstep(lw*.5-aa,lw*.5+aa,abs(d)); "
             "fc=mix(fc,pc,cv); wd=max(wd,eg*step(dz,8.)); em*=1.-cv;",
    "INK": "float cv=clamp(.5-d/aa,0.,1.); ink=max(ink,cv); ic=mix(ic,pc,cv);",
    "SPARK": "float cv=clamp(.5-d/aa,0.,1.); em=max(em,cv*gk); emc=mix(emc,pc,cv);",
    "GLOWP": "float cv=clamp(.5-d/aa,0.,1.); fc=mix(fc,pc,cv); em=max(em,cv*gk); emc=mix(emc,pc,cv); "
             "gw+=gk*exp(-max(d,0.)*28.)*.35; gwc=mix(gwc,pc,clamp(exp(-max(d,0.)*20.),0.,1.));",
}

def _expand(s):
    for k, v in _ACC.items():
        s = s.replace(" " + k + " ", " " + v + " ")
    return s

PARAMS = lambda nv, dv=0, dst=0, hue=0.0: [
    ("Variant", 0, nv - 1, dv), ("Style", 0, 5, dst), ("Tiles", 1, 4, 1), ("Mix Styles", 0, 1, 0),
    ("Size", .4, 2, 1), ("Motion", 0, 2, 1), ("Audio", 0, 1, .6), ("Hue", -.5, .5, hue),
    ("Line", 0, 2, 1), ("Detail", 0, 1, .5), ("Backdrop", 0, 4, 0), ("Glow", 0, 1, .6)]

def illus_gen(key, name, color, figs, dv=0, dst=0, scene_pre=""):
    """figs: list of (prelude code, Fig). Prelude may declare animation floats using tt (time), M (motion),
    bt (beat pulse), lo (bass), hi (treble), cid (cell random 0..1)."""
    nv = len(figs)
    params = PARAMS(nv, dv, dst)
    branches = []
    for i, fg in enumerate(figs):
        kw = "if" if i == 0 else "else if"
        branches.append(f"{kw}(vi=={f(i)}){{\n{_expand(fg.build())}\n}}")
    body = f"""vec2 uvp=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float nt=clamp(floor(P(2)+.5),1.,4.);
float SZ=P(4); float M=P(5); float AU=P(6); float HU=P(7); float LN=P(8); float DT=P(9); float BK=floor(P(10)+.5); float GL=P(11);
float cols=floor(uRes.x/uRes.y*nt+.999);
vec2 gp=uvp*nt+vec2(cols,nt)*.5; vec2 cell=floor(gp); vec2 tp=nt<1.5?uvp*2.:(fract(gp)-.5)*2.; if(nt<1.5) cell=vec2(0.);
float cid=hash(cell+vec2(3.1,7.7));
float vi=nt<1.5?vr:gmod(vr+cell.x+(nt-1.-cell.y)*cols,{f(nv)});
float st=sty; if(P(3)>.5&&nt>1.5) st=gmod(sty+floor(cid*5.99)+1.,6.);
float tt=uT*(.3+.7*min(M,1.))+(nt>1.5?cid*13.:0.);
float bt=uBeat*AU; float lo=uLow*AU; float hi=uHigh*AU; float mi=uMid*AU;
float bnc=1.+bt*.045*M;
vec2 p=tp*1.1/(SZ*bnc);
float aa=2.2*nt/(SZ*uRes.y)*1.2;
float lw=LN*(st==0.?.016:(st==1.?.008:(st==5.?.011:.007)))+aa*.35;
vec3 fc=vec3(0.); vec3 ic=vec3(0.); float dz=-9.; float ink=0.; float wd=0.; float sd=9.; float em=0.; vec3 emc=vec3(0.); float gw=0.; vec3 gwc=vec3(1.);
{scene_pre}
{chr(10).join(branches)}
""" + _COMPOSE
    return (key, name, color, params, body)

# ---------------------------------------------------------------- style composition
_COMPOSE = """
float cov=clamp(.5-sd/aa,0.,1.);
// hue shift of the drawing's colours
if(abs(HU)>.001){ vec3 hv=rgb2hsv(max(fc,vec3(0.))); hv.x=fract(hv.x+HU); fc=hsv2rgb(hv); vec3 hw=rgb2hsv(max(ic,vec3(0.))); hw.x=fract(hw.x+HU); ic=hsv2rgb(hw); vec3 he=rgb2hsv(max(emc,vec3(0.))); he.x=fract(he.x+HU); emc=hsv2rgb(he); vec3 hg=rgb2hsv(max(gwc,vec3(0.))); hg.x=fract(hg.x+HU); gwc=hsv2rgb(hg); }
float shd=smoothstep(0.,.09,dz);
float lum=dot(fc,vec3(.299,.587,.114));
float rr=length(tp);
// ---- backgrounds
bool dark=(st==0.)?(gmod(cell.x+cell.y,2.)<.5):false;
if(nt<1.5&&st==0.) dark=true;
vec3 bg=vec3(0.);
if(st==0.) bg=dark?vec3(.075,.12,.2)*(1.1-.35*rr*rr):vec3(.95,.92,.84)*(1.03-.12*rr*rr);
else if(st==1.){ float pn=fbm(tp*3.+cell*7.); bg=vec3(.93,.86,.7)*(.9+.12*pn)*(1.05-.28*rr*rr); }
else if(st==2.){ vec2 gq=abs(fract(tp*5.)-.5); float gr=1.-smoothstep(.0,.04,min(gq.x,gq.y)); bg=vec3(.03,.07,.13)+vec3(.05,.15,.25)*gr*.35+vec3(.0,.05,.1)*(1.-rr*.6); }
else if(st==3.) bg=vec3(.03,.015,.05)+vec3(.04,.01,.06)*(1.-rr*.7);
else if(st==4.) bg=vec3(.025,.02,.015)+vec3(.06,.04,.015)*(1.-rr*.8);
else { float pn=fbm(tp*4.+cell*5.); bg=vec3(.94,.9,.8)*(.95+.06*pn); }
if(BK>.5&&BK<1.5) bg=vec3(0.);
else if(BK>1.5&&BK<2.5) bg=(st==1.||st==5.)?vec3(.95,.92,.85):vec3(.95,.93,.88)*(st==0.?1.:.08);
else if(BK>2.5&&BK<3.5){ float ra=atan2(tp.y,tp.x); float ray=step(0.,sin(ra*12.+uT*.4*M)); bg=mix(bg,bg*.6+vec3(.25,.1,.05)*(st==2.?vec3(.1,.6,1.):vec3(1.)),ray*.6*(1.-smoothstep(.3,1.5,rr))+lo*.15); }
else if(BK>3.5){ float md=length(tp)-.92; float disc=clamp(.5-md/aa*.5,0.,1.); vec3 mc=st==2.?vec3(.05,.2,.35):(st==3.?vec3(.15,.02,.2):(st==4.?vec3(.15,.1,.03):(dark?vec3(.18,.26,.38):vec3(.85,.7,.5))));
  bg=mix(bg,mc,disc); bg=mix(bg,st==4.?vec3(.85,.65,.25):(st==2.||st==3.?vec3(.3,.9,1.):vec3(.15,.1,.05)),1.-smoothstep(.006,.006+aa*.6,abs(md+.03))); }
if(nt>1.5){ vec2 gq=abs(fract(gp)-.5); float gut=smoothstep(.494,.5,max(gq.x,gq.y)); bg*=1.-gut*.8; }
vec3 colr=bg;
vec3 eglow=emc*em+gwc*gw*(.5+GL);
if(st==0.){ // Cartoon
  colr*=1.-.3*(1.-smoothstep(0.,.05,sd-.01))*(1.-cov);
  vec3 fl=fc*(.84+.16*shd)+vec3(.12)*smoothstep(.55,1.,shd)*smoothstep(.0,.3,p.y+p.x*.3);
  colr=mix(colr,fl,cov); colr=mix(colr,vec3(.06,.05,.08),clamp(ink,0.,1.)); colr+=eglow*.6;
} else if(st==1.){ // Illustrated (engraved)
  vec3 fl=fc*mix(.62,1.05,shd);
  float hd=60.+DT*120.; float h1=sin((p.x+p.y)*hd); float h2=sin((p.x-p.y)*hd);
  float dk=1.-smoothstep(.0,.7,shd+lum*.6);
  fl*=1.-.45*dk*smoothstep(-.1,.4,h1)-.25*smoothstep(.4,1.,dk)*smoothstep(-.1,.4,h2);
  fl*=.93+.1*fbm(p*9.);
  colr=mix(colr,fl,cov); colr=mix(colr,vec3(.17,.11,.06),clamp(ink,0.,1.)*.92); colr+=eglow*.45;
  float fr=max(abs(tp.x),abs(tp.y)); float frl=(1.-smoothstep(.0,aa*.8,abs(fr-.95)-.006))+(1.-smoothstep(.0,aa*.8,abs(fr-.91)-.003));
  if(BK<.5) colr=mix(colr,vec3(.35,.22,.1),frl*.8);
} else if(st==2.){ // Wireframe hologram
  vec3 lc=hsv2rgb(vec3(.54+HU,.65,1.));
  float den=4.+DT*16.; float cl=abs(fract(dz*den)-.5)/den; float cont=(1.-smoothstep(lw*.6,lw*.6+aa,cl))*cov*step(.012,dz);
  float scan=.5+.5*sin(p.y*260.*(.5+DT)-uT*3.);
  colr+=lc*cov*(.05+.05*scan); colr+=lc*(clamp(ink,0.,1.)*1.1+wd*.6+cont*.4);
  colr+=lc*exp(-max(sd,0.)*14.)*.22*GL*(1.+bt);
  colr+=eglow*.8; colr*=.92+.08*sin(uT*31.+p.y*3.)*GL;
} else if(st==3.){ // Neon
  vec3 tc=ic; vec3 th=rgb2hsv(max(tc,vec3(.001))); tc=th.z<.2?vec3(.85,.92,1.):hsv2rgb(vec3(th.x,max(th.y,.55),1.));
  vec3 fh=rgb2hsv(max(fc,vec3(.001))); vec3 fn=hsv2rgb(vec3(fh.x,max(fh.y,.6),1.));
  colr+=fn*cov*.1*(1.+lo);
  float ik=clamp(ink,0.,1.); colr=mix(colr,mix(tc,vec3(1.),.45*ik),ik); colr+=tc*ik*.4*(1.+bt);
  colr+=fn*exp(-abs(sd)*22.)*.35*GL*(1.+bt*.8)+fn*wd*.35;
  colr+=eglow;
} else if(st==4.){ // Gold relief
  vec3 gd=mix(vec3(.28,.15,.04),vec3(1.,.83,.42),clamp(lum*1.25+.1,0.,1.));
  vec3 fh=rgb2hsv(max(fc,vec3(.001)));
  bool jewel=fh.x>.42&&fh.x<.72&&fh.y>.35;
  vec3 fl=jewel?fc*1.1+vec3(.02,.05,.08):gd;
  fl*=.55+.6*smoothstep(0.,.05,dz)-.25*smoothstep(.05,.2,dz)+.35*(1.-smoothstep(.0,.025,abs(dz-.02)));
  colr=mix(colr,fl,cov); colr=mix(colr,vec3(.1,.05,.01),clamp(ink,0.,1.)*.85);
  colr+=vec3(1.,.8,.4)*pow(max(sin(p.x*2.+p.y*1.3-uT*.8),0.),40.)*cov*.5*GL;
  colr+=eglow*.7;
} else { // Woodcut
  vec3 ind=vec3(.12,.22,.45); vec3 cr=vec3(.95,.91,.8);
  float hd=70.+DT*120.; float hl=.5+.5*sin((p.x*.4+p.y)*hd);
  float tone=lum*(.65+.45*shd);
  float wv=smoothstep(.0,.06,tone-hl*.55-.15);
  vec3 fl=mix(ind,cr,wv);
  colr=mix(colr,fl,cov); colr=mix(colr,ind,clamp(ink,0.,1.)); colr+=eglow*.4;
}
colr+=vec3(1.)*bt*.06*cov*GL;
OUT(vec4(max(colr,vec3(0.)),1.));"""
