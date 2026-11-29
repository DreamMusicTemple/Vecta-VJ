"""Vector Geometry (Vector Solids, Vector Corridor, Math Sculpture) and Alien Worlds (Alien Horizon,
Dimensional Portal). Same portable dialect as tools/shaderlib.py. Original procedural designs in the spirit of
1980s vector displays and synthwave graphics."""
from gens_3d import _norm_loop
from gens_ufo import LCOL, STARS

CAT_GEO = "Vector Geometry"
CAT_WORLDS = "Alien Worlds"

# ---------------------------------------------------------------- Vector Solids: true edge-list wireframes
# Vertex `fi` of the current variant → canonical position u (4D for the tesseract), then rotated / projected.
_VERT = """{ float b0=gmod(FI,2.), b1=gmod(floor(FI/2.),2.), b2=gmod(floor(FI/4.),2.), b3=gmod(floor(FI/8.),2.);
  vec4 u=vec4(b0,b1,b2,b3)*2.-vec4(1.);
  if(vr==2.){ float a=FI*1.5708+.7854; u=FI>3.5?vec4(0.,1.15,0.,0.):vec4(cos(a)*1.3,-.7,sin(a)*1.3,0.); }
  if(vr==3.){ float axi=floor(FI/2.); float sg=b0*2.-1.; u=vec4(axi==0.?sg:0.,axi==1.?sg:0.,axi==2.?sg:0.,0.)*1.35; }
  if(vr==5.){ float g=floor(FI/4.); float sa=b0*2.-1.; float sb=b1*2.-1.; vec3 w=vec3(0.,sa,sb*1.618); w=g==1.?w.yzx:(g==2.?w.zxy:w); u=vec4(w*.72,0.); }
  vec3 w3=u.xyz;
  if(vr==6.){ vec4 r4=u; r4.xw=rot(uT*P(2)*.7+fc)*r4.xw; r4.yz=rot(uT*P(3)*.5)*r4.yz; float k=1.6/(2.8-r4.w); w3=r4.xyz*k*.75; }
  w3.yz=rot(ax)*w3.yz; w3.xz=rot(ay)*w3.xz; w3.xy=rot(az)*w3.xy;
  vec3 wp=w3*sz+off+vec3(0.,0.,4.6);
  float pz=max(wp.z,.2); float pf=1.8/pz; pf=pf+(1.8/4.6-pf)*(1.-P(7));
  OUTV=vec3(wp.xy*pf,pz); OUTU=u; }
"""

_CANON_END = "  vec3 w3=u.xyz;"
def _canon(idx, outu):
    """Canonical vertex only (used for the edge test)."""
    head = _VERT.split(_CANON_END)[0]
    return head.replace("FI", idx) + f"  {outu}=u; }}\n"

def _proj(u, outv):
    """Projection of an already known canonical vertex."""
    tail = _VERT.split(_CANON_END)[1]
    return "{ vec4 u=" + u + "; vec3 w3=u.xyz;" + tail.replace("OUTV", outv).replace("OUTU=u;", "")

def _vert(idx, outv, outu):
    return _VERT.replace("FI", idx).replace("OUTV", outv).replace("OUTU", outu)

SOLIDS = ("vectorsolids", "Vector Solids", 0x00FFD0,
 [("Variant",0,7,0),("Style",0,9,0),("Spin X",-2,2,.35),("Spin Y",-2,2,.5),("Spin Z",-2,2,.1),("Size",.3,2,.7),
  ("Copies",1,6,1),("Perspective",0,1,.8),("Pulse",0,1,.5),("Hue",0,1,.48),("Glow",0,1,.6),("Line",0,1,.4)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float hue=P(9); float fr=0.; vec3 oq=vec3(uv,0.);
""" + LCOL(fr="0.", y="uv.y") + """
float px=1./uRes.y; float lw=px*(.8+P(11)*3.);
vec3 col=vec3(0.);
float nv=vr==2.?5.:(vr==3.?6.:(vr==5.?12.:(vr==6.?16.:8.)));
float nC=vr==7.?6.:(vr==1.?max(4.,floor(P(6))):floor(P(6)));
for(int c=0;c<6;c++){ if(float(c)>=nC) break; float fc=float(c);
  vec3 off=nC>1.5?vec3(cos(fc/nC*6.2831+uT*.3)*1.7,sin(fc*1.7+uT*.4)*.5,sin(fc/nC*6.2831+uT*.3)*1.2):vec3(0.);
  float sz=P(5)*(1.+uBeat*.18*P(8))*(nC>1.5?.5:1.);
  if(vr==1.){ off=vec3(0.); sz=P(5)*(1.-fc*.2)*(1.+uBeat*.18*P(8)*(1.-fc*.2)); }
  if(vr==7.){ float hc=hash(vec2(fc,7.3)); float zc=fract(uT*.12*(.5+hc)+hc)*14.-6.; off=vec3((hash(vec2(fc,1.))-.5)*5.,(hash(vec2(fc,2.))-.5)*2.6,-zc); sz=.35; }
  float ax=uT*P(2)+fc*.7, ay=uT*P(3)+fc*1.3, az=uT*P(4)+fc*.4; if(vr==1.){ ax*=1.+fc*.35; ay*=1.-fc*.25; }
  vec3 tint=hsv2rgb(vec3(hue+fc*.08,.75,1.));
  vec3 lc0=sty==0.?tint:lcol;
  for(int i=0;i<16;i++){ float fi=float(i); if(fi>=nv) break;
    vec3 A=vec3(0.); vec4 ua=vec4(0.);
""" + _vert("fi", "A", "ua") + """
    float dv=length(uv-A.xy); col+=lc0*(1.-smoothstep(lw*1.5,lw*3.,dv))*(sty==9.?1.4:.5)/(.6+A.z*.12);
    if(sty!=9.){
    for(int j=0;j<16;j++){ float fj=float(j); if(fj>=nv) break; if(fj<=fi) continue;
      vec3 B=vec3(0.); vec4 ub=vec4(0.);
""" + _canon("fj", "ub") + """
      vec4 dd=ua-ub; float d2=dot(dd,dd); float e=0.;
      if(vr==0.||vr==1.||vr==7.) e=abs(d2-4.)<.1?1.:0.;
      if(vr==2.) e=(fj>3.5||abs(fj-fi)==1.||(fi==0.&&fj==3.))?1.:0.;
      if(vr==3.) e=abs(d2-3.645)<.1?1.:0.;
      if(vr==4.){ float pa=gmod(gmod(fi,2.)+gmod(floor(fi/2.),2.)+gmod(floor(fi/4.),2.),2.); float pb=gmod(gmod(fj,2.)+gmod(floor(fj/2.),2.)+gmod(floor(fj/4.),2.),2.); e=(pa==pb&&abs(d2-8.)<.1)?1.:0.; }
      if(vr==5.) e=abs(d2-2.0736)<.08?1.:0.;
      if(vr==6.) e=abs(d2-4.)<.1?1.:0.;
      if(e>.5){
""" + _proj("ub", "B") + """
        vec2 pa2=uv-A.xy, ba=B.xy-A.xy; float hh=clamp(dot(pa2,ba)/max(dot(ba,ba),1e-6),0.,1.); float sd=length(pa2-ba*hh);
        float zz=A.z+(B.z-A.z)*hh; float fade=1.4/(.6+zz*.18);
        vec3 ec=sty==6.?hsv2rgb(vec3(hue+(fi+fj)*.05+uTime*.1,.85,1.)):lc0;
        col+=ec*((1.-smoothstep(lw*.5,lw*1.6,sd))+exp(-sd*55.)*P(10)*.35)*fade*(sty==8.?1.6:1.); }
    } } } }
if(sty==7.){ col*=.75+.25*sin(vUv.y*uRes.y*1.4-uTime*25.); }
if(sty==8.){ col=col+(vec3(1.)-col)*clamp(max(col.r,max(col.g,col.b))-1.,0.,1.)*.6; }
OUT(vec4(col,1.));""")

# ---------------------------------------------------------------- Vector Corridor
CORRIDOR = ("vectortunnel", "Vector Corridor", 0x4DA6FF,
 [("Variant",0,4,0),("Style",0,9,0),("Speed",0,4,1),("Sides",3,12,4),("Twist",-1,1,.1),("Density",2,16,6),
  ("Turn",0,1,.4),("Pulse",0,1,.6),("Hue",0,1,.55),("Glow",0,1,.6),("Audio",0,1,.6),("Line",0,1,.4)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float hue=P(8); float aud=P(10)*(uLow*.8+uBeat*.3); float fr=0.;
vec3 oq=vec3(uv,0.);
""" + LCOL(fr="0.", y="uv.y") + """
float px=1./uRes.y; vec3 col=vec3(0.); float travel=uT*P(2)*2.;
if(vr<1.5){
  // polygon corridor / hyperspace tube (camera on the axis)
  float n=vr==1.?40.:floor(P(3)); vec3 rd=normalize(vec3(uv,1.2)); rd.xy=rot(sin(uT*.3)*.3*P(6))*rd.xy; rd.xz=rot(sin(uT*.23)*.25*P(6))*rd.xz;
  float a=atan2(rd.y,rd.x)+uT*P(4); float sg=6.2831/n; float k=floor(a/sg+.5); float la=a-k*sg; vec2 nn=vec2(cos(k*sg),sin(k*sg));
  float rr=length(rd.xy); float cs=max(cos(la),.001); float tt=cos(3.1416/n)/max(rr*cs,1e-4); float z=tt*rd.z+travel;
  float sideU=tan(la)/tan(3.1416/n); // -1..1 across a face
  float tw=P(4)*z*.1;
  float wz=tt*px*1.4*(1.+P(11)*2.); float rz=(.5-abs(fract(z*P(5)*.25)-.5))/(P(5)*.25);
  float ring=1.-smoothstep(wz*.5,wz*1.6,rz);
  float edge=1.-smoothstep(px*1.2,px*3.,(1.-abs(sideU))*rr*cs*.6/(1.+tt*.02));
  float cross1=1.-smoothstep(wz*.5,wz*1.6,abs(fract(sideU*1.5+.5)-.5)*tt*.4);
  float fade=exp(-tt*.06);
  float pulse=1.+P(7)*pow(.5+.5*sin(z*.6-uPhase*3.1416),8.)*2.*(1.+aud);
  float lines=max(ring,max(edge,vr==1.?0.:cross1*.6));
  col=lcol*lines*fade*pulse;
  if(vr==1.){ float lane=floor(a/6.2831*90.); float st=hash(vec2(lane,floor(z*.15))); float lx=abs(fract(a/6.2831*90.)-.5); float streak=step(.8,st)*smoothstep(.0,.7,fract(z*.15+st))*(1.-smoothstep(.0,.12,lx));
    col+=hsv2rgb(vec3(hue+st*.3,.6,1.))*streak*fade*1.2; col+=lcol*exp(-rr*8.)*.0; }
  col+=lcol*exp(-tt*.02)*.0;
}
else if(vr<2.5){
  // vector labyrinth seen from above
  vec3 ro=vec3(sin(uT*.2)*2.,6.,travel); vec3 rd=normalize(vec3(uv.x,uv.y-.6,1.)); rd.xz=rot(sin(uT*.15)*.4*P(6))*rd.xz;
  float t=0.; float hit=0.; float hgt=1.;
  for(int i=0;i<80;i++){ vec3 p=ro+rd*t;
    float X=floor(p.x+.5); float Z=floor(p.z+.5);
    float wx=hash(vec2(X,floor(p.z)))>.5?abs(p.x-X)-.05:9.; float wz=hash(vec2(floor(p.x),Z)+vec2(17.,3.))>.5?abs(p.z-Z)-.05:9.;
    float wall=max(min(wx,wz),p.y-hgt); float d=min(wall,p.y);
    d=min(d,.45);
    if(d<.002){ hit=1.; break; } t+=d*.9; if(t>40.) break; }
  vec3 hp=ro+rd*t; float wpx=t*px*1.2*(1.+P(11)*2.);
  float top=step(hgt-.01,hp.y)*1.; float ground=step(hp.y,.01);
  vec2 gq=hp.xz; vec2 gd=vec2(.5)-abs(fract(gq*P(5)*.25)-vec2(.5)); gd/=P(5)*.25;
  float gl=max(1.-smoothstep(wpx*.5,wpx*1.6,gd.x),1.-smoothstep(wpx*.5,wpx*1.6,gd.y))*ground;
  float wl=(1.-smoothstep(wpx*.5,wpx*1.6,abs(hp.y-hgt)))*(1.-ground)+(1.-smoothstep(wpx*.5,wpx*1.6,min(abs(fract(hp.x+.5)-.5),abs(fract(hp.z+.5)-.5))))*(1.-ground)*(1.-top)*.0;
  float ends=(1.-ground)*(1.-smoothstep(wpx*.5,wpx*1.8,min(abs(fract(hp.z)-.5)-.5+.5,abs(fract(hp.x)-.5)-.5+.5)));
  float fade=exp(-t*.05); float pulse=1.+P(7)*pow(.5+.5*sin(hp.z*.4-uPhase*3.1416),8.)*2.;
  col=(lcol*(wl+ends*.7)*pulse+cB*gl*.22+lcol*(1.-ground)*.05)*fade*hit;
}
else if(vr<3.5){
  // concentric polygons expanding forever
  float n=floor(P(3)); float r=length(uv); float a=atan2(uv.y,uv.x);
  for(int k=0;k<3;k++){ float fk=float(k); float ang=a+uT*P(4)*(fk+1.)*(gmod(fk,2.)>.5?-1.:1.); float sg=6.2831/n;
    float pr=r*cos(3.1416/n)/max(cos(gmod(ang,sg)-sg*.5),.001);
    float lz=log(max(pr,1e-3))*P(5)*.3-uT*P(2)*.5-fk*.33; float f=fract(lz); float wl=px*P(5)*.3/max(pr,1e-3)*(1.+P(11)*3.);
    float pulse=1.+P(7)*uBeat*(1.+aud);
    col+=hsv2rgb(vec3(hue+fk*.12+floor(lz)*.07,.75,1.))*(1.-smoothstep(wl*.5,wl*1.8,min(f,1.-f)))*pulse*.6*smoothstep(0.,.06,pr)*(sty==0.?1.:0.)
      +lcol*(1.-smoothstep(wl*.5,wl*1.8,min(f,1.-f)))*pulse*smoothstep(0.,.06,pr)*(sty==0.?0.:1.); }
}
else {
  // grid world: an endless lattice of light
  vec3 ro=vec3(.5,.5,travel); vec3 rd=normalize(vec3(uv,1.3)); rd.xy=rot(uT*P(4)*.3)*rd.xy; rd.xz=rot(sin(uT*.2)*.4*P(6))*rd.xz;
  float t=0.; float g=0.; float sp=6./P(5)*1.5;
  for(int i=0;i<72;i++){ vec3 p=ro+rd*t; vec3 q=gmod(p,vec3(sp))-vec3(sp*.5);
    float d=min(min(length(q.xy),length(q.yz)),length(q.xz))-.012*(1.+P(11)*2.)*(1.+aud);
    g+=.0035/(.004+d*d*30.)*exp(-t*.06); if(d<.001) break; t+=max(d*.8,.02); if(t>40.) break; }
  col=lcol*g*.12*(1.+P(7)*uBeat);
}
if(sty==7.){ col*=.75+.25*sin(vUv.y*uRes.y*1.4-uTime*25.); }
col*=1.+P(9)*.4;
OUT(vec4(col,1.));""")

# ---------------------------------------------------------------- Math Sculpture
_SCULPT_SDF = """  vec3 q=p; q.xz=rot(spin)*q.xz; q.yz=rot(tilt)*q.yz; q/=sc;
  float sd=9.; float u=0.; float v=0.;
  if(vr<.5){ sd=length(q)-1.2; }
  else if(vr<1.5){ float tw=P(5)*atan2(q.z,q.x); vec2 tq=vec2(length(q.xz)-1.1,q.y); tq=rot(tw)*tq; sd=length(tq*vec2(1.,1.+P(6)))-.42; }
  else if(vr<2.5){ float ua=atan2(q.z,q.x); vec2 mq=vec2(length(q.xz)-1.15,q.y); mq=rot(ua*.5+uT*.2)*mq; vec2 bq=abs(mq)-vec2(.45,.035+P(6)*.06); sd=(length(max(bq,vec2(0.)))+min(max(bq.x,bq.y),0.))*.5; }
  else if(vr<3.5){ vec3 a=q; float r1=length(vec2(length(a.xz*vec2(1.,1.25))-1.,a.y))-.09-P(6)*.08; vec3 b=q; b.xy=b.yx; float r2=length(vec2(length(b.xz*vec2(1.25,1.))-1.,b.y))-.09-P(6)*.08;
    vec3 c3=q; c3.yz=c3.zy; float r3=length(vec2(length(c3.xz*vec2(1.,1.25))-1.,c3.y))-.09-P(6)*.08; sd=min(min(r1,r2),r3); }
  else if(vr<4.5){ float k=3.2+P(5)*2.; vec3 g=q*k; float gy=abs(dot(sin(g),cos(g.zxy)))/k-.03-P(6)*.05; sd=max(gy*.7,length(q)-1.35); }
  else if(vr<5.5){ vec3 z=q*1.1; float s=1.;
    for(int k=0;k<6;k++){ if(z.x+z.y<0.) z.xy=-z.yx; if(z.x+z.z<0.) z.xz=-z.zx; if(z.y+z.z<0.) z.zy=-z.yz; z=z*2.-vec3(1.); s*=2.; }
    sd=(length(z)-1.2-P(6))/s*.9; }
  else { // impossible triangle: three bars that close only when seen along (1,1,1)
    vec3 b1=abs(q-vec3(.0,-.75,-.75))-vec3(.9,.13,.13); float a1=length(max(b1,vec3(0.)))+min(max(b1.x,max(b1.y,b1.z)),0.);
    vec3 b2=abs(q-vec3(.75,.0,-.75))-vec3(.13,.9,.13); float a2=length(max(b2,vec3(0.)))+min(max(b2.x,max(b2.y,b2.z)),0.);
    vec3 b3=abs(q-vec3(.75,.75,.0))-vec3(.13,.13,.9); float a3=length(max(b3,vec3(0.)))+min(max(b3.x,max(b3.y,b3.z)),0.);
    sd=min(a1,min(a2,a3)); }
  d=sd*sc;
"""

SCULPT = ("mathsculpt", "Math Sculpture", 0xFFB3F0,
 [("Variant",0,6,0),("Style",0,9,0),("Spin",-2,2,.35),("Tilt",-90,90,20),("Density",4,40,16),("Twist",-3,3,1),
  ("Thickness",0,1,.3),("Pulse",0,1,.5),("Hue",0,1,.9),("Glow",0,1,.5),("Audio",0,1,.6),("Line",0,1,.4)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float hue=P(8); float aud=P(10)*(uLow*.8+uBeat*.3);
float foc=1.8; vec3 ro=vec3(0.,0.,-4.2); vec3 rd=normalize(vec3(uv,foc));
float spin=uT*P(2); float tilt=RAD(P(3)); float sc=1.+P(7)*uBeat*.08+aud*.05;
if(vr>5.5){ // fixed isometric view for the impossible object
  vec3 fw=normalize(vec3(-1.,-1.,-1.)); vec3 rt=normalize(cross(vec3(0.,1.,0.),fw)); vec3 up=cross(fw,rt); vec2 ou=uv*2.5; ro=-fw*8.+rt*ou.x+up*ou.y; rd=fw; spin=0.; tilt=0.; }
float t=0.; float hit=0.; float gl=0.;
for(int i=0;i<110;i++){ vec3 p=ro+rd*t; float d=0.;
""" + _SCULPT_SDF + """  gl+=.004/(.02+abs(d));
  if(d<.001*max(t,1.)){ hit=1.; break; } t+=d*(vr>1.5&&vr<2.5?.5:.8); if(t>20.) break; }
vec3 hp=ro+rd*t;
""" + _norm_loop(_SCULPT_SDF) + """
vec3 oq=hp; oq.xz=rot(spin)*oq.xz; oq.yz=rot(tilt)*oq.yz; oq/=sc;
float fr=pow(1.-max(dot(nrm,-rd),0.),2.5)*hit; vec3 lg=normalize(vec3(.4,.8,-.5)); float dif=max(dot(nrm,lg),0.)*hit; float spc=pow(max(dot(reflect(rd,nrm),lg),0.),32.)*hit;
""" + LCOL() + """
float D=P(4); float wpx=(vr>5.5?2.5/uRes.y:t/(foc*uRes.y))/sc; float hw=min(wpx*(.8+P(11)*2.),.25/D);
float gu=0.; float gv=0.; float su=1.; float sv=1.;
if(vr<.5){ gu=atan2(oq.z,oq.x)/6.2831*D; gv=asin(clamp(oq.y/1.2,-1.,1.))/3.1416*D*.5; su=6.2831*max(length(oq.xz),.05)/D; sv=3.1416*1.2/(D*.5); }
else if(vr<1.5){ float ua=atan2(oq.z,oq.x); vec2 tq=vec2(length(oq.xz)-1.1,oq.y); tq=rot(P(5)*ua)*tq; gu=ua/6.2831*D*1.5; gv=atan2(tq.y,tq.x)/6.2831*D*.5; su=6.2831*max(length(oq.xz),.1)/(D*1.5); sv=6.2831*.42/(D*.5); }
else if(vr<2.5){ float ua=atan2(oq.z,oq.x); vec2 mq=vec2(length(oq.xz)-1.15,oq.y); mq=rot(ua*.5+uT*.2)*mq; gu=ua/6.2831*D*2.; gv=mq.x*D*.35; su=6.2831*1.15/(D*2.); sv=1./(D*.35); }
else { gu=oq.x*D*.35; gv=oq.y*D*.35; su=1./(D*.35); sv=su; }
float du=(.5-abs(fract(gu)-.5))*su; float dv=(.5-abs(fract(gv)-.5))*sv;
float ln=max(1.-smoothstep(hw*.5,hw*1.5,du),1.-smoothstep(hw*.5,hw*1.5,dv));
if(vr>2.5){ float dw=(.5-abs(fract(oq.z*D*.35)-.5))/(D*.35); ln=max(ln,1.-smoothstep(hw*.5,hw*1.5,dw))*(vr>3.5&&vr<5.5?.8:1.); ln*=vr>5.5?0.:1.; }
ln*=hit; float pt=(1.-smoothstep(hw,hw*2.6,length(vec2(du,dv))))*hit;
vec3 col=lcol*(sty==9.?pt:ln)*(1.+P(7)*uBeat*.4)+lcol*(.05+.2*dif+.55*fr)*hit*(sty==9.?0.:1.);
if(vr>5.5&&sty!=8.){ col=lcol*(.15+.85*dif)*hit+lcol*fr*.6; float sh=dot(nrm,vec3(.0,1.,.0))*.5+.5; col=hsv2rgb(vec3(hue+(abs(nrm.x)>.5?0.:(abs(nrm.y)>.5?.33:.66)),.6,.4+.6*sh))*hit; }
if(sty==7.){ col*=.7+.3*sin(vUv.y*uRes.y*1.3-uTime*25.); }
vec3 env=reflect(rd,nrm); vec3 solid=(hsv2rgb(vec3(hue,.35,.8))*(.12+.88*dif)+vec3(spc)+hsv2rgb(vec3(hue+env.y*.4+uT*.03,.6,1.))*fr*.8)*hit;
col=sty==8.?solid:col;
col+=lcol*gl*P(9)*.03;
OUT(vec4(col,1.));""")

GEO_GENS = [SOLIDS, CORRIDOR, SCULPT]

# ---------------------------------------------------------------- Alien Horizon
HORIZON = ("alienhorizon", "Alien Horizon", 0xFF8C6B,
 [("Variant",0,5,0),("Style",0,7,0),("Speed",0,3,1),("Planet Size",0,1.5,.8),("Rings",0,1,.6),("Moons",0,6,3),
  ("Terrain",0,2,1),("Grid",4,30,10),("Hue",0,1,.82),("Glow",0,1,.5),("Audio",0,1,.6),("Sky",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float hue=P(8); float aud=P(10)*(uLow*.8+uBeat*.3); float fr=0.; vec3 oq=vec3(uv,0.);
""" + LCOL(fr="0.", y="uv.y") + STARS + """
float px=1./uRes.y;
// sky
vec3 col=bgc*(1.-P(11)*.5)+(hsv2rgb(vec3(hue+.08,.7,1.))*exp(-max(uv.y,0.)*5.)*.35+hsv2rgb(vec3(hue+.6,.6,.25))*smoothstep(0.,.6,uv.y))*P(11);
// planet
float R=P(3)*.32; vec2 pc=vr==2.?vec2(-.05,.05):vec2(.18,-.05+.32*smoothstep(0.,1.,fract(uT*P(2)*.006))+(vr==0.?0.:.2));
if(vr==3.){ R=.07; pc=vec2(0.,.05); }
vec2 pq=uv-pc; float pr=length(pq)/max(R,1e-3);
vec2 rq=rot(-.35)*pq; float re=length(rq*vec2(1.,3.4))/max(R,1e-3);
float ringOn=P(4)*step(1.35,re)*step(re,2.35)*(.6+.4*sin(re*40.))*smoothstep(1.35,1.45,re)*smoothstep(2.35,2.2,re);
float behind=step(0.,rq.y)*step(pr,1.);
col+=hsv2rgb(vec3(hue+.12,.4,1.))*ringOn*(1.-step(0.,rq.y))*0.;
if(R>.001&&vr!=3.){
  col+=hsv2rgb(vec3(hue+.1,.5,1.))*ringOn*.7*(1.-behind);
  if(pr<1.){ vec3 n=vec3(pq/R,sqrt(max(1.-pr*pr,0.))); vec3 ld=normalize(vec3(-.6,.5,.6)); float df=max(dot(n,ld),0.);
    float band=fbm(vec2(n.y*6.+fbm(n.xy*3.+uT*.02)*2.,uT*.03)); vec3 pcol=hsv2rgb(vec3(hue+band*.25,.55,.35+.65*band))*(.06+.94*df);
    float wire=sty>0.5?1.:0.; vec2 lw2=vec2(.5)-abs(fract(vec2(atan2(n.x,n.z)*2.,asin(n.y)*3.)/1.)-vec2(.5));
    float pl=max(1.-smoothstep(.0,.04,lw2.x),1.-smoothstep(.0,.04,lw2.y))*(.3+.7*df);
    col=pcol*(1.-wire)+lcol*pl*wire+lcol*.08*df*wire; col+=hsv2rgb(vec3(hue+.55,.6,1.))*pow(1.-n.z,3.)*.7*(1.+aud); }
  col+=hsv2rgb(vec3(hue+.55,.6,1.))*exp(-max(pr-1.,0.)*12.)*.25*step(1.,pr);
  if(pr>=1.||rq.y<0.) col+=hsv2rgb(vec3(hue+.1,.5,1.))*ringOn*.7*behind*0.;
}
// moons
for(int k=0;k<6;k++){ float fk=float(k); if(fk>=P(5)) break; float a=uT*P(2)*.15*(1.+fk*.4)+fk*2.1; vec2 mc=pc+vec2(cos(a)*R*(2.6+fk*.5),sin(a)*R*.55); float mr=R*(.12+.06*hash(vec2(fk,1.)))+.008;
  if(vr==3.) { mc=pc+vec2(cos(a),sin(a)*.32)*(.12+fk*.075); mr=.012+.008*hash(vec2(fk,2.)); }
  float front=sin(a)<0.?1.:(length(uv-pc)>R?1.:0.);
  float md=length(uv-mc); col=col+((hsv2rgb(vec3(hue+.3+fk*.1,.35,.9))*(.3+.7*smoothstep(mr,-mr,(uv-mc).x+(uv-mc).y)))-col)*smoothstep(mr,mr-px*1.5,md)*front;
  if(vr==3.){ vec2 oe=(uv-pc)/vec2(1.,.32); float orb=abs(length(oe)-(.12+fk*.075)); col+=lcol*(1.-smoothstep(px,px*2.5,orb*.32))*.35; } }
if(vr==3.){ col+=hsv2rgb(vec3(hue+.12,.6,1.))*(exp(-length(uv-pc)*20.)*1.4+smoothstep(R,R-px*2.,length(uv-pc))*1.2)*(1.+aud); }
// sci-fi atmosphere: a vector dome over the world
if(vr==5.&&uv.y>0.){ vec3 rd=normalize(vec3(uv,1.2)); float az=atan2(rd.x,rd.z)*8./3.1416*P(7)*.25+uT*.05; float el=asin(rd.y)*P(7)*.6;
  vec2 gd=vec2(.5)-abs(fract(vec2(az,el))-vec2(.5)); col+=lcol*max(1.-smoothstep(0.,.04,gd.x),1.-smoothstep(0.,.05,gd.y))*.6*(1.-rd.y*.5); }
// terrain / floor below the horizon (wire), with floating monoliths
if((uv.y<0.||vr==4.)&&vr!=2.&&vr!=3.){
  vec3 ro=vec3(0.,1.4,uT*P(2)*2.); vec3 rd=normalize(vec3(uv,1.3)); float t=.5; float hit=0.; float mh=0.;
  for(int i=0;i<64;i++){ vec3 p=ro+rd*t; float h=P(6)*(vr==1.?2.2:1.)*(fbm(p.xz*.12)*2.-.6)*(smoothstep(1.,6.,abs(p.x))*.85+.15);
    float d=(p.y-h)*.55;
    if(vr==4.){ vec2 cell=floor(p.xz/7.); vec3 mq=p-vec3(cell.x*7.+3.5,2.+sin(uT+cell.x*3.)*.4,cell.y*7.+3.5); mq.xz=rot(uT*.3+cell.y)*mq.xz; vec3 mb=abs(mq)-vec3(.35,1.1,.08);
      float mono=(length(max(mb,vec3(0.)))+min(max(mb.x,max(mb.y,mb.z)),0.)); mono=hash(cell)>.4?mono:9.; if(mono<d){ mh=1.; } else { mh=0.; } d=min(d,mono*.8); }
    if(d<.003*t){ hit=1.; break; } t+=d; if(t>70.) break; }
  vec3 hp=ro+rd*t; float wpx=t*px*1.4;
  vec2 gq=hp.xz*P(7)*.1; vec2 gd=(vec2(.5)-abs(fract(gq)-vec2(.5)))/(P(7)*.1);
  float g=max(1.-smoothstep(wpx*.5,wpx*1.6,gd.x),1.-smoothstep(wpx*.5,wpx*1.6,gd.y));
  float fade=exp(-t*.035);
  vec3 tc=(sty==0.?cB:lcol)*g*fade*hit*(1.-mh)*(1.+P(9)*uBeat*.5);
  tc+=(sty==0.?cA:lcol)*.6*mh*hit*(.5+.5*sin(hp.y*20.-uTime*4.));
  if(uv.y<0.) col=tc+hsv2rgb(vec3(hue+.08,.7,1.))*exp(uv.y*30.)*.5; else col=col*(1.-hit*mh)+tc*hit*mh;
}
if(sty==7.){ col*=.75+.25*sin(vUv.y*uRes.y*1.4-uTime*25.); }
OUT(vec4(col,1.));""")

PORTAL = ("portal", "Dimensional Portal", 0xD47BFF,
 [("Variant",0,3,0),("Style",0,7,0),("Rings",2,16,9),("Spin",-2,2,.4),("Pull",0,2,.8),("Arcs",0,1,.6),
  ("Energy",0,1,.7),("Size",.3,1.5,1),("Hue",0,1,.72),("Glow",0,1,.6),("Audio",0,1,.6)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.)/P(7);
float vr=floor(P(0)+.5); float sty=floor(P(1)+.5); float hue=P(8); float aud=P(10)*(uLow*.8+uBeat*.3); float fr=0.; vec3 oq=vec3(uv,0.);
""" + LCOL(fr="0.", y="uv.y") + STARS + """
float px=1./uRes.y/P(7); float r=length(uv); float a=atan2(uv.y,uv.x);
vec3 col=bgc*.7;
if(vr<.5){
  // the gate: chevron ring, inner rings, an event horizon
  float n=floor(P(2)); float ga=a+uT*P(3)*.3; float sg=6.2831/n; float ka=gmod(ga+sg*.5,sg)-sg*.5; float kid=floor((ga+sg*.5)/sg);
  float ringR=.42; float band=abs(r-ringR)-.045; col+=cB*.35*smoothstep(px*2.,0.,band)+lcol*(1.-smoothstep(0.,px*2.,abs(band)))*.9;
  vec2 cq=vec2(ka*ringR,r-ringR-.07); float chev=max(abs(cq.x)*1.2+cq.y*1.,-cq.y-.03)-.035; float lit=step(gmod(kid-floor(uPhase),n),2.5)+aud;
  col+=hsv2rgb(vec3(hue+.08,.8,1.))*smoothstep(px*2.,0.,chev)*(.3+lit*1.2);
  for(int k=1;k<4;k++){ float fk=float(k); float rk=ringR-.06*fk; float spk=a*(gmod(fk,2.)>.5?1.:-1.)+uT*P(3)*fk*.5; float seg=step(.3,fract(spk/6.2831*(6.+fk*4.)));
    col+=lcol*(1.-smoothstep(0.,px*2.,abs(r-rk)))*seg*.5; }
  if(r<.36){ float lp=log(max(r,1e-3)); float sw=fbm(vec2(a*2.+lp*3.*P(4)-uT*P(4)*2.,lp*4.-uT*P(4)*2.)); float ev=sw*sw*1.8*P(6)*(1.+aud);
    col=col*.3+hsv2rgb(vec3(hue+sw*.25,.7,1.))*ev*smoothstep(.36,.3,r)+vec3(1.)*exp(-r*30.)*.4; }
}
else if(vr<1.5){
  // vortex: log-polar spiral pulling inward
  float lp=log(max(r,1e-3)); float sp=a/6.2831*floor(P(2))+lp*2.+uT*P(4)*1.5; float sw=a*2.-lp*4.*P(4)+uT*P(3)*2.;
  float rings=1.-smoothstep(.0,.08,abs(fract(lp*P(2)*.5-uT*P(4)*.6)-.5)-.4); float arms=pow(.5+.5*sin(sw*floor(P(2)*.5)),6.);
  col+=hsv2rgb(vec3(hue+lp*.08,.75,1.))*(rings*.6+arms*.8*P(6))*smoothstep(0.,.08,r)*(1.+aud)+vec3(1.)*exp(-r*18.)*(.5+aud);
}
else if(vr<2.5){
  // cosmic energy formation: filaments of plasma
  vec2 q=uv*2.5; vec2 w=vec2(fbm(q+uT*.15),fbm(q*1.3-uT*.12+vec2(5.2,1.3)));
  float f=fbm(q+w*2.5*P(4)+vec2(uT*.1,0.)); float fil=pow(1.-abs(f*2.-1.),10.)*P(6)*2.;
  col+=hsv2rgb(vec3(hue+w.x*.4,.7,1.))*fil*(1.+aud*1.5)+hsv2rgb(vec3(hue+.5,.6,1.))*f*f*.3+vec3(1.)*exp(-r*12.)*.3*(1.+uBeat);
}
else {
  // rift: a tear in space that opens on the beat
  float open=.02+.12*(.5+.5*sin(uPhase*1.5708))*P(6)+aud*.05; float jag=(fbm(vec2(uv.y*6.,uT*.5))-.5)*.25+(vnoise(vec2(uv.y*30.,uT*2.))-.5)*.05;
  float edge=abs(uv.x-jag)-open*smoothstep(.55,.0,abs(uv.y)); float glow=exp(-max(edge,0.)*25.);
  col+=hsv2rgb(vec3(hue,.6,1.))*glow*(1.+aud)+vec3(1.)*smoothstep(px*2.,-px*2.,edge)*(.6+.4*fbm(uv*20.+uT));
  for(int k=0;k<8;k++){ float fk=float(k); vec2 sp=vec2(jag+(hash(vec2(fk,1.))-.5)*.5,(hash(vec2(fk,2.))-.5)*1.); sp.x+=sin(uT+fk)*.05; float sh=length((uv-sp)*vec2(1.,.5))-.012;
    col+=lcol*smoothstep(px*2.,0.,sh)*.8; }
}
// crackling arcs around the portal
if(P(5)>.01&&vr!=2.){ for(int k=0;k<4;k++){ float fk=float(k); float aa=hash(vec2(fk,floor(uTime*10.)))*6.2831; vec2 dir=vec2(cos(aa),sin(aa));
    float along=dot(uv,dir); vec2 perp=uv-dir*along; float jit=(vnoise(vec2(along*25.,uTime*20.+fk*7.))-.5)*.05; float dl=abs(length(perp)-0.)+0.; dl=abs(dot(uv,vec2(-dir.y,dir.x))-jit);
    float seg=step(.3,along)*step(along,.62); col+=hsv2rgb(vec3(hue+.5,.4,1.))*.002/(dl*dl+.00015)*.008*seg*P(5)*step(.5,hash(vec2(fk,floor(uTime*10.)+3.)))*(1.+aud); } }
col+=lcol*P(9)*.08*exp(-abs(r-.42)*8.)*step(vr,.5);
if(sty==7.){ col*=.75+.25*sin(vUv.y*uRes.y*1.4-uTime*25.); }
OUT(vec4(col,1.));""")

WORLD_GENS = [HORIZON, PORTAL]
