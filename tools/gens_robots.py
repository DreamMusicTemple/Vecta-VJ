"""Robots & Mechs and Retro Future & Studio: cute and battle robots, an Aloha portrait (human and android),
ray guns, dub sound systems, synths and modular racks, satellites and factory robot arms, as illustrated icons
(engine and styles: tools/gens_illus.py). Every drawing is original, built from simple procedural shapes."""
import math
from gens_illus import (arcrep, pick, petals, Fig, illus_gen, f, v2, col, C, E, B, S, T, LEAF, RING, ARC, TRI, POLY, U, SUB, I, SM, SHELL)

CAT_ROBOTS = "Robots & Mechs"
CAT_STUDIO = "Retro Future & Studio"

def piv(px, py, a, q="p"):
    """Point expression: q rotated about (px, py) by angle expression a."""
    return f"(rot({a})*({q}-{v2(px, py)})+{v2(px, py)})"

STEEL, LSTEEL, DSTEEL = col("#9aa5b1"), col("#d5dde5"), col("#4a525c")
CYAN, RED, AMBER = col("#46f0ff"), col("#ff3b3b"), col("#ffb627")

# ================================================================ Cute robots
def bolt_bot():
    fg = Fig("float wv=sin(tt*2.)*.35*M; float bl=step(.93,fract(tt*.27+cid)); float hb=sin(tt*1.5)*.03*M; float hap=smoothstep(.2,.6,bt);")
    body, lt = col("#cfd8e3"), col("#eef3f7")
    for s in (-1, 1):
        arm = piv(s * .36, -.33, f"{f(s)}*(wv*{f(1 if s > 0 else .3)}+.2)")
        fg.fill(S("q", s * .36, -.33, s * .62, -.62, .055), col("#9fb0c2"), q=arm)
        fg.fill(SUB(C("q", s * .64, -.66, .1), C("q", s * .7, -.72, .06)), col("#ff8c42"), q=arm)
        fg.fill(B("q", s * .17, -.9, .09, .1, .04), col("#9fb0c2"))
        fg.fill(B("q", s * .17, -1., .13, .045, .04), col("#ff8c42"))
    fg.fill(B("q", 0, -.5, .38, .33, .15), body)
    fg.fill(B("q", 0, -.48, .2, .14, .05), col("#7fb3d5"))
    for k in range(3):
        fg.glow(C("p", -.1 + k * .1, -.43, .03), [col("#ff5d5d"), col("#ffd23f"), col("#5dff9b")][k], k=f"step(.5,fract(tt*1.3+{f(k * .33)}))*.8+.1")
    fg.ink(B("q", 0, -.57, .12, .012, .01), c=col("#30475e"))
    hd = f"(p-vec2(0.,hb))"
    fg.fill(B("q", 0, -.14, .07, .06, .02), col("#9fb0c2"), q=hd)
    fg.fill(S("q", 0, .55, 0, .75, .018), col("#9fb0c2"), q=hd)
    fg.glow(C("q", 0, .8, ".055+bt*.02"), RED, q=hd, k=".5+bt")
    fg.fill(C("q", -.5, .24, .09), col("#ff8c42"), q=hd)
    fg.fill(C("q", .5, .24, .09), col("#ff8c42"), q=hd)
    fg.fill(B("q", 0, .24, .48, .35, .2), lt, q=hd)
    fg.fill(B("q", 0, .24, .37, .25, .13), col("#0f1f2e"), q=hd)
    for s in (-1, 1):
        fg.glow(f"mix(((length((q-vec2({f(s * .15)},.29))/vec2(.065,.08*(1.-bl*.9)+.004))-1.)*.065),{ARC('q', s * .15, .24, .07, .018, .4, 2.7)},hap)", CYAN, q=hd, k=.9)
    fg.glow(ARC("q", 0, .2, ".1+hap*.03", .016, -2.6, -.55), CYAN, q=hd, k=.8)
    fg.paint(E("q", -.25, .45, .1, .035, .3), col("#ffffff"), q=hd)
    return fg

def tin_bot():
    fg = Fig("float wk=sin(tt*2.2)*M; float dl=tt*1.5;")
    tin, dk = col("#b8c2cc"), col("#6c7a89")
    for s in (-1, 1):
        lg = f"(p-vec2(0.,max(0.,{f(s)}*wk)*.05))"
        fg.fill(B("q", s * .16, -.8, .1, .18, .02), dk, q=lg)
        fg.fill(B("q", s * .17, -1., .16, .06, .02), col("#d64545"), q=lg)
    for s in (-1, 1):
        arm = piv(s * .42, -.1, f"{f(s)}*(.25+wk*.25)")
        fg.fill(B("q", s * .5, -.3, .07, .22, .03), dk, q=arm)
        for k in range(3):
            fg.ink(B("q", s * .5, -.18 - k * .1, .075, .006, 0), q=arm, c=col("#2f3a45"))
        fg.fill(SUB(C("q", s * .5, -.6, .1), B("q", s * .5, -.68, .04, .08)), col("#d64545"), q=arm)
    fg.fill(B("q", 0, -.3, .42, .34, .04), tin)
    fg.fill(B("q", 0, -.3, .3, .22, .03), col("#d9e0e6"))
    for k, x in enumerate((-.15, .15)):
        fg.fill(C("p", x, -.22, .09), col("#f4f1de"))
        fg.ink(S("q", x, -.22, x + .07 * math.cos(1), -.22 + .07 * math.sin(1), .008), q=piv(x, -.22, f"sin(dl*{f(1 + k)})*1.2+lo*2."), c=col("#d64545"))
        fg.ink(RING("p", x, -.22, .09, .006), c=col("#2f3a45"))
    for k in range(5):
        fg.glow(C("p", -.2 + k * .1, -.43, .025), AMBER, k=f"step(.5,fract(tt*2.+{f(k * .2)}))*.9")
    fg.fill(B("q", 0, .03, .09, .05, .01), dk)
    hd = "(p-vec2(0.,sin(tt*1.2)*.02*M))"
    for s in (-1, 1):
        fg.fill(S("q", s * .18, .6, s * .3, .85, .015), dk, q=hd)
        fg.glow(C("q", s * .3, .88, .04), AMBER, q=hd, k=".4+bt*.8")
    fg.fill(B("q", 0, .32, .34, .28, .05), tin, q=hd)
    fg.fill(B("q", -.36, .32, .04, .1, .01), col("#d64545"), q=hd)
    fg.fill(B("q", .36, .32, .04, .1, .01), col("#d64545"), q=hd)
    for s in (-1, 1):
        fg.fill(C("q", s * .14, .4, .09), col("#2f3a45"), q=hd)
        fg.glow(C("q", s * .14, .4, ".05+lo*.02"), AMBER, q=hd, k=.9)
    fg.fill(B("q", 0, .17, .18, .06, .02), col("#2f3a45"), q=hd)
    for k in range(5):
        fg.ink(B("q", -.12 + k * .06, .17, .006, .05, 0), q=hd, c=col("#b8c2cc"))
    for (x, y) in [(-.29, .55), (.29, .55), (-.29, .09), (.29, .09)]:
        fg.paint(C("q", x, y, .018), dk, q=hd)
    return fg

def ball_bot():
    fg = Fig("float rl=tt*1.2*M; float hb=sin(tt*1.6)*.03*M; float hl=sin(tt*.9)*.12*M;")
    W, Tl = col("#f2f5f7"), col("#1fb5a8")
    fg.fill(E("q", 0, -.97, .45, .06), col("#0a0f14"))
    bq = "(rot(rl)*(p-vec2(0.,-.4)))"
    fg.fill(C("q", 0, 0, .55), W, q=bq)
    for k in range(4):
        a = k * 1.5708
        fg.paint(RING("q", math.cos(a) * .3, math.sin(a) * .3, .16, .035), Tl, q=bq)
        fg.paint(C("q", math.cos(a) * .3, math.sin(a) * .3, .07), col("#8a96a3"), q=bq)
    fg.paint(RING("q", 0, 0, .52, .02), col("#8a96a3"), q=bq)
    hd = piv(0, .15, "hl", f"(p-vec2(0.,hb))")
    fg.fill(I(E("q", 0, .16, .34, .3), "(.16-q.y)"), W, q=hd)
    fg.paint(B("q", 0, .2, .34, .025), Tl, q=hd)
    fg.fill(C("q", .08, .32, .1), col("#1b1f24"), q=hd)
    fg.glow(C("q", .08, .32, ".04+bt*.015"), CYAN, q=hd, k=1.)
    fg.fill(C("q", -.15, .3, .04), col("#1b1f24"), q=hd)
    fg.fill(S("q", -.12, .42, -.2, .7, .01), col("#8a96a3"), q=hd)
    fg.glow(C("q", -.2, .72, .025), RED, q=hd, k=".3+bt")
    return fg

def astro_bot():
    fg = Fig("float fl=sin(tt*1.1)*.05*M; float wv=sin(tt*2.3)*.4*M; float bl=step(.94,fract(tt*.25+cid)); p.y-=fl;")
    W, O = col("#f4f6f8"), col("#ff8a3d")
    fg.fill(B("q", 0, -.42, .3, .26, .1), col("#c9d2dc"))
    fg.fill(B("q", 0, -.4, .3, .3, .14), W)
    fg.fill(B("q", 0, -.38, .14, .1, .03), col("#5c6b7a"))
    fg.glow(C("p", -.06, -.36, .025), col("#5dff9b"), k=".5+bt")
    fg.glow(C("p", .06, -.36, .025), RED, k=".3+lo")
    fg.fill(S("q", -.3, -.3, -.5, -.55, .08), W)
    fg.fill(S("q", .3, -.3, .5, -.05, .08), W, q=piv(.3, -.3, "wv"))
    fg.fill(C("q", .52, 0, .09), O, q=piv(.3, -.3, "wv"))
    fg.fill(C("p", -.52, -.58, .09), O)
    fg.fill(B("q", -.14, -.8, .1, .12, .05), W)
    fg.fill(B("q", .14, -.8, .1, .12, .05), W)
    fg.fill(B("q", -.14, -.93, .12, .05, .03), O)
    fg.fill(B("q", .14, -.93, .12, .05, .03), O)
    fg.fill(C("p", 0, .32, .46), W)
    fg.fill(E("q", 0, .3, .36, .3), col("#152238"))
    fg.paint(E("q", -.15, .45, .12, .05, .4), col("#3c5a85"))
    for s in (-1, 1):
        fg.glow(f"((length((q-vec2({f(s * .13)},.28))/vec2(.06,.07*(1.-bl*.9)+.004))-1.)*.06)", CYAN, k=.9)
    fg.glow(ARC("q", 0, .2, .07, .012, -2.5, -.65), CYAN, k=.7)
    fg.fill(C("p", -.46, .32, .07), O)
    fg.fill(C("p", .46, .32, .07), O)
    fg.fill(S("q", .3, .7, .38, .9, .012), col("#8a96a3"))
    fg.glow(C("p", .38, .92, .03), O, k=".4+bt")
    return fg

def tv_bot():
    fg = Fig("float hb=sin(tt*1.4)*.025*M; float ar=sin(tt*1.7)*.3*M;")
    wood, sc = col("#a0643a"), col("#0b1a14")
    fg.fill(B("q", 0, -.62, .26, .25, .08), col("#8d99a6"))
    fg.fill(B("q", -.12, -.95, .07, .08, .02), col("#5a6672"))
    fg.fill(B("q", .12, -.95, .07, .08, .02), col("#5a6672"))
    for s in (-1, 1):
        fg.fill(U(S("q", s * .26, -.5, s * .45, -.7, .04), S("q", s * .45, -.7, s * .52, -.45, .04)), col("#5a6672"), q=piv(s * .26, -.5, f"{f(s)}*ar"))
    hd = "(p-vec2(0.,hb))"
    fg.fill(S("q", -.12, .62, -.35, .92, .012), col("#5a6672"), q=hd)
    fg.fill(S("q", .12, .62, .35, .92, .012), col("#5a6672"), q=hd)
    fg.fill(C("q", -.35, .93, .03), RED, q=hd)
    fg.fill(C("q", .35, .93, .03), RED, q=hd)
    fg.fill(B("q", 0, .16, .62, .45, .08), wood, q=hd)
    fg.fill(B("q", -.1, .16, .45, .37, .1), col("#2a3138"), q=hd)
    fg.fill(B("q", -.1, .16, .4, .32, .09), sc, q=hd)
    fg.glow(("max(max(abs(q.x+.1)-.38,abs(q.y-.16)-.3),"
             "max(abs(fract((q.x+.1)*9.)-.5)-.36,(q.y+.12)-SPECAT(clamp((floor((q.x+.1)*9.)+3.5)/8.,0.,1.))*.5-.05))"),
            col("#3dff8c"), q=hd, k=.9)
    fg.ink("(abs(q.y-.16-sin(q.x*30.-uT*6.)*.08*(.3+mi))-.007)+max(abs(q.x+.1)-.38,0.)*9.", q=hd, c=col("#9effc4"))
    fg.fill(C("q", .46, .3, .07), col("#d9c3a5"), q=hd)
    fg.ink(S("q", .46, .3, .46, .36, .012), q=piv(.46, .3, "tt*.5", hd), c=col("#3a2a1a"))
    fg.fill(C("q", .46, .1, .05), col("#d9c3a5"), q=hd)
    for k in range(3):
        fg.ink(B("q", .46, -.05 - k * .05, .08, .007, 0), q=hd, c=col("#3a2a1a"))
    return fg

# ================================================================ Battle robots
def heavy_mech():
    fg = Fig("float st=sin(tt*1.)*.03*M; float fire=clamp(bt*1.6,0.,1.); float aim=sin(tt*.7)*.12*M;")
    gm, dg, hz = col("#4b5563"), col("#2b313a"), col("#f59e0b")
    p_ = "(p-vec2(0.,st))"
    for s in (-1, 1):
        fg.fill(POLY("q", [(s * .14, -.35), (s * .38, -.35), (s * .42, -.75), (s * .12, -.75)]), dg, q=p_)
        fg.fill(B("q", s * .28, -.88, .2, .12, .03), gm, q=p_)
        fg.paint("max(abs(fract((q.x-q.y)*6.)-.5)-.25," + B("q", s * .28, -.88, .19, .04) + ")", hz, q=p_)
    fg.fill(POLY("q", [(-.45, .25), (.45, .25), (.32, -.4), (-.32, -.4)]), gm, q=p_)
    fg.fill(B("q", 0, -.05, .18, .16, .03), dg, q=p_)
    fg.glow(C("q", 0, -.05, ".07+lo*.03"), col("#ff4d2e"), q=p_, k=".6+lo")
    for s in (-1, 1):
        arm = piv(s * .55, .2, f"{f(s)}*aim", p_)
        fg.fill(B("q", s * .55, .22, .2, .17, .06), gm, q=p_)
        fg.paint("max(abs(fract((q.x+q.y)*6.)-.5)-.25," + B("q", s * .55, .32, .19, .04) + ")", hz, q=p_)
        fg.fill(B("q", s * .62, -.15, .12, .25, .04), dg, q=arm)
        fg.fill(B("q", s * .62, -.5, .07, .16, .02), gm, q=arm)
        fg.fill(B("q", s * .62, -.66, .09, .03, .01), dg, q=arm)
        fg.glow(f"(length((q-vec2({f(s * .62)},-.72))/vec2(1.,1.+fire*2.))-.03-fire*.12)", col("#ffd166"), q=arm, k="fire*1.5")
    fg.fill(B("q", 0, .38, .16, .13, .05), dg, q=p_)
    fg.glow(B("q", 0, .4, .12, .022, .02), RED, q=p_, k=".8+bt")
    fg.fill(S("q", .1, .5, .2, .72, .012), dg, q=p_)
    return fg

def skull_droid():
    fg = Fig("float jw=clamp(bt*1.2+max(sin(tt*1.3),0.)*.2*M,0.,1.)*.08; float tl=sin(tt*.6)*.06*M; vec2 p0=p; p=rot(tl)*p;")
    ch, dk = col("#c9d3dd"), col("#2a2f36")
    for s in (-1, 1):
        fg.fill(S("q", s * .12, -.55, s * .2, -1.1, .04), dk)
        fg.fill(S("q", s * .25, -.5, s * .45, -1.1, .025), col("#7a8693"))
    fg.fill(B("q", 0, -.75, .1, .3, .04), col("#4a525c"))
    fg.fill(SM(E("q", 0, .2, .52, .55), E("q", 0, -.15, .38, .3), .1), ch)
    fg.ink(S("q", 0, .72, 0, .3, .007), c=col("#5a6672"))
    fg.ink(ARC("q", 0, .1, .5, .007, .6, 2.5), c=col("#5a6672"))
    fg.paint(E("q", -.2, .5, .12, .06, .5), col("#ffffff"))
    for s in (-1, 1):
        fg.fill(E("q", s * .2, .12, .15, .12, s * .2), col("#0c0f12"))
        fg.glow(C("q", s * .2, .11, ".045+lo*.02"), RED, k=".9+bt")
        fg.paint(E("q", s * .38, -.12, .07, .1), col("#8a96a3"))
    fg.fill(TRI("q", -.06, -.1, .06, -.1, 0, .02), col("#0c0f12"))
    fg.fill(B("q", 0, -.28, .26, .07, .02), ch)
    for k in range(8):
        fg.ink(B("q", -.21 + k * .06, -.28, .004, .06, 0), c=col("#2a2f36"))
    jq = "(p+vec2(0.,jw))"
    fg.fill(SUB(B("q", 0, -.45, .3, .1, .08), B("q", 0, -.35, .27, .03)), ch, q=jq)
    fg.fill(B("q", 0, -.37, .25, .05, .01), col("#dde4ea"), q=jq)
    for k in range(8):
        fg.ink(B("q", -.21 + k * .06, -.37, .004, .05, 0), q=jq, c=col("#2a2f36"))
    for s in (-1, 1):
        fg.fill(C("q", s * .33, -.3, .05), col("#4a525c"))
        fg.ink(S("q", s * .33, -.3, s * .3, -.45, .02), c=col("#7a8693"), q=jq)
    return fg

def spider_bot():
    fg = Fig("float wk=tt*3.*M; float bh=sin(wk*2.)*.02;")
    gm, dk = col("#3d4450"), col("#22262d")
    for side in (-1, 1):
        for k in range(4):
            ph = k * 1.57 + (side > 0) * .78
            hx, hy = side * .2, -.05 - k * .06
            kx, ky = side * (.55 + k * .05), .25 - k * .05
            fx, fy = side * (.85 + k * .02), -.55 - k * .08
            lift = f"max(sin(wk+{f(ph)}),0.)*.08"
            fg.fill(S("q", hx, hy, kx, ky, .035), dk, q=f"(p-vec2(0.,{lift}*0.))")
            fg.fill(T("q", kx, ky, fx, fy, .035, .012), gm, q=f"(p-vec2(0.,{lift}*(clamp((p.y-{f(fy)})/{f(ky - fy)},0.,1.)-1.)*-1.))")
            fg.fill(C("p", kx, ky, .045), col("#d4a017"))
    bq = "(p-vec2(0.,bh))"
    fg.fill(E("q", 0, -.35, .32, .26), gm, q=bq)
    fg.paint("max(abs(fract((q.x-q.y)*5.)-.5)-.25," + E("q", 0, -.42, .3, .1) + ")", col("#d4a017"), q=bq)
    fg.fill(E("q", 0, .05, .25, .2), dk, q=bq)
    for (x, y, r) in [(-.08, .1, .05), (.08, .1, .05), (-.16, .02, .03), (.16, .02, .03), (0, .0, .035)]:
        fg.glow(C("q", x, y, r), RED, q=bq, k=".7+bt*.6")
    return fg

def drone():
    fg = Fig("float hv=sin(tt*1.6)*.04*M; float tl=sin(tt*.9)*.08*M; float fire=clamp(bt*1.5,0.,1.); vec2 p0=p; p=rot(tl)*(p-vec2(0.,hv));")
    gm, dk = col("#454d59"), col("#1f242b")
    for s in (-1, 1):
        fg.fill(S("q", s * .2, .05, s * .62, .3, .04), dk)
        fg.fill(B("q", s * .62, .34, .07, .06, .02), gm)
        fg.fill(E("q", s * .62, .42, ".3*(.6+.4*abs(sin(uT*40.)))", .03), col("#9aa5b1"))
        fg.ink(f"(abs(length((q-vec2({f(s * .62)},.42))/vec2(1.,.12))-.28)-.004)", c=col("#c8d0d8"))
        fg.fill(S("q", s * .22, -.1, s * .3, -.35, .025), dk)
    fg.fill(SM(E("q", 0, 0, .34, .2), B("q", 0, -.12, .2, .08, .04), .05), gm)
    fg.paint(B("q", 0, .1, .2, .03, .01), col("#f59e0b"))
    fg.fill(C("p", 0, -.05, .1), dk)
    fg.glow(C("p", 0, -.05, ".05+lo*.02"), RED, k=".9+bt")
    fg.fill(B("q", 0, -.28, .05, .1, .02), dk)
    fg.glow("(length((q-vec2(0.,-.42))/vec2(1.,1.5))-.02-fire*.1)", col("#ffd166"), k="fire*1.4")
    return fg

# ================================================================ Aloha portrait
def aloha(android):
    fg = Fig("float hs=sin(tt*.9)*.03*M; float bl=step(.95,fract(tt*.2+cid)); float br=sin(tt*1.2)*.01*M;")
    skin = col("#b8c4d0") if android else col("#c68a5a")
    hair = col("#2b1a14") if not android else col("#1e2a3a")
    hq = f"(p-vec2(hs*(p.y+1.)*.5*clamp(.3-p.y,0.,1.),0.))"
    fg.fill(SM(E("q", 0, .1, .58, .7), B("q", 0, -.55, .62, .5, .3), .15), hair, q=hq)
    for k in range(7):
        x = -.5 + k * .166
        fg.ink(f"(abs(q.x-{f(x)}-sin(q.y*4.+{f(k)})*.04)-.005)+max(q.y-.3,0.)*9.+max(-.95-q.y,0.)*9.", q=hq, c=col("#4a2e22") if not android else col("#3a4a5e"))
    fg.fill(POLY("q", [(-.75, -1.2), (.75, -1.2), (.55, -.72), (-.55, -.72)]), skin)
    fg.fill(B("q", 0, -.48, .12, .22, .06), skin)
    fg.paint(E("q", 0, -.38, .13, .06), col("#9c6a43") if not android else col("#7d8b99"))
    fg.fill(E("q", 0, .05, .36, .46), skin, lwk=.7)
    if android:
        fg.ink(ARC("q", 0, .05, .3, .006, -2.4, -.7), c=col("#5a6a7a"))
        fg.ink(S("q", -.36, .05, -.2, .05, .006), c=col("#5a6a7a"))
        fg.ink(S("q", .36, .05, .2, .05, .006), c=col("#5a6a7a"))
        fg.paint(E("q", -.15, .3, .1, .05, .3), col("#ffffff"))
    for s in (-1, 1):
        fg.ink(ARC("q", s * .14, .1, .13, .008, .9, 2.24), c=hair)
        eye = f"((length((q-vec2({f(s * .14)},.05))/vec2(.1,.05*(1.-bl*.9)+.003))-1.)*.05)"
        fg.fill(eye, col("#f6f1ea"), lwk=.35)
        if android:
            fg.glow(I(C("q", s * .14, .05, .038), eye), CYAN, k=1.)
        else:
            fg.paint(I(C("q", s * .14, .05, .038), eye), col("#5a3420"))
            fg.paint(I(C("q", s * .14, .05, .018), eye), col("#0d0705"))
            fg.paint(C("q", s * .14 + .015, .07, .009), col("#ffffff"))
        fg.ink(ARC("q", s * .14, .0, .11, .006, .45, 2.69), c=col("#1a0f0a"))
        fg.paint(E("q", s * .2, -.1, .07, .04), col("#e07a7a") if not android else col("#7ab7e0"))
    fg.ink(ARC("q", 0, -.05, .045, .007, -2.6, -.5), c=col("#8a5a3a") if not android else col("#5a6a7a"))
    lips = col("#c0392b") if not android else col("#5a6a7a")
    fg.fill(SM(E("q", -.04, -.22, .07, .03), E("q", .04, -.22, .07, .03), .02), lips, lwk=.4)
    fg.fill(E("q", 0, -.255, .08, .03), col("#a93226") if not android else col("#4a5868"), lwk=.4)
    fg.ink(S("q", -.09, -.235, .09, -.235, .004), c=col("#5a1a12"))
    # flower crown (one repeated flower along the arc)
    crown = arcrep(0, .32, .42, .3, math.pi * .12, math.pi * .88, 9)
    fr = "mix(.07,.09,step(gmod(fk,2.),.5))"
    fg.fill(f"(length(q-vec2({fr}*.55,0.))-{fr}*.5)", pick("fk", ["#ff4d6d", "#ffd166", "#ffffff", "#ff8fab", "#f77f00"]),
            pre=crown + petals("fq", 5, "fk+sin(tt*.7+fk)*.1*M") + "q*=1.-lo*.12;")
    fg.paint(f"(length(fq)-{fr}*.25)", pick("fk", ["#ffe066", "#f77f00"]), pre=crown)
    for k, (x, y) in enumerate([(-.5, .3), (.48, .35), (-.15, .62), (.2, .6)]):
        fg.fill(LEAF("q", x, y, x + .15 * (1 if x > 0 else -1), y + .05, .04), col("#2d9c4a"))
    # big hibiscus behind the ear
    pre = "vec2 qq=p-vec2(.42,.05); float an=atan2(qq.y,qq.x)+.3; float sec=1.2566; an=gmod(an+sec*.5,sec)-sec*.5; vec2 q=length(qq)*vec2(cos(an),sin(an));"
    fg.fill("(length(q-vec2(.1,0.))-.09)", col("#e5383b"), pre=pre)
    fg.paint(C("p", .42, .05, .05), col("#9d0208"))
    fg.fill(S("q", .42, .05, .52, .16, .01), col("#ffd166"))
    # lei
    lei = arcrep(0, -.57, .48, .25, math.pi * 1.1, math.pi * 1.9, 13)
    fg.fill("(length(q-vec2(.045,0.))-.042)", pick("fk", ["#ff4d6d", "#ffd166", "#ff8fab", "#ffffff", "#f77f00"]), pre=lei + petals("fq", 5, "fk*.7+br*5."))
    fg.paint("(length(fq)-.018)", col("#ffe066"), pre=lei)
    return fg

# ================================================================ Ray guns
def raygun(kind):
    fg = Fig("float fire=clamp(bt*1.6+step(.86,fract(tt*.4))*.6,0.,1.); float wob=sin(tt*1.3)*.04*M; p=rot(wob)*p; float zap=fract(tt*2.)*fire;")
    R, Sv, dk = col("#d62839"), col("#c9d3dd"), col("#3a3f47")
    if kind == 0:
        fg.fill(POLY("q", [(-.45, -.05), (-.22, -.05), (-.3, -.62), (-.52, -.58)]), col("#7a3e2b"))
        for k in range(4):
            fg.ink(S("q", -.47 + k * .01, -.15 - k * .1, -.27 + k * .01, -.15 - k * .1, .008), c=col("#4a2418"))
        fg.fill(C("p", -.55, .12, .2), R)
        for s in (-1, 1):
            fg.fill(TRI("q", -.6, .12, -.35, .12 + s * .1, -.72, .12 + s * .38), R)
        fg.fill(T("q", -.45, .12, .55, .12, .17, .07), Sv)
        for k in range(4):
            fg.fill(RING("p", -.2 + k * .16, .12, .15 - k * .02, .02), R)
            fg.fill(E("q", -.2 + k * .16, .12, .035, .17 - k * .022), R)
        fg.fill(B("q", .6, .12, .06, .07, .02), dk)
        fg.fill(C("p", .7, .12, .06), col("#7ee8fa"))
        fg.fill(TRI("q", -.15, -.03, .05, -.03, -.1, -.2), R)
        mz = (.72, .12)
    elif kind == 1:
        fg.fill(B("q", -.32, -.32, .09, .26, .05, .25), dk)
        fg.fill(B("q", -.05, .05, .45, .13, .06), col("#2b6777"))
        fg.fill(E("q", -.25, .25, .16, .1), Sv)
        fg.glow(E("q", -.25, .25, .12, .065), col("#5dff9b"), k=".4+lo*.8")
        fg.paint(C("q", -.3, ".26+fract(tt*.7)*.0", .02), col("#d4ffe5"))
        for k in range(6):
            fg.fill(E("q", .1 + k * .07, .05, .03, .16), col("#d4a017"))
        fg.fill(T("q", .45, .05, .75, .05, .07, .04), Sv)
        fg.fill(C("p", .78, .05, .07), dk)
        fg.glow(C("p", .78, .05, ".04+fire*.03"), col("#5dff9b"), k=".5+fire")
        fg.ink(S("q", -.4, .05, .4, .05, .006), c=col("#52ab98"))
        mz = (.8, .05)
    else:
        fg.fill(POLY("q", [(-1., -.05), (-.55, .1), (-.5, -.12), (-.95, -.25)]), col("#e8e3d8"))
        fg.fill(B("q", -.3, -.28, .07, .2, .03, .3), dk)
        fg.fill(B("q", 0, .05, .55, .09, .045), col("#f2f2f2"))
        fg.paint(B("q", 0, .05, .55, .025), R)
        fg.fill(B("q", -.05, .2, .22, .05, .03), dk)
        fg.glow(C("p", .1, .2, .03), RED, k=".4+bt")
        fg.fill(T("q", .5, .05, .95, .05, .05, .03), Sv)
        for k in range(3):
            fg.fill(RING("p", .62 + k * .1, .05, .06, .015), dk)
        mz = (.97, .05)
    mx, my = mz
    fg.glow(f"max(abs(q.y-{f(my)}-sin(q.x*40.-uT*30.)*.02*fire)-.012-fire*.02,{f(mx)}-q.x)+(1.-step(.25,fire))*3.", col("#ff4dd2") if kind == 0 else (col("#5dff9b") if kind == 1 else col("#4dc9ff")), k="fire*1.3")
    fg.glow(f"(length(q-vec2({f(mx)},{f(my)}))-.04-fire*.1)", col("#ffffff"), k="fire")
    return fg

# ================================================================ Sound system
def cone(fg, x, y, r, q="p", hi_freq=False, pre="", pump=None):
    if pump is None:
        pump = "(1.+(hi*.08+bt*.04))" if hi_freq else "(1.+lo*.12+bt*.05)"
    qq = f"(({q}-{v2(x, y)})/{pump})"
    fg.fill(C("q", 0, 0, r), col("#1a1a1d"), q=qq, pre=pre)
    fg.fill(C("q", 0, 0, r * .84), col("#2c2c31"), q=qq, pre=pre)
    fg.ink(f"(abs(abs(length(q)-{f(r * .61)})-{f(r * .09)})-.006)", q=qq, pre=pre, c=col("#4a4a52"))
    fg.fill(C("q", 0, 0, r * .3), col("#3a3a42"), q=qq, pre=pre)
    fg.paint(E("q", -r * .08, r * .08, r * .12, r * .08, .5), col("#6a6a75"), q=qq, pre=pre)
    fg.paint(f"(length(vec2(length(q)-{f(r * .92)},(gmod(atan2(q.y,q.x)+.5236,1.0472)-.5236)*{f(r * .92)}))-{f(r * .035)})", col("#8a8a95"), q=qq, pre=pre)

def dub_stack():
    fg = Fig("")
    wood, dk = col("#3a2c22"), col("#16161a")
    fg.fill(B("q", 0, -1.02, 1.1, .05, .01), col("#2a2a2e"))
    bass = "vec2 ci=clamp(floor((p-vec2(-.62,-.68))/vec2(.62,.6)+.5),vec2(0.),vec2(2.,1.)); vec2 cq=p-vec2(-.62,-.68)-ci*vec2(.62,.6);"
    fg.fill(B("q", 0, 0, .29, .29, .02), wood, q="cq", pre=bass)
    cone(fg, 0, 0, .24, q="cq", pre=bass, pump="(1.+lo*.12+bt*.05+hash(ci)*lo*.03)")
    tops = "float hx=clamp(floor((p.x+.62)/.62+.5),0.,2.); vec2 hq=p-vec2(-.62+hx*.62,0.);"
    fg.fill(B("q", 0, .42, .29, .19, .02), wood, q="hq", pre=tops)
    fg.fill(POLY("q", [(-.25, .56), (.25, .56), (.1, .42), (-.1, .42)]), dk, q="hq", pre=tops)
    fg.fill(POLY("q", [(-.25, .28), (.25, .28), (.1, .42), (-.1, .42)]), col("#202024"), q="hq", pre=tops)
    fg.glow(C("q", 0, .42, ".035+hi*.02"), col("#ff9f1c"), q="hq", pre=tops, k=".2+hi")
    fg.fill(B("q", 0, .72, .29, .1, .02), wood, q="hq", pre=tops)
    tw = tops + "vec2 tq=vec2(abs(hq.x)-.12,hq.y);"
    cone(fg, 0, .72, .07, q="tq", pre=tw, hi_freq=True)
    fg.glow("max(abs(q.y-.885)-.012,abs(q.x)-.9)", col("#ff3b3b"), k=".3+lo")
    return fg

def bass_bin():
    fg = Fig("")
    fg.fill(B("q", 0, 0, .95, .95, .05), col("#2e241d"))
    fg.paint("max(abs(fract(q.y*14.)-.5)-.47,abs(q.x)-.93)", col("#251c16"))
    for (x, y) in [(-.85, .85), (.85, .85), (-.85, -.85), (.85, -.85)]:
        fg.fill(C("p", x, y, .05), col("#b8b8c0"))
    cone(fg, 0, 0, .78)
    fg.glow("(abs(length(p)-.8-lo*.05)-.004)", col("#ff3b3b"), k="lo*1.2")
    return fg

def pyramid_stack():
    fg = Fig("")
    wood = col("#3b2b20")
    pre = ("float rw=clamp(floor((p.y+1.02)/.4),0.,3.); float nn=4.-rw; float cx0=-(nn-1.)*.23; "
           "float ck=clamp(floor((p.x-cx0)/.46+.5),0.,nn-1.); vec2 cq=p-vec2(cx0+ck*.46,-.82+rw*.4);")
    fg.fill(B("q", 0, 0, .22, .2, .02), wood, q="cq", pre=pre)
    cone(fg, 0, 0, .17, q="cq", pre=pre, pump="(1.+mix(lo*.12+bt*.05,hi*.08+bt*.04,step(2.5,rw)))")
    fg.fill(POLY("q", [(-.3, .9), (.3, .9), (.12, .66), (-.12, .66)]), col("#1c1c20"))
    fg.glow("(length(p-vec2(0.,.72))-.03-hi*.03)", col("#ffd166"), k=".3+hi")
    led = "float lk=clamp(floor((p.x+1.)/.25+.5),0.,8.);"
    fg.glow("(length(p-vec2(-1.+lk*.25,-1.04))-.018)", pick("lk", ["#ff3b3b", "#ffb627", "#5dff9b"]), pre=led, k="step(.5,fract(uPhase*.25+lk*.11))")
    return fg

# ================================================================ Synths & modular
def keyboard_synth():
    fg = Fig("")
    body, panel = col("#2d2a32"), col("#4b4552")
    fg.fill(B("q", 0, .05, 1.05, .55, .06), body)
    fg.fill(B("q", -.92, .05, .07, .5, .04), col("#7a4a26"))
    fg.fill(B("q", .92, .05, .07, .5, .04), col("#7a4a26"))
    fg.fill(B("q", 0, .32, .82, .2, .03), panel)
    for k in range(7):
        x = -.65 + k * .17
        fg.fill(C("p", x, .38, .055), col("#e8e3d8"))
        fg.ink(S("q", x, .38, x, .43, .01), q=piv(x, .38, f"sin(tt*{f(.5 + k * .13)}+{f(k)})*2.*M+SPECAT({f(k / 7)})*2."), c=col("#d62839"))
    fg.fill(B("q", .55, .22, .2, .07, .02), col("#081b12"))
    fg.glow("(abs(q.y-.22-WAVEAT(clamp((q.x-.35)/.4,0.,1.))*.06)-.006)+max(abs(q.x-.55)-.18,0.)*9.", col("#3dff8c"), k=.8)
    for k in range(4):
        fg.glow(C("p", -.68 + k * .08, .21, .02), [RED, AMBER, col("#5dff9b"), CYAN][k], k=f"step(.5,fract(uPhase*.5+{f(k * .25)}))*.9")
    fg.fill(B("q", -.75, -.25, .04, .14, .02), col("#1a181d"))
    fg.fill(B("q", -.65, -.25, .04, .14, .02), col("#1a181d"))
    fg.fill(B("q", -.75, "-.25+sin(tt*1.3)*.05*M", .045, .03, .01), col("#8a8a95"))
    # white keys
    kw = ("vec2 kq=p-vec2(.08,-.28); float kx=floor(kq.x/.085+7.); float kon=step(.55,SPECAT(clamp(kx/14.,0.,1.))+bt*.1*step(.8,hash(vec2(kx,floor(uPhase)))));")
    fg.fill("max(max(abs(fract(kq.x/.085)-.5)*.085-.04,abs(kq.y)-.22),abs(kq.x)-.595)", col("#f4f1ea"), pre=kw + "vec2 q=p;")
    fg.paint("max(max(abs(fract(kq.x/.085)-.5)*.085-.036,abs(kq.y+.02)-.19),abs(kq.x)-.59)+(1.-kon)*5.", col("#7ee8fa"), pre=kw)
    # black keys (pattern 2+3 per octave of 7)
    bk = ("vec2 kq=p-vec2(.08,-.28); float bx=floor(kq.x/.085+.5+7.); float bm=gmod(bx,7.); float has=(bm==0.||bm==3.)?0.:1.;")
    fg.fill("max(max(abs(fract(kq.x/.085+.5)-.5)*.085-.022,abs(kq.y-.07)-.15),max(abs(kq.x)-.55,0.))+(1.-has)*5.", col("#1a181d"), pre=bk + "vec2 q=p;")
    return fg

def modular():
    fg = Fig("float sw=sin(tt*1.2)*M;")
    fg.fill(B("q", 0, 0, 1.05, .95, .03), col("#1d1b20"))
    fg.fill(B("q", 0, .45, 1., .42, .01), col("#2a272e"))
    fg.fill(B("q", 0, -.45, 1., .42, .01), col("#2a272e"))
    mod = ("float mr=p.y>0.?0.:1.; float mi=clamp(floor((p.x+.99)/.33),0.,5.); float mh=hash(vec2(mi,mr)+.3); "
           "vec2 mq=vec2(p.x+.99-(mi+.5)*.33,p.y-(mr<.5?.45:-.45)); float sd0=mq.x<0.?-1.:1.;")
    fg.fill(B("q", 0, 0, .157, .4, .01), pick("floor(mh*4.)", ["#c9ced6", "#2c2c34", "#d9c9a8", "#3a6b8c"]), q="mq", pre=mod)
    kn = mod + "vec2 kq=vec2(abs(mq.x)-.07,mq.y);"
    fg.fill(C("q", 0, .22, .05), col("#141418"), q="kq", pre=kn)
    fg.ink("max(abs(dot(q-vec2(0.,.22),vec2(cos(ka),sin(ka))))-.007,dot(q-vec2(0.,.22),vec2(-sin(ka),cos(ka))))+max(length(q-vec2(0.,.22))-.045,0.)*9.",
           q="kq", pre=kn + "float ka=sin(tt*(.3+mh*.4)+sd0+mi)*2.*M+mh*6.;", c=col("#ffffff"))
    fg.fill(C("q", 0, .03, .03), col("#141418"), q="kq", pre=kn)
    jk = kn + "vec2 jq=vec2(kq.x,gmod(kq.y+.355,.13)-.065); float jin=step(abs(kq.y+.225),.13);"
    fg.fill("(length(q)-.033+(1.-jin)*9.)", col("#b8b8c0"), q="jq", pre=jk)
    fg.paint("(length(q)-.015+(1.-jin)*9.)", col("#0b0b0e"), q="jq", pre=jk)
    fg.glow(C("q", .11, .35, .018), pick("floor(mh*4.)", ["#ff3b3b", "#ffb627", "#5dff9b", "#46f0ff"]), q="mq", pre=mod,
            k="step(.5,fract(uPhase*(.25+floor(mh*3.)*.25)+mh))")
    # patch cables: sagging curves between jacks
    cables = [(-.9, .16, -.25, -.61, "#ff3b3b"), (-.56, .29, .3, .16, "#ffd166"), (.1, -.61, .63, .29, "#46f0ff"), (-.1, .16, .89, -.61, "#ff7ad9"), (-.76, -.61, -.42, -.61, "#5dff9b")]
    for k, (ax, ay, bx, by, c) in enumerate(cables):
        sag = .12 + .05 * k
        t = f"clamp((q.x-{f(min(ax, bx))})/{f(abs(bx - ax))},0.,1.)"
        y0, y1 = (ay, by) if ax < bx else (by, ay)
        expr = (f"(abs(q.y-(mix({f(y0)},{f(y1)},{t})-({f(sag)}+sw*.04)*4.*{t}*(1.-{t})))-.022)"
                f"+max(max({f(min(ax, bx))}-q.x,q.x-{f(max(ax, bx))}),0.)*9.")
        fg.fill(expr, col(c))
        fg.fill(U(C("p", ax, ay, .04), C("p", bx, by, .04)), col(c))
    return fg

def groovebox():
    fg = Fig("float st=floor(gmod(uPhase*4.,16.));")
    fg.fill(B("q", 0, 0, .95, .85, .06), col("#2b2d31"))
    fg.fill(B("q", 0, .62, .85, .15, .03), col("#3a3d43"))
    for k in range(6):
        x = -.7 + k * .28
        fg.fill(C("p", x, .62, .07), col("#e8e3d8"))
        fg.ink(S("q", x, .62, x, .68, .012), q=piv(x, .62, f"sin(tt*{f(.4 + k * .15)}+{f(k)})*2.*M"), c=col("#d62839"))
    pads = ("vec2 g=(p-vec2(0.,-.2))/.38; vec2 ci=floor(g+2.); float idx=ci.x+(3.-ci.y)*4.; vec2 q=(fract(g+2.)-.5)*.38; "
            "float on=step(abs(idx-st),.5)*step(ci.x,3.5)*step(-.5,ci.x)*step(ci.y,3.5)*step(-.5,ci.y); float pat=step(.55,hash(vec2(idx,3.)));")
    fg.fill("max(" + B("q", 0, 0, .16, .16, .04) + ",max(abs(g.x)-2.,abs(g.y)-2.))", col("#4a4e57"), pre=pads)
    fg.glow("max(" + B("q", 0, 0, .14, .14, .035) + ",max(abs(g.x)-2.,abs(g.y)-2.))", col("#ff6b35"), pre=pads, k="on*(.8+bt)+pat*.25")
    return fg

# ================================================================ Satellites
def earth(fg):
    fg.fill(C("p", 0, -2.35, 1.6), col("#1b4f9c"))
    fg.paint("max(.52-fbm(vec2(p.x*2.+tt*.05,p.y*3.))," + C("p", 0, -2.35, 1.6) + ")", col("#3f9b4a"))
    fg.paint("max(.62-fbm(vec2(p.x*3.-tt*.08,p.y*4.)+5.)," + C("p", 0, -2.35, 1.6) + ")", col("#f2f6fa"))
    fg.glow("(abs(length(p-vec2(0.,-2.35))-1.62)-.01)", col("#7ec8ff"), k=.4)

def stars(fg):
    fg.spark("(length(fract(p*6.)-.5-vec2(hash(floor(p*6.))-.5,hash(floor(p*6.)+3.)-.5)*.6)-.07*step(.6,hash(floor(p*6.)+7.)))/6.", col("#ffffff"),
            k=".4+.4*sin(uT*3.+hash(floor(p*6.))*20.)")

def comsat():
    fg = Fig("float ro=tt*.15*M; float bob=sin(tt*.8)*.03*M;")
    stars(fg)
    earth(fg)
    s = f"(rot(ro*.3)*(p-vec2(0.,.15+bob)))"
    for sd_ in (-1, 1):
        fg.fill(S("q", sd_ * .18, 0, sd_ * .3, 0, .015), col("#9aa5b1"), q=s)
        fg.fill(B("q", sd_ * .62, 0, .32, .16, .01), col("#1e3a8a"), q=s)
        fg.paint(f"max(min(abs(fract((q.x-{f(sd_ * .3)})*10.)-.5),abs(fract(q.y*10.)-.5))/10.-.004," + B("q", sd_ * .62, 0, .31, .15) + ")", col("#7ec8ff"), q=s)
        fg.glow(B("q", sd_ * .62, 0, .31, .15), col("#3b82f6"), q=s, k="hi*.3")
    fg.fill(B("q", 0, 0, .18, .2, .02), col("#d4a017"), q=s)
    fg.paint("max(abs(fract((q.x+q.y)*12.)-.5)-.4," + B("q", 0, 0, .17, .19) + ")", col("#f2c94c"), q=s)
    fg.fill(S("q", 0, .2, 0, .35, .012), col("#9aa5b1"), q=s)
    fg.fill(SUB(C("q", 0, .45, .14), C("q", 0, .55, .13)), col("#e8e3d8"), q=s)
    fg.glow(C("q", 0, .38, ".02+bt*.01"), RED, q=s, k=".4+bt")
    return fg

def dishsat():
    fg = Fig("float ro=sin(tt*.4)*.3*M; float bob=sin(tt*.7)*.03*M;")
    stars(fg)
    earth(fg)
    s = f"(rot(ro)*(p-vec2(-.05,.2+bob)))"
    fg.fill(B("q", 0, -.05, .14, .18, .02), col("#c0c6cc"), q=s)
    fg.paint("max(abs(fract(q.y*14.)-.5)-.42," + B("q", 0, -.05, .13, .17) + ")", col("#8a96a3"), q=s)
    fg.fill(B("q", -.4, -.05, .24, .09, .01), col("#1e3a8a"), q=s)
    fg.fill(B("q", .4, -.05, .24, .09, .01), col("#1e3a8a"), q=s)
    fg.fill(SUB(C("q", .05, .55, .45), C("q", .05, .75, .48)), col("#eef1f4"), q=s)
    fg.ink(ARC("q", .05, .55, .4, .006, -2.4, -.75), q=s, c=col("#9aa5b1"))
    fg.fill(U(S("q", -.25, .25, .05, .5, .01), S("q", .35, .25, .05, .5, .01)), col("#9aa5b1"), q=s)
    fg.glow(C("q", .05, .5, ".03+lo*.02"), CYAN, q=s, k=".5+lo")
    fg.glow(f"(abs(length(q-vec2(.05,.5))-fract(uT*.6)*1.2)-.01)+max(-(q.y-.5)+abs(q.x-.05)*.6,0.)*3.", CYAN, q=s, k="(1.-fract(uT*.6))*.6")
    return fg

def orbit_sat():
    fg = Fig("float an=tt*.5*M; vec2 sp=vec2(cos(an)*.85,sin(an)*.32+.1);")
    stars(fg)
    fg.fill(C("p", 0, .1, .36), col("#2b6cb0"))
    fg.paint("max(.5-fbm(p*5.+vec2(tt*.1,0.))," + C("p", 0, .1, .36) + ")", col("#48a868"))
    fg.paint("max(.6-fbm(p*7.+vec2(-tt*.12,3.))," + C("p", 0, .1, .36) + ")", col("#ffffff"))
    fg.paint("max(" + C("p", .12, .2, .4) + "*-1.," + C("p", 0, .1, .36) + ")", col("#0e2a4a"))
    fg.ink("(abs(length((p-vec2(0.,.1))/vec2(.85,.32))-1.)*.3-.004)", c=col("#9fdcff"))
    fg.code("float behind=step(0.,sin(an))*step(length(p-vec2(0.,.1)),.36);")
    fg.fill(f"(max(abs(q.x)-.06,abs(q.y)-.06)+behind*9.)", col("#d4a017"), q="(p-sp)")
    fg.fill(f"(max(abs(q.x)-.2,abs(q.y)-.03)+behind*9.)", col("#1e3a8a"), q="(p-sp)")
    fg.glow(f"(length(p-sp-vec2(0.,.08))-.015+behind*9.)", RED, k=".5+bt")
    return fg

# ================================================================ Robot arms
ORANGE = col("#f28c28")

def arm_chain(fg, bx, by, a1, a2, a3, grip, L1=.6, L2=.5, color=ORANGE, tool="grip"):
    """Draws a 3-joint arm: base at (bx, by); joint angles are expressions (radians from vertical)."""
    q1 = f"(rot({a1})*(p-{v2(bx, by + .12)}))"
    q2 = f"(rot({a2})*({q1}-vec2(0.,{f(L1)})))"
    q3 = f"(rot({a3})*({q2}-vec2(0.,{f(L2)})))"
    fg.fill(POLY("q", [(bx - .22, by - .1), (bx + .22, by - .1), (bx + .14, by + .08), (bx - .14, by + .08)]), col("#2b2f36"))
    fg.fill(B("q", bx, by + .1, .12, .05, .02), col("#3a3f47"))
    fg.fill(S("q", 0, 0, 0, L1, .085), color, q=q1)
    fg.paint(B("q", 0, L1 * .5, .02, L1 * .32, .01), col("#2b2f36"), q=q1)
    fg.fill(C("q", 0, 0, .1), col("#2b2f36"), q=q1)
    fg.fill(S("q", 0, 0, 0, L2, .065), color, q=q2)
    fg.fill(C("q", 0, 0, .08), col("#2b2f36"), q=q2)
    fg.paint(C("q", 0, 0, .03), col("#9aa5b1"), q=q2)
    fg.fill(B("q", 0, .06, .05, .07, .02), col("#3a3f47"), q=q3)
    fg.fill(C("q", 0, 0, .055), col("#2b2f36"), q=q3)
    if tool == "grip":
        for s in (-1, 1):
            fg.fill(U(B("q", f"{f(s)}*(.05+{grip})", .15, .018, .06, .008), B("q", f"{f(s)}*(.035+{grip})", .22, .03, .015, .006)), col("#9aa5b1"), q=q3)
    else:
        fg.fill(T("q", 0, .12, 0, .26, .03, .012), col("#9aa5b1"), q=q3)
        fg.glow(C("q", 0, .28, ".025+bt*.02"), col("#bfe9ff"), q=q3, k="1.2+bt*2.")
    return q3

def pick_arm():
    fg = Fig("float c=tt*.9*M; float a1=-.5+sin(c)*.25; float a2=-1.7+sin(c+1.2)*.3; float a3=-3.14159-a1-a2; float gr=.025+.02*sin(c*2.);")
    fg.fill(B("q", 0, -.95, 1.1, .06, .01), col("#2a2d33"))
    fg.paint("max(abs(fract(p.x*4.-tt*.4)-.5)-.4," + B("q", 0, -.95, 1.1, .05) + ")", col("#f59e0b"))
    fg.fill(B("q", .42, -.8, .12, .1, .01), col("#b07a46"))
    fg.ink(B("q", .42, -.8, .12, .006, 0), c=col("#7a522c"))
    arm_chain(fg, -.3, -.89, "a1", "a2", "a3", "gr")
    return fg

def weld_arm():
    fg = Fig("float c=tt*.7*M; float a1=-.35+sin(c)*.05; float a2=-1.65+sin(c*1.3)*.06; float a3=-.6+sin(c*1.7)*.08;")
    fg.fill(B("q", .4, -.8, .45, .14, .02), col("#5a6470"))
    fg.paint("max(abs(fract(p.x*8.)-.5)-.45," + B("q", .4, -.8, .44, .13) + ")", col("#4a525c"))
    fg.fill(B("q", 0, -.95, 1.1, .06, .01), col("#2a2d33"))
    arm_chain(fg, -.55, -.89, "a1", "a2", "a3", "0.", tool="torch")
    for k in range(10):
        fg.glow(f"(length(p-vec2({f(.25)},-.65)-vec2(cos({f(k * .7)}+hash(vec2({f(k)},floor(uT*6.)))*3.)*.25,abs(sin({f(k * 1.3)}+uT*3.))*.2)*fract(uT*2.+{f(k * .1)}))-.012)",
                col("#ffcf5c"), k="(.5+bt)*step(.3,hash(vec2(floor(uT*8.),3.)))")
    fg.glow("(length(p-vec2(.25,-.65))-.03-bt*.03)", col("#ffffff"), k="1.+bt")
    return fg

def assembly_line():
    fg = Fig("float c=tt*1.1*M;")
    fg.fill(B("q", 0, -.7, 1.15, .07, .02), col("#2a2d33"))
    fg.paint("max(abs(fract(p.x*5.-tt*.5)-.5)-.42," + B("q", 0, -.7, 1.15, .06) + ")", col("#5a6470"))
    for k in range(6):
        fg.fill(B("q", f"-1.2+fract(tt*.08+{f(k / 6)})*2.4", -.57, .07, .06, .01), col("#3b82f6") if k % 2 else col("#d64545"))
    for j, x in enumerate((-.65, 0, .65)):
        ph = j * 2.1
        fg.code(f"float b1{j}=sin(c+{f(ph)})*.3; float b2{j}=sin(c+{f(ph + 1)})*.6; float b3{j}=-b1{j}-b2{j};")
        arm_chain(fg, x, .55, f"(3.14159+b1{j})", f"b2{j}", f"b3{j}", ".02", L1=.5, L2=.45, color=[ORANGE, col("#f2c12e"), col("#e94f37")][j])
    fg.fill(B("q", 0, .72, 1.15, .06, .01), col("#3a3f47"))
    return fg

CUTE = [bolt_bot(), tin_bot(), ball_bot(), astro_bot(), tv_bot()]
BATTLE = [heavy_mech(), skull_droid(), spider_bot(), drone()]
ALOHA = [aloha(False), aloha(True)]
GUNS = [raygun(0), raygun(1), raygun(2)]
SOUND = [dub_stack(), bass_bin(), pyramid_stack()]
SYNTH = [keyboard_synth(), modular(), groovebox()]
SATS = [comsat(), dishsat(), orbit_sat()]
ARMS = [pick_arm(), weld_arm(), assembly_line()]

ROBOT_GENS = [
    illus_gen("rob_cute", "Cute Robots", 0x7FD8FF, CUTE),
    illus_gen("rob_battle", "Battle Robots", 0xFF5252, BATTLE, dst=2),
    illus_gen("rob_aloha", "Aloha Portrait", 0xFF8FAB, ALOHA, dst=1),
    illus_gen("rob_arms", "Robot Arms", 0xF28C28, ARMS),
]
STUDIO_GENS = [
    illus_gen("st_raygun", "Ray Guns", 0xFF4DD2, GUNS, dst=3),
    illus_gen("st_sound", "Sound System", 0xFF9F1C, SOUND),
    illus_gen("st_synth", "Synths & Modular", 0x3DFF8C, SYNTH),
    illus_gen("st_sat", "Satellites", 0x7EC8FF, SATS, dst=2),
]
