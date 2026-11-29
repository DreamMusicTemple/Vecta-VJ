"""Sixth pack: psytrance toolkit. Five effects (Mutate, Pixel Sort, RGB Pulse, Palette Snap, Hue Cycle) and five
generators (Kaleido Fractal 3D, Hyperbolic Tiling, Tentacle Field, Cell Division, Particle Swarm). Original shaders in
the portable dialect of tools/shaderlib.py: no helper functions, no arrays, vector bounds for clamp/min/max on vectors,
vector mixes written as a + (b - a) * w.
"""

# ================================================================ Kaleido Fractal 3D (folded-space fly-through, glow march)
KFRACTAL = ("kaleidofractal", "Kaleido Fractal 3D", 0xB45CFF,
 [("Speed",0,3,1),("Iterations",3,9,5),("Fold",.5,2,1.1),("Twist",-1,1,.3),("Scale",1.3,2.6,1.9),("Hue",0,1,.75),
  ("Spread",0,1,.6),("Glow",0,2,1),("Audio",0,1,.6),("Symmetry",2,8,4)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
float tt=uT*P(0)*.4; vec3 ro=vec3(0.,0.,tt*2.); vec3 rd=normalize(vec3(uv,1.1));
rd.xy=rot(tt*.3+P(3)*sin(tt*.2))*rd.xy;
float t=0.; vec3 col=vec3(0.); float it=floor(P(1));
for(int i=0;i<80;i++){ vec3 p=ro+rd*t; vec3 q0=p;
  p.z=gmod(p.z,4.)-2.;
  float sym=floor(P(9)); float an=atan2(p.y,p.x); float sec=6.2831/sym; an=gmod(an+sec*.5,sec)-sec*.5; float rr=length(p.xy); p.xy=vec2(cos(an),sin(an))*rr;
  float sc=1.; float orb=10.;
  for(int k=0;k<9;k++){ if(float(k)>=it) break;
    p=abs(p)-vec3(P(2)*(1.+uLow*P(8)*.25));
    p.xy=rot(.5+P(3)+tt*.05)*p.xy; p.yz=rot(.3+P(3)*.5)*p.yz;
    float s=P(4); p*=s; sc*=s; orb=min(orb,length(p)); }
  float d=(max(abs(p.x),max(abs(p.y),abs(p.z)))-1.)/sc;
  d=max(d,.55+.15*sin(q0.z*.7)-length(q0.xy));
  vec3 c=hsv2rgb(vec3(P(5)+fract(orb*.15)*P(6)*.5+t*.04*P(6),.8,1.));
  col+=c*.0006*P(7)/(.0006+d*d*80.)*(1.+uBeat*P(8)*.6)*exp(-t*.22);
  t+=max(abs(d)*.7,.006); if(t>14.) break; }
col=col*.12;
OUT(vec4(col/(1.+col*.4),1.));""")

# ================================================================ Hyperbolic Tiling (Poincaré disc {p,q})
HYPER = ("hyperbolic", "Hyperbolic Tiling", 0x3DD8FF,
 [("P",3,8,5),("Q",3,8,4),("Spin",-1,1,.1),("Drift",0,.9,.3),("Hue",0,1,.55),("Spread",0,1,.5),("Lines",0,1,.5),
  ("Glow",0,2,1),("Audio",0,1,.5),("Fill",0,1,.7)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.1;
float pp=floor(P(0)); float qq=floor(P(1)); qq=1./pp+1./qq>=.499?max(qq,floor(2.*pp/(pp-2.))+1.):qq;
float a=3.14159/pp; float b=3.14159/qq;
float cb=cos(b); float sa=sin(a); float den=max(cb*cb-sa*sa,.0005); float cx=cb/sqrt(den); float r=sqrt(max(cx*cx-1.,.0001));
vec2 z=uv; float rz=length(z);
float dt=P(3)*sin(uT*.15)*(1.+uLow*P(8)*.3); vec2 m=vec2(dt*cos(uT*.07),dt*sin(uT*.05));
vec2 nu=z-m; vec2 de=vec2(1.,0.)-vec2(m.x*z.x+m.y*z.y,m.x*z.y-m.y*z.x); z=vec2(nu.x*de.x+nu.y*de.y,nu.y*de.x-nu.x*de.y)/max(dot(de,de),1e-5);
z=rot(uT*P(2)*.3)*z;
float cnt=0.;
for(int i=0;i<48;i++){ bool ch=false;
  if(z.y<0.){ z.y=-z.y; cnt+=1.; ch=true; }
  vec2 n=vec2(-sin(a),cos(a)); float d0=dot(z,n); if(d0>0.){ z-=2.*d0*n; cnt+=1.; ch=true; }
  vec2 w=z-vec2(cx,0.); float l2=dot(w,w); if(l2<r*r){ z=vec2(cx,0.)+w*(r*r/l2); cnt+=1.; ch=true; }
  if(!ch) break; }
float e1=abs(z.y); vec2 n2=vec2(-sin(a),cos(a)); float e2=abs(dot(z,n2)); float e3=abs(length(z-vec2(cx,0.))-r);
float edge=min(e3,min(e1,e2)*.6);
float scale=max(1.-dot(uv,uv),.02);
float ln=1.-smoothstep(0.,.012*(.4+P(6))*scale*4.,edge);
float par=gmod(cnt,2.);
vec3 c1=hsv2rgb(vec3(P(4)+cnt*.03*P(5),.75,.85)); vec3 c2=hsv2rgb(vec3(P(4)+.5*P(5)+cnt*.03*P(5),.8,.35));
vec3 fill=c1+(c2-c1)*par;
float glow=exp(-edge/(scale*.05))*P(7)*.6;
vec3 col=fill*P(9)*(.35+.65*smoothstep(.0,.3,edge/scale))+hsv2rgb(vec3(P(4)+.15,.6,1.))*(ln+glow)*(1.+uBeat*P(8)*.5);
col*=step(rz,1.);
col+=hsv2rgb(vec3(P(4),.7,1.))*(1.-smoothstep(0.,.02,abs(rz-1.)))*.8;
OUT(vec4(col,1.));""")

# ================================================================ Tentacle Field (2D, layered depth)
TENT = ("tentacles", "Tentacle Field", 0xFF5A9E,
 [("Count",2,16,7),("Height",.3,1.2,.8),("Sway",0,1,.6),("Speed",0,3,1),("Thickness",.3,2,1),("Hue",0,1,.88),
  ("Tip Hue",0,1,.5),("Suckers",0,1,.6),("Layers",1,4,3),("Audio",0,1,.6),("Glow",0,2,1)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=hsv2rgb(vec3(P(5)+.55,.7,.03+.05*vUv.y));
float ar=uRes.x/uRes.y; float nl=floor(P(8));
for(int L=0;L<4;L++){ if(float(L)>=nl) break; float fl=float(L); float dep=(fl+1.)/nl; float sc=.55+dep*.6;
  vec2 q=uv/sc; q.y+=.5/sc-.5; q.x+=fl*.37;
  float n=floor(P(0)); float cw=ar/sc/n;
  float cx=floor((q.x+ar/sc*.5)/cw); float h=hash(vec2(cx,fl)); float h2=hash(vec2(cx,fl+7.));
  float bx=-ar/sc*.5+(cx+.5)*cw+(h-.5)*cw*.4;
  float y=q.y+.5; float H=P(1)*(.6+.5*h2)*(1.+SPECAT(h)*P(9)*.5);
  float k=clamp(y/H,0.,1.);
  float ph=uT*P(3)+h*20.;
  float sw=P(2)*(.09*sin(y*5.+ph)+.05*sin(y*11.-ph*1.3))*k*(1.+uLow*P(9)*.6);
  float dsw=P(2)*(.45*cos(y*5.+ph)+.55*cos(y*11.-ph*1.3))*k;
  float cxl=bx+sw; float w=.035*P(4)*(1.-k*.85)*(1.+uBeat*P(9)*.15);
  float dd=abs(q.x-cxl)/sqrt(1.+dsw*dsw)-w;
  float inside=step(0.,y)*step(y,H);
  float tip=length(vec2(q.x-cxl,y-H))-w*1.2;
  float d=inside>.5?dd:1.;
  d=min(d,tip);
  float side=q.x-cxl;
  float suck=(1.-smoothstep(.35,.5,length(vec2(side/w*.8+.45,fract(y*14./P(4))-.5)*vec2(1.,1.))))*step(abs(side),w)*inside*P(7);
  vec3 c=hsv2rgb(vec3(P(5)+h*.12+k*.08,.75,.35+.65*(1.-abs(side)/max(w,.001))))*dep;
  vec3 tc=hsv2rgb(vec3(P(6)+h*.1,.8,1.));
  float a=1.-smoothstep(0.,.004+(1.-dep)*.01,d);
  col=col*(1.-a)+(c+tc*pow(k,4.)*1.4-vec3(.25)*suck)*a;
  col+=tc*exp(-max(tip,0.)*60.)*.35*P(10)*dep+c*exp(-max(d,0.)*40.)*.08*P(10); }
OUT(vec4(col,1.));""")

# ================================================================ Cell Division (2D mitosis)
CELLS = ("celldivide", "Cell Division", 0x7CFF6B,
 [("Cells",2,12,5),("Rate",0,2,.5),("Wobble",0,1,.5),("Membrane",0,1,.6),("Hue",0,1,.35),("Nucleus Hue",0,1,.95),
  ("Audio",0,1,.5),("Glow",0,2,1)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0); float best=10.; float bf=0.; float bnu=10.; float bph=0.; float bid=0.;
for(int j=-1;j<=1;j++){ for(int i=-1;i<=1;i++){
  vec2 id=floor(uv)+vec2(float(i),float(j)); float h=hash(id); float h2=hash(id+vec2(5.3,1.7));
  vec2 c=id+.5+(vec2(h,h2)-.5)*.35+vec2(sin(uT*.4+h*9.),cos(uT*.33+h2*7.))*.05;
  float ph=fract(uT*P(1)*.12+h);
  float sp=smoothstep(.45,.95,ph); float an=h2*6.2831+uT*.05;
  vec2 dr=vec2(cos(an),sin(an))*sp*.22;
  float rad=.3*(1.-.18*sp)*(1.+SPECAT(h)*P(6)*.25);
  vec2 q=uv-c;
  float wob=P(2)*.03*sin(atan2(q.y,q.x)*5.+uT*2.+h*10.);
  float d1=length(q-dr)-rad; float d2=length(q+dr)-rad;
  float k=.12*(1.-sp)+.02; float hh=clamp(.5+.5*(d2-d1)/k,0.,1.); float dm=d2+(d1-d2)*hh-k*hh*(1.-hh);
  dm+=wob;
  float nu=min(length(q-dr*1.15),length(q+dr*1.15))-rad*.32*(1.+uBeat*P(6)*.3);
  if(dm<best){ best=dm; bnu=nu; bph=ph; bid=h; } }}
float mem=(1.-smoothstep(.0,.025,abs(best)))*P(3);
float ins=smoothstep(.01,-.01,best);
vec3 cyto=hsv2rgb(vec3(P(4)+bid*.1,.6,.25+.35*smoothstep(-.3,0.,best)));
vec3 nuc=hsv2rgb(vec3(P(5)+bph*.1,.7,.9))*smoothstep(.01,-.01,bnu);
vec3 col=cyto*ins+nuc*ins+hsv2rgb(vec3(P(4)+.08,.5,1.))*mem*1.3;
col+=hsv2rgb(vec3(P(4),.6,1.))*exp(-max(best,0.)*30.)*.15*P(7);
col+=hsv2rgb(vec3(P(4)+.5,.6,.04))*(1.-ins);
OUT(vec4(col,1.));""")

# ================================================================ Particle Swarm (GPU particles on audio-driven orbits)
SWARMP = ("particleswarm", "Particle Swarm", 0xFFD84D,
 [("Particles",16,240,140),("Shape",0,3,0),("Speed",0,3,1),("Size",.3,3,1),("Trails",0,1,.6),("Hue",0,1,.12),
  ("Spread",0,1,.6),("Bass Pull",0,1,.7),("Kick Burst",0,1,.6),("Swirl",0,1,.5),("Glow",0,2,1)],
 """vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=vec3(0.); float n=floor(P(0)); float sh=floor(P(1)+.5);
float tt=uT*P(2)*.5; float pull=1.+uLow*P(7)*1.2; float burst=uBeat*P(8)*.35; float sw=P(9)*(.5+uMid*1.5);
for(int i=0;i<240;i++){ if(float(i)>=n) break; float fi=float(i); float h=hash(vec2(fi,1.3)); float h2=hash(vec2(fi,7.1)); float h3=hash(vec2(fi,3.7));
  vec2 p0=vec2(0.); vec2 p1=vec2(0.);
  for(int s=0;s<2;s++){ float ts=tt-float(s)*.06*P(4)*(1.+P(2));
    float a=ts*(.6+h*.8)*(1.+sw*.5)+h2*6.2831; float R=(.12+.3*h3)*pull+burst*h;
    vec2 p=vec2(cos(a),sin(a*(1.+sh*.0)))*R;
    p=sh<.5?p:(sh<1.5?vec2(sin(a)*R*1.6,sin(a*2.)*R*.7):(sh<2.5?vec2(cos(a)*R,sin(a)*R*cos(ts*.5+h*3.))*(1.+.3*sin(ts+h*6.)):vec2(cos(a+R*4.*sw),sin(a+R*4.*sw))*R*(1.+.4*sin(ts*.7+h*9.))));
    p+=vec2(sin(ts*.3+h*5.),cos(ts*.27+h2*5.))*.04;
    p0=s==0?p:p0; p1=s==1?p:p1; }
  vec2 ab=p0-p1; float tq=clamp(dot(uv-p1,ab)/max(dot(ab,ab),1e-6),0.,1.); float dl=length(uv-p1-ab*tq);
  float sz=.004*P(3)*(1.+h*1.5);
  vec3 c=hsv2rgb(vec3(P(5)+(h-.5)*P(6)*.6+length(ab)*4.,.7,1.));
  col+=c*(sz*sz/(dl*dl+sz*sz))*(.35+.65*tq)*P(10);
  col+=vec3(1.)*smoothstep(sz,0.,length(uv-p0))*.6; }
OUT(vec4(col/(1.+col*.3),1.));""")

GENS_PSY = [KFRACTAL, HYPER, TENT, CELLS, SWARMP]

FX_PSY_SPECS = [
 ("mutate", "Mutate", "WARP", [("Amount",0,.3,.08),("Scale",.5,8,3),("Speed",0,3,.6),("Melt",0,1,.4),("Audio",0,1,.5)], """
vec2 q=vUv*P(1); float tt=uT*P(2)*.3;
vec2 w=vec2(fbm(q+vec2(tt,0.)),fbm(q+vec2(3.1,1.7)-vec2(0.,tt)));
vec2 w2=vec2(fbm(q+w*2.+vec2(1.7,9.2)+tt*.5),fbm(q+w*2.+vec2(8.3,2.8)-tt*.4));
float amt=P(0)*(1.+uLow*P(4)*1.5+uBeat*P(4)*.5);
vec2 off=(w2-.5)*amt;
off.y-=P(3)*amt*1.5*smoothstep(.3,.8,w2.x)*(.6+.4*sin(vUv.x*20.+tt*3.));
OUT(TEX(uTex,clamp(vUv+off,vec2(0.),vec2(1.))));"""),
 ("pixelsort", "Pixel Sort", "IMG", [("Threshold",0,1,.45),("Length",4,120,50),("Angle",0,360,90),("Mix",0,1,1),("Audio",0,1,.4),("Invert",0,1,0)], """
vec4 c=TEX(uTex,vUv); vec2 dr=vec2(cos(RAD(P(2))),sin(RAD(P(2))))/uRes;
float thr=P(0)-uLow*P(4)*.25; float stp=P(1)*(1.+uBeat*P(4))/24.;
float inv=step(.5,P(5)); float cnt=0.; vec3 acc=vec3(0.); float mx=0.; vec3 brightest=c.rgb;
for(int i=1;i<=24;i++){ vec3 s=TEX(uTex,vUv-dr*float(i)*stp).rgb; float l=dot(s,vec3(.299,.587,.114));
  float on=inv>.5?step(l,thr):step(thr,l); if(on<.5) break; cnt+=1.; acc+=s; if(l>mx){ mx=l; brightest=s; } }
float l0=dot(c.rgb,vec3(.299,.587,.114)); float on0=inv>.5?step(l0,thr):step(thr,l0);
vec3 sorted=cnt>0.?(acc/cnt+(brightest-acc/cnt)*(1.-cnt/24.)):c.rgb;
vec3 o2=on0>.5?sorted:c.rgb;
OUT(vec4(c.rgb+(o2-c.rgb)*P(3),c.a));"""),
 ("rgbpulse", "RGB Pulse", "IMG", [("Amount",0,.05,.008),("Kick",0,1,.7),("Angle",0,360,0),("Zoom Punch",0,1,.3),("Flash",0,1,.2)], """
float k=uBeat*P(1); vec2 dr=vec2(cos(RAD(P(2))),sin(RAD(P(2))))*(P(0)+k*.04);
vec2 q=(vUv-.5)/(1.+k*P(3)*.08)+.5;
float r=TEX(uTex,q+dr).r; vec4 g=TEX(uTex,q); float b=TEX(uTex,q-dr).b;
vec3 col=vec3(r,g.g,b)+vec3(k*P(4)*.35);
OUT(vec4(col,g.a));"""),
 ("palettesnap", "Palette Snap", "COL", [("Colours",3,5,4),("Scheme",0,4,0),("Hue",0,1,.8),("Mix",0,1,1),("Dither",0,1,.3),("Cycle",0,1,0)], """
vec4 c=TEX(uTex,vUv); float l=dot(c.rgb,vec3(.299,.587,.114));
float n=floor(P(0)+.5); float dz=(hash(floor(vUv*uRes))-.5)*P(4)/n;
float k=clamp(floor((l+dz)*n),0.,n-1.); float f=k/max(n-1.,1.);
float sc=floor(P(1)+.5); float hb=P(2)+uPhase*.0625*P(5);
float sp=sc<.5?.33:(sc<1.5?.09:(sc<2.5?.5:(sc<3.5?.17:.04)));
float hk=sc>1.5&&sc<2.5?hb+gmod(k,2.)*.5+floor(k/2.)*.06:hb+k*sp;
float sat=sc>3.5?.95:.85; float val=.15+.85*f;
vec3 pc=sc>3.5?clamp(vec3(f*1.8,f*1.8-.6,f*2.5-1.8),vec3(0.),vec3(1.))+vec3(0.,0.,.1)*(1.-f):hsv2rgb(vec3(hk,sat,val));
pc=k<.5&&sc<3.5?pc*.25:pc;
OUT(vec4(c.rgb+(pc-c.rgb)*P(3),c.a));"""),
 ("huecycle", "Hue Cycle", "COL", [("Bars",1,32,4),("Steps",0,1,0),("Amount",0,1,1),("Saturation",0,2,1.1)], """
vec4 c=TEX(uTex,vUv); float beats=P(0)*4.;
float ph=fract(uPhase/beats); float st=floor(fract(uPhase/beats)*beats)/beats;
float sh=(P(1)>.5?st:ph)*P(2);
vec3 h=rgb2hsv(c.rgb); h.x=fract(h.x+sh); h.y=clamp(h.y*P(3),0.,1.);
OUT(vec4(hsv2rgb(h),c.a));"""),
]
