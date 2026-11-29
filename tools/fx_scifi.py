"""Cybernetic & Sci-Fi processing: three effect categories (wireframe, futuristic, alien). Same portable dialect
as tools/shaderlib.py. Entries: (key, name, category, state, params, body); state "prev" = the effect's own
previous output in uPrev (persistence, echoes, trails)."""

CAT_SF_WIRE = "Sci-Fi · Wireframe"
CAT_SF_FUT = "Sci-Fi · Futuristic"
CAT_SF_ALIEN = "Sci-Fi · Alien"

_LUM = "dot(TEX(uTex,UV).rgb,vec3(.299,.587,.114))"
def lum(uv):
    return _LUM.replace("UV", uv)

_SOBEL = """vec2 px=1./uRes; float s00=""" + lum("vUv+px*vec2(-1.,-1.)*K") + """, s10=""" + lum("vUv+px*vec2(0.,-1.)*K") + """, s20=""" + lum("vUv+px*vec2(1.,-1.)*K") + """;
float s01=""" + lum("vUv+px*vec2(-1.,0.)*K") + """, s21=""" + lum("vUv+px*vec2(1.,0.)*K") + """;
float s02=""" + lum("vUv+px*vec2(-1.,1.)*K") + """, s12=""" + lum("vUv+px*vec2(0.,1.)*K") + """, s22=""" + lum("vUv+px*vec2(1.,1.)*K") + """;
float gx=s20+2.*s21+s22-s00-2.*s01-s02; float gy=s02+2.*s12+s22-s00-2.*s10-s20; float edge=length(vec2(gx,gy));
"""

FX_SCIFI = [
 # ------------------------------------------------------------------ wireframe
 ("wireconvert", "Wireframe", CAT_SF_WIRE, None, [("Mode",0,2,1),("Thickness",.5,4,1.2),("Grid",4,80,28),("Hue",-1,1,.48),("Glow",0,1,.5),("Mix",0,1,1)], """
vec4 src=TEX(uTex,vUv); """ + _SOBEL.replace("K", "P(1)") + """
float md=floor(P(0)+.5); float l0=dot(src.rgb,vec3(.299,.587,.114));
vec2 g=vUv*vec2(uRes.x/uRes.y,1.)*P(2); vec2 gd=vec2(.5)-abs(fract(g+vec2(l0*.6,l0*.9))-vec2(.5)); float gw=P(2)/uRes.y*1.2*P(1);
float grid=max(1.-smoothstep(gw*.5,gw*1.5,gd.x),1.-smoothstep(gw*.5,gw*1.5,gd.y))*smoothstep(.04,.2,l0);
float ln=md<.5?smoothstep(.15,.6,edge):(md<1.5?max(smoothstep(.15,.6,edge),grid*.8):grid);
vec3 lc=P(3)<0.?normalize(src.rgb+vec3(.05))*1.4:hsv2rgb(vec3(P(3),.75,1.));
vec3 col=lc*ln*(1.+uBeat*.3)+lc*smoothstep(.0,.8,edge)*P(4)*.4;
OUT(vec4(src.rgb+(col-src.rgb)*P(5),1.));"""),
 ("triangulate", "Triangulate", CAT_SF_WIRE, None, [("Size",4,60,18),("Jitter",0,1,.6),("Edges",0,1,.6),("Animate",0,2,.4),("Mix",0,1,1)], """
vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 p=vUv*asp*P(0); vec2 cell=floor(p); vec2 f=fract(p);
vec2 j00=(vec2(hash(cell),hash(cell+vec2(9.1,3.3)))-vec2(.5))*P(1)*.8*sin(uT*P(3)+hash(cell)*6.);
vec2 j10=(vec2(hash(cell+vec2(1.,0.)),hash(cell+vec2(10.1,3.3)))-vec2(.5))*P(1)*.8*sin(uT*P(3)+hash(cell+vec2(1.,0.))*6.)+vec2(1.,0.);
vec2 j01=(vec2(hash(cell+vec2(0.,1.)),hash(cell+vec2(9.1,4.3)))-vec2(.5))*P(1)*.8*sin(uT*P(3)+hash(cell+vec2(0.,1.))*6.)+vec2(0.,1.);
vec2 j11=(vec2(hash(cell+vec2(1.,1.)),hash(cell+vec2(10.1,4.3)))-vec2(.5))*P(1)*.8*sin(uT*P(3)+hash(cell+vec2(1.,1.))*6.)+vec2(1.,1.);
// which side of the diagonal j10–j01
vec2 dg=j01-j10; float sd=(f.x-j10.x)*dg.y-(f.y-j10.y)*dg.x; vec2 c=sd>0.?(j00+j10+j01)/3.:(j11+j10+j01)/3.;
vec3 tc=TEX(uTex,(cell+c)/P(0)/asp).rgb;
float e1=abs(sd)/length(dg); vec2 e2v=sd>0.?j00:j11; float e2=min(abs(f.x-e2v.x),abs(f.y-e2v.y));
float px=P(0)/uRes.y*1.2; float edge=1.-smoothstep(px*.5,px*1.5,min(e1,e2));
vec3 col=tc+(vec3(1.)*(.5+.5*uBeat)-tc)*edge*P(2)*.6;
OUT(vec4(TEX(uTex,vUv).rgb+(col-TEX(uTex,vUv).rgb)*P(4),1.));"""),
 ("pointcloud", "Point Cloud", CAT_SF_WIRE, None, [("Spacing",4,40,10),("Depth",0,1,.5),("Tilt",0,1,.4),("Size",0,1,.5),("Hue",-1,1,-1),("Mix",0,1,1)], """
vec2 asp=vec2(uRes.x/uRes.y,1.); float sp=P(0)/uRes.y; vec3 col=vec3(0.);
for(int k=0;k<3;k++){ // rows below may be lifted onto this pixel
  vec2 q=vUv*asp; vec2 id=floor(q/sp)-vec2(0.,float(k)); vec2 cen=(id+vec2(.5))*sp;
  vec3 s=TEX(uTex,cen/asp).rgb; float l=dot(s,vec3(.299,.587,.114));
  vec2 pos=cen+vec2(0.,l*P(1)*sp*2.5); pos.x=(pos.x-asp.x*.5)*(1.-P(2)*.4*(1.-pos.y))+asp.x*.5;
  float r=sp*(.12+.4*P(3))*(.4+l);
  vec3 c=P(4)<0.?s:hsv2rgb(vec3(P(4)+l*.2,.7,1.))*l;
  col+=c*(1.-smoothstep(r*.6,r,length(q-pos)))*1.4; }
OUT(vec4(TEX(uTex,vUv).rgb+(col-TEX(uTex,vUv).rgb)*P(5),1.));"""),
 ("surfgrid", "Surface Grid", CAT_SF_WIRE, None, [("Lines",10,120,48),("Height",0,.3,.08),("Wave",0,1,.3),("Thickness",.5,4,1.2),("Hue",-1,1,.5),("Mix",0,1,1)], """
float n=P(0); vec3 col=vec3(0.); float px=1./uRes.y*P(3);
for(int k=-2;k<=2;k++){
  float ry=(floor(vUv.y*n)+float(k)+.5)/n; float l=dot(TEX(uTex,vec2(vUv.x,ry)).rgb,vec3(.299,.587,.114));
  float y=ry+l*P(1)+sin(vUv.x*12.+uT*3.+ry*20.)*P(2)*.01; float d=abs(vUv.y-y);
  vec3 c=P(4)<0.?TEX(uTex,vec2(vUv.x,ry)).rgb*1.5:hsv2rgb(vec3(P(4)+l*.25,.7,1.))*(.3+l);
  col=max(col,c*(1.-smoothstep(px*.5,px*1.6,d)));
  float rx=(floor(vUv.x*n*uRes.x/uRes.y)+float(k)+.5)/(n*uRes.x/uRes.y); float lx=dot(TEX(uTex,vec2(rx,vUv.y)).rgb,vec3(.299,.587,.114));
  float x=rx+sin(vUv.y*12.-uT*3.)*P(2)*.006; float yy=vUv.y-lx*P(1)*.6; float dx=abs(vUv.x-x)*uRes.x/uRes.y;
  col=max(col,(P(4)<0.?TEX(uTex,vec2(rx,vUv.y)).rgb*1.3:hsv2rgb(vec3(P(4)+.1+lx*.25,.7,1.))*(.25+lx))*(1.-smoothstep(px*.5,px*1.6,dx))*.6); }
OUT(vec4(TEX(uTex,vUv).rgb+(col-TEX(uTex,vUv).rgb)*P(5),1.));"""),
 ("vectoroutline", "Vector Outline", CAT_SF_WIRE, None, [("Levels",2,16,6),("Width",.5,4,1.2),("Fill",0,1,.15),("Hue",-1,1,.55),("Shift",0,1,.3)], """
vec4 src=TEX(uTex,vUv); vec2 px=1./uRes*P(1);
float l=dot(src.rgb,vec3(.299,.587,.114))*P(0)+uT*P(4);
float lx=dot(TEX(uTex,vUv+vec2(px.x,0.)).rgb,vec3(.299,.587,.114))*P(0)+uT*P(4); float ly=dot(TEX(uTex,vUv+vec2(0.,px.y)).rgb,vec3(.299,.587,.114))*P(0)+uT*P(4);
float iso=step(.5,abs(floor(lx)-floor(l))+abs(floor(ly)-floor(l)));
vec3 c=P(3)<0.?src.rgb*1.5:hsv2rgb(vec3(P(3)+floor(l)*.09,.75,1.));
OUT(vec4(c*iso+src.rgb*P(2),1.));"""),
 ("vertexshake", "Vertex Shake", CAT_SF_WIRE, None, [("Amount",0,.1,.02),("Cells",2,30,10),("Speed",0,4,1),("Beat",0,1,.6),("Edges",0,1,.3)], """
vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 p=vUv*asp*P(1); vec2 c=floor(p); vec2 f=fract(p);
float kick=1.+P(3)*uBeat*3.;
vec2 o00=vec2(vnoise(c+vec2(uT*P(2),0.)),vnoise(c+vec2(5.,uT*P(2))))-vec2(.5);
vec2 o10=vec2(vnoise(c+vec2(1.,0.)+vec2(uT*P(2),0.)),vnoise(c+vec2(6.,uT*P(2))))-vec2(.5);
vec2 o01=vec2(vnoise(c+vec2(0.,1.)+vec2(uT*P(2),0.)),vnoise(c+vec2(5.,1.+uT*P(2))))-vec2(.5);
vec2 o11=vec2(vnoise(c+vec2(1.,1.)+vec2(uT*P(2),0.)),vnoise(c+vec2(6.,1.+uT*P(2))))-vec2(.5);
vec2 off=(o00+(o10-o00)*f.x)+((o01+(o11-o01)*f.x)-(o00+(o10-o00)*f.x))*f.y;
vec2 uv=vUv+off*P(0)*2.*kick;
vec3 col=TEX(uTex,uv).rgb; float e=min(min(f.x,1.-f.x),min(f.y,1.-f.y)); col+=vec3(.6,.9,1.)*(1.-smoothstep(0.,.04,e))*P(4)*(.5+uBeat);
OUT(vec4(col,1.));"""),
 # ------------------------------------------------------------------ futuristic
 ("hologram", "Hologram", CAT_SF_FUT, None, [("Hue",0,1,.52),("Lines",50,600,240),("Flicker",0,1,.4),("Glitch",0,1,.3),("Ghost",0,1,.4),("Mix",0,1,1)], """
float gl=step(1.-P(3)*.35,hash(vec2(floor(vUv.y*30.),floor(uTime*12.)))); vec2 uv=vUv+vec2((hash(vec2(floor(vUv.y*60.),floor(uTime*20.)))-.5)*.05*gl,0.);
vec3 s=TEX(uTex,uv).rgb; float l=dot(s,vec3(.299,.587,.114));
float r=TEX(uTex,uv+vec2(.004+gl*.01,0.)).r; float b=TEX(uTex,uv-vec2(.004+gl*.01,0.)).b;
vec3 h=hsv2rgb(vec3(P(0),.6,1.))*l*1.4+vec3(r,0.,b)*.25;
float sl=.65+.35*sin(vUv.y*P(1)*3.1416-uTime*8.); float band=smoothstep(.0,.03,abs(fract(vUv.y*.5-uTime*.15)-.5)-.47);
float fl=1.-P(2)*.45*step(.7,hash(vec2(floor(uTime*18.),1.)));
vec3 col=h*sl*fl+hsv2rgb(vec3(P(0),.4,1.))*(1.-band)*.25;
col+=TEX(uTex,uv+vec2(.02,0.)).rgb*P(4)*.25*hsv2rgb(vec3(P(0)+.1,.5,1.));
OUT(vec4(s+(col-s)*P(5),1.));"""),
 ("vectorcrt", "Vector CRT", CAT_SF_FUT, "prev", [("Persistence",0,.97,.8),("Phosphor",0,4,0),("Curve",0,.3,.12),("Bloom",0,2,.8),("Lines",0,1,.5)], """
vec2 c=vUv-vec2(.5); c*=1.+dot(c,c)*P(2)*2.; vec2 uv=c+vec2(.5);
float inb=step(0.,uv.x)*step(uv.x,1.)*step(0.,uv.y)*step(uv.y,1.);
vec3 s=TEX(uTex,uv).rgb; float l=dot(s,vec3(.299,.587,.114));
float ph=floor(P(1)+.5); vec3 tint=ph<.5?vec3(.25,1.,.4):(ph<1.5?vec3(1.,.65,.15):(ph<2.5?vec3(.9,.95,1.):(ph<3.5?vec3(.3,.6,1.):s/max(l,.001)*.6)));
vec3 now=tint*l*1.2; vec3 bl=vec3(0.); for(int i=0;i<8;i++){ float a=float(i)*.785; bl+=TEX(uTex,uv+vec2(cos(a),sin(a))*.006).rgb; } bl/=8.;
now+=tint*dot(bl,vec3(.333))*P(3)*.8;
vec3 old=TEX(uPrev,vUv).rgb*P(0);
vec3 col=max(now,old*vec3(.92,1.,.95));
col*=1.-P(4)*.35*(.5+.5*sin(vUv.y*uRes.y*1.5));
OUT(vec4(col*inb,1.));"""),
 ("rgbsplit", "RGB Separation", CAT_SF_FUT, None, [("Amount",0,.05,.008),("Angle",0,360,0),("Radial",0,1,.5),("Beat",0,1,.6)], """
vec2 c=vUv-vec2(.5); float k=P(0)*(1.+P(3)*uBeat*3.); vec2 d=vec2(cos(RAD(P(1))),sin(RAD(P(1))))*k; vec2 rd=c*k*8.;
vec2 of=d+(rd-d)*P(2);
OUT(vec4(TEX(uTex,vUv+of).r,TEX(uTex,vUv).g,TEX(uTex,vUv-of).b,1.));"""),
 ("datafragment", "Data Fragment", CAT_SF_FUT, None, [("Mode",0,2,0),("Blocks",4,64,16),("Amount",0,1,.4),("Rate",0,4,1),("Beat",0,1,.6)], """
float md=floor(P(0)+.5); vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 b=floor(vUv*asp*P(1)); float tk=floor(uTime*8.*P(2)*0.+uPhase*P(3)*2.);
float h=hash(b+vec2(tk,0.)); float on=step(1.-P(2)*(.5+P(4)*uBeat),h);
vec2 uv=vUv;
if(md<.5){ vec2 jump=(vec2(hash(b+vec2(tk,7.)),hash(b+vec2(3.,tk)))-vec2(.5))*.3; uv+=jump*on; }
else if(md<1.5){ float smear=vnoise(vec2(b.y*.7,tk))*on; uv.y+=smear*.08; uv.x-=fract(uTime*.5+h)*.05*on; }
else { vec3 s=TEX(uTex,vUv).rgb; float l=dot(s,vec3(.333)); uv+=(vec2(s.r,s.b)-vec2(.5))*.08*on*P(2)*2.; }
vec3 col=TEX(uTex,uv).rgb; col=on>.5&&hash(b+vec2(tk,11.))>.8?col.gbr:col;
OUT(vec4(col,1.));"""),
 ("scandistort", "Scan Distort", CAT_SF_FUT, None, [("Wobble",0,.05,.008),("Bar",0,1,.5),("Noise",0,1,.25),("Speed",0,4,1),("Lines",0,1,.4)], """
float y=vUv.y; float bar=fract(uTime*.2*P(3)); float near=exp(-abs(y-bar)*40.);
float wob=sin(y*180.+uTime*20.*P(3))*P(0)*(.3+near*P(1)*3.)+(vnoise(vec2(y*80.,uTime*30.))-.5)*P(0)*.6;
vec3 col=TEX(uTex,vec2(vUv.x+wob,y)).rgb;
col+=vec3(.5,.9,1.)*near*P(1)*.35;
col+=vec3(hash(vUv*uRes+vec2(uTime*61.,0.))-.5)*P(2)*.5;
col*=1.-P(4)*.4*step(.5,fract(vUv.y*uRes.y*.5));
OUT(vec4(col,1.));"""),
 ("cyberflicker", "Cyber Flicker", CAT_SF_FUT, None, [("Rate",.25,8,1),("Depth",0,1,.6),("Chroma",0,.03,.008),("Noise",0,1,.3)], """
float ph=fract(uPhase/P(0)); float tk=floor(uPhase/P(0)*4.); float fl=step(.55,hash(vec2(tk,3.)))*exp(-ph*6.);
float ch=P(2)*(1.+fl*4.); vec3 col=vec3(TEX(uTex,vUv+vec2(ch,0.)).r,TEX(uTex,vUv).g,TEX(uTex,vUv-vec2(ch,0.)).b);
float drop=1.-P(1)*step(.5,hash(vec2(floor(uTime*24.),tk)))*fl; col*=drop;
col+=vec3(hash(vUv*uRes+vec2(floor(uTime*30.))))*P(3)*fl*.6;
col=hash(vec2(tk,9.))>.8&&fl>.3?col.bgr:col;
OUT(vec4(col,1.));"""),
 ("spectralghost", "Spectral Ghost", CAT_SF_FUT, "prev", [("Decay",0,.98,.85),("Hue Shift",0,.2,.04),("Drift X",-.01,.01,.002),("Drift Y",-.01,.01,.003),("Zoom",0,.02,.004)], """
vec3 s=TEX(uTex,vUv).rgb; vec2 c=vUv-vec2(.5); vec2 pu=c*(1.-P(4))+vec2(.5)-vec2(P(2),P(3));
vec3 g=TEX(uPrev,pu).rgb; vec3 hv=rgb2hsv(max(g,vec3(0.))); hv.x=fract(hv.x+P(1)); g=hsv2rgb(hv)*P(0);
OUT(vec4(max(s,g),1.));"""),
 ("radialspin", "Radial Spin Warp", CAT_SF_FUT, None, [("Amount",0,.2,.04),("Spokes",1,16,6),("Spin",-3,3,.6),("Zoom",-.5,.5,0),("Beat",0,1,.5)], """
vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 c=(vUv-vec2(.5))*asp; float r=length(c); float a=atan2(c.y,c.x);
float w=sin(a*floor(P(1))+uT*P(2))*P(0)*(1.+P(4)*uBeat*2.); float rr=r*(1.+w)*(1.-P(3)*.5); float aa=a+w*2.;
vec2 q=vec2(cos(aa),sin(aa))*rr/asp+vec2(.5);
OUT(vec4(TEX(uTex,q).rgb,1.));"""),
 # ------------------------------------------------------------------ alien
 ("portalwarp", "Portal Warp", CAT_SF_ALIEN, None, [("Radius",.05,.6,.3),("Swirl",-8,8,3),("Pull",0,1,.5),("Glow",0,2,1),("Hue",0,1,.75)], """
vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 c=(vUv-vec2(.5))*asp; float r=length(c); float R=P(0)*(1.+uBeat*.05);
float inside=smoothstep(R,R*.9,r); float k=1.-smoothstep(0.,R,r);
float a=atan2(c.y,c.x)+P(1)*k*k+uT*.5*inside; float rr=r*(1.-P(2)*k*.8);
vec2 q=vec2(cos(a),sin(a))*rr/asp+vec2(.5);
vec3 col=TEX(uTex,q).rgb; col=col*(1.-inside*.3)+hsv2rgb(vec3(P(4)+r*2.,.7,1.))*inside*fbm(vec2(a*2.,r*10.-uT*2.))*.6;
col+=hsv2rgb(vec3(P(4),.6,1.))*exp(-abs(r-R)*60.)*P(3)*(1.+uLow);
OUT(vec4(col,1.));"""),
 ("gravlens", "Gravity Lens", CAT_SF_ALIEN, None, [("Mass",0,.1,.03),("Size",0,.3,.08),("Orbit",0,1,.4),("Ring",0,2,.8),("Hue",0,1,.08)], """
vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 cen=vec2(.5)+vec2(sin(uT*.4),cos(uT*.31)*.6)*.25*P(2);
vec2 c=(vUv-cen)*asp; float r=max(length(c),1e-4); float m=P(0)*(1.+uLow*.5);
vec2 q=vUv-c/r*(m/r)*.1/asp;
vec3 col=TEX(uTex,q).rgb*smoothstep(P(1)*.95,P(1)*1.05,r);
float er=sqrt(m*.1); col+=hsv2rgb(vec3(P(4)+atan2(c.y,c.x)*.05,.7,1.))*exp(-abs(r-max(er,P(1)*1.1))*120.)*P(3);
OUT(vec4(col,1.));"""),
 ("energyfield", "Energy Field", CAT_SF_ALIEN, None, [("Amount",0,2,1),("Speed",0,4,1),("Hue",0,1,.55),("Edges",0,1,.6),("Mix",0,1,1)], """
vec4 src=TEX(uTex,vUv); """ + _SOBEL.replace("K", "1.5") + """
vec2 q=vUv*vec2(uRes.x/uRes.y,1.)*6.; float n=fbm(q+vec2(uT*P(1),-uT*P(1)*.7)); float arcs=pow(1.-abs(sin(n*12.+uT*P(1)*3.)),12.);
float l=dot(src.rgb,vec3(.299,.587,.114)); float aura=smoothstep(.05,.4,edge+l*.3)*(.5+.5*sin(uT*4.+n*6.));
vec3 ec=hsv2rgb(vec3(P(2)+n*.2,.75,1.));
vec3 col=src.rgb+ec*(arcs*smoothstep(.0,.3,edge*P(3)*3.+l*.4)+aura*.25)*P(0)*(1.+uBeat*.6);
OUT(vec4(src.rgb+(col-src.rgb)*P(4),1.));"""),
 ("beamwarp", "Beam Warp", CAT_SF_ALIEN, None, [("Width",.05,.6,.22),("Lift",0,.3,.08),("Light",0,2,1),("Position",0,1,.5),("Hue",0,1,.45)], """
float bx=P(3); float w=P(0)*(.4+.6*(1.-vUv.y)); float dx=(vUv.x-bx)*uRes.x/uRes.y; float inb=smoothstep(w,w*.8,abs(dx));
float lift=P(1)*inb*fract(vUv.y*2.+uT*.5); vec2 uv=vec2(vUv.x+sin(vUv.y*40.+uT*6.)*.004*inb,vUv.y-lift);
vec3 col=TEX(uTex,uv).rgb; vec3 bc=hsv2rgb(vec3(P(4),.35,1.));
col+=bc*inb*(.35+.25*sin(vUv.y*60.-uT*12.))*P(2)*(1.+uLow);
col+=bc*exp(-abs(abs(dx)-w)*80.)*P(2)*.6;
OUT(vec4(col,1.));"""),
 ("biomorph", "Biomorph", CAT_SF_ALIEN, None, [("Flow",0,.1,.03),("Ribs",0,1,.4),("Sheen",0,1,.5),("Speed",0,3,.6),("Scale",1,10,3)], """
vec2 q=vUv*P(4); float t=uT*P(3); vec2 w=vec2(fbm(q+vec2(t,0.)),fbm(q+vec2(0.,t)+vec2(5.2,1.3)))-vec2(.5);
vec2 uv=vUv+w*P(0)*2.*(1.+uLow);
float rib=sin((uv.y+w.x*.5)*80.)*.5+.5; vec3 col=TEX(uTex,uv).rgb*(1.-P(1)*.35*rib);
vec3 n=normalize(vec3(w*4.+vec2(0.,rib*P(1)*.6),1.)); float sh=pow(max(dot(reflect(vec3(0.,0.,-1.),n),normalize(vec3(.4,.6,-.7))),0.),12.);
col+=vec3(.7,1.,.85)*sh*P(2);
OUT(vec4(col,1.));"""),
 ("xenointerf", "Xeno Interference", CAT_SF_ALIEN, None, [("Amount",0,1,.5),("Bands",4,80,24),("Glyphs",0,1,.4),("Speed",0,4,1),("Hue",0,1,.35)], """
vec3 s=TEX(uTex,vUv).rgb; vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 p=(vUv-vec2(.5))*asp;
float m=sin(length(p-vec2(.2,.1))*P(1)*6.-uT*P(3)*2.)*sin(length(p+vec2(.25,.05))*P(1)*6.+uT*P(3)*1.7);
float band=smoothstep(.6,.9,m); vec3 col=s+(vec3(1.)-s-s)*band*P(0)*.6;
vec2 gc=floor(p*14.); float on=step(1.-P(2)*.25,hash(gc+vec2(floor(uPhase*2.),0.))); vec2 gf=fract(p*14.)-vec2(.5);
float gly=step(.5,hash(floor(gf*4.+vec2(2.))+gc))*step(max(abs(gf.x),abs(gf.y)),.36);
col+=hsv2rgb(vec3(P(4),.7,1.))*gly*on*(.7+uBeat);
col+=hsv2rgb(vec3(P(4)+.5,.6,1.))*(1.-smoothstep(0.,.05,abs(m)))*P(0)*.25;
OUT(vec4(col,1.));"""),
 ("energywaves", "Energy Waves", CAT_SF_ALIEN, None, [("Strength",0,.05,.015),("Speed",0,3,1),("Rings",1,8,3),("Glow",0,2,.8),("Hue",0,1,.6)], """
vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 c=(vUv-vec2(.5))*asp; float r=length(c); vec2 dir=c/max(r,1e-4);
float disp=0.; float glw=0.;
for(int k=0;k<8;k++){ float fk=float(k); if(fk>=P(2)) break; float age=fract(uPhase*.25*P(1)+fk/P(2)); float rr=age*1.2;
  float w=exp(-abs(r-rr)*30.)*(1.-age); disp+=w; glw+=exp(-abs(r-rr)*90.)*(1.-age); }
vec2 uv=vUv+dir/asp*disp*P(0)*(1.+uLow);
vec3 col=TEX(uTex,uv).rgb+hsv2rgb(vec3(P(4)+r,.65,1.))*glw*P(3);
OUT(vec4(col,1.));"""),
 ("spacewarp", "Space Warp", CAT_SF_ALIEN, None, [("Amount",0,.1,.03),("Scale",1,12,4),("Speed",0,3,.6),("Grid",0,1,.4),("Hue",0,1,.55)], """
vec2 asp=vec2(uRes.x/uRes.y,1.); vec2 p=vUv*asp*P(1); float t=uT*P(2);
vec2 w=vec2(sin(p.y*1.3+t)+sin(p.x*.7-t*1.3),cos(p.x*1.1-t*.8)+sin(p.y*.9+t*1.1))*.5;
vec2 uv=vUv+w*P(0)*(1.+uLow*.6);
vec3 col=TEX(uTex,uv).rgb; vec2 g=(uv*asp*P(1)*2.); vec2 gd=vec2(.5)-abs(fract(g)-vec2(.5)); float gw=P(1)*2./uRes.y*1.2;
col+=hsv2rgb(vec3(P(4)+length(w)*.3,.7,1.))*max(1.-smoothstep(gw*.5,gw*1.6,gd.x),1.-smoothstep(gw*.5,gw*1.6,gd.y))*P(3)*.6;
OUT(vec4(col,1.));"""),
 ("cosmictrails", "Cosmic Trails", CAT_SF_ALIEN, "prev", [("Decay",0,.98,.9),("Zoom",0,.03,.008),("Sparkle",0,1,.4),("Hue Shift",0,.1,.02),("Spin",-.05,.05,.004)], """
vec3 s=TEX(uTex,vUv).rgb; vec2 c=vUv-vec2(.5); c=rot(P(4))*c; vec2 pu=c*(1.-P(1))+vec2(.5);
vec3 g=TEX(uPrev,pu).rgb; vec3 hv=rgb2hsv(max(g,vec3(0.))); hv.x=fract(hv.x+P(3)); g=hsv2rgb(hv)*P(0);
float sp=step(.997-P(2)*.006,hash(floor(vUv*uRes*.5)+vec2(floor(uTime*20.),0.)))*dot(s,vec3(.333));
OUT(vec4(max(s,g)+vec3(sp)*2.,1.));"""),
]
