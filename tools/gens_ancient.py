"""Ancient Egypt (hieroglyph walls and icons) and Aztec icons, as illustrated drawings (engine and styles:
tools/gens_illus.py). All designs are original and procedural; they draw on ancient public-domain motifs
(the ankh, the wedjat eye, the winged scarab, painted hieroglyph registers, feathered-serpent heads, jaguar
and eagle warrior helmets, feather headdresses) and do not trace any modern illustration."""
import math
from gens_illus import (arcrep, pick, petals, Fig, illus_gen, f, v2, col, C, E, B, S, T, LEAF, RING, ARC, TRI, POLY, U, SUB, I, SM, SHELL)

CAT_EGYPT = "Ancient Egypt"

GOLD, LAPIS, TURQ, CARN = col("#e0b23a"), col("#23408e"), col("#1fa38a"), col("#b8401c")
SAND = col("#e6cf9c")

def piv(px, py, a, q="p"):
    return f"(rot({a})*({q}-{v2(px, py)})+{v2(px, py)})"

# ---------------------------------------------------------------- hieroglyph library (local coords l in ±.5)
GLYPHS = [
    # ankh
    (U(f"(abs(length((l-vec2(0.,.2))/vec2(.8,1.))-.12)-.035)", B("l", 0, .03, .2, .035, .01), T("l", 0, .0, 0, -.42, .035, .05)), "#d4a017"),
    # wedjat eye
    (U(I(C("l", 0, -.18, .32), C("l", 0, .22, .32)), B("l", 0, .2, .26, .025, .02, -.05), S("l", -.02, -.06, -.06, -.38, .025),
       ARC("l", .12, -.26, .08, .022, -2.8, .6)), "#2b4c9a"),
    # falcon
    (U(E("l", -.02, -.08, .2, .15, -.5), C("l", .14, .17, .09), TRI("l", .2, .2, .32, .14, .2, .1), TRI("l", -.15, -.1, -.38, -.38, -.1, -.25),
       S("l", .0, -.2, .02, -.4, .015)), "#1f9e89"),
    # reed leaf
    (U(LEAF("l", -.02, -.42, .08, .42, .1), S("l", .04, .3, .16, .36, .02)), "#3f8f3a"),
    # water
    (U(f"(abs(l.y-.1-.06*abs(fract(l.x*6.)-.5)*2.)-.028)+max(abs(l.x)-.4,0.)*9.", f"(abs(l.y+.1-.06*abs(fract(l.x*6.)-.5)*2.)-.028)+max(abs(l.x)-.4,0.)*9."), "#2b4c9a"),
    # sun disk
    (U(C("l", 0, 0, .2), RING("l", 0, 0, .3, .02)), "#c1440e"),
    # horned viper
    (U(f"(abs(l.y+.05-.07*sin(l.x*13.))-.04)+max(abs(l.x+.05)-.33,0.)*9.", C("l", .3, -.02, .07), S("l", .3, .05, .26, .16, .012), S("l", .32, .05, .38, .14, .012)), "#c1440e"),
    # forearm
    (U(T("l", -.42, 0, .25, 0, .045, .06), E("l", .32, .02, .1, .065), S("l", .3, .07, .42, .1, .02)), "#b5651d"),
    # loaf
    (I(C("l", 0, -.2, .3), "(-.2-l.y)"), "#d4a017"),
    # djed
    (U(B("l", 0, -.1, .07, .32, .02), B("l", 0, .3, .2, .03, .01), B("l", 0, .2, .2, .03, .01), B("l", 0, .1, .2, .03, .01), B("l", 0, .0, .18, .03, .01), B("l", 0, -.42, .18, .04, .01)), "#1f9e89"),
    # feather
    (U(LEAF("l", -.05, -.42, .06, .4, .09), C("l", .1, .4, .05)), "#2b4c9a"),
    # basket
    (I(RING("l", 0, .1, .32, .06), "(l.y-.1)"), "#c1440e"),
]

def glyph_code(sel="gi"):
    code = "float gd=9.; vec3 gc=vec3(0.);\n"
    for k, (d, c) in enumerate(GLYPHS):
        kw = "if" if k == 0 else "else if"
        code += f"{kw}({sel}<{f(k + .5)}){{ gd={d}; gc={col(c)}; }}\n"
    return code

def wall(vertical):
    fg = Fig("float scl=.42;")
    fg.fill(B("q", 0, 0, 1.6, 1.2), SAND)
    if not vertical:
        pre = ("float rw=floor(p.y/scl+.5); float dir=gmod(rw,2.)<.5?1.:-1.; vec2 g=vec2(p.x+tt*.12*M*dir,p.y)/scl; vec2 cl=floor(g+.5); "
               "vec2 l=(g-cl)*1.08; float gi=floor(hash(cl+vec2(rw*3.1,7.))*12.); ") + glyph_code() + "vec2 q=p;"
        fg.fill("(gd*scl/1.08)", "gc", pre=pre, lwk=.6)
        fg.ink("(abs(abs(fract(p.y/scl)-.5)*scl-.0)-.007)", c=col("#8a6a3a"))
    else:
        pre = ("float cn=floor(p.x/scl+.5); float dir=gmod(cn,2.)<.5?1.:-1.; vec2 g=vec2(p.x,p.y+tt*.12*M*dir)/scl; vec2 cl=floor(g+.5); "
               "vec2 l=(g-cl)*1.08; float gi=floor(hash(cl+vec2(cn*5.3,1.))*12.); ") + glyph_code() + "vec2 q=p;"
        fg.fill("(gd*scl/1.08)", "gc", pre=pre, lwk=.6)
        fg.ink("(abs(abs(fract(p.x/scl)-.5)*scl)-.007)", c=col("#8a6a3a"))
    return fg

def cartouche():
    fg = Fig("float scl=.36;")
    fg.fill(B("q", 0, 0, .42, .95, .4), col("#f1dfb0"))
    fg.ink(f"(abs({B('p', 0, 0, .42, .95, .4)})-.03)", c=col("#c1440e"))
    fg.fill(B("q", 0, -1.02, .5, .04, .02), col("#c1440e"))
    pre = ("vec2 g=vec2(p.x,p.y+tt*.15*M)/scl; vec2 cl=floor(g+.5); vec2 l=(g-cl)*1.1; float gi=floor(hash(cl+vec2(2.,9.))*12.); "
           ) + glyph_code() + "vec2 q=p;"
    fg.fill("max(gd*scl/1.1," + B("p", 0, 0, .36, .88, .34) + ")", "gc", pre=pre, lwk=.6)
    return fg

# ---------------------------------------------------------------- Egyptian icons
def pharaoh():
    fg = Fig("float gl0=.5+.5*sin(tt*1.3); float bl=step(.95,fract(tt*.2+cid));")
    stripes = "max(abs(fract(q.y*7.)-.5)-.25,{})"
    nemes = POLY("q", [(-.62, -.55), (.62, -.55), (.48, .35), (0, .72), (-.48, .35)])
    nemes = SM(nemes, C("q", 0, .32, .45), .1)
    fg.fill(nemes, GOLD)
    fg.paint(stripes.format(nemes), LAPIS)
    for s in (-1, 1):
        lap = POLY("q", [(s * .3, -.1), (s * .52, -.1), (s * .5, -.85), (s * .3, -.85)])
        fg.fill(lap, GOLD)
        fg.paint(stripes.format(lap), LAPIS)
    fg.fill(SM(E("q", 0, -.88, .7, .3), B("q", 0, -1.1, .75, .2), .05), TURQ)
    for k in range(4):
        fg.paint(f"(abs(length((q-vec2(0.,-.62))/vec2(1.,.55))-{f(.44 + k * .1)})-.022)", [CARN, LAPIS, GOLD, CARN][k])
    fg.fill(B("q", 0, -.05, .32, .38, .3), col("#e9be55"))
    fg.paint(B("q", 0, .27, .32, .05), LAPIS)
    for s in (-1, 1):
        fg.fill(f"((length((q-vec2({f(s * .13)},.08))/vec2(.09,.04*(1.-bl*.9)+.003))-1.)*.04)", col("#f7f1e3"), lwk=.4)
        fg.paint(C("q", s * .13, .08, .025), col("#111111"))
        fg.ink(f"(abs(q.y-.12-(q.x-{f(s * .13)})*{f(s * .15)})-.012)+max(abs(q.x-{f(s * .16)})-.13,0.)*9.", c=col("#111111"))
        fg.ink(S("q", s * .07, .16, s * .26, .19, .015), c=LAPIS)
    fg.ink(S("q", 0, .02, 0, -.12, .008), c=col("#9a6b16"))
    fg.paint(E("q", 0, -.2, .08, .025), col("#a8452a"))
    fg.fill(B("q", 0, -.48, .07, .1, .05), GOLD)
    fg.paint("max(abs(fract(q.y*25.)-.5)-.2," + B("q", 0, -.48, .07, .1, .05) + ")", LAPIS)
    fg.fill(U(S("q", 0, .38, 0, .5, .035), C("q", 0, .53, .045)), GOLD)
    fg.glow(C("q", 0, .53, .02), col("#ff5a3c"), k=".3+gl0*.5*M+bt")
    return fg

def scarab():
    fg = Fig("float fl=.75+.25*sin(tt*2.*M)+bt*.1; vec2 w=vec2(abs(p.x),p.y);")
    for k in range(5):
        y = .08 - k * .1
        L = 1.05 - k * .1
        wq = f"(vec2(.2+(w.x-.2)/fl,w.y))"
        fg.fill(f"(max(abs(q.y-{f(y)}+(q.x-.2)*{f(.12 + k * .05)})-.05,max(.2-q.x,q.x-{f(L)})))", [LAPIS, TURQ, CARN, TURQ, LAPIS][k], q=wq, lwk=.6)
    fg.fill(C("p", 0, .52, .2), CARN)
    fg.glow(C("p", 0, .52, ".2+lo*.03"), col("#ff7a3c"), k=".2+lo*.6")
    fg.fill(U(S("q", -.08, .25, -.16, .38, .02), S("q", .08, .25, .16, .38, .02)), col("#1e2a24"))
    for s in (-1, 1):
        fg.fill(U(S("q", s * .1, -.05, s * .25, -.2, .02), S("q", s * .25, -.2, s * .2, -.4, .02)), col("#1e2a24"))
    fg.fill(E("q", 0, -.25, .2, .3), col("#2d6b5a"))
    fg.ink(S("q", 0, -.05, 0, -.52, .008), c=col("#123a30"))
    fg.paint(E("q", -.08, -.15, .05, .1, .2), col("#5fb59a"))
    fg.fill(E("q", 0, .06, .17, .08), col("#24584a"))
    fg.fill(SUB(C("q", 0, .18, .1), "(.15-q.y)"), col("#24584a"))
    fg.fill(I(C("q", 0, .14, .1), "(.14-q.y)*-1."), col("#1e4a3e"))
    return fg

def ankh():
    fg = Fig("float sh=fract(tt*.25*M); float rk=sin(tt*.8)*.05*M; p=rot(rk)*p;")
    shape = U(f"(abs(length((q-vec2(0.,.45))/vec2(.78,1.))-.3)-.09)", B("q", 0, .05, .5, .09, .03), T("q", 0, .02, 0, -.95, .09, .13))
    fg.fill(shape, GOLD)
    fg.paint(U(f"(abs(length((q-vec2(0.,.45))/vec2(.78,1.))-.3)-.035)", B("q", 0, .05, .44, .035, .02), T("q", 0, -.02, 0, -.88, .035, .06)), TURQ)
    fg.spark(f"max(abs(q.x+q.y*.5-(sh*3.-1.5))-.025,({shape})+.02)", col("#fff3c4"), k=".35")
    return fg

def horus_eye():
    fg = Fig("float bl=step(.95,fract(tt*.2+cid)); float lk=sin(tt*.7)*.05*M;")
    fg.fill(B("q", -.05, .42, .62, .07, .05, -.04), LAPIS)
    fg.fill(f"(max({C('q', -.05, -.45, .78)},{C('q', -.05, .63, .78)})+bl*(.04))", col("#f7f1e3"))
    fg.fill(C("q", "-.05+lk", .08, .18), LAPIS)
    fg.paint(C("q", "-.05+lk", .08, .08), col("#0b0b10"))
    fg.paint(C("q", "-.0+lk", .13, .03), col("#ffffff"))
    fg.ink(f"(abs(max({C('q', -.05, -.45, .78)},{C('q', -.05, .63, .78)}))-.035)", c=LAPIS)
    fg.fill(S("q", .55, .1, .95, .12, .05), LAPIS)
    fg.fill(T("q", -.12, -.18, -.2, -.85, .06, .05), LAPIS)
    fg.fill(U(T("q", .05, -.15, .35, -.6, .05, .04), ARC("q", .2, -.75, .17, .045, -2.5, 1.8)), LAPIS)
    fg.glow(f"(abs(length(q-vec2(-.05,.08))-.25-fract(uT*.5)*.6)-.01)+max({C('q', -.05, .08, .9)},0.)*5.", col("#7ec8ff"), k="(1.-fract(uT*.5))*(.3+bt)")
    return fg

def pyramids():
    fg = Fig("float sr=sin(tt*.2*M)*.05;")
    fg.code("")
    fg.fill(C("p", .55, "(.55+sr)", .24), col("#f4a259"))
    fg.glow(C("p", .55, "(.55+sr)", ".22+lo*.03"), col("#ffcf7a"), k=".3+lo")
    for k in range(12):
        a = k * math.pi / 6
        fg.spark(f"(abs(dot(p-vec2(.55,.55+sr),vec2({f(-math.sin(a))},{f(math.cos(a))})))-.008)+max(.32-dot(p-vec2(.55,.55+sr),vec2({f(math.cos(a))},{f(math.sin(a))})),0.)*9.+max(dot(p-vec2(.55,.55+sr),vec2({f(math.cos(a))},{f(math.sin(a))}))-.42-bt*.15,0.)*9.",
                 col("#ffd18a"), k=".5+bt")
    for (cx, base, h, w) in [(-.45, -.55, .9, .75), (.3, -.55, .6, .5), (.75, -.6, .35, .3)]:
        fg.fill(TRI("q", cx - w, base, cx + w, base, cx, base + h), col("#e8b96a"))
        fg.paint(TRI("q", cx, base, cx + w, base, cx, base + h), col("#b98a46"))
        fg.paint(f"max(abs(fract((q.y-{f(base)})*14.)-.5)-.46,{TRI('q', cx - w, base, cx + w, base, cx, base + h)})", col("#9a7038"))
    fg.fill("(p.y+.55-.05*sin(p.x*3.+1.))", col("#e3b874"))
    fg.paint("(p.y+.75-.06*sin(p.x*4.-1.))", col("#d4a35e"))
    return fg

# ---------------------------------------------------------------- Aztec icons
JADE, AZRED, AZGOLD, AZTURQ = col("#2e9e6a"), col("#c8302c"), col("#e9b43a"), col("#1fa3a3")

def serpent():
    fg = Fig("float jw=clamp(bt*1.4+max(sin(tt*1.2),0.)*.3*M,0.,1.); float fs=sin(tt*1.5)*.08*M;")
    # feather crest behind the head
    for k in range(9):
        a = math.pi * (.15 + .7 * k / 8)
        bx, by = -.05 + math.cos(a) * .75, .05 + math.sin(a) * .7
        c = [JADE, AZTURQ, AZRED, AZGOLD][k % 4]
        fg.fill(LEAF("q", -.05, .05, bx, by, .13), c, q=piv(-.05, .05, f"fs*{f(.5 + (k % 3) * .3)}"))
        fg.paint(LEAF("q", -.05, .05, bx * .9 - .005, by * .9 + .005, .04), col("#f7efd6"), q=piv(-.05, .05, f"fs*{f(.5 + (k % 3) * .3)}"))
    jq = piv(-.2, -.15, "jw*.35")
    fg.fill(SM(E("q", .15, -.35, .55, .14, .25), E("q", -.25, -.3, .3, .18), .08), JADE, q=jq)
    for k in range(4):
        fg.fill(TRI("q", .0 + k * .15, -.25 + k * .04, .07 + k * .15, -.25 + k * .04, .035 + k * .15, -.12 + k * .04), col("#fbf3dc"), q=jq, lwk=.5)
    fg.fill(U(S("q", .6, -.22, .95, -.3, .02), S("q", .95, -.3, 1.05, -.22, .015), S("q", .95, -.3, 1.05, -.38, .015)), AZRED, q=jq)
    fg.fill(SM(E("q", 0, .0, .45, .28, .15), E("q", .4, .02, .42, .16, -.2), .1), JADE)
    fg.paint("max(abs(fract((q.x+q.y)*9.)-.5)-.3," + SM(E("q", 0, .0, .44, .27, .15), E("q", .4, .02, .41, .15, -.2), .1) + ")", col("#26845a"))
    for k in range(5):
        fg.fill(TRI("q", .1 + k * .14, -.1 - k * .02, .17 + k * .14, -.1 - k * .02, .135 + k * .14, -.24 - k * .02), col("#fbf3dc"), lwk=.5)
    fg.fill(E("q", .02, .14, .14, .1), col("#f7efd6"))
    fg.glow(C("q", .05, .14, ".05+lo*.02"), AZGOLD, k=".4+bt")
    fg.paint(C("q", .05, .14, .025), col("#111111"))
    fg.fill(U(B("q", .02, .3, .2, .05, .03, .15), TRI("q", .15, .33, .3, .3, .2, .45)), AZRED)
    fg.paint(C("q", .72, .06, .03), col("#0e3a26"))
    return fg

def jaguar():
    fg = Fig("float rr0=clamp(bt*1.3,0.,1.); float bl=step(.95,fract(tt*.22+cid));")
    fur, dk = col("#e9a23b"), col("#2a1a0e")
    for s in (-1, 1):
        fg.fill(C("q", s * .5, .55, .17), fur)
        fg.paint(C("q", s * .5, .55, .09), dk)
    fg.fill(SM(E("q", 0, .1, .66, .58), E("q", 0, -.38, .42, .3), .15), fur)
    ros = ("vec2 rq=p*5.; vec2 rc=floor(rq); vec2 rf=fract(rq)-.5+vec2(hash(rc)-.5,hash(rc+3.)-.5)*.3; ")
    fg.paint("max((abs(length(rf)-.22)-.07)/5.," + SM(E("q", 0, .1, .64, .56), E("q", 0, -.38, .4, .28), .15) + "+.0)", dk, pre=ros)
    fg.paint(SM(E("q", -.17, -.33, .2, .16), E("q", .17, -.33, .2, .16), .05), col("#fff3dc"))
    for s in (-1, 1):
        fg.fill(f"((length((q-vec2({f(s * .25)},.12))/vec2(.12,.08*(1.-bl*.9)+.004))-1.)*.08)", col("#f2d14a"), lwk=.6)
        fg.paint(E("q", s * .25, .12, .025, .07), col("#111111"))
    fg.fill(POLY("q", [(-.12, -.12), (.12, -.12), (.05, -.22), (-.05, -.22)]), col("#5a2d1a"))
    fg.fill("((length((q-vec2(0.,-.48))/vec2(.17,.03+.12*rr0))-1.)*.03)", col("#6b0f1a"))
    for s in (-1, 1):
        fg.paint(f"(length(q-vec2({f(s * .1)},-.43-rr0*.04))-.025*rr0-.003)", col("#ffffff"))
    # turquoise and gold mosaic frame: geometric step-fret band
    fg.fill(f"(abs(length(p*vec2(1.,1.05))-.98)-.07)", AZTURQ)
    fg.paint(f"max(abs(fract(atan2(p.y,p.x)*3.82+tt*.1)-.5)-.25,abs(length(p*vec2(1.,1.05))-.98)-.04)", AZGOLD)
    return fg

def eagle():
    fg = Fig("float hb=sin(tt*1.2)*.03*M; float jw=clamp(bt*1.3,0.,1.); p.y-=hb;")
    for k in range(7):
        a = math.pi * (.35 + .5 * k / 6)
        bx, by = -.25 + math.cos(a) * .85, .1 + math.sin(a) * .7
        fg.fill(LEAF("q", -.25, .1, bx, by, .11), [AZTURQ, JADE, AZGOLD][k % 3], q=piv(-.25, .1, f"sin(tt*1.4+{f(k)})*.05*M"))
    fg.fill(SM(E("q", -.1, -.05, .55, .5), E("q", -.45, -.55, .3, .35), .15), col("#6b4226"))
    fg.paint("max(abs(fract((q.y-q.x*.5)*8.)-.5)-.3," + E("q", -.1, -.05, .53, .48) + ")", col("#8b5a33"))
    jq = piv(.35, -.05, "-jw*.25")
    fg.fill(SM(E("q", .55, -.12, .2, .07), C("q", .72, -.18, .05), .03), AZGOLD, q=jq)
    fg.fill(SM(E("q", .55, .02, .28, .12, -.1), U(C("q", .8, -.08, .09), TRI("q", .75, .0, .95, -.15, .8, -.2)), .05), AZGOLD)
    fg.fill(E("q", .1, -.05, .22, .26), col("#c68a5a"))
    fg.paint(B("q", .1, -.05, .22, .04), AZRED)
    for s in (-1, 1):
        fg.paint(E("q", .1 + s * .08, .04, .04, .025), col("#111111"))
    fg.fill(E("q", .3, .12, .07, .05), col("#f7efd6"))
    fg.glow(C("q", .3, .12, .03), AZGOLD, k=".3+bt")
    fg.fill(S("q", -.55, -.85, .55, -.85, .08), AZRED)
    fg.paint("max(abs(fract(p.x*6.)-.5)-.25," + S("q", -.55, -.85, .55, -.85, .05) + ")", AZGOLD)
    return fg

def sun_medallion():
    fg = Fig("float rt=tt*.1*M; float ch=fract(uPhase*.25);")
    pre = "vec2 qq=rot(rt)*p; float an=atan2(qq.y,qq.x); float sec=.7854; an=gmod(an+sec*.5,sec)-sec*.5; vec2 q=length(qq)*vec2(cos(an),sin(an));"
    fg.fill("max(abs(q.y)-(.98-q.x)*.35,max(q.x-.98,.55-q.x))", AZGOLD, pre=pre)
    fg.paint("max(abs(q.y)-(.98-q.x)*.15,max(q.x-.9,.62-q.x))", AZRED, pre=pre)
    fg.fill(C("p", 0, 0, .66), col("#e6cf9c"))
    fg.paint("max(abs(fract(atan2(p.y,p.x)*3.18-rt*3.)-.5)-.22,abs(length(p)-.58)-.06)", AZTURQ)
    fg.ink("(abs(length(p)-.5)-.008)", c=col("#6b4a1a"))
    pre2 = "vec2 qq=rot(-rt*2.)*p; float an=atan2(qq.y,qq.x); float sec=.3307; float k=floor((an+3.1416)/sec); an=gmod(an+sec*.5,sec)-sec*.5; vec2 q=length(qq)*vec2(cos(an),sin(an));"
    fg.fill(B("q", .42, 0, .055, .055, .015), AZRED, pre=pre2, lwk=.5)
    fg.glow(B("q", .42, 0, .035, .035, .01), AZGOLD, pre=pre2, k="step(abs(k-floor(ch*19.)),.5)*(.6+bt)")
    fg.fill(C("p", 0, 0, .3), AZGOLD)
    for s in (-1, 1):
        fg.paint(E("q", s * .1, .06, .05, .03), col("#3a2a10"))
    fg.paint(E("q", 0, -.12, .1, ".02+bt*.03"), AZRED)
    fg.fill(TRI("q", -.03, -.14, .03, -.14, 0, -.3), AZTURQ, lwk=.5)
    for s in (-1, 1):
        fg.fill(C("q", s * .34, 0, .06), JADE, lwk=.5)
    return fg

def headdress():
    fg = Fig("float fn=1.+lo*.05; float sw=sin(tt*1.1)*.04*M;")
    for ring, (r, w, cs) in enumerate([(.95, .11, ["#1fa3a3", "#2e9e6a"]), (.75, .1, ["#c8302c", "#e9b43a"]), (.55, .09, ["#2e9e6a", "#1fa3a3"])]):
        n = 13 - ring * 2
        a0, a1 = math.pi * .08, math.pi * .92
        st = (a1 - a0) / (n - 1)
        pre = (f"vec2 v=(p-vec2(0.,-.05))/fn; float fa=atan2(v.y,v.x); float fk=clamp(floor((fa-{f(a0)})/{f(st)}+.5),0.,{f(n - 1)}); "
               f"float ak={f(a0)}+fk*{f(st)}+sw*cos(fk*.5); vec2 q=rot(ak)*v;")
        fg.fill(LEAF("q", 0, 0, r, 0, w), pick("fk", cs), pre=pre, lwk=.6)
        fg.paint(C("q", r * .9, 0, w * .35), col("#f7efd6") if ring == 0 else col("#1a1a2a"), pre=pre)
    fg.fill(B("q", 0, .0, .38, .12, .05), AZGOLD)
    fg.paint("max(abs(fract(p.x*7.)-.5)-.25," + B("q", 0, .0, .37, .06) + ")", AZRED)
    fg.fill(E("q", 0, -.32, .26, .33), col("#b07a50"))
    for s in (-1, 1):
        fg.paint(E("q", s * .1, -.25, .05, .022), col("#1a1010"))
        fg.paint(B("q", s * .17, -.4, .05, .015), AZRED)
        fg.fill(C("q", s * .27, -.33, .05), AZGOLD, lwk=.5)
    fg.ink(S("q", -.06, -.48, .06, -.48, .008), c=col("#4a2a1a"))
    fg.fill(SM(E("q", 0, -.95, .7, .3), B("q", 0, -1.1, .75, .1), .05), col("#b07a50"))
    fg.fill(I("(abs(length((p-vec2(0.,-.78))/vec2(1.,.55))-.45)-.06)", "(p.y+.72)"), AZTURQ)
    return fg

GLYPH_WALLS = [wall(False), wall(True), cartouche()]
EGYPT_ICONS = [pharaoh(), scarab(), ankh(), horus_eye(), pyramids()]
AZTEC_ICONS = [serpent(), jaguar(), eagle(), sun_medallion(), headdress()]

EGYPT_GENS = [
    illus_gen("eg_glyphs", "Hieroglyph Wall", 0xD4A017, GLYPH_WALLS, dst=1),
    illus_gen("eg_icons", "Egyptian Icons", 0x1FA38A, EGYPT_ICONS, dst=4),
]
AZTEC_GENS = [
    illus_gen("mz_icons", "Aztec Icons", 0x2E9E6A, AZTEC_ICONS, dst=1),
]
