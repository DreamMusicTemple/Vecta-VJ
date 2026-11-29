"""Transform & Fulldome tools: 360° (equirectangular) reorientation and panning, fulldome master (domemaster
fisheye) projection, flat-to-360 wrapping and Little Planet. Same portable dialect as tools/shaderlib.py.

Conventions (both builds): an equirectangular frame covers longitude −180…180° left→right and latitude −90…90°
bottom→top (vUv.y = 1 is the top). Direction vectors are y-up, z = forward (centre of the equirect frame).
Domemaster: azimuthal-equidistant fisheye in a circle filling the frame height; the bottom of the circle is the
front of the dome, the centre is the zenith.
"""

CAT_DOME = "Transform & Fulldome"

# direction d (y-up) → equirect uv, sampled with horizontal wrap
_EQ = "vec2(fract(atan2(DIR.x,DIR.z)/6.28318+.5),clamp(asin(clamp(DIR.y,-1.,1.))/3.14159+.5,0.,1.))"
def eq(dirvar):
    return _EQ.replace("DIR", dirvar)

FX_DOME_SPECS = [
 # 1 · rotate a 360° frame (smooth, with auto-rotation)
 ("equirotate", "360 Reorient", [("Yaw",-180,180,0),("Pitch",-90,90,0),("Roll",-180,180,0),("Auto Yaw",-90,90,0),("Auto Pitch",-30,30,0)], f"""
float lon=(vUv.x-.5)*6.28318; float lat=(vUv.y-.5)*3.14159;
vec3 d=vec3(cos(lat)*sin(lon),sin(lat),cos(lat)*cos(lon));
d.xy=rot(RAD(P(2)))*d.xy;
d.yz=rot(RAD(P(1)+P(4)*uTime))*d.yz;
d.xz=rot(RAD(P(0)+P(3)*uTime))*d.xz;
OUT(TEX(uTex,{eq('d')}));"""),
 # 2 · look around inside a 360° frame with a virtual camera
 ("equiview", "360 View", [("Yaw",-180,180,0),("Pitch",-90,90,0),("Roll",-180,180,0),("FOV",20,160,90),("Auto Pan",-90,90,0),("Wobble",0,1,0)], f"""
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.; float f=tan(RAD(P(3))*.5);
vec3 d=normalize(vec3(p.x*f,p.y*f,1.));
d.xy=rot(RAD(P(2))+sin(uTime*.7)*P(5)*.15)*d.xy;
d.yz=rot(RAD(P(1))+sin(uTime*.5)*P(5)*.1)*d.yz;
d.xz=rot(RAD(P(0)+P(4)*uTime))*d.xz;
OUT(TEX(uTex,{eq('d')}));"""),
 # 3 · domemaster for planetarium / fulldome projection
 ("domemaster", "Fulldome Master", [("Input",0,2,0),("Dome FOV",160,240,180),("Tilt",-90,90,0),("Spin",-180,180,0),("Auto Spin",-60,60,0),("Tiles",1,8,3),("Front FOV",30,170,100),("Mask",0,1,1),("Edge",0,.2,.01)], f"""
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.; float r=length(p);
float th=r*RAD(P(1))*.5; float ph=atan2(p.y,p.x);
vec3 dd=vec3(sin(th)*cos(ph),sin(th)*sin(ph),cos(th));
vec3 d=vec3(dd.x,dd.z,-dd.y);
d.yz=rot(-RAD(P(2)))*d.yz;
d.xz=rot(RAD(P(3)+P(4)*uTime))*d.xz;
float md=floor(P(0)+.5);
vec2 uv={eq('d')};
float lon=atan2(d.x,d.z); float lat=asin(clamp(d.y,-1.,1.));
vec2 wrap=vec2(fract(lon/6.28318*floor(P(5))+.5),clamp(lat/1.5708,0.,1.));
float fz=tan(RAD(P(6))*.5); vec2 front=d.xy/max(d.z,.001)/fz*.5+.5; front.x=(front.x-.5)*uRes.y/uRes.x*1.+.5;
float fin=step(0.,d.z)*step(0.,front.x)*step(front.x,1.)*step(0.,front.y)*step(front.y,1.);
uv=md<.5?uv:(md<1.5?wrap:front);
vec4 c=TEX(uTex,uv);
c=md>1.5?c*fin:c;
c=md>.5&&md<1.5?c*step(0.,lat):c;
float ed=max(P(8),.001); float m=P(7)>.5?smoothstep(1.,1.-ed,r):1.;
OUT(vec4(c.rgb*m,1.));"""),
 # 4 · wrap a flat picture into a 360° (equirect) frame
 ("flat2equi", "Flat to 360", [("Mode",0,1,0),("Tiles",1,8,3),("Height",.1,1,.6),("Offset",-1,1,0),("FOV",30,170,100),("Mirror",0,1,1)], """
float lon=(vUv.x-.5)*6.28318; float lat=(vUv.y-.5)*3.14159;
vec3 d=vec3(cos(lat)*sin(lon),sin(lat),cos(lat)*cos(lon));
float md=floor(P(0)+.5);
float u=fract(vUv.x*floor(P(1))); u=P(5)>.5?1.-abs(1.-2.*fract(vUv.x*floor(P(1))*.5)):u;
float v=(vUv.y-.5-P(3)*.5)/P(2)+.5;
vec4 cyl=TEX(uTex,vec2(u,clamp(v,0.,1.)))*step(0.,v)*step(v,1.);
float fz=tan(RAD(P(4))*.5); vec2 fr=d.xy/max(d.z,.001)/fz*.5+.5; fr.x=(fr.x-.5)*uRes.y/uRes.x*2.+.5;
float fin=step(0.,d.z)*step(0.,fr.x)*step(fr.x,1.)*step(0.,fr.y)*step(fr.y,1.);
vec4 fro=TEX(uTex,fr)*fin;
OUT(md<.5?cyl:fro);"""),
 # 5 · Little Planet (stereographic view of a 360° frame); Invert looks up into a tunnel
 ("littleplanet", "Little Planet", [("Zoom",.2,4,1),("Spin",-180,180,0),("Auto Spin",-90,90,10),("Invert",0,1,0),("Tilt",-45,45,0)], f"""
vec2 p=(vUv-.5)*vec2(uRes.x/uRes.y,1.)*2.; p=rot(RAD(P(1)+P(2)*uTime))*p;
float r=length(p); float th=2.*atan(r/P(0)); float ph=atan2(p.y,p.x);
vec3 d=vec3(sin(th)*cos(ph),-cos(th),sin(th)*sin(ph));
d.y=P(3)>.5?-d.y:d.y;
d.yz=rot(RAD(P(4)))*d.yz;
OUT(TEX(uTex,{eq('d')}));"""),
]
