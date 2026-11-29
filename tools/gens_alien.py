"""Alien Intelligence (2D members of the family): Alien Eyes and Alien Mind. Same portable dialect as
tools/shaderlib.py. Original procedural designs."""

# Almond eye at centre C, size S, slant A, blink B (1 open … 0 shut), seed H. Adds into col / acc.
_EYE = """
  { vec2 e=rot(EA)*(uv-EC)/ES; e.y/=max(EB,.03);
    float k=.62, r=1.;  // lens of two circles: width ≈ 1.57, height .76
    float dl=max(length(e-vec2(0.,-k))-r,length(e-vec2(0.,k))-r)*ES*max(EB,.03);
    float px=1.5/uRes.y;
    vec2 g=vec2(sin(uT*.55+EH*7.)*.35,cos(uT*.43+EH*5.)*.12)*P(GAZE)*ES;
    vec2 pe=uv-EC-g; float pr=length(pe)/ES;
    float inside=1.-smoothstep(-px,px,dl);
    float edge=1.-smoothstep(0.,px*2.5,abs(dl));
    float rings=.5+.5*sin(pr*P(IRIS)*30.-uT*3.-EH*9.);
    vec3 ic=hsv2rgb(vec3(hue+EH*.15+pr*.4,.8,1.));
    vec3 ec=vec3(.01,.012,.02)+ic*rings*smoothstep(.55,.1,pr)*.55*P(IRIS);
    ec+=ic*smoothstep(.16,.0,pr)*(P(PUP)*2.)*(1.+aud*1.5);
    ec+=vec3(1.)*smoothstep(.07,.0,length(uv-EC-vec2(-.18,.1)*ES*vec2(1.,EB)))*.9;
    col=col*(1.-inside)+ec*inside*EF;
    col+=hsv2rgb(vec3(hue+.5,.7,1.))*edge*EF*.9;
    acc+=exp(-max(dl,0.)/(ES*.25))*EF*inside*0.+exp(-max(dl,0.)/(ES*.35))*EF*.12; }
"""

def _eye(c, s, a, b, h, f):
    return (_EYE.replace("EC", c).replace("ES", s).replace("EA", a).replace("EB", b).replace("EH", h).replace("EF", f)
            .replace("GAZE", "2").replace("IRIS", "5").replace("PUP", "4"))

ALIENEYES = ("alieneyes", "Alien Eyes", 0x5CFF9A,
 [("Variant",0,3,0),("Count",3,16,8),("Gaze",0,1,.6),("Blink",0,16,4),("Pupil Glow",0,2,1),("Iris",0,1,.6),
  ("Size",.3,2,1),("Spin",-1,1,.15),("Hue",0,1,.35),("Glow",0,1,.6),("Audio",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float hue=P(8)+uT*.01; float aud=P(10)*(uLow*.8+uBeat*.3);
vec3 col=vec3(0.); float acc=0.;
float bp0=P(3)>.01?fract(uPhase/max(P(3),.25)):.5;
if(vr<.5){
  // the pair, in the outline of a head
  vec2 hp=uv-vec2(0.,.08); float hd=length(hp/vec2(.42,.5))-1.; float ch=length((uv-vec2(0.,-.3))/vec2(.2,.26))-1.;
  float hs=min(hd*.42,ch*.2); col+=hsv2rgb(vec3(hue+.5,.6,1.))*(1.-smoothstep(0.,.006,abs(hs)))*.6;
  col+=hsv2rgb(vec3(hue,.5,.25))*smoothstep(.0,-.15,hs)*.25;
  float bl=1.-smoothstep(.9,.95,bp0)+smoothstep(.95,1.,bp0);
""" + _eye("vec2(-.17,.0)", "(.14*P(6)*(1.+aud*.04))", ".45", "bl", ".1", "1.") + _eye("vec2(.17,.0)", "(.14*P(6)*(1.+aud*.04))", "-.45", "bl", ".6", "1.") + """
}
else if(vr<1.5){
  // a swarm of eyes, each blinking on its own
  vec2 gp=uv*3./P(6); vec2 ip=floor(gp);
  for(int j=-1;j<=1;j++){ for(int i=-1;i<=1;i++){
    vec2 cc=ip+vec2(float(i),float(j)); float h=hash(cc); float h2=hash(cc+vec2(3.1,7.7));
    if(h2>.15+P(1)*.05){
    vec2 cen=(cc+vec2(.5)+(vec2(h,h2)-vec2(.5))*.4)*P(6)/3.; float sz=(.05+.06*h)*P(6);
    float bp=fract(uPhase/max(P(3),.25)+h*.7); float bl=P(3)>.01?1.-smoothstep(.85,.92,bp)+smoothstep(.92,1.,bp):1.;
""" + _eye("cen", "sz", "(h-.5)*1.2", "bl", "h", "1.") + """
    } } }
}
else if(vr<2.5){
  // third-eye mandala: rings of eyes around one great eye
  float n=floor(P(1)); vec2 rp=rot(uT*P(7))*uv;
  for(int i=0;i<16;i++){ if(float(i)>=n) break; float fi=float(i);
    float a=fi/n*6.2831; vec2 cen=vec2(cos(a),sin(a))*.33; float bp=fract(uPhase/max(P(3),.25)+fi/n);
    float bl=P(3)>.01?1.-smoothstep(.85,.92,bp)+smoothstep(.92,1.,bp):1.;
    vec2 keep=uv; uv=rp;
""" + _eye("cen", "(.065*P(6))", "-a+1.5708", "bl", "fi/n", "1.") + """
    uv=keep; }
  float bl=1.-smoothstep(.9,.95,bp0)+smoothstep(.95,1.,bp0);
""" + _eye("vec2(0.)", "(.13*P(6)*(1.+aud*.06))", "0.", "bl", ".5", "1.") + """
  float rr=length(uv); col+=hsv2rgb(vec3(hue+.25,.7,1.))*(1.-smoothstep(0.,.004,abs(rr-.45-.01*sin(atan2(uv.y,uv.x)*n+uT*2.))))*.7;
}
else {
  // watchers in the dark: pairs open on the beat, stare, and fade
  float n=floor(P(1));
  for(int i=0;i<16;i++){ if(float(i)>=n) break; float fi=float(i);
    float ep=floor(uPhase/4.+fi*.37); float h=hash(vec2(fi,ep)); float h2=hash(vec2(ep,fi+3.));
    float lp=fract(uPhase/4.+fi*.37); float fade=smoothstep(0.,.15,lp)*smoothstep(1.,.7,lp);
    vec2 cen=(vec2(h,h2)-vec2(.5))*vec2(uRes.x/uRes.y*.85,.8); float sz=(.03+.04*hash(vec2(h,fi)))*P(6);
    float bl=smoothstep(0.,.12,lp);
""" + _eye("cen-vec2(sz*1.3,0.)", "sz", ".4", "bl", "h", "fade") + _eye("cen+vec2(sz*1.3,0.)", "sz", "-.4", "bl", "h", "fade") + """
  }
}
col+=hsv2rgb(vec3(hue,.7,1.))*acc*P(9);
OUT(vec4(col,1.));""")

ALIENMIND = ("alienmind", "Alien Mind", 0x8A7CFF,
 [("Variant",0,3,0),("Nodes",8,40,28),("Fire",0,4,1),("Spin",-1,1,.1),("Size",.5,1.5,1),("Pulse",0,1,.6),
  ("Line",0,1,.4),("Hue",0,1,.7),("Cycle",0,1,.2),("Glow",0,1,.6),("Audio",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.)/P(4);
float vr=floor(P(0)+.5); float hue=P(7)+uT*P(8)*.05; float aud=P(10)*(uLow*.8+uBeat*.3); float px=1./uRes.y/P(4);
vec3 col=vec3(0.);
// the alien cranium outline (front view)
float hd=length((uv-vec2(0.,.1))/vec2(.36,.4))-1.; float ch=length((uv-vec2(0.,-.22))/vec2(.17,.24))-1.;
float hs=min(hd*.36,ch*.17); float inside=smoothstep(.01,-.01,hs);
vec3 c1=hsv2rgb(vec3(hue,.7,1.)); vec3 c2=hsv2rgb(vec3(hue+.4,.75,1.));
col+=c1*(1.-smoothstep(0.,px*2.5*(1.+P(6)*2.),abs(hs)))*.8;
if(vr<.5){
  // neurons: nodes inside the skull, each wired to two others; signals race along on the beat
  float n=floor(P(1));
  for(int i=0;i<40;i++){ if(float(i)>=n) break; float fi=float(i);
    vec2 a=vec2(hash(vec2(fi*1.618+.37,fi*.29+1.3)),hash(vec2(fi*.733+5.1,fi*1.11+.7)))*vec2(.62,.62)-vec2(.31,.2); a=rot(sin(uT*P(3)+fi)*.15)*a; a.y+=.08;
    float nd=length(uv-a); float fire=pow(fract(uPhase*P(2)*.25+hash(vec2(fi,5.))),8.);
    col+=c2*(smoothstep(.012,.0,nd)*(.5+fire*2.)+.0015/(nd*nd+.0015)*.08*(1.+fire*3.))*P(9);
    for(int k=1;k<3;k++){ float fj=floor(hash(vec2(fi,float(k)*9.))*n);
      vec2 b=vec2(hash(vec2(fj*1.618+.37,fj*.29+1.3)),hash(vec2(fj*.733+5.1,fj*1.11+.7)))*vec2(.62,.62)-vec2(.31,.2); b=rot(sin(uT*P(3)+fj)*.15)*b; b.y+=.08;
      vec2 pa=uv-a, ba=b-a; float hh=clamp(dot(pa,ba)/max(dot(ba,ba),1e-5),0.,1.); float sd=length(pa-ba*hh);
      float sig=fract(uPhase*P(2)*.5+hash(vec2(fi,float(k)))); float spark=smoothstep(.08,.0,abs(hh-sig))*step(.4,hash(vec2(fi+float(k),floor(uPhase))));
      col+=c1*(1.-smoothstep(0.,px*1.5*(1.+P(6)*2.),sd))*(.25+spark*1.6+aud*.6); } }
  col*=.4+.6*inside+.0;
}
else if(vr<1.5){
  // hive: a hex lattice of minds, a wave of thought crossing it on every beat
  vec2 g=uv*9.; vec2 s=vec2(1.,1.732); vec2 ga=gmod(g,s)-s*.5; vec2 gb=gmod(g-s*.5,s)-s*.5; vec2 gq=dot(ga,ga)<dot(gb,gb)?ga:gb; vec2 cid=g-gq;
  float hx=max(abs(gq.x)*.866+abs(gq.y)*.5,abs(gq.y))-.42; float r=length(cid/9.);
  float wave=pow(.5+.5*sin(r*14.-uPhase*3.1416*P(2)),6.)*(.3+P(5));
  col+=c2*(1.-smoothstep(0.,.06,abs(hx)))*(.25+wave*1.5)*(.5+.5*inside);
  col+=c1*smoothstep(.15,.0,length(gq))*(wave*2.+aud)*hash(cid);
}
else if(vr<2.5){
  // telepathy: waves of thought flowing out from the head
  float w=sin(hs*60.-uT*4.-uPhase*P(2)*1.5)*.5+.5; float far=exp(-max(hs,0.)*3.5);
  col+=c2*smoothstep(.75,.95,w)*far*step(0.,hs)*(1.+aud);
  vec2 e1=rot(.45)*(uv-vec2(-.13,0.)); vec2 e2=rot(-.45)*(uv-vec2(.13,0.));
  float ey=min(length(e1/vec2(.11,.045)),length(e2/vec2(.11,.045)));
  col+=c1*smoothstep(1.,.6,ey)*(1.+P(5)*uBeat*2.);
}
else {
  // thought glyphs: rings of signs orbiting the head
  for(int k=0;k<3;k++){ float fk=float(k); float rr=.48+fk*.12; float a=atan2(uv.y,uv.x)+uT*P(3)*(fk+1.)*(gmod(fk,2.)>.5?-1.:1.);
    float seg=floor(a/6.2831*(18.+fk*6.)); float la=fract(a/6.2831*(18.+fk*6.))-.5; float lr=(length(uv)-rr)/.045;
    vec2 gp=vec2(la*1.6,lr); vec2 cell=floor((gp+vec2(.5))*3.); float on=step(.45,hash(cell+vec2(seg,fk*7.)))*step(abs(gp.x),.45)*step(abs(gp.y),.45);
    float flick=step(.2,hash(vec2(seg,floor(uPhase*P(2)+fk))));
    col+=(gmod(fk,2.)>.5?c1:c2)*on*flick*(.6+aud); }
  col+=c2*inside*.08;
}
col+=c1*exp(-abs(hs)*20.)*P(9)*.25*(1.+P(5)*uBeat);
OUT(vec4(col,1.));""")

ALIEN_2D = [ALIENEYES, ALIENMIND]
