"""Nature & Animals: flowers, plants, water and animals as illustrated icons (see tools/gens_illus.py for the
engine and its six styles). Every drawing is original, built from simple procedural shapes."""
from gens_illus import (arcrep, pick, petals, Fig, illus_gen, f, v2, col, C, E, B, S, T, LEAF, RING, ARC, TRI, POLY, U, SUB, I, SM, SHELL)

CAT_NATURE = "Nature & Animals"

def polar(cx, cy, n, rot="0.", var="q"):
    """Pre-code: fold the plane around (cx, cy) into n sectors; the petal lies along +x in `var`."""
    sec = 6.28318 / n
    return (f"vec2 qq=p-{v2(cx, cy)}; float an=atan2(qq.y,qq.x)+{rot}; an=gmod(an+{f(sec * .5)},{f(sec)})-{f(sec * .5)}; "
            f"vec2 {var}=length(qq)*vec2(cos(an),sin(an));")

def sway(px, py, amt):
    """Point expression: p rotated about pivot (px, py) by angle expression amt."""
    return f"(rot({amt})*(p-{v2(px, py)})+{v2(px, py)})"

GREEN, DGREEN, LGREEN = col("#4f9d3a"), col("#2f6b25"), col("#8cc152")
BROWN, DBROWN = col("#7a4a26"), col("#4a2c17")

# ================================================================ Blossoms
def rose():
    fg = Fig("float sw=sin(tt*1.1)*.07*M; vec2 p0=p; p=" + sway(0, -1.05, "sw") + "; float bl=1.+lo*.06;")
    fg.fill(S("q", 0, -.15, .03, -1.05, .03), DGREEN)
    fg.fill(LEAF("q", .02, -.55, .42, -.36, .12), GREEN)
    fg.ink(S("q", .02, -.55, .42, -.36, .006))
    fg.fill(LEAF("q", .02, -.74, -.4, -.58, .11), GREEN)
    fg.ink(S("q", .02, -.74, -.4, -.58, .006))
    fg.fill(LEAF("q", 0, -.12, .2, -.28, .05), DGREEN)
    fg.fill(LEAF("q", 0, -.12, -.2, -.28, .05), DGREEN)
    h = "((p-vec2(0.,.2))/bl+vec2(0.,.2))"
    fg.fill(E("q", -.3, .2, .22, .2, .4), col("#b5121b"), q=h)
    fg.fill(E("q", .3, .2, .22, .2, -.4), col("#b5121b"), q=h)
    fg.fill(E("q", 0, .27, .33, .3), col("#d62839"), q=h)
    fg.fill(E("q", -.14, .07, .26, .17, -.3), col("#e63946"), q=h)
    fg.fill(E("q", .14, .07, .26, .17, .3), col("#e63946"), q=h)
    fg.fill(E("q", 0, .4, .19, .13), col("#a4161a"), q=h)
    fg.ink(ARC("q", .0, .38, .1, .009, -2.6, 1.4), q=h)
    fg.ink(ARC("q", .02, .39, .045, .008, -1.0, 2.8), q=h)
    fg.ink(ARC("q", 0, .2, .27, .008, -2.4, -.7), q=h)
    fg.paint(E("q", -.1, .15, .07, .03, -.3), col("#ff6b75"), q=h)
    return fg

def sakura():
    fg = Fig("float sw=sin(tt*.9)*.03*M; p=" + sway(-1.1, -.7, "sw") + ";")
    fg.fill(T("q", -1.2, -.75, .2, .05, .07, .04), BROWN)
    fg.fill(T("q", .15, .02, 1.05, .55, .045, .02), BROWN)
    fg.fill(T("q", -.45, -.33, -.25, .45, .035, .018), BROWN)
    fg.fill(T("q", .3, .1, .55, -.35, .03, .015), BROWN)
    fg.ink(S("q", -1., -.66, -.3, -.3, .006))
    flowers = [(-.25, .45, .2), (.1, .1, .22), (.55, .38, .2), (.95, .55, .14), (.55, -.33, .17), (-.55, -.32, .16), (-.85, -.55, .12)]
    for i, (x, y, r) in enumerate(flowers):
        rt = f"{f(i * 1.3)}+sin(tt*.8+{f(i)})*.15*M"
        pre = polar(x, y, 5, rt)
        petal = SUB(LEAF("q", 0, 0, r, 0, r * .42, .5), C("q", r * 1.04, 0, r * .13))
        fg.fill(petal, col("#f9c0cf"), pre=pre)
        fg.paint(LEAF("q", 0, 0, r * .55, 0, r * .12), col("#f08cab"), pre=pre)
        fg.fill(C("p", x, y, r * .17), col("#d6336c"))
        fg.paint(C("p", x + r * .05, y + r * .05, r * .06), col("#ffe066"))
    for k in range(6):
        x0 = -.9 + k * .37
        fg.code(f"float fy{k}=1.-gmod(tt*.12*M+{f(k * .37)},1.)*2.3; float fx{k}={f(x0)}+sin(tt*.7+{f(k)})*.15;")
        fg.fill(E("q", 0, 0, .045, .025, k * .7), col("#f7a8c0"), q=f"(rot(tt*{f(1 + k * .3)})*(p-vec2(fx{k},fy{k})))")
    return fg

def hibiscus():
    fg = Fig("float sw=sin(tt*.9)*.05*M; p=" + sway(0, -1., "sw") + "; float bl=1.+lo*.05;")
    fg.fill(LEAF("q", -.1, -.4, -.85, -.75, .2), GREEN)
    fg.ink(S("q", -.1, -.4, -.85, -.75, .006))
    fg.fill(LEAF("q", .1, -.4, .85, -.8, .2), DGREEN)
    fg.ink(S("q", .1, -.4, .85, -.8, .006))
    pre = polar(0, 0, 5, "1.5708+sin(tt*.6)*.05*M")
    petal = f"(length(q/bl-vec2(.42,0.))-.33)"
    fg.fill(SM(petal, C("q", .1, 0, .12), .08), col("#e5383b"), pre=pre)
    fg.ink(S("q", .12, 0, .62, 0, .006), pre=pre)
    fg.ink(S("q", .15, .03, .55, .2, .005), pre=pre)
    fg.ink(S("q", .15, -.03, .55, -.2, .005), pre=pre)
    fg.paint(C("p", 0, 0, .2), col("#9d0208"))
    fg.fill(T("q", 0, 0, .3, .55, .025, .018), col("#ffb703"))
    for i in range(5):
        fg.fill(C("p", .3 + .06 * (i - 2), .55 + .05 * abs(i - 2) * -1 + .04, .035), col("#ffd166"))
    return fg

def lotus():
    fg = Fig("float bob=sin(tt*1.)*.02*M; p.y-=bob; float wv=sin(p.x*9.+tt*2.)*.015;")
    fg.fill(E("q", .45, -.55, .5, .14), col("#3a8a4a"))
    fg.fill(SUB(E("q", -.55, -.6, .42, .12), TRI("q", -.55, -.6, -.2, -.52, -.25, -.68)), col("#2f7a3a"))
    pet = col("#f7a1c4")
    for a, l, w, c in [(-1.05, .55, .17, "#e879a8"), (1.05, .55, .17, "#e879a8"), (-.6, .7, .19, "#f49ac1"), (.6, .7, .19, "#f49ac1"), (-.22, .82, .2, "#f7b6d2"), (.22, .82, .2, "#f7b6d2"), (0, .9, .2, "#fbd0e3")]:
        import math
        bx, by = math.sin(a) * l, -.45 + math.cos(a) * l
        fg.fill(LEAF("q", 0, -.48, bx, by, w, .3), col(c))
        fg.paint(LEAF("q", 0, -.45, bx * .8, -.45 + (by + .45) * .8, w * .25), col("#d94f8a"))
    fg.fill(B("q", 0, -.5, .9, .03, .03), col("#5aa9e6"), q="(p+vec2(0.,wv))")
    fg.glow(C("p", 0, .1, .06), col("#fff3b0"), k=.4)
    return fg

def sunflower():
    fg = Fig("float sw=sin(tt*.8)*.05*M; p=" + sway(0, -1.1, "sw") + "; float sp=tt*.15*M;")
    fg.fill(S("q", 0, -.2, 0, -1.1, .04), DGREEN)
    fg.fill(LEAF("q", 0, -.6, .5, -.45, .15), GREEN)
    fg.fill(LEAF("q", 0, -.8, -.48, -.6, .14), GREEN)
    h = "(p-vec2(0.,.2))"
    pre = "vec2 qq=" + h + "; float an=atan2(qq.y,qq.x)+sp; float sec=.2992; an=gmod(an+sec*.5,sec)-sec*.5; vec2 q=length(qq)*vec2(cos(an),sin(an));"
    fg.fill(LEAF("q", .2, 0, .62 + 0.0, 0, .075), col("#f4a300"), pre=pre)
    pre2 = "vec2 qq=" + h + "; float an=atan2(qq.y,qq.x)+sp+.1496; float sec=.2992; an=gmod(an+sec*.5,sec)-sec*.5; vec2 q=length(qq)*vec2(cos(an),sin(an));"
    fg.fill(LEAF("q", .2, 0, .56, 0, .07), col("#ffc300"), pre=pre2)
    fg.fill(C("p", 0, .2, .27), col("#6b3e1f"))
    fg.paint("max(length(fract(rot(.6)*(p-vec2(0.,.2))*16.)-.5)/16.-.012-.01*length(p-vec2(0.,.2)),length(p-vec2(0.,.2))-.25)", col("#3d2412"))
    fg.ink(RING("p", 0, .2, .2, .006))
    return fg

# ================================================================ Leaves & Plants
def monstera():
    fg = Fig("float sw=sin(tt*.9)*.06*M; p=" + sway(0, -1.05, "sw") + ";")
    fg.fill(S("q", 0, -1.05, 0, -.2, .035), DGREEN)
    leaf = SM(E("q", -.3, .05, .5, .62), E("q", .3, .05, .5, .62), .1)
    # notches: slots cut from the rim toward the midrib, alternating
    slots = []
    for side in (-1, 1):
        for k, y in enumerate((.48, .2, -.1, -.38)):
            ax, ay = side * .2, y * .9 + .05
            bx, by = side * .9, y + .12
            slots.append(S("q", ax + side * .14, ay, bx, by, .022))
    d = SUB(leaf, U(*slots))
    d = SUB(d, C("q", 0, .78, .1))
    holes = U(E("q", .45, .05, .05, .09, .4), E("q", -.45, -.05, .05, .09, -.4), E("q", .3, -.32, .04, .07, .5), E("q", -.3, .32, .04, .07, -.5))
    d = SUB(d, holes)
    fg.fill(d, GREEN)
    fg.ink(S("q", 0, -.5, 0, .72, .009))
    for side in (-1, 1):
        for y in (.5, .22, -.08, -.36):
            fg.ink(S("q", 0, y - .08, side * .16, y + .02, .005))
    fg.paint(E("q", -.25, .35, .12, .05, -.5), LGREEN)
    return fg

def fern():
    fg = Fig("float sw=sin(tt*1.)*.06*M;")
    for j, (bx, ang, ln, c) in enumerate([(-.2, .55, .8, DGREEN), (.2, -.55, .8, DGREEN), (0, .05, 1., GREEN)]):
        L = 1.95 * ln
        pre = (f"vec2 r=rot({f(ang)}+sw*{f(1 + j * .3)})*(p-vec2({f(bx)},-1.05)); float cx=.12*sin(r.y*1.6); "
               f"float yy=clamp(r.y,0.,{f(L)}); float sg={f(.16 * ln)}; float ky=clamp(floor(r.y/sg),1.,11.); float ly=r.y-(ky+.3)*sg; "
               f"float wl=(1.-ky/12.5)*{f(.42 * ln)}+.06; vec2 q=vec2(abs(r.x-cx),ly);")
        lf = ("(length(q-vec2(wl,wl*.4)*clamp(dot(q,vec2(wl,wl*.4))/dot(vec2(wl,wl*.4),vec2(wl,wl*.4)),0.,1.))"
              "-(.045*(1.-ky/14.)+.015)*sin(3.14159*pow(clamp(dot(q,vec2(wl,wl*.4))/dot(vec2(wl,wl*.4),vec2(wl,wl*.4)),0.,1.),.82)))")
        fg.fill(f"min({lf},"
                f"max(abs(r.x-cx)-.03*(1.-yy/{f(L * 1.1)})-.008,max(-r.y,r.y-{f(L)})))", c, pre=pre)
        fg.ink(f"max(abs(r.x-cx)-.005,max(-r.y,r.y-{f(L)}))", pre=pre, c=col("#2a5a1e"))
    return fg

def palm():
    fg = Fig("float sw=sin(tt*.9)*.05*M;")
    fg.fill(T("q", .1, -1.1, -.05, .25, .09, .06), col("#9c6b3c"), q=sway(.1, -1.1, "sw*.4"))
    fg.paint("(abs(fract(p.y*9.)-.5)-.38)", col("#7a5230"))
    for k in range(7):
        import math
        a = -2.7 + k * .72
        
        q = sway(-.05, .25, f"sw*{f(1 + k * .2)}+sin(tt*1.3+{f(k)})*.03*M")
        tx, ty = -.05 + math.cos(a + 3.14159) * -.95, .25 + math.sin(-a) * .55
        tx, ty = -.05 + math.cos(-a) * .95 * (1 if k % 2 else .9), .25 + math.sin(-a) * .6 - .15 * abs(math.cos(a))
        fg.fill(LEAF("q", -.05, .25, tx, ty, .16, .2), GREEN if k % 2 else DGREEN, q=q)
        fg.ink(S("q", -.05, .25, tx, ty, .006), q=q, c=DGREEN)
    fg.fill(C("p", -.12, .2, .07), col("#6b4423"))
    fg.fill(C("p", .03, .17, .07), col("#6b4423"))
    return fg

def mushrooms():
    fg = Fig("float bb=1.+lo*.06; float sq=sin(tt*1.5)*.02*M;")
    fg.fill(E("q", 0, -.88, .95, .12), col("#3f7d2a"))
    for (x, y, h, r, c) in [(-.45, -.85, .55, .32, "#d62828"), (.35, -.85, .8, .42, "#e85d04"), (.0, -.86, .35, .22, "#c9184a")]:
        fg.fill(T("q", x, y, x + .02, y + h, .09 * r / .3, .07 * r / .3), col("#f1e3c8"), q=f"(p-vec2(0.,sq*{f(h)}*(p.y-{f(y)})))")
        cap = I(E("q", x, y + h, r * 1.15, r * .8), f"({y + h - .03:.3f}-q.y)*-1.")
        cap = I(E("q", x, y + h, r * 1.15, r * .85), f"(q.y-{f(y + h - .06)})*-1.")
        fg.fill(cap, col(c), q=f"((p-vec2({f(x)},{f(y + h)}))/bb+vec2({f(x)},{f(y + h)}))")
        for (dx, dy, dr) in [(-.4, .35, .09), (.2, .5, .1), (.5, .2, .07), (-.05, .7, .07), (-.7, .1, .06)]:
            fg.paint(C("q", x + dx * r, y + h + dy * r, dr * r), col("#fff5e1"), q=f"((p-vec2({f(x)},{f(y + h)}))/bb+vec2({f(x)},{f(y + h)}))")
    fg.fill(LEAF("q", -.8, -.85, -.95, -.5, .06), GREEN)
    fg.fill(LEAF("q", .85, -.85, 1., -.55, .06), GREEN)
    return fg

def cactus():
    fg = Fig("float sw=sin(tt*1.4)*.03*M;")
    fg.fill(POLY("q", [(-.5, -.55), (.5, -.55), (.4, -1.05), (-.4, -1.05)]), col("#c8553d"))
    fg.fill(B("q", 0, -.55, .56, .07, .03), col("#b04632"))
    fg.fill(B("q", 0, -.05, .22, .55, .22), GREEN)
    fg.fill(U(B("q", -.38, .05, .1, .28, .1), B("q", -.25, -.18, .14, .07, .05)), GREEN, q=sway(-.25, -.2, "sw"))
    fg.fill(U(B("q", .38, .2, .1, .3, .1), B("q", .25, -.05, .14, .07, .05)), GREEN, q=sway(.25, -.05, "-sw"))
    fg.ink(S("q", 0, -.45, 0, .4, .006), c=DGREEN)
    fg.ink(S("q", -.1, -.45, -.1, .35, .005), c=DGREEN)
    fg.ink(S("q", .1, -.45, .1, .35, .005), c=DGREEN)
    pre = polar(0, .55, 5, "tt*.3")
    fg.fill(LEAF("q", 0, 0, .14, 0, .06), col("#ff70a6"), pre=pre)
    fg.fill(C("p", 0, .55, .04), col("#ffd166"))
    return fg

# ================================================================ Water & Waves
def great_wave():
    import math
    fg = Fig("float ph=tt*.4*M; vec2 w=p+vec2(sin(ph)*.04,0.); float fo=sin(tt*2.5)*.012*M;")
    sky = "(w.y-(-.62+.07*sin(w.x*5.+ph*2.)))"
    fg.paint(C("p", -.62, .6, .14), col("#f6e7c8"))
    mound = SM(E("q", .42, -.42, .62, .55), sky, .12)
    crest = ARC("q", .1, .18, .4, .13, -.7, 3.1)
    body = SUB(SM(mound, crest, .08), C("q", .1, .18, .27))
    fg.fill(body, col("#1d4e89"), q="w")
    fg.paint(SUB(I(SM(mound, crest, .08), "(.35-length(q-vec2(.1,.18)))"), C("q", .1, .18, .27)), col("#3577bd"), q="w")
    fg.ink(ARC("q", .1, .18, .33, .008, -.3, 3.0), q="w", c=col("#a9c8e8"))
    fg.ink(ARC("q", .1, .18, .41, .007, -.5, 2.9), q="w", c=col("#a9c8e8"))
    fg.ink(ARC("q", .55, -.45, .5, .007, 1.7, 2.9), q="w", c=col("#a9c8e8"))
    fg.fill(ARC("q", .1, .18, .52, .05, -.2, 2.95), col("#eef4fa"), q="(w+vec2(0.,fo))")
    for k in range(9):
        a = 3.05 - k * .07
        r = .52
        cx, cy = .1 + math.cos(a + .25) * (r - .02), .18 + math.sin(a + .25) * (r - .02)
        fg.fill(LEAF("q", cx, cy, cx - .1 - .03 * (k % 3), cy - .12 - .02 * k, .03), col("#f4f8fb"), q="(w+vec2(0.,fo))")
    for k in range(6):
        a = 2.5 - k * .45
        cx, cy = .1 + math.cos(a) * .57, .18 + math.sin(a) * .57
        fg.fill(C("q", cx, cy, .035), col("#f4f8fb"), q=f"(w+vec2(0.,sin(tt*3.+{f(k)})*.012*M))")
    fg.fill("(w.y-(-.85+.06*sin(w.x*7.+ph*3.)))", col("#163e6e"), q="w")
    fg.ink("(abs(w.y-(-.78+.05*sin(w.x*7.+ph*3.)))-.006)", pre="vec2 w=p;", c=col("#e8f1f8"))
    for k in range(6):
        fg.paint(C("q", -1. + k * .4, -.66 + .05 * math.sin(k * 2.), .035), col("#f4f8fb"), q="(w+vec2(0.,fo))")
    return fg

def swells():
    fg = Fig("float ph=tt*.6*M;")
    layers = [("#0b2545", -.05, .18, 1.8), ("#13315c", -.3, .16, 2.3), ("#134074", -.55, .14, 2.9), ("#1b6ca8", -.8, .12, 3.6)]
    fg.fill("(p.y-.9)", col("#f6c177"))
    fg.paint(C("p", .45, .55, .22), col("#ff9f43"))
    fg.glow(C("p", .45, .55, .2), col("#ffd29d"), k=.3)
    for i, (c, y, a, fr) in enumerate(layers):
        fg.fill(f"(p.y-({f(y)}+{f(a)}*sin(p.x*{f(fr)}+ph*{f(1 + i * .4)}+{f(i * 1.7)})+.04*sin(p.x*{f(fr * 3)}-ph*2.)+lo*.05))", col(c))
        fg.ink(f"(abs(p.y-({f(y)}+{f(a)}*sin(p.x*{f(fr)}+ph*{f(1 + i * .4)}+{f(i * 1.7)})+.04*sin(p.x*{f(fr * 3)}-ph*2.)+lo*.05)+.015)-.006)", c=col("#cde7f0"))
    return fg

def droplet():
    fg = Fig("float ph=fract(tt*.35*M+.2); float rp=ph*1.2;")
    fg.fill("(p.y+.25)", col("#1b6ca8"))
    for k in range(3):
        fg.ink(f"(abs(length((p-vec2(0.,-.45))*vec2(1.,3.2))-(rp*{f(1 - k * .25)}+.05))-.012)", c=col("#cde7f0"),
               pre="")
    fg.code("float dy=.95-ph*1.6; if(ph>.75) dy=99.;")
    fg.fill(SM(C("q", 0, 0, .13), TRI("q", -.1, .07, .1, .07, 0, .32), .03), col("#5ab4e6"), q="(p-vec2(0.,dy))")
    fg.paint(E("q", -.05, .04, .03, .05, .3), col("#e8f7ff"), q="(p-vec2(0.,dy))")
    fg.fill(C("q", 0, 0, .05 + .0), col("#5ab4e6"), q="(p-vec2(0.,-.3+max(0.,sin(ph*12.))*.3*step(.75,ph)))")
    return fg

# ================================================================ Cats & big cats
def house_cat():
    fg = Fig("float tl=sin(tt*1.6)*.35*M; float bl=step(.94,fract(tt*.23+cid)); float ear=sin(tt*2.3)*.05*M;")
    orange, dor = col("#f4a259"), col("#d9822b")
    fg.fill(T("q", .38, -.85, .95, -.2, .07, .06), orange, q=sway(.38, -.85, "tl"))
    fg.paint("(abs(fract(length(q-vec2(.38,-.85))*7.)-.5)-.3)", dor, q=sway(.38, -.85, "tl"), pre="")
    fg.fill(SM(E("q", 0, -.55, .45, .42), E("q", 0, -.2, .3, .3), .1), orange)
    fg.paint(E("q", 0, -.45, .2, .3), col("#fbe2c4"))
    fg.fill(E("q", -.18, -.92, .13, .07), orange)
    fg.fill(E("q", .18, -.92, .13, .07), orange)
    hd = "(p-vec2(0.,.25))"
    fg.fill(TRI("q", -.38, .1, -.1, .3, -.33, .52), orange, q=f"(rot(ear)*({hd}+vec2(.3,-.2))-vec2(.3,-.2))")
    fg.fill(TRI("q", .38, .1, .1, .3, .33, .52), orange, q=f"(rot(-ear)*({hd}-vec2(.3,.2))+vec2(.3,.2))")
    fg.paint(TRI("q", -.32, .16, -.17, .27, -.31, .4), col("#f7a8b8"), q=hd)
    fg.paint(TRI("q", .32, .16, .17, .27, .31, .4), col("#f7a8b8"), q=hd)
    fg.fill(E("q", 0, 0, .4, .33), orange, q=hd)
    for s in (-1, 1):
        for k in range(3):
            fg.paint(S("q", s * (.06 + k * .09), .3, s * (.04 + k * .08), .2, .022), dor, q=hd)
    fg.paint(E("q", 0, -.12, .17, .12), col("#fbe2c4"), q=hd)
    for s in (-1, 1):
        fg.fill(f"((length((q-vec2({f(s * .15)},.04))/vec2(.075,.085*(1.-bl*.92)+.003))-1.)*.075)", col("#9bd65a"), q=hd)
        fg.paint(f"((length((q-vec2({f(s * .15)},.04))/vec2(.02,.07*(1.-bl*.92)+.002))-1.)*.02)", col("#111111"), q=hd)
        fg.paint(C("q", s * .15 + .025, .07, .015), col("#ffffff"), q=hd)
        for k in (-1, 0, 1):
            fg.ink(S("q", s * .2, -.1 + k * .02, s * .55, -.06 + k * .08, .004), q=hd, c=col("#ffffff"))
    fg.fill(TRI("q", -.045, -.06, .045, -.06, 0, -.11), col("#f7768e"), q=hd)
    fg.ink(ARC("q", -.04, -.13, .04, .007, -3.1, -.2), q=hd)
    fg.ink(ARC("q", .04, -.13, .04, .007, -3.1, -.2), q=hd)
    return fg

def big_cat(lion):
    roar = "float rr0=clamp(bt*1.5+max(sin(tt*.7),0.)*.0,0.,1.); float hb=sin(tt*1.2)*.02*M;"
    fg = Fig(roar + "p.y-=hb;")
    fur = col("#e0a03c") if lion else col("#f28c28")
    if lion:
        pre = polar(0, -.05, 18, "sin(tt*.8)*.05*M+lo*.1")
        fg.fill(f"(length(q-vec2(.62+.04*lo,0.))-.3)", col("#8c4a1f"), pre=pre)
        pre2 = polar(0, -.05, 18, ".17+sin(tt*.8)*.05*M")
        fg.fill(f"(length(q-vec2(.52,0.))-.26)", col("#b5651d"), pre=pre2)
    fg.fill(C("p", -.5, .45, .16), fur)
    fg.fill(C("p", .5, .45, .16), fur)
    fg.paint(C("p", -.5, .45, .08), col("#5a3a22") if lion else col("#2b2b2b"))
    fg.paint(C("p", .5, .45, .08), col("#5a3a22") if lion else col("#2b2b2b"))
    fg.fill(SM(E("q", 0, .05, .62, .55), E("q", 0, -.35, .42, .35), .15), fur)
    if not lion:
        # tiger stripes (mirrored)
        m = "vec2(abs(p.x),p.y)"
        for (ax, ay, bx, by, w) in [(.62, .2, .38, .15, .035), (.6, -.02, .4, -.02, .03), (.55, -.25, .38, -.2, .028), (.12, .58, .1, .42, .03), (.25, .55, .2, .4, .025), (.0, .62, .0, .5, .025)]:
            fg.paint(T("q", ax, ay, bx, by, w, .005), col("#1c1c1c"), q=m)
    fg.paint(SM(E("q", -.18, -.32, .2, .16), E("q", .18, -.32, .2, .16), .05), col("#fff4e0"))
    fg.paint(E("q", 0, .15, .1, .3), col("#ffd08a") if lion else col("#ffb15c"))
    for s in (-1, 1):
        fg.fill(E("q", s * .23, .15, .1, .07, s * -.25), col("#fff1c1"))
        fg.paint(E("q", s * .23, .15, .065, .06), col("#f6c90e") if lion else col("#9ad13b"))
        fg.paint(E("q", s * .23, .15, .02, .055), col("#111111"))
        fg.ink(ARC("q", s * .23, .09, .14, .008, .5, 2.6) if s > 0 else ARC("q", s * .23, .09, .14, .008, .5, 2.6))
    fg.fill(POLY("q", [(-.11, -.12), (.11, -.12), (.04, -.22), (-.04, -.22)]), col("#c9605c") if lion else col("#3b2b2b"))
    fg.fill("(length((q-vec2(0.,-.48))/vec2(.17,.04+.13*rr0))-1.)*.04", col("#6b0f1a"), pre="")
    for s in (-1, 1):
        fg.paint(f"(length(q-vec2({f(s * .1)},-.44-rr0*.03))-.025*rr0-.003)", col("#ffffff"))
    fg.ink(S("q", 0, -.22, 0, -.32, .008))
    fg.ink(ARC("q", -.09, -.34, .09, .008, -2.9, -.1))
    fg.ink(ARC("q", .09, -.34, .09, .008, -3.04, -.24))
    for s in (-1, 1):
        for k in (-1, 0, 1):
            fg.ink(S("q", s * .22, -.3 + k * .03, s * .7, -.25 + k * .1, .004), c=col("#ffffff"))
    return fg

# ================================================================ Wild animals
def panda():
    fg = Fig("float ch=sin(tt*2.)*.04*M; float bl=step(.95,fract(tt*.21+cid));")
    W, K = col("#f7f7f2"), col("#1f1f24")
    fg.fill(E("q", -.55, -.25, .16, .3, -.4), K)
    fg.fill(SM(E("q", 0, -.5, .55, .48), E("q", 0, -.1, .4, .35), .1), W)
    fg.fill(E("q", .5, -.2, .15, .3, .5), K, q=sway(.45, -.4, "ch*3."))
    fg.fill(LEAF("q", .55, -.05, .65, .4, .06), GREEN, q=sway(.45, -.4, "ch*3."))
    fg.fill(S("q", .5, -.15, .6, .55, .025), col("#7fb069"), q=sway(.45, -.4, "ch*3."))
    fg.fill(E("q", -.3, -.95, .2, .12), K)
    fg.fill(E("q", .3, -.95, .2, .12), K)
    fg.paint(C("p", -.3, -.95, .07), col("#5a5a63"))
    fg.paint(C("p", .3, -.95, .07), col("#5a5a63"))
    hd = "(p-vec2(0.,.4))"
    fg.fill(C("q", -.36, .32, .14), K, q=hd)
    fg.fill(C("q", .36, .32, .14), K, q=hd)
    fg.fill(E("q", 0, 0, .48, .4), W, q=hd)
    for s in (-1, 1):
        fg.paint(E("q", s * .19, .03, .11, .15, s * .6), K, q=hd)
        fg.paint(f"((length((q-vec2({f(s * .17)},.06))/vec2(.045,.045*(1.-bl*.9)+.002))-1.)*.04)", W, q=hd)
        fg.paint(C("q", s * .17, .06, .02), K, q=hd)
        fg.paint(E("q", s * .3, -.12, .07, .04), col("#f7b2bd"), q=hd)
    fg.fill(E("q", 0, -.12, .07, .045), K, q=hd)
    fg.ink(S("q", 0, -.15, 0, -.21, .007), q=hd)
    fg.ink(ARC("q", -.04, -.22, .04, .007, -3.1, -.1), q=hd)
    fg.ink(ARC("q", .04, -.22, .04, .007, -3.1, -.1), q=hd)
    return fg

def giraffe():
    fg = Fig("float nk=sin(tt*.8)*.05*M; float chew=sin(tt*4.)*.008*M; float tl=sin(tt*2.)*.3*M;")
    Y, Bn = col("#f6d68a"), col("#b5651d")
    spots = "max(-(length(fract(q*7.+vec2(hash(floor(q*7.))*.0,0.))-.5)-.36)/7.,-.1)"
    leg = lambda x, y0: B("q", x, y0 - .32, .045, .32, .04)
    for x in (-.45, -.28, .2, .36):
        fg.fill(leg(x, -.35), Y if x in (-.28, .36) else col("#e8c477"))
        fg.paint(B("q", x, -.97, .05, .04, .02), col("#3b2a1a"))
    fg.fill(T("q", -.55, -.2, -.72, -.55, .025, .012), Y, q=sway(-.55, -.2, "tl"))
    fg.fill(E("q", -.12, -.22, .52, .24), Y)
    nq = sway(.25, -.2, "nk")
    fg.fill(T("q", .22, -.2, .5, .55, .16, .075), Y, q=nq)
    fg.paint(spots, Bn)
    fg.fill(T("q", .1, -.1, .4, .55, .03, .02), col("#9a5420"), q=nq)
    hd = f"(rot(-.35)*({nq}-vec2(.55,.65)))"
    fg.fill(S("q", -.05, .1, -.07, .25, .02), Y, q=hd)
    fg.fill(S("q", .05, .1, .06, .25, .02), Y, q=hd)
    fg.fill(C("q", -.07, .26, .035), col("#6b3a12"), q=hd)
    fg.fill(C("q", .06, .26, .035), col("#6b3a12"), q=hd)
    fg.fill(E("q", -.15, .08, .1, .035, .5), Y, q=hd)
    fg.fill(SM(E("q", 0, 0, .14, .13), E("q", .2, -.05, .15, .09), .07), Y, q=hd)
    fg.paint(E("q", .28, -.07, .08, .065), col("#e6b866"), q=hd)
    fg.paint(C("q", .03, .03, .03), col("#1a1a1a"), q=hd)
    fg.paint(C("q", .04, .045, .01), col("#ffffff"), q=hd)
    fg.paint(C("q", .3, -.03, .012), col("#5a2d0c"), q=hd)
    fg.ink(S("q", .25, -.11, .34, -.1, .006), q=f"({hd}+vec2(0.,chew))")
    return fg

def gorilla():
    fg = Fig("float bp=max(sin(tt*3.),0.)*M*.5+bt*.6; float bh=sin(tt*1.)*.02*M;")
    K, G, Sk = col("#2b2b30"), col("#45454d"), col("#6e5a52")
    fg.fill(E("q", 0, -.45, .62, .5), K)
    fg.fill(E("q", -.4, -.95, .22, .1), K)
    fg.fill(E("q", .4, -.95, .22, .1), K)
    fg.paint(E("q", 0, -.4, .38, .33), G)
    fg.ink(ARC("q", -.15, -.25, .17, .007, -2.6, -.4), c=col("#888888"))
    fg.ink(ARC("q", .15, -.25, .17, .007, -2.7, -.5), c=col("#888888"))
    for s in (-1, 1):
        arm = f"(rot({f(s)}*(-.9*bp))*(p-vec2({f(s * .45)},-.05))+vec2({f(s * .45)},-.05))"
        fg.fill(T("q", s * .45, -.05, s * .75, -.7, .17, .13), K, q=arm)
        fg.fill(E("q", s * .78, -.8, .14, .1), Sk, q=arm)
    hd = "(p-vec2(0.,.38+bh))"
    fg.fill(SM(E("q", 0, 0, .34, .33), E("q", 0, .22, .22, .2), .1), K, q=hd)
    fg.fill(C("q", -.33, .02, .08), K, q=hd)
    fg.fill(C("q", .33, .02, .08), K, q=hd)
    fg.fill(SM(E("q", 0, -.12, .24, .17), E("q", 0, .07, .26, .08), .05), Sk, q=hd)
    for s in (-1, 1):
        fg.paint(C("q", s * .1, .03, .035), col("#1a1010"), q=hd)
        fg.paint(C("q", s * .1 + .012, .042, .01), col("#ffffff"), q=hd)
        fg.paint(E("q", s * .045, -.08, .03, .02), col("#1a1010"), q=hd)
    fg.ink(S("q", -.22, .12, .22, .12, .02), q=hd, c=K)
    fg.ink(ARC("q", 0, -.12, .1, .007, -2.6, -.5), q=hd)
    return fg

# ================================================================ Tropical birds
def macaw():
    fg = Fig("float hb=sin(tt*1.6)*.04*M; float wf=sin(tt*2.2)*.06*M; float tl=sin(tt*1.1)*.05*M;")
    R, Bl, Yl = col("#e63946"), col("#1d6fd1"), col("#ffcf3f")
    fg.fill(T("q", -1.1, -.55, 1.1, -.35, .05, .04), BROWN)
    fg.fill(LEAF("q", .6, -.4, .95, -.1, .1), GREEN)
    fg.fill(LEAF("q", -.7, -.5, -1., -.2, .09), DGREEN)
    tq = sway(-.05, -.4, "tl")
    fg.fill(T("q", -.05, -.4, -.25, -1.15, .1, .03), Bl, q=tq)
    fg.fill(T("q", .02, -.4, .0, -1.1, .09, .03), R, q=tq)
    fg.fill(E("q", 0, .0, .27, .45, -.15), R)
    wq = sway(.0, .25, "wf")
    fg.fill(LEAF("q", .0, .25, -.15, -.55, .2, .3), Yl, q=wq)
    fg.fill(LEAF("q", -.03, .05, -.17, -.6, .14, .2), col("#2ba84a"), q=wq)
    fg.fill(LEAF("q", -.05, -.15, -.18, -.65, .1), Bl, q=wq)
    hd = f"(p-vec2(.08,.45+hb))"
    fg.fill(C("q", 0, 0, .21), R, q=hd)
    fg.paint(E("q", .07, .0, .1, .08), col("#f6f1ee"), q=hd)
    for k in range(3):
        fg.ink(S("q", .02, .02 - k * .03, .13, .03 - k * .03, .004), q=hd, c=col("#555555"))
    fg.paint(C("q", .07, .02, .03), col("#ffe27a"), q=hd)
    fg.paint(C("q", .07, .02, .016), col("#111111"), q=hd)
    fg.fill(SUB(C("q", .2, -.02, .13), U(C("q", .05, -.15, .14), "(.13-q.x)")), col("#e7e1d7"), q=hd)
    fg.fill(SUB(C("q", .2, -.02, .13), U(C("q", .32, -.12, .11), "(q.x-.13)")), col("#2a2a2a"), q=hd)
    fg.fill(E("q", .21, -.1, .05, .04), col("#2a2a2a"), q=hd)
    for s in (-.08, .08):
        fg.fill(S("q", s, -.42, s, -.52, .03), col("#666666"))
    return fg

def toucan():
    fg = Fig("float hb=sin(tt*1.3)*.03*M; float tl=sin(tt*1.)*.06*M;")
    K, W, O = col("#141414"), col("#fff5d6"), col("#ff8c1a")
    fg.fill(T("q", -1.1, -.6, 1.1, -.5, .05, .04), BROWN)
    fg.fill(LEAF("q", .7, -.55, 1., -.2, .1), GREEN)
    fg.fill(T("q", -.15, -.4, -.25, -1.1, .12, .06), K, q=sway(-.15, -.4, "tl"))
    fg.fill(E("q", -.1, -.05, .3, .48, -.1), K)
    fg.paint(E("q", .05, .15, .17, .2), W)
    fg.paint(E("q", .06, -.06, .13, .05), col("#e63946"))
    fg.fill(LEAF("q", -.05, .2, -.25, -.55, .17, .2), col("#202020"))
    hd = f"(p-vec2(.0,.42+hb))"
    fg.fill(C("q", 0, 0, .2), K, q=hd)
    fg.paint(E("q", .08, -.02, .1, .13), W, q=hd)
    fg.paint(C("q", .08, .06, .06), col("#7bd389"), q=hd)
    fg.paint(C("q", .08, .06, .028), col("#111111"), q=hd)
    beak = SM(E("q", .45, .03, .32, .14, -.12), E("q", .42, -.06, .3, .07, -.08), .03)
    fg.fill(beak, O, q=hd)
    fg.paint(I(beak, "(q.y-.1+q.x*.15)*-1."), col("#ffd23f"), q=hd)
    fg.paint(I(beak, "(.53-q.x)"), col("#d62828"), q=hd)
    fg.ink(S("q", .16, -.04, .74, -.04, .006), q=hd)
    fg.paint(E("q", .2, .1, .04, .08), col("#5fb3e8"), q=hd)
    for s in (-.1, .05):
        fg.fill(S("q", s, -.48, s, -.56, .03), col("#5b8bd8"))
    return fg

def peacock():
    fg = Fig("float fan=.92+.08*sin(tt*.8)*M+lo*.08; float hb=sin(tt*1.4)*.03*M;")
    pre = ("vec2 qq=(p-vec2(0.,-.55))/(fan*.86); float an=atan2(qq.x,qq.y); float ns=17.; float sec=3.4/ns; "
           "float k=floor((an+1.7)/sec); float ac=-1.7+(k+.5)*sec; float lr=length(qq); "
           "vec2 q=vec2(sin(an-ac)*lr,cos(an-ac)*lr); float fl=step(abs(an),1.7)*1.;")
    fg.fill("(max(max(abs(q.x)-.03-q.y*.13,q.y-1.38),-q.y))+(1.-fl)*5.", col("#1b9e77"), pre=pre)
    fg.paint("(length((q-vec2(0.,1.12))/vec2(.8,1.))-.2)+(1.-fl)*5.", col("#7ed957"), pre=pre)
    fg.paint("(length((q-vec2(0.,1.12))/vec2(.8,1.))-.14)+(1.-fl)*5.", col("#f2b134"), pre=pre)
    fg.glow("(length((q-vec2(0.,1.12))/vec2(.8,1.))-.095)+(1.-fl)*5.", col("#1e64c8"), pre=pre, k=".25+hi*.8")
    fg.paint("(length((q-vec2(0.,1.12))/vec2(.8,1.))-.05)+(1.-fl)*5.", col("#0b1d51"), pre=pre)
    fg.ink("max(abs(q.x)-.005,max(-q.y,q.y-.92))+(1.-fl)*5.", pre=pre, c=col("#c8f2d6"))
    fg.paint("max(abs(fract(q.y*14.)-.5)/14.-.012,max(abs(q.x)-.02-q.y*.11,max(-q.y+.1,q.y-.9)))+(1.-fl)*5.", col("#147a5c"), pre=pre)
    fg.fill(E("q", 0, -.45, .2, .32), col("#1d4fa3"))
    fg.paint(E("q", 0, -.55, .14, .2), col("#2e86de"))
    fg.fill(LEAF("q", -.05, -.3, -.2, -.85, .1), col("#2f6b5a"))
    fg.fill(LEAF("q", .05, -.3, .2, -.85, .1), col("#2f6b5a"))
    hd = f"(p-vec2(0.,hb))"
    fg.fill(T("q", 0, -.25, .0, .15, .09, .055), col("#1d4fa3"), q=hd)
    fg.fill(C("q", 0, .2, .085), col("#1d4fa3"), q=hd)
    for k in (-1, 0, 1):
        fg.fill(S("q", 0, .27, k * .07, .45, .006), col("#1d4fa3"), q=hd)
        fg.fill(C("q", k * .07, .46, .022), col("#2e86de"), q=hd)
    fg.paint(E("q", .02, .21, .035, .014), col("#ffffff"), q=hd)
    fg.paint(C("q", .02, .21, .012), col("#111111"), q=hd)
    fg.fill(TRI("q", .07, .2, .07, .15, .15, .17), col("#9e9e9e"), q=hd)
    return fg

def flamingo():
    fg = Fig("float hb=sin(tt*1.2)*.03*M; float lg=sin(tt*.9)*.04*M;")
    Pk, dP = col("#f78fb3"), col("#e05a8a")
    fg.fill("(p.y+.92+.02*sin(p.x*8.+tt))", col("#5aa9e6"))
    fg.fill(S("q", .05, -.35, .02, -.95, .018), dP)
    fg.fill(U(S("q", -.02, -.35, -.2, -.62, .016), S("q", -.2, -.62, .04, -.7, .016)), dP, q=sway(-.02, -.35, "lg"))
    fg.fill(E("q", 0, -.15, .36, .22, .15), Pk)
    fg.fill(LEAF("q", -.25, -.1, .25, -.02, .12), dP)
    fg.fill(TRI("q", -.3, -.15, -.5, -.05, -.45, -.3), col("#c2185b"))
    nk = f"(p-vec2(0.,hb))"
    fg.fill(f"(length(q-vec2(.15+.15*sin(clamp(q.y,-.05,.6)*5.+1.),clamp(q.y,-.05,.6)))-.045)", Pk, q=nk)
    fg.fill(C("q", .27, .65, .09), Pk, q=nk)
    fg.fill(SM(E("q", .4, .6, .1, .045, -.5), E("q", .44, .55, .07, .04, -.9), .03), col("#f5f0e6"), q=nk)
    fg.paint(I(E("q", .44, .55, .07, .045, -.9), "(.44-q.x)"), col("#1a1a1a"), q=nk)
    fg.paint(C("q", .28, .68, .018), col("#1a1a1a"), q=nk)
    return fg

# ================================================================ Insects
def mantis():
    fg = Fig("float st0=clamp(bt*1.4+max(sin(tt*.9)-.7,0.)*2.*M,0.,1.); float hs=sin(tt*1.3)*.08*M; float an0=sin(tt*1.7)*.1*M;")
    G1, G2 = col("#7cc142"), col("#4f8f2a")
    fg.fill(T("q", -1.1, -.95, 1.1, -.5, .04, .03), col("#5a7d3a"))
    fg.fill(LEAF("q", .8, -.55, 1.05, -.1, .1), GREEN)
    for (ax, ay, bx, by, cx, cy) in [(-.3, -.35, -.55, -.55, -.7, -.82), (-.1, -.35, .05, -.6, .25, -.66), (-.55, -.4, -.85, -.55, -1., -.84)]:
        fg.fill(U(S("q", ax, ay, bx, by, .02), S("q", bx, by, cx, cy, .018)), G2)
    fg.fill(T("q", -1.0, -.45, -.15, -.28, .1, .14), G1)
    fg.paint("(abs(fract((q.x+1.)*7.)-.5)-.46)", G2, q="p")
    fg.fill(LEAF("q", -.15, -.22, -.95, -.36, .1), col("#9fd067"))
    fg.ink(S("q", -.2, -.25, -.9, -.37, .005), c=G2)
    fg.fill(T("q", -.15, -.3, .25, .32, .06, .045), G1)
    hd = f"(rot(hs)*(p-vec2(.27,.42))+vec2(.27,.42))"
    fg.fill(TRI("q", .14, .5, .44, .5, .29, .26), G1, q=hd)
    fg.fill(C("q", .14, .5, .06), col("#a6d65c"), q=hd)
    fg.fill(C("q", .44, .5, .06), col("#a6d65c"), q=hd)
    fg.paint(C("q", .15, .51, .02), col("#1e3d14"), q=hd)
    fg.paint(C("q", .43, .51, .02), col("#1e3d14"), q=hd)
    fg.ink(T("q", .22, .55, -.05, 1.05, .006, .003), q=f"(rot(an0)*({hd}-vec2(.22,.55))+vec2(.22,.55))", c=G2)
    fg.ink(T("q", .36, .55, .65, 1.02, .006, .003), q=f"(rot(-an0)*({hd}-vec2(.36,.55))+vec2(.36,.55))", c=G2)
    for s, ox in ((1, 0), (-1, .05)):
        arm = f"(rot(-st0*.9)*(p-vec2({f(.22 + ox)},.12))+vec2({f(.22 + ox)},.12))"
        fg.fill(T("q", .22 + ox, .12, .52 + ox, -.08, .05, .04), G1 if s > 0 else G2, q=arm)
        fore = f"(rot(st0*1.8)*({arm}-vec2({f(.52 + ox)},-.08))+vec2({f(.52 + ox)},-.08))"
        fg.fill(T("q", .52 + ox, -.08, .45 + ox, .3, .035, .02), G1 if s > 0 else G2, q=fore)
        for k in range(3):
            fg.ink(S("q", .5 + ox - k * .02, -.02 + k * .1, .46 + ox - k * .02, .0 + k * .1, .006), q=fore, c=G2)
    return fg

def butterfly():
    fg = Fig("float fl=.35+.65*abs(cos(tt*3.*M+.3))*(1.-bt*.3); vec2 b=vec2(abs(p.x)/max(fl,.08),p.y-sin(tt*1.5)*.05*M);")
    O, K = col("#f77f00"), col("#1a1a1a")
    fg.fill(SM(E("q", .4, .25, .38, .4, -.5), C("q", .15, .1, .15), .05), K, q="b")
    fg.paint(SM(E("q", .4, .25, .32, .34, -.5), C("q", .2, .12, .1), .05), O, q="b")
    fg.paint(E("q", .42, .3, .11, .14, -.5), col("#ffba49"), q="b")
    fg.fill(SM(E("q", .3, -.3, .25, .3, .6), C("q", .1, -.1, .1), .05), K, q="b")
    fg.paint(E("q", .3, -.3, .19, .24, .6), O, q="b")
    for (x, y) in [(.65, .55), (.75, .3), (.72, .05), (.48, -.52), (.35, -.58)]:
        fg.paint(C("q", x, y, .035), col("#ffffff"), q="b")
    fg.ink(S("q", .1, .05, .55, .45, .01), q="b", c=K)
    fg.ink(S("q", .08, -.05, .3, -.45, .01), q="b", c=K)
    fg.fill(T("q", 0, .25, 0, -.45, .055, .03), K)
    fg.fill(C("p", 0, .32, .07), K)
    fg.ink(T("q", .02, .37, .2, .65, .008, .004), q="vec2(abs(p.x),p.y)", c=K)
    fg.fill(C("q", .2, .66, .022), K, q="vec2(abs(p.x),p.y)")
    return fg

BLOSSOMS = [rose(), sakura(), hibiscus(), lotus(), sunflower()]
PLANTS = [monstera(), fern(), palm(), mushrooms(), cactus()]
WATER = [great_wave(), swells(), droplet()]
CATS = [house_cat(), big_cat(False), big_cat(True)]
WILD = [panda(), giraffe(), gorilla()]
BIRDS = [macaw(), toucan(), peacock(), flamingo()]
BUGS = [mantis(), butterfly()]

NATURE_GENS = [
    illus_gen("nat_bloom", "Blossoms", 0xF06292, BLOSSOMS),
    illus_gen("nat_plant", "Leaves & Plants", 0x66BB6A, PLANTS),
    illus_gen("nat_water", "Waves & Water", 0x42A5F5, WATER, dst=5),
    illus_gen("nat_cats", "Cats & Big Cats", 0xFFA726, CATS),
    illus_gen("nat_wild", "Wild Animals", 0x8D6E63, WILD),
    illus_gen("nat_birds", "Tropical Birds", 0x26C6DA, BIRDS),
    illus_gen("nat_bugs", "Mantis & Insects", 0x9CCC65, BUGS, dst=1),
]
