"""Generate (Sources → Generate): three procedural generators that build a source from a few choices, written in the
portable dialect of tools/shaderlib.py. A starting point for more generative sources later.

  Generated Shapes      2D and 3D wireframe shapes: polygon, star, prism, pyramid, cube, bipyramid, sphere, torus,
                        a Vecta-style spaceship, a pixel invader (an original sprite) and an arcade cabinet.
  Generated Landscapes  synth grid, mountains, ocean and canyon, flown over with a sun and stars.
  Generated Faces       wireframe head, mask, robot and alien, drawn as glowing contour lines.

Every one has: colours (Hue, Hue 2), Speed, Wireframe (line thickness), Outline (glow around the lines), a shape or
detail control, Warp, spin or turn, move X / Y (/ Z), Break Apart (pieces drift apart), Surge (a "power surge": a glow
that travels along the lines) with Sparks, and Audio. Up to 20 parameters each (the renderer passes 20).

Original procedural designs; no existing game sprite or character is reproduced.
"""

CAT_GENERATE = "Generate"

# ------------------------------------------------------------------------------------------------ shapes
SHAPE_NAMES = ["Polygon", "Star", "Prism", "Pyramid", "Cube", "Bipyramid", "Sphere", "Torus", "Vecta Ship", "Pixel Invader", "Arcade Cabinet"]

# Vecta-style ship: vertices (x, y, z), nose towards the viewer, and its edges.
SHIP_V = [(0, 0, -1.4), (-1.3, -.05, .7), (1.3, -.05, .7), (0, .38, -.1), (0, .25, .8), (-.45, 0, .85), (.45, 0, .85),
          (0, -.25, .3), (-.95, .32, .75), (.95, .32, .75)]
SHIP_E = [(0, 1), (0, 2), (0, 3), (3, 4), (1, 5), (2, 6), (5, 6), (4, 5), (4, 6), (1, 3), (2, 3), (0, 7), (7, 1), (7, 2),
          (7, 5), (7, 6), (1, 8), (8, 5), (2, 9), (9, 6)]
# Arcade cabinet: side profile (depth, height), front towards the viewer; extruded to both sides.
CAB_P = [(-.5, -1.0), (.5, -1.0), (.5, -.2), (.72, -.1), (.42, .12), (.3, .72), (.48, .8), (.48, 1.0), (-.5, 1.0)]
CAB_W = .55
# Pixel invader (original design), 11 × 8, two animation frames for the last two rows. Bit 10 = leftmost column.
INV_ROWS = ["...X...X...", "....XXX....", "..XXXXXXX..", ".XX..X..XX.", "XXXXXXXXXXX", "X..XXXXX..X", "X.X..X..X.X", ".X.X...X.X."]
INV_ALT = {6: "X.X..X..X.X", 7: "X...X.X...X"}


def _bits(row):
    return sum(1 << (10 - i) for i, ch in enumerate(row) if ch == "X")


def _table(var_idx, out, rows, fmt):
    """if-chain: out = rows[var_idx]."""
    parts = []
    for i, r in enumerate(rows):
        parts.append(f"{'if' if i == 0 else 'else if'}({var_idx}=={float(i)}){{ {out}={fmt(r)}; }}")
    return " ".join(parts)


def _xf(v, w):
    """object point v → world w (scale, rotate X, Y, Z, move, push back)."""
    return (f"vec3 {w}={v}*sz; {w}.yz=mrx*{w}.yz; {w}.xz=mry*{w}.xz; {w}.xy=mrz*{w}.xy; "
            f"{w}+=off+vec3(0.,0.,4.6);")


_v3 = lambda t: f"vec3({float(t[0])},{float(t[1])},{float(t[2])})"
_v2 = lambda t: f"vec2({float(t[0])},{float(t[1])})"

SHIP_EA = _table("fe", "ia", [e[0] for e in SHIP_E], lambda x: f"{float(x)}")
SHIP_EB = _table("fe", "ib", [e[1] for e in SHIP_E], lambda x: f"{float(x)}")
SHIP_VA = _table("ia", "a", SHIP_V, _v3)
SHIP_VB = _table("ib", "b", SHIP_V, _v3)
CAB_PA = _table("ja", "pa2", CAB_P, _v2)
CAB_PB = _table("jb", "pb2", CAB_P, _v2)
INV_R0 = _table("ry", "rv", [_bits(r) for r in INV_ROWS], lambda x: f"{float(x)}")
INV_R1 = _table("ry", "rv", [_bits(INV_ALT.get(i, r)) for i, r in enumerate(INV_ROWS)], lambda x: f"{float(x)}")

SHAPES_BODY = """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float sh=floor(P(0)+.5); float N=floor(P(1)+.5); float sz=P(2)*(1.+P(19)*uLow*.35);
float tt=uT*P(5); float flat2=(sh<=1.||sh==9.)?0.:1.;
float ax=tt*P(10)+.35*flat2, ay=tt*P(11)+.55*flat2, az=tt*P(12);
vec3 off=vec3(P(13)*1.6,P(14),P(15)*2.5);
mat2 mrx=rot(ax), mry=rot(ay), mrz=rot(az);
vec3 c1=hsv2rgb(vec3(P(3),.75,1.)); vec3 c2=hsv2rgb(vec3(P(4),.75,1.));
float lw=.0015+.009*P(6); float og=P(7); float gm=P(8); float wp=P(9); float brk=P(16); float sg=P(17); float spk=P(18);
vec3 col=vec3(0.);
if(sh==9.){
  vec3 rd=vec3(p/1.8,1.); vec3 c0=off+vec3(0.,0.,4.6);
  vec3 ro2=-c0; ro2.xy=rot(-az)*ro2.xy; ro2.xz=rot(-ay)*ro2.xz; ro2.yz=rot(-ax)*ro2.yz;
  vec3 rd2=rd; rd2.xy=rot(-az)*rd2.xy; rd2.xz=rot(-ay)*rd2.xz; rd2.yz=rot(-ax)*rd2.yz;
  float tq=-ro2.z/(abs(rd2.z)<1e-4?1e-4:rd2.z);
  if(tq>0.){
    vec2 q=(rd2.xy*tq+ro2.xy)/sz;
    q+=sin(q.yx*4.+uT*1.3)*wp*.1;
    float spc=1.+brk*1.2;
    vec2 g=q/(.17*spc)+vec2(5.5,4.);
    vec2 gi=floor(g); vec2 lc=(fract(g)-vec2(.5))*spc;
    float ry=7.-gi.y; float rv=0.;
    float fr=step(.5,fract(uT*(.5+P(5)*.5)));
    if(fr<.5){ """ + INV_R0 + """ } else { """ + INV_R1 + """ }
    float inb=step(0.,gi.x)*step(gi.x,10.)*step(0.,gi.y)*step(gi.y,7.);
    float bit=gmod(floor(rv/pow(2.,10.-clamp(gi.x,0.,10.))),2.)*inb;
    float bx=max(abs(lc.x),abs(lc.y));
    float filled=1.-smoothstep(.40,.47,bx);
    float edgeL=1.-smoothstep(.0,.04+.06*P(6),abs(bx-.42));
    float px=mix(filled,edgeL,P(6))*bit;
    vec3 ec=hsv2rgb(vec3(mix(P(3),P(4),gi.y/7.),.8,1.));
    col+=ec*px*1.2;
    col+=ec*og*.45*bit*(1.-smoothstep(.45,.5+.6*og,bx));
    float bandX=fract(uT*(.25+P(5)*.3))*16.-2.5;
    float band=exp(-(g.x-bandX)*(g.x-bandX)*.6);
    col+=mix(vec3(1.),ec,.3)*sg*band*px*1.5;
    if(spk>.001&&sg>.001){
      for(int k=0;k<5;k++){ float fk=float(k); float ph=fract(uT*2.+fk*.2);
        vec2 kp=vec2(bandX+(hash(vec2(fk,floor(uT*2.+fk*.2)))-.5)*3.*spk*(.4+ph),hash(vec2(fk+7.,floor(uT*2.+fk*.2)))*8.-ph*spk*2.);
        col+=vec3(1.,.85,.6)*sg*spk*(1.-ph)*.04/(length(g-kp)+.04); }
    }
  }
} else {
  float L=1.+floor(gm*2.99);
  float M=N; float K=max(3.,min(3.+floor(gm*5.),floor(48./max(M,1.))));
  float cp=1.+floor(gm*2.99);
  float E=sh==0.?N*cp:(sh==1.?2.*N:(sh==2.?3.*N:(sh==3.?2.*N:(sh==4.?12.:(sh==5.?3.*N:(sh==6.?N*(2.*L+1.):(sh==7.?2.*M*K:(sh==8.?""" + f"{float(len(SHIP_E))}" + """:32.))))))));
  for(int i=0;i<96;i++){ float fe=float(i); if(fe>=E) break;
    vec3 a=vec3(0.), b=vec3(0.);
    if(sh==0.){ float ring=floor(fe/N); float j=fe-ring*N; float rr=1.-ring*.33;
      float a0=j/N*6.2831+1.5708, a1=(j+1.)/N*6.2831+1.5708; a=vec3(cos(a0),sin(a0),0.)*rr; b=vec3(cos(a1),sin(a1),0.)*rr; }
    else if(sh==1.){ float ri=.7-.5*gm; float a0=fe/N*3.14159+1.5708, a1=(fe+1.)/N*3.14159+1.5708;
      float r0=gmod(fe,2.)<.5?1.:ri; float r1=gmod(fe+1.,2.)<.5?1.:ri; a=vec3(cos(a0)*r0,sin(a0)*r0,0.); b=vec3(cos(a1)*r1,sin(a1)*r1,0.); }
    else if(sh==2.||sh==4.){ float nn=sh==4.?4.:N; float hh=sh==4.?.6:(.3+.7*gm); float rr=sh==4.?.85:1.; float ao=sh==4.?.7854:1.5708;
      float grp=floor(fe/nn); float j=fe-grp*nn; float a0=j/nn*6.2831+ao, a1=(j+1.)/nn*6.2831+ao;
      if(grp<.5){ a=vec3(cos(a0)*rr,hh,sin(a0)*rr); b=vec3(cos(a1)*rr,hh,sin(a1)*rr); }
      else if(grp<1.5){ a=vec3(cos(a0)*rr,-hh,sin(a0)*rr); b=vec3(cos(a1)*rr,-hh,sin(a1)*rr); }
      else { a=vec3(cos(a0)*rr,hh,sin(a0)*rr); b=vec3(cos(a0)*rr,-hh,sin(a0)*rr); } }
    else if(sh==3.){ float j=gmod(fe,N); float a0=j/N*6.2831+1.5708, a1=(j+1.)/N*6.2831+1.5708;
      a=vec3(cos(a0),-.55,sin(a0)); b=fe<N?vec3(cos(a1),-.55,sin(a1)):vec3(0.,.55+.6*gm,0.); }
    else if(sh==5.){ float grp=floor(fe/N); float j=fe-grp*N; float a0=j/N*6.2831, a1=(j+1.)/N*6.2831; float hh=.8+.6*gm;
      a=vec3(cos(a0),0.,sin(a0)); b=grp<.5?vec3(cos(a1),0.,sin(a1)):(grp<1.5?vec3(0.,hh,0.):vec3(0.,-hh,0.)); }
    else if(sh==6.){
      if(fe<L*N){ float ri=floor(fe/N); float j=fe-ri*N; float la=(ri+1.)/(L+1.)*3.14159-1.5708;
        float o0=j/N*6.2831, o1=(j+1.)/N*6.2831; a=vec3(cos(la)*cos(o0),sin(la),cos(la)*sin(o0)); b=vec3(cos(la)*cos(o1),sin(la),cos(la)*sin(o1)); }
      else { float e2=fe-L*N; float mm=floor(e2/(L+1.)); float s=e2-mm*(L+1.); float lo=mm/N*6.2831;
        float l0=s/(L+1.)*3.14159-1.5708, l1=(s+1.)/(L+1.)*3.14159-1.5708;
        a=vec3(cos(l0)*cos(lo),sin(l0),cos(l0)*sin(lo)); b=vec3(cos(l1)*cos(lo),sin(l1),cos(l1)*sin(lo)); } }
    else if(sh==7.){ float R=.72, r=.3; float u0=0., u1=0., v0=0., v1=0.;
      if(fe<M*K){ float ii=floor(fe/K); float jj=fe-ii*K; u0=ii/M*6.2831; u1=u0; v0=jj/K*6.2831; v1=(jj+1.)/K*6.2831; }
      else { float e2=fe-M*K; float jj=floor(e2/M); float ii=e2-jj*M; u0=ii/M*6.2831; u1=(ii+1.)/M*6.2831; v0=jj/K*6.2831; v1=v0; }
      a=vec3((R+r*cos(v0))*cos(u0),r*sin(v0),(R+r*cos(v0))*sin(u0)); b=vec3((R+r*cos(v1))*cos(u1),r*sin(v1),(R+r*cos(v1))*sin(u1)); }
    else if(sh==8.){ float ia=0., ib=0.; """ + SHIP_EA + " " + SHIP_EB + " " + SHIP_VA + " " + SHIP_VB + """
      a*=.75; b*=.75; }
    else { float W=""" + f"{CAB_W}" + """;
      vec2 pa2=vec2(0.), pb2=vec2(0.); float xa=0., xb=0.;
      if(fe<27.){ float grp=floor(fe/9.); float ja=fe-grp*9.; float jb=grp<1.5?gmod(ja+1.,9.):ja;
        """ + CAB_PA + " " + CAB_PB + """
        xa=grp<.5?-W:W; xb=grp<1.5?xa:W; if(grp>1.5) xa=-W;
        a=vec3(xa,pa2.y,-pa2.x); b=vec3(xb,pb2.y,-pb2.x); }
      else { vec3 s0=vec3(0.,.12,-.42), s1=vec3(0.,.72,-.3); float k=fe-27.;
        vec3 lo=mix(s0,s1,.12), hi=mix(s0,s1,.88); float sx=W*.72;
        if(k<.5){ a=lo+vec3(-sx,0.,0.); b=lo+vec3(sx,0.,0.); }
        else if(k<1.5){ a=hi+vec3(-sx,0.,0.); b=hi+vec3(sx,0.,0.); }
        else if(k<2.5){ a=lo+vec3(-sx,0.,0.); b=hi+vec3(-sx,0.,0.); }
        else if(k<3.5){ a=lo+vec3(sx,0.,0.); b=hi+vec3(sx,0.,0.); }
        else { a=vec3(-W*.4,-.05,-.62); b=vec3(-W*.4,.12,-.62); } }
      a*=.85; b*=.85; }
    if(wp>.001){ a+=sin(a.yzx*3.+uT*1.3)*wp*.18; b+=sin(b.yzx*3.+uT*1.3)*wp*.18; }
    float hh2=hash(vec2(fe,3.7));
    if(brk>.001){ vec3 mid=(a+b)*.5;
      vec3 dirm=normalize(mid+vec3(.001,.002,.003));
      vec3 da=a-mid, db=b-mid; float ra=brk*(hh2-.5)*4.; mat2 r1=rot(ra), r2=rot(ra*.7);
      da.xy=r1*da.xy; db.xy=r1*db.xy; da.yz=r2*da.yz; db.yz=r2*db.yz;
      mid+=dirm*brk*(.5+hh2)*(1.+.15*sin(uT*1.7+fe));
      a=mid+da; b=mid+db; }
    """ + _xf("a", "wa") + " " + _xf("b", "wb") + """
    float za=max(wa.z,.3), zb=max(wb.z,.3);
    vec2 sa=wa.xy*1.8/za, sb=wb.xy*1.8/zb;
    vec2 pa=p-sa, ba=sb-sa; float h=clamp(dot(pa,ba)/max(dot(ba,ba),1e-6),0.,1.);
    float d=length(pa-ba*h);
    float dep=clamp(1.25-(mix(za,zb,h)-3.6)*.35,.35,1.2);
    vec3 ec=mix(c1,c2,.5+.5*sin(6.2831*(fe/max(E,1.)+h*.2)));
    float core=1.-smoothstep(lw*.4,lw*1.6,d);
    float glow=og*.0045/(d+.004);
    col+=ec*(core*1.3+glow)*dep;
    if(sg>.001){
      float s=fract(uT*(.25+P(5)*.35)+hh2);
      vec2 sp=mix(sa,sb,s); float ds=length(p-sp);
      float tr=(1.-smoothstep(0.,.3,s-h))*step(h,s);
      col+=mix(vec3(1.),ec,.35)*sg*(.0035/(ds+.0025)+core*tr*1.5)*dep;
      if(spk>.001){
        for(int k=0;k<3;k++){ float fk=float(k); float cyc=uT*3.+hh2*7.+fk*.33; float ph=fract(cyc);
          vec2 sd=vec2(hash(vec2(fe+fk*13.,floor(cyc))),hash(vec2(fk+fe*1.7,floor(cyc)+5.)))-vec2(.5);
          vec2 kp=sp+sd*spk*.18*ph+vec2(0.,-.04*ph*ph*spk);
          col+=vec3(1.,.85,.6)*sg*spk*(1.-ph)*.0012/(length(p-kp)+.0012); }
      }
    }
  }
  if(sh==8.){ vec3 en=vec3(0.,.08,.86)*.75; """ + _xf("en", "we") + """
    vec2 se=we.xy*1.8/max(we.z,.3); float fl=.8+.2*sin(uT*31.)+P(19)*uLevel;
    col+=c2*fl*.012/(length(p-se)+.008); }
}
col*=1.+P(19)*uLevel*.8;
OUT(vec4(col,1.));"""

SHAPES = ("gshape", "Generated Shapes", 0x00E5FF,
          [("Shape", 0, 10, 4), ("Sides", 3, 12, 6), ("Size", .2, 2, .8), ("Hue", 0, 1, .52), ("Hue 2", 0, 1, .85),
           ("Speed", 0, 3, 1), ("Wireframe", 0, 1, .35), ("Outline", 0, 1, .4), ("Geometry", 0, 1, .4), ("Warp", 0, 1, 0),
           ("Spin X", -2, 2, .2), ("Spin Y", -2, 2, .5), ("Spin Z", -2, 2, 0), ("Move X", -1, 1, 0), ("Move Y", -1, 1, 0),
           ("Move Z", -1, 1, 0), ("Break Apart", 0, 1, 0), ("Surge", 0, 1, 0), ("Sparks", 0, 1, .5), ("Audio", 0, 1, .5)],
          SHAPES_BODY)

# ------------------------------------------------------------------------------------------------ landscapes
LAND_NAMES = ["Synth Grid", "Mountains", "Ocean", "Canyon"]
_HEIGHT = """
  float hn=vnoise(q.xz*.25)+.5*vnoise(q.xz*.52+vec2(3.1,7.7));
  float h=0.;
  if(st==0.){ h=(hn*1.6-.5)*hgt*smoothstep(.8,4.,abs(q.x-ro.x)); }
  else if(st==1.){ h=hn*hn*hgt*2.4-.5; }
  else if(st==2.){ h=(sin(q.x*.8+uT*1.3)*.25+sin(q.z*.6+uT*.9+q.x*.3)*.35+sin((q.x+q.z)*1.7-uT*2.)*.1)*hgt-.3; }
  else { h=hgt*1.8*smoothstep(.8,3.5,abs(q.x-ro.x+sin(q.z*.3)*1.5))*(.6+.4*hn)-.6; }
  vec2 cell=floor(q.xz*den*.25); float hb=hash(cell);
  h+=brk*(hb-.3)*1.2*(.5+.5*sin(uT*1.5+hb*6.2831));"""
LAND_BODY = """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float st=floor(P(0)+.5); float hgt=P(1)*(1.+P(18)*uLow*.5); float den=P(2); float brk=P(14); float sg=P(15); float spk=P(16);
float tt=uT*P(5);
vec3 ro=vec3(P(10)*3.,.9+P(11)*1.5,tt*2.);
vec3 rd=vec3(p.x,p.y-.18,1.2);
rd.y+=rd.x*rd.x*P(8)*.35-P(8)*.05;
rd=normalize(rd); rd.xz=rot(sin(uT*.25)*P(9)*.6)*rd.xz;
float t=.2; float hit=0.; vec3 q=ro; float hl=0.;
for(int i=0;i<56;i++){
  q=ro+rd*t;""" + _HEIGHT + """
  hl=h; float dh=q.y-h;
  if(dh<.002*t){ hit=1.; break; }
  t+=max(.04,dh*.45);
  if(t>40.) break;
}
vec3 c1=hsv2rgb(vec3(P(3),.8,1.)); vec3 c2=hsv2rgb(vec3(P(4),.75,1.));
vec3 sky=mix(c2*.05,c2*.22,smoothstep(.35,-.1,p.y));
vec3 col=sky;
float sunR=.08+.2*P(12);
vec2 sc=p-vec2(0.,.18);
float sun=1.-smoothstep(sunR-.005,sunR,length(sc));
float stripes=step(.5,fract((sc.y+uT*.02)*28.))+step(0.,sc.y);
col+=mix(c2,c1,clamp(.5-sc.y*4.,0.,1.))*sun*min(stripes,1.)*P(12)*1.4;
col+=c2*P(12)*.08/(length(sc)+.05)*.4;
vec2 sg2=floor(p*240.); float star=step(.996,hash(sg2))*(.5+.5*sin(uT*3.+hash(sg2+3.)*20.));
col+=vec3(star)*P(13)*step(.05,p.y);
if(hit>.5){
  vec2 gg=q.xz*den*.25; vec2 gf=abs(fract(gg)-vec2(.5));
  float gap=brk*.22; float inTile=step(gap,.5-max(gf.x,gf.y));
  float lwg=(.01+.06*P(6))*(1.+t*.04);
  float ln=1.-smoothstep(lwg,lwg*2.,min(gf.x,gf.y));
  float fade=exp(-t*.06*(.3+P(17)));
  vec3 ec=mix(c1,c2,clamp(hl*.45+.35,0.,1.));
  vec3 g=ec*.07*inTile+ec*ln*1.4*inTile;
  g+=ec*P(7)*.03/(min(gf.x,gf.y)+.03)*inTile;
  float band=1.-smoothstep(0.,.07,abs(fract(q.z*.04-uT*(.3+P(5)*.25))-.5));
  float zl=1.-smoothstep(lwg,lwg*2.,gf.x);
  g+=mix(vec3(1.),c2,.3)*sg*band*(zl*2.+.15)*inTile;
  col=mix(col,g,fade);
}
if(spk>.001&&sg>.001){
  for(int k=0;k<6;k++){ float fk=float(k); float cyc=uT*1.5+fk*.17; float ph=fract(cyc);
    vec2 kp=vec2(hash(vec2(fk,floor(cyc)))-.5,-.05-hash(vec2(fk+9.,floor(cyc)))*.4)*vec2(uRes.x/uRes.y,1.)+vec2(0.,ph*.12*spk);
    col+=vec3(1.,.85,.6)*sg*spk*(1.-ph)*.0015/(length(p-kp)+.0015); }
}
col*=1.+P(18)*uLevel*.6;
OUT(vec4(col,1.));"""

LANDS = ("gland", "Generated Landscapes", 0xFF4FD8,
         [("Landscape", 0, 3, 0), ("Height", 0, 2, 1), ("Geometry", 4, 40, 14), ("Hue", 0, 1, .85), ("Hue 2", 0, 1, .55),
          ("Speed", 0, 3, 1), ("Wireframe", 0, 1, .3), ("Outline", 0, 1, .4), ("Warp", 0, 1, .2), ("Turn", 0, 1, .2),
          ("Move X", -1, 1, 0), ("Move Y", -1, 1, 0), ("Sun", 0, 1, .7), ("Stars", 0, 1, .5), ("Break Apart", 0, 1, 0),
          ("Surge", 0, 1, 0), ("Sparks", 0, 1, .5), ("Fog", 0, 1, .4), ("Audio", 0, 1, .5)],
         LAND_BODY)

# ------------------------------------------------------------------------------------------------ faces
FACE_NAMES = ["Wire Head", "Mask", "Robot", "Alien"]


def _face_sdf(pos, out):
    """Distance to the selected face at object point `pos` → float `out` (inline, no functions in the dialect)."""
    return f"""{{ vec3 q={pos};
  float band=floor(q.y*5.); q.xz+=(vec2(hash(vec2(band,9.)),hash(vec2(band,3.)))-vec2(.5))*brk*.9;
  q+=sin(q.yzx*4.+uT)*wp*.08;
  float dd=0.;
  if(fc<1.5){{
    vec3 hq=q; hq.x*=1.+max(0.,-q.y-.15)*.7;
    dd=(length(hq/vec3(.72,.95,.82))-1.)*.72;
    float ns=(length((q-vec3(0.,-.05,-.8))/vec3(.11,.24,.16))-1.)*.11;
    float kk=.08; float hs=clamp(.5+.5*(ns-dd)/kk,0.,1.); dd=mix(ns,dd,hs)-kk*hs*(1.-hs);
    float ey=length(vec3(abs(q.x)-.28,q.y-.16,q.z+.72))-.14; dd=max(dd,-ey);
    float mo=(length((q-vec3(0.,-.46,-.74))/vec3(.24,.025+.11*mopen,.2))-1.)*.025; dd=max(dd,-mo);
    if(fc>.5){{ dd=max(abs(dd)-.02,q.z+.05); }}
  }} else if(fc<2.5){{
    vec3 bq=abs(q)-vec3(.62,.78,.62); dd=length(max(bq,vec3(0.)))+min(max(bq.x,max(bq.y,bq.z)),0.)-.12;
    float an=length(q-vec3(0.,clamp(q.y,.9,1.25),0.))-.035; dd=min(dd,an); dd=min(dd,length(q-vec3(0.,1.3,0.))-.08);
    vec3 vq=abs(q-vec3(0.,.2,-.74))-vec3(.45,.08+.02*(1.-blink),.1); dd=max(dd,-(length(max(vq,vec3(0.)))+min(max(vq.x,max(vq.y,vq.z)),0.)));
    vec3 mq=abs(q-vec3(0.,-.38,-.74))-vec3(.3,.02+.08*mopen,.1); dd=max(dd,-(length(max(mq,vec3(0.)))+min(max(mq.x,max(mq.y,mq.z)),0.)));
  }} else {{
    vec3 aq=q-vec3(0.,.15,0.); aq.x*=1.+max(0.,-aq.y)*1.5; aq.z*=1.+max(0.,-aq.y)*.6;
    dd=(length(aq/vec3(.82,1.05,.85))-1.)*.8;
    float mo=(length((q-vec3(0.,-.62,-.55))/vec3(.12,.012+.05*mopen,.2))-1.)*.012; dd=max(dd,-mo);
  }}
  {out}=dd; }}"""


FACE_BODY = """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float fc=floor(P(0)+.5); float den=P(1); float sz=P(2)*(1.+P(19)*uLow*.25);
float tt=uT*P(5); float wp=P(10); float brk=P(16); float sg=P(17); float spk=P(18);
float ax=tt*P(11), ay=tt*P(12)+sin(uT*.4)*.25, az=tt*P(13);
float mopen=clamp(P(8)*(.6+.4*sin(uT*2.))+P(19)*uLevel*.5,0.,1.);
float bl=fract(uT*(.15+P(9)*.6)); float blink=P(9)>.01?step(.94,bl):0.;
vec3 off=vec3(P(14)*1.6,P(15),0.);
vec3 ro=vec3(0.,0.,-3.2)-off; vec3 rd=normalize(vec3(p,1.6));
ro.xy=rot(-az)*ro.xy; ro.xz=rot(-ay)*ro.xz; ro.yz=rot(-ax)*ro.yz;
rd.xy=rot(-az)*rd.xy; rd.xz=rot(-ay)*rd.xz; rd.yz=rot(-ax)*rd.yz;
ro/=sz;
float t=0.; float hit=0.; float mind=10.; vec3 qh=ro;
for(int i=0;i<60;i++){
  vec3 pos=ro+rd*t; float d=0.;
  """ + _face_sdf("pos", "d") + """
  mind=min(mind,d);
  if(d<.002){ hit=1.; qh=pos; break; }
  t+=d*.75;
  if(t>8.) break;
}
vec3 c1=hsv2rgb(vec3(P(3),.8,1.)); vec3 c2=hsv2rgb(vec3(P(4),.75,1.));
vec3 col=vec3(0.);
if(hit>.5){
  float e=.004; float d0=0., dx=0., dy=0., dz=0.;
  """ + _face_sdf("qh", "d0") + "\n  " + _face_sdf("qh+vec3(e,0.,0.)", "dx") + "\n  " + _face_sdf("qh+vec3(0.,e,0.)", "dy") + "\n  " + _face_sdf("qh+vec3(0.,0.,e)", "dz") + """
  vec3 nrm=normalize(vec3(dx-d0,dy-d0,dz-d0)+vec3(1e-5));
  float lit=clamp(dot(nrm,normalize(vec3(-.4,.5,-.8))),0.,1.);
  float fres=pow(1.-clamp(dot(nrm,-rd),0.,1.),2.);
  float lw=.004+.02*P(6);
  float cy=abs(fract(qh.y*den*.5)-.5)/(den*.5);
  float ang=atan2(qh.x,-qh.z); float cm=abs(fract(ang/6.2831*den)-.5)/den*6.2831*length(qh.xz);
  float wire=max(1.-smoothstep(lw,lw*2.,cy),(1.-smoothstep(lw,lw*2.,cm))*.7);
  vec3 ec=mix(c1,c2,clamp(qh.y*.5+.5,0.,1.));
  col=ec*(.06+.18*lit)+ec*wire*1.5+c2*fres*.35;
  float band=1.-smoothstep(0.,.09,abs(qh.y-(fract(uT*(.2+P(5)*.3))*2.6-1.3)));
  col+=mix(vec3(1.),c2,.3)*sg*band*(wire*2.5+.25);
  if(spk>.001) col+=vec3(1.,.85,.6)*step(.985,hash(floor(p*180.)+floor(uT*20.)))*band*spk*sg*2.;
  float eyeG=0.;
  if(fc>1.5&&fc<2.5) eyeG=step(abs(qh.y-.2),.09)*step(qh.z,-.55)*step(abs(qh.x),.47);
  if(fc>2.5){ vec2 eq=vec2(abs(qh.x)-.32,qh.y-.08); eq=rot(-.45)*eq; eyeG=1.-smoothstep(.9,1.,length(eq/vec2(.24,.1))); col*=1.-eyeG*.85; }
  col+=c2*eyeG*(1.-blink)*1.6*(1.+P(19)*uHigh);
}
col+=c1*P(7)*.035/(max(mind,0.)+.035)*(1.-hit);
col*=1.+P(19)*uLevel*.6;
OUT(vec4(col,1.));"""

FACES = ("gface", "Generated Faces", 0xB7FF3D,
         [("Face", 0, 3, 0), ("Detail", 4, 30, 14), ("Size", .4, 1.6, 1), ("Hue", 0, 1, .48), ("Hue 2", 0, 1, .8),
          ("Speed", 0, 3, 1), ("Wireframe", 0, 1, .3), ("Outline", 0, 1, .5), ("Expression", 0, 1, .2), ("Blink", 0, 1, .3),
          ("Warp", 0, 1, 0), ("Spin X", -2, 2, 0), ("Spin Y", -2, 2, .3), ("Spin Z", -2, 2, 0), ("Move X", -1, 1, 0),
          ("Move Y", -1, 1, 0), ("Break Apart", 0, 1, 0), ("Surge", 0, 1, 0), ("Sparks", 0, 1, .5), ("Audio", 0, 1, .5)],
         FACE_BODY)

GENERATE_GENS = [SHAPES, LANDS, FACES]
for _g in GENERATE_GENS:
    assert len(_g[3]) <= 20, (_g[0], len(_g[3]))
