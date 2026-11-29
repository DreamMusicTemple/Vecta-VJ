"""Second generator pack (37 sources) — same portable dialect as tools/shaderlib.py.
Rules: vector bounds for clamp/max/min on vectors, no helper functions, no arrays, no locals named o / in / half."""

EXTRA = [
 ("sunburst", "Sunburst Rays", 0xFFC24A, [("Rays",4,48,16),("Spin",-2,2,.3),("Sharp",0,1,.6),("Hue",0,1,.1),("Pulse",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p); float a=atan2(p.y,p.x)+uT*P(1);
float ray=.5+.5*cos(a*floor(P(0)));
ray=pow(ray,1.+P(2)*12.);
float core=.06/(r+.04)*(1.+uLow*P(4)*2.);
vec3 col=hsv2rgb(vec3(P(3)+r*.2,.75,1.))*(ray*(1.-smoothstep(0.,.9,r))*(.6+uBeat*P(4))+core*.25);
OUT(vec4(col,1.));"""),
 ("radar", "Radar Sweep", 0x58FF8A, [("Speed",0,3,.8),("Rings",2,12,5),("Trail",.05,1,.5),("Blips",0,1,.6),("Hue",0,1,.36)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.2; float r=length(p); float a=atan2(p.y,p.x);
float sw=gmod(a-uT*P(0)*3.,6.2831)/6.2831;
float trail=exp(-(1.-sw)*6./P(2))*step(r,1.);
float ring=(1.-smoothstep(0.,.012,abs(fract(r*P(1))-.5)/P(1)))*step(r,1.)*.35;
float crs=(1.-smoothstep(0.,.006,min(abs(p.x),abs(p.y))))*step(r,1.)*.25;
vec2 cell=floor(p*6.); float bl=step(.93-P(3)*.1,hash(cell+floor(uT*.5)))*(1.-smoothstep(.0,.08,length(fract(p*6.)-.5)))*trail*3.;
float edge=1.-smoothstep(0.,.01,abs(r-1.));
vec3 col=hsv2rgb(vec3(P(4),.85,1.))*(trail*.8+ring+crs+bl+edge+uBeat*.15*step(r,1.));
OUT(vec4(col,1.));"""),
 ("dotgrid", "Pulse Dot Grid", 0xFF6FB1, [("Density",6,60,24),("Wave",0,2,.8),("Size",.1,.9,.45),("Hue",0,1,.9),("Audio",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec2 g=p*P(0); vec2 id=floor(g); vec2 f=fract(g)-.5;
float d=length(id/P(0)); float w=.5+.5*sin(d*12.*P(1)-uT*3.);
float s=P(2)*.5*(.35+.65*w)*(1.+SPECAT(clamp(d*1.2,0.,1.))*P(4)*1.5);
float dot1=1.-smoothstep(s-.06,s,length(f));
vec3 col=hsv2rgb(vec3(P(3)+d*.4+w*.1,.7,1.))*dot1*(.4+w*.8);
OUT(vec4(col,1.));"""),
 ("lavalamp", "Lava Lamp", 0xFF5A36, [("Speed",0,2,.4),("Blobs",1,6,3),("Hue",0,1,.03),("Glow",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(1); float t=uT*P(0);
vec2 q=vec2(fbm(p+vec2(0.,t)),fbm(p+vec2(5.2,-t*.7)));
float f=fbm(p+q*2.5+vec2(t*.3,-t*.5)+uLow*.4);
float blob=smoothstep(.45,.55,f);
float rim=exp(-abs(f-.5)*30.)*P(3);
vec3 col=mix(hsv2rgb(vec3(P(2)+.6,.7,.15)),hsv2rgb(vec3(P(2)+f*.15,.9,1.)),blob)+hsv2rgb(vec3(P(2)+.08,.6,1.))*rim;
OUT(vec4(col,1.));"""),
 ("galaxy", "Spiral Galaxy", 0xB79CFF, [("Arms",1,6,2),("Twist",1,10,5),("Spin",0,2,.2),("Stars",0,1,.6),("Hue",0,1,.7)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.; float r=length(p); float a=atan2(p.y,p.x);
float arm=.5+.5*cos(floor(P(0))*(a-log(r+.001)*P(1))+uT*P(2)*2.);
float dust=fbm(p*3.+vec2(uT*.05,0.));
float disc=exp(-r*2.2)*(pow(arm,3.)*.9+.25)*(.6+dust*.8);
float core=exp(-r*12.)*(1.5+uLow);
float st=step(1.-P(3)*.015,hash(floor(vUv*uRes/2.)))*(.5+.5*sin(uT*3.+hash(floor(vUv*uRes/2.)+3.)*30.));
vec3 col=hsv2rgb(vec3(P(4)+r*.15,.55,1.))*disc+vec3(1.,.9,.75)*core+vec3(st);
OUT(vec4(col,1.));"""),
 ("vinyl", "Vinyl Spin", 0x2B2B2B, [("Speed",0,3,1),("Grooves",20,200,90),("Shine",0,1,.6),("Label",0,1,.05)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.2; float r=length(p); float a=atan2(p.y,p.x)-uT*P(0)*3.;
float groove=.5+.5*sin(r*P(1)+SPECAT(clamp(r,0.,1.))*4.);
float shine=pow(abs(cos(a*2.)),6.)*P(2)*smoothstep(.3,.95,r);
float disc=step(r,.98)*step(.32,r);
float lab=step(r,.32)*step(.04,r);
vec3 vin=vec3(.05)+vec3(.12)*groove+vec3(shine);
vec3 lc=hsv2rgb(vec3(P(3)+uBeat*.05,.8,.9))*(.7+.3*cos(a*3.));
vec3 col=vin*disc+lc*lab;
OUT(vec4(col,1.));"""),
 ("radialeq", "Radial Equalizer", 0x4BE0FF, [("Bars",16,128,64),("Radius",.05,.4,.18),("Length",.1,1,.6),("Hue",0,1,.52),("Spin",-1,1,.1)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p); float a=atan2(p.y,p.x)+uT*P(4);
float n=floor(P(0)); float u=fract(a/6.2831+.5); float id=floor(u*n);
float bx=abs(fract(u*n)-.5);
float lv=SPECAT(abs(id/n*2.-1.)*.9);
float r0=P(1)*(1.+uLow*.3), r1=r0+lv*P(2)*.45+.01;
float bar=step(bx,.32)*step(r0,r)*step(r,r1);
float ringg=exp(-abs(r-r0)*120.);
vec3 col=hsv2rgb(vec3(P(3)+id/n*.5,.8,1.))*(bar*(.5+(r-r0)/(r1-r0+.001)*.7)+ringg*.6);
OUT(vec4(col,1.));"""),
 ("ribbons", "Waveform Ribbons", 0x7DFFD4, [("Lines",2,24,10),("Spread",.1,1,.6),("Gain",0,2,1),("Hue",0,1,.45),("Glow",0,1,.5)], """
vec2 p=vUv; vec3 col=vec3(0.);
for(int i=0;i<24;i++){ if(float(i)>=P(0)) break; float fi=float(i)/max(1.,P(0)-1.);
  float y=.5+(fi-.5)*P(1)+(WAVEAT(fract(p.x+fi*.13+uT*.05))-.5)*P(2)*.5*(1.-abs(fi-.5));
  float d=abs(p.y-y);
  col+=hsv2rgb(vec3(P(3)+fi*.3,.7,1.))*(1.-smoothstep(0.,2.5/uRes.y,d)+P(4)*.004/(d+.004)); }
OUT(vec4(col,1.));"""),
 ("moire", "Moiré Circles", 0xE6E6E6, [("Freq",20,200,80),("Drift",0,1,.5),("Contrast",0,1,.7),("Hue",0,1,.6),("Colour",0,1,.4)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec2 c1=vec2(sin(uT*.3),cos(uT*.23))*.2*P(1), c2=vec2(cos(uT*.27),sin(uT*.31))*.2*P(1);
float a1=sin(length(p-c1)*P(0)), a2=sin(length(p-c2)*P(0)*(1.+uLow*.05));
float m=a1*a2; float v=.5+.5*m; v=mix(v,step(.5,v),P(2));
vec3 col=mix(vec3(v),hsv2rgb(vec3(P(3)+m*.2,.8,v)),P(4));
OUT(vec4(col,1.));"""),
 ("wavemesh", "Wave Mesh", 0x6CA9FF, [("Grid",8,60,26),("Waves",0,2,1),("Height",0,1,.5),("Hue",0,1,.6),("Audio",0,1,.5)], """
vec2 p=vUv-.5; float hz=.2; vec3 col=vec3(0.);
if(p.y<hz){ float z=.35/(hz-p.y+.02); float x=p.x*z*1.6;
  float h=(sin(x*1.5+uT)+sin(z*.8-uT*1.3)*.7)*P(1)*P(2)*.3+SPECAT(clamp(abs(p.x)*1.5,0.,1.))*P(4)*.4;
  vec2 g=vec2(x,z+uT*1.5+h*2.)*P(0)*.12; vec2 f=abs(fract(g)-.5);
  float ln=1.-smoothstep(0.,.05*z,min(f.x,f.y)*2.);
  col=hsv2rgb(vec3(P(3)+h*.3,.7,1.))*ln*exp(-z*.08)*(1.+uBeat*.5); }
else col=hsv2rgb(vec3(P(3)+.1,.6,.15))*(1.-smoothstep(hz,.5,p.y));
OUT(vec4(col,1.));"""),
 ("flowfield", "Flow Field", 0x9DFF6B, [("Scale",1,8,3),("Speed",0,2,.4),("Lines",10,80,40),("Hue",0,1,.3),("Warp",0,3,1.2)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0);
float a=fbm(p*.6+uT*P(1)*.2)*6.2831*P(4);
vec2 d=vec2(cos(a),sin(a));
float s=dot(p,vec2(-d.y,d.x))*P(2)+fbm(p+uT*.1)*4.;
float ln=pow(.5+.5*cos(s),8.);
vec3 col=hsv2rgb(vec3(P(3)+a*.03,.7,1.))*ln*(.6+uMid*.8);
OUT(vec4(col,1.));"""),
 ("kaleidonoise", "Kaleido Noise", 0xFF9AE8, [("Segments",3,16,8),("Zoom",.5,4,1.5),("Speed",0,2,.4),("Hue",0,1,.85),("Contrast",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p); float a=atan2(p.y,p.x);
float seg=6.2831/floor(P(0)); a=abs(gmod(a,seg)-seg*.5);
vec2 q=vec2(cos(a),sin(a))*r*P(1)*3.;
float f=fbm(q+vec2(uT*P(2),-uT*P(2)*.7)); float g=fbm(q*2.-f*2.+uLow);
float v=pow(g,1.+P(4)*3.)*2.;
vec3 col=hsv2rgb(vec3(P(3)+f*.5+r*.2,.75,clamp(v,0.,1.)));
OUT(vec4(col,1.));"""),
 ("hypno", "Hypno Spiral", 0xFFFFFF, [("Arms",1,12,3),("Tight",2,30,10),("Speed",-4,4,1.5),("Hue",0,1,0),("Colour",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p); float a=atan2(p.y,p.x);
float s=sin(a*floor(P(0))+r*P(1)*6.-uT*P(2)*3.-uLow*2.);
float v=smoothstep(-.1,.1,s);
vec3 col=mix(vec3(v),hsv2rgb(vec3(P(3)+r*.5+uT*.05,.8,v)),P(4))*(1.-smoothstep(.6,1.2,r)*.5);
OUT(vec4(col,1.));"""),
 ("neonrain", "Neon Rain", 0x3DFF9E, [("Columns",10,120,50),("Speed",.2,3,1),("Length",.05,.6,.25),("Hue",0,1,.38),("Glyphs",0,1,.7)], """
vec2 p=vUv; float n=floor(P(0)); float cx=floor(p.x*n); float rnd=hash(vec2(cx,3.1));
float y=fract(p.y+uT*P(1)*(.4+rnd)+rnd*7.);
float tail=smoothstep(1.-P(2),1.,y);
float head=smoothstep(.985,1.,y);
vec2 gl=vec2(fract(p.x*n),fract(p.y*n*.5*uRes.y/uRes.x*2.)); vec2 gid=vec2(cx,floor(p.y*n*uRes.y/uRes.x));
float glyph=mix(1.,step(.4,hash(gid+floor(uT*6.*rnd)))*step(abs(gl.x-.5),.35),P(4));
vec3 col=hsv2rgb(vec3(P(3),.85,1.))*tail*glyph*(.6+uMid)+vec3(.8,1.,.9)*head*glyph;
OUT(vec4(col,1.));"""),
 ("lightning", "Lightning", 0xBFD4FF, [("Bolts",1,6,2),("Branch",0,1,.5),("Flash",0,1,.7),("Hue",0,1,.62),("Jitter",0,1,.6)], """
vec2 p=vUv; vec3 col=vec3(0.); float t=floor(uT*8.*P(4)+uBeat*3.);
for(int i=0;i<6;i++){ if(float(i)>=P(0)) break; float fi=float(i);
  float x0=.15+.7*hash(vec2(fi,t*.1));
  float x=x0+(fbm(vec2(p.y*6.,t+fi*9.))-.5)*.35+(vnoise(vec2(p.y*30.,t+fi))-.5)*.04;
  float d=abs(p.x-x);
  float br=(fbm(vec2(p.y*8.+fi,t))-.5); float xb=x+br*P(1)*.3*smoothstep(.6,.2,p.y);
  float d2=abs(p.x-xb)+step(.55,p.y)*1.;
  col+=hsv2rgb(vec3(P(3),.4,1.))*(.0015/(d+.001)+.0007/(d2+.001)*P(1)); }
float fl=uBeat*P(2)*.25; col+=hsv2rgb(vec3(P(3),.3,1.))*fl;
OUT(vec4(col,1.));"""),
 ("gyroid", "Gyroid 3D", 0x9AF7FF, [("Speed",0,2,.6),("Scale",1,6,2),("Thick",.005,.2,.03),("Hue",0,1,.55),("Fog",0,1,.5)], """
vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 ro=vec3(0.,0.,uT*P(0)); vec3 rd=normalize(vec3(uv,1.));
rd.xy=rot(uT*.08)*rd.xy; float t=0.; float g=0.; float th=P(2)*(1.+uLow*.6);
for(int i=0;i<80;i++){ vec3 q=(ro+rd*t)*P(1);
  float d=(abs(dot(sin(q),cos(q.yzx)))/1.5-th)/P(1);
  g+=.01/(.02+abs(d)); if(d<.001) break; t+=d; if(t>20.) break; }
vec3 col=hsv2rgb(vec3(P(3)+t*.03,.6,1.))*(g*.09)*exp(-t*(.04+P(4)*.12))*(1.+uBeat*.3);
OUT(vec4(col,1.));"""),
 ("menger", "Menger Sponge 3D", 0xD6B4FF, [("Speed",0,2,.4),("Iter",1,4,3),("Spin",0,1,.3),("Hue",0,1,.75),("Glow",0,1,.5)], """
vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 ro=vec3(0.,0.,-3.); vec3 rd=normalize(vec3(uv,1.5));
float t=0.; float hit=0.; float stp=0.; float ang=uT*P(0);
for(int i=0;i<72;i++){ vec3 q=ro+rd*t; q.xz=rot(ang)*q.xz; q.xy=rot(ang*P(2))*q.xy;
  vec3 b=abs(q)-vec3(1.); float d=max(b.x,max(b.y,b.z)); float s=1.;
  for(int k=0;k<4;k++){ if(float(k)>=floor(P(1))) break;
    vec3 a=vec3(gmod(q.x*s,2.)-1.,gmod(q.y*s,2.)-1.,gmod(q.z*s,2.)-1.); s*=3.;
    vec3 r=abs(vec3(1.)-3.*abs(a)); float da=max(r.x,r.y), db=max(r.y,r.z), dc=max(r.z,r.x);
    float c=(min(da,min(db,dc))-1.)/s; d=max(d,c); }
  if(d<.001){ hit=1.; break; } t+=d; stp+=1.; if(t>10.) break; }
float sh=1.-stp/72.;
vec3 col=hsv2rgb(vec3(P(3)+t*.05,.5,1.))*hit*sh*sh*(1.+uLow*.6)+hsv2rgb(vec3(P(3)+.1,.7,1.))*stp/72.*P(4);
OUT(vec4(col,1.));"""),
 ("pillars", "Infinite Pillars 3D", 0xFFD27A, [("Speed",0,3,1),("Spacing",1,4,2),("Width",.1,.6,.3),("Hue",0,1,.1),("Fog",0,1,.6)], """
vec2 uv=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 ro=vec3(sin(uT*.3)*.5,.2,uT*P(0)*2.); vec3 rd=normalize(vec3(uv,1.2));
rd.xy=rot(sin(uT*.2)*.15)*rd.xy;
float t=0.; float hit=0.; vec3 q=ro;
for(int i=0;i<80;i++){ q=ro+rd*t; vec2 c=vec2(gmod(q.x+P(1)*.5,P(1))-P(1)*.5,gmod(q.z+P(1)*.5,P(1))-P(1)*.5);
  float h=hash(floor((q.xz+P(1)*.5)/P(1)))*1.5+.3+uLow*.5;
  float dp=max(length(c)-P(2),q.y-h); float dfl=q.y+1.; float d=min(dp,dfl);
  if(d<.002){ hit=1.; break; } t+=d*.9; if(t>40.) break; }
float fog=exp(-t*P(4)*.08); float stripe=.5+.5*sin(q.y*20.);
vec3 col=hsv2rgb(vec3(P(3)+q.y*.05,.6,1.))*hit*fog*(.4+.6*stripe*step(-.99,q.y))+hsv2rgb(vec3(P(3)+.5,.5,.2))*(1.-fog);
OUT(vec4(col,1.));"""),
 ("ocean", "Ocean Waves", 0x2E7BFF, [("Waves",.2,2,1),("Speed",0,2,.6),("Sun",0,1,.6),("Hue",0,1,.58),("Choppy",0,1,.5)], """
vec2 p=vUv-.5; float hz=.12; vec3 col;
vec3 sky=mix(hsv2rgb(vec3(P(3)+.02,.5,.9)),hsv2rgb(vec3(P(3)-.05,.6,.4)),clamp(p.y*2.,0.,1.));
if(p.y>hz){ float sd=length(vec2(p.x,p.y-hz-.12)); col=sky+vec3(1.,.8,.5)*P(2)*(.02/(sd+.02)); }
else { float z=.25/(hz-p.y+.01); vec2 w=vec2(p.x*z,z+uT*P(1));
  float h=fbm(w*P(0))+fbm(w*P(0)*2.3+uT*.3)*P(4)*.5+uLow*.2;
  float spec=pow(clamp(h*1.2-.3,0.,1.),4.)*P(2)*exp(-abs(p.x)*4.);
  col=mix(hsv2rgb(vec3(P(3),.8,.25+h*.4)),sky,exp(-z*.06)*.6)+vec3(1.,.85,.6)*spec; }
OUT(vec4(col,1.));"""),
 ("clouds", "Sky Clouds", 0xCFE8FF, [("Cover",0,1,.5),("Speed",0,2,.3),("Scale",.5,4,1.5),("Hue",0,1,.58),("Sunset",0,1,.3)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.);
vec3 sky=mix(hsv2rgb(vec3(P(3),.55,.95)),hsv2rgb(vec3(.05,.7,1.)),P(4)*(1.-vUv.y));
vec2 q=p*P(2)*2.+vec2(uT*P(1)*.3,0.);
float c=fbm(q+fbm(q*2.+uT*.05)); c=smoothstep(1.-P(0)-.2,1.-P(0)+.3,c);
float sh=fbm(q+vec2(.08,.08));
vec3 cl=mix(vec3(1.),vec3(.6,.62,.7),sh)*(1.+uLow*.2);
OUT(vec4(mix(sky,cl,c),1.));"""),
 ("constellation", "Constellations", 0xFFF3B0, [("Stars",10,60,30),("Links",0,.4,.18),("Drift",0,1,.4),("Hue",0,1,.13),("Twinkle",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=vec3(0.); float n=floor(P(0));
for(int i=0;i<60;i++){ if(float(i)>=n) break; float fi=float(i);
  vec2 a=(vec2(hash(vec2(fi,1.)),hash(vec2(fi,2.)))-.5)*vec2(1.8,1.)+vec2(sin(uT*.2+fi),cos(uT*.17+fi*1.3))*.05*P(2);
  float tw=.6+.4*sin(uT*3.*P(4)+fi*7.)+uBeat*.3;
  col+=hsv2rgb(vec3(P(3)+fi*.01,.3,1.))*.0007/(dot(p-a,p-a)+.0004)*tw;
  float fj=fi+1.; vec2 b=(vec2(hash(vec2(fj,1.)),hash(vec2(fj,2.)))-.5)*vec2(1.8,1.)+vec2(sin(uT*.2+fj),cos(uT*.17+fj*1.3))*.05*P(2);
  if(length(a-b)<P(1)*2.){ vec2 pa=p-a, ba=b-a; float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.); float d=length(pa-ba*h);
    col+=hsv2rgb(vec3(P(3)+.5,.5,1.))*(1.-smoothstep(0.,1.5/uRes.y,d))*.35*(.5+uMid); } }
OUT(vec4(col,1.));"""),
 ("honeycomb", "Honeycomb Glow", 0xFFB300, [("Scale",3,30,10),("Pulse",0,1,.6),("Edge",0,1,.4),("Hue",0,1,.11),("Wave",0,2,1)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0);
vec2 r=vec2(1.,1.732); vec2 h=r*.5;
vec2 a=vec2(gmod(p.x,r.x)-h.x,gmod(p.y,r.y)-h.y), b=vec2(gmod(p.x-h.x,r.x)-h.x,gmod(p.y-h.y,r.y)-h.y);
vec2 g=dot(a,a)<dot(b,b)?a:b; vec2 id=p-g;
float e=max(abs(g.x)*.866+abs(g.y)*.5,abs(g.y));
float edge=1.-smoothstep(.42-P(2)*.1,.5,e);
float w=.5+.5*sin(length(id)*.5*P(4)-uT*3.)+hash(id)*.2;
vec3 col=hsv2rgb(vec3(P(3)+hash(id)*.08,.85,1.))*(edge*(.15+w*(.5+uLow*P(1))))+hsv2rgb(vec3(P(3),.9,1.))*(1.-edge)*.3*w;
OUT(vec4(col,1.));"""),
 ("triangles", "Triangle Mosaic", 0x7EE0C3, [("Scale",3,30,10),("Speed",0,2,.5),("Hue",0,1,.45),("Spread",0,1,.5),("Flash",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0); p.x+=p.y*.577;
vec2 id=floor(p); vec2 f=fract(p); float up=step(f.x,f.y); vec2 tid=id*2.+vec2(up,0.);
float rnd=hash(tid); float v=.5+.5*sin(uT*P(1)*3.+rnd*6.2831);
float fl=step(.9,fract(rnd*13.+floor(uT*2.)*.37))*uBeat*P(4);
float edge=min(min(f.x,f.y),abs(f.x-f.y)); float ln=smoothstep(0.,.04,edge);
vec3 col=hsv2rgb(vec3(P(2)+rnd*P(3)*.4,.7,.3+v*.7+fl))*ln;
OUT(vec4(col,1.));"""),
 ("checkerfloor", "Checker Floor", 0xF2F2F2, [("Speed",0,3,1),("Size",.2,3,.6),("Turn",-1,1,.2),("Hue",0,1,.85),("Colour",0,1,.5)], """
vec2 p=vUv-.5; vec3 col=vec3(0.); float hz=.15;
if(p.y<hz){ float z=.3/(hz-p.y); vec2 w=vec2(p.x*z,z+uT*P(0)*2.); w=rot(uT*P(2)*.3)*w;
  vec2 c=floor(w/P(1)); float ch=gmod(c.x+c.y,2.);
  vec3 a=mix(vec3(1.),hsv2rgb(vec3(P(3),.8,1.)),P(4)), b=mix(vec3(.05),hsv2rgb(vec3(P(3)+.5,.8,.25)),P(4));
  col=mix(b,a,ch)*exp(-z*.07)*(1.+uBeat*.3); }
else col=hsv2rgb(vec3(P(3)+.1,.5,.25))*(1.-smoothstep(hz,.5,p.y));
OUT(vec4(col,1.));"""),
 ("retrosun", "Retro Sun", 0xFF4FA3, [("Bands",4,20,10),("Grid",0,1,1),("Speed",0,3,1),("Hue",0,1,.92),("Glow",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=vec3(0.); float hz=-.05;
vec3 sky=mix(hsv2rgb(vec3(P(3)-.15,.8,.25)),hsv2rgb(vec3(P(3),.7,.05)),clamp((p.y-hz)*2.,0.,1.));
if(p.y>hz){ vec2 c=p-vec2(0.,.12); float r=length(c); float sun=step(r,.28+uLow*.02);
  float band=step(.5,fract((c.y+.3)*P(0)*(1.-c.y*1.2)))+step(0.,c.y);
  col=sky+mix(vec3(1.,.85,.2),hsv2rgb(vec3(P(3),.8,1.)),clamp(.5-c.y*2.,0.,1.))*sun*clamp(band,0.,1.)+hsv2rgb(vec3(P(3),.7,1.))*P(4)*.02/(abs(r-.28)+.02); }
else { float z=.25/(hz-p.y+.01); vec2 w=vec2(p.x*z,z+uT*P(2)*2.); vec2 f=abs(fract(w)-.5);
  float ln=(1.-smoothstep(0.,.03*z,min(f.x,f.y)))*P(1);
  col=hsv2rgb(vec3(P(3)-.1,.8,1.))*ln*exp(-z*.05)*(1.+uBeat*.4)+vec3(.02,0.,.05); }
OUT(vec4(col,1.));"""),
 ("circuit", "Circuit Board", 0x3BFF8F, [("Scale",4,30,12),("Speed",0,3,1),("Pulse",0,1,.6),("Hue",0,1,.38),("Density",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0); vec2 id=floor(p); vec2 f=fract(p)-.5; float rnd=hash(id);
float hv=step(.5,rnd); float d=hv>.5?abs(f.y):abs(f.x);
float trace=step(rnd,.6+P(4)*.4)*(1.-smoothstep(.04,.07,d));
float pad=1.-smoothstep(.12,.16,length(f)); pad*=step(.75,hash(id+3.));
float sig=pow(.5+.5*sin((hv>.5?p.x:p.y)*2.-uT*P(1)*6.+rnd*20.),12.)*P(2)*(1.+uLow);
vec3 base=hsv2rgb(vec3(P(3),.7,.25));
vec3 col=base*(trace+pad)+hsv2rgb(vec3(P(3)+.05,.5,1.))*(trace*sig+pad*uBeat);
OUT(vec4(col,1.));"""),
 ("plasmaorb", "Plasma Orb", 0xFF66FF, [("Size",.15,.45,.3),("Arcs",2,12,6),("Speed",0,3,1),("Hue",0,1,.82),("Glow",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p); float a=atan2(p.y,p.x); float R=P(0)*(1.+uLow*.15);
vec3 col=vec3(0.);
for(int i=0;i<12;i++){ if(float(i)>=P(1)) break; float fi=float(i);
  float aa=fi/P(1)*6.2831+sin(uT*P(2)*.7+fi)*1.5;
  float wig=(fbm(vec2(r*6.-uT*P(2)*2.,fi*3.))-.5)*.6*(r/R);
  float d=abs(sin((a-aa-wig)*.5))*r;
  col+=hsv2rgb(vec3(P(3)+fi*.02,.6,1.))*.004/(d+.004)*step(.03,r)*(1.-smoothstep(R*.8,R,r)); }
float shell=exp(-abs(r-R)*60.)*.8+exp(-r*8.)*.6;
col+=hsv2rgb(vec3(P(3),.5,1.))*(shell+P(4)*.03/(abs(r-R)+.03))*(1.+uBeat*.3);
OUT(vec4(col,1.));"""),
 ("roses", "Rose Curves", 0xFF7A8A, [("Petals",2,12,5),("Layers",1,8,4),("Spin",-1,1,.2),("Hue",0,1,.95),("Width",0,1,.4)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float r=length(p); float a=atan2(p.y,p.x); vec3 col=vec3(0.);
for(int i=0;i<8;i++){ if(float(i)>=P(1)) break; float fi=float(i);
  float k=floor(P(0))+fi*.5; float rr=(.12+fi*.05)*(1.+uLow*.2)*abs(cos(k*(a+uT*P(2)*(1.+fi*.2))));
  float d=abs(r-rr);
  col+=hsv2rgb(vec3(P(3)+fi*.06,.65,1.))*(1.-smoothstep(0.,.004+P(4)*.012,d))*(.6+.4*uMid); }
OUT(vec4(col,1.));"""),
 ("spirograph", "Spirograph", 0x8AF0FF, [("Ratio",1.5,9,4.3),("Offset",.1,1,.7),("Speed",0,2,.4),("Hue",0,1,.5),("Trail",.5,6,3)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=vec3(0.);
float R=.3, rr=R/P(0), dd=rr*P(1)*(1.+uLow*.3);
for(int i=0;i<200;i++){ float t=uT*P(2)*3.-float(i)*.032*P(4);
  vec2 q=vec2((R-rr)*cos(t)+dd*cos((R-rr)/rr*t),(R-rr)*sin(t)-dd*sin((R-rr)/rr*t));
  float fade=1.-float(i)/200.;
  col+=hsv2rgb(vec3(P(3)+float(i)*.003,.6,1.))*.00012/(dot(p-q,p-q)+.00012)*fade*.35; }
OUT(vec4(col,1.));"""),
 ("seedoflife", "Seed of Life", 0xFFE08A, [("Rings",1,3,2),("Radius",.05,.3,.14),("Spin",-1,1,.1),("Hue",0,1,.12),("Glow",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); p=rot(uT*P(2)*.3)*p; float R=P(1)*(1.+uLow*.1); float d=abs(length(p)-R);
for(int i=0;i<6;i++){ float a=float(i)*1.0472; d=min(d,abs(length(p-vec2(cos(a),sin(a))*R)-R)); }
if(P(0)>=2.){ for(int i=0;i<12;i++){ float a=float(i)*.5236; float rr=(i-i/2*2==0)?2.*R:1.732*R; d=min(d,abs(length(p-vec2(cos(a),sin(a))*rr)-R)); } }
if(P(0)>=3.) d=min(d,abs(length(p)-3.*R));
vec3 col=hsv2rgb(vec3(P(3)+length(p)*.3,.55,1.))*((1.-smoothstep(0.,2./uRes.y,d))+P(4)*.004/(d+.004))*(1.+uBeat*.3);
OUT(vec4(col,1.));"""),
 ("phyllotaxis", "Golden Spiral", 0xF4C430, [("Seeds",50,600,300),("Size",.002,.02,.008),("Spin",-1,1,.15),("Hue",0,1,.1),("Pulse",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); p=rot(uT*P(2)*.3)*p; vec3 col=vec3(0.);
float r=length(p); float n=floor(P(0)); float c=.45/sqrt(n);
float k0=floor((r/c)*(r/c));
for(int j=-6;j<=6;j++){ float k=k0+float(j); if(k<0.||k>=n) continue;
  float a=k*2.39996; vec2 q=vec2(cos(a),sin(a))*c*sqrt(k);
  float s=P(1)*(1.+SPECAT(clamp(k/n,0.,1.))*P(4)*2.);
  col+=hsv2rgb(vec3(P(3)+k/n*.4,.75,1.))*(1.-smoothstep(s*.6,s,length(p-q))); }
OUT(vec4(col,1.));"""),
 ("bubbles", "Bubbles", 0x8FE3FF, [("Count",5,60,25),("Rise",0,2,.5),("Size",.01,.12,.05),("Hue",0,1,.55),("Wobble",0,1,.5)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=hsv2rgb(vec3(P(3)+.05,.6,.08)); float ar=uRes.x/uRes.y;
for(int i=0;i<60;i++){ if(float(i)>=P(0)) break; float fi=float(i);
  float s=P(2)*(.5+hash(vec2(fi,4.)))*(1.+uLow*.2);
  float y=fract(hash(vec2(fi,7.))+uT*P(1)*(.2+hash(vec2(fi,9.))*.3))*1.3-.65;
  vec2 c=vec2((hash(vec2(fi,1.))-.5)*ar+sin(uT*2.+fi)*.03*P(4),y);
  float d=length(p-c);
  float rim=exp(-abs(d-s)*200./(1.+s*20.))*.9+(1.-smoothstep(s*.2,s*.4,length(p-c-vec2(-.35,.35)*s)))*.8;
  col+=hsv2rgb(vec3(P(3)+fi*.01,.4,1.))*rim*step(d,s*1.2); }
OUT(vec4(col,1.));"""),
 ("smoke", "Smoke", 0xB0B0B0, [("Speed",0,2,.5),("Scale",.5,4,1.5),("Density",0,1,.6),("Hue",0,1,.6),("Colour",0,1,.3)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(1); float t=uT*P(0);
vec2 q=vec2(fbm(p+vec2(0.,-t)),fbm(p+vec2(3.1,-t*1.3)));
float f=fbm(p*1.5+q*2.+vec2(0.,-t*1.5)+uLow*.3);
float v=smoothstep(.3,.9,f)*(P(2)+.3)*(1.-vUv.y*.4);
vec3 col=mix(vec3(v),hsv2rgb(vec3(P(3)+f*.2,.6,v)),P(4));
OUT(vec4(col,1.));"""),
 ("marble", "Ink Marble", 0x5C7CFF, [("Scale",.5,5,2),("Swirl",0,4,2),("Speed",0,1,.2),("Hue",0,1,.62),("Veins",0,1,.6)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*P(0); float t=uT*P(2);
vec2 q=vec2(fbm(p+t),fbm(p+vec2(5.2,1.3)-t));
vec2 r2=vec2(fbm(p+P(1)*q+vec2(1.7,9.2)+t*.5),fbm(p+P(1)*q+vec2(8.3,2.8)-t*.3));
float f=fbm(p+P(1)*r2+uLow*.2);
float vein=pow(1.-abs(sin(f*12.)),8.)*P(4);
vec3 col=mix(hsv2rgb(vec3(P(3),.7,.15)),hsv2rgb(vec3(P(3)+.1,.5,.95)),f)+vec3(1.,.95,.85)*vein;
OUT(vec4(col,1.));"""),
 ("glitchbars", "Glitch Bars", 0xFF2E63, [("Bars",4,60,20),("Speed",0,4,1.5),("Chaos",0,1,.5),("Hue",0,1,.95),("Mono",0,1,0)], """
vec2 p=vUv; float n=floor(P(0)); float row=floor(p.y*n); float t=floor(uT*P(1)*8.);
float r=hash(vec2(row,t)); float on=step(1.-P(2)*.8-.1-uBeat*.3,r);
float x=fract(p.x+hash(vec2(row,t+1.))*on);
float bar=step(.5,fract(x*(2.+floor(r*8.))));
vec3 c=hsv2rgb(vec3(P(3)+r*.3,.9,1.));
vec3 col=mix(c,vec3(1.),P(4))*bar*on*(.4+r*.6)+vec3(step(.97,hash(vec2(floor(p.x*80.),t))))*on*.3;
OUT(vec4(col,1.));"""),
 ("barcode", "Barcode Stripes", 0xEDEDED, [("Density",10,200,80),("Speed",0,3,.6),("Height",0,1,.6),("Hue",0,1,0),("Colour",0,1,.2)], """
vec2 p=vUv; float n=floor(P(0)); float id=floor(p.x*n+uT*P(1)*20.);
float w=step(.5,hash(vec2(id,1.)));
float h=.5+(hash(vec2(id,2.))-.5)*P(2)+SPECAT(fract(id/n))*.3*uLevel;
float bar=w*step(abs(p.y-.5),h*.5);
vec3 col=mix(vec3(bar),hsv2rgb(vec3(P(3)+hash(vec2(id,3.))*.2,.8,bar)),P(4));
OUT(vec4(col,1.));"""),
 ("starpoly", "Star Polygons", 0xFFD84D, [("Points",3,12,5),("Step",2,5,2),("Layers",1,8,4),("Hue",0,1,.13),("Spin",-1,1,.3)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); vec3 col=vec3(0.); float n=floor(P(0)); float k=floor(P(1));
for(int L=0;L<8;L++){ if(float(L)>=P(2)) break; float fl=float(L); float R=.08+fl*.06; float ang=uT*P(4)*(fl+1.)*.3;
  for(int i=0;i<12;i++){ if(float(i)>=n) break; float fi=float(i);
    float a1=ang+fi*6.2831/n, a2=ang+(fi+k)*6.2831/n;
    vec2 A=vec2(cos(a1),sin(a1))*R, B=vec2(cos(a2),sin(a2))*R;
    vec2 pa=p-A, ba=B-A; float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.); float d=length(pa-ba*h);
    col+=hsv2rgb(vec3(P(3)+fl*.07,.7,1.))*(1.-smoothstep(0.,2./uRes.y,d))*(.6+uLow*.6); } }
OUT(vec4(col,1.));"""),
 ("squares", "Concentric Squares", 0x00E5FF, [("Count",4,40,16),("Speed",-3,3,1),("Twist",0,1,.3),("Hue",0,1,.5),("Width",0,1,.3)], """
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.); float d0=max(abs(p.x),abs(p.y));
vec2 q=rot(d0*P(2)*6.+uT*.2)*p; float d=max(abs(q.x),abs(q.y));
float s=fract(d*P(0)-uT*P(1));
float ln=1.-smoothstep(P(4)*.4,P(4)*.4+.1,abs(s-.5)*2.);
vec3 col=hsv2rgb(vec3(P(3)+floor(d*P(0)-uT*P(1))*.04,.75,1.))*ln*(1.-smoothstep(.4,.8,d))*(1.+uBeat*.4);
OUT(vec4(col,1.));"""),
]
