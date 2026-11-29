#version 300 es
precision highp float;
precision highp int;
in vec2 vUv;
out vec4 isf_out;
uniform vec3 iResolution;
uniform float iTime;
uniform float iTimeDelta;
uniform int iFrame;
uniform float iFrameRate;
uniform vec4 iMouse;
uniform vec4 iDate;
uniform float iSampleRate;
uniform sampler2D iChannel0;
uniform sampler2D iChannel1;
uniform sampler2D iChannel2;
uniform sampler2D iChannel3;
uniform vec3 iChannelResolution[4];
uniform float iChannelTime[4];
uniform float iBPM;
uniform float iBeat;
uniform float iBar;
uniform float iBeatPhase;
uniform float iBarPhase;
uniform float iLow;
uniform float iMid;
uniform float iHigh;
uniform float iLevel;
uniform float iKick;
uniform float iPitch;
#line 1
// Chromatic Ripple — rings of RGB-split refraction that pulse out on every kick (iChannel0 = input)
uniform float uAmount; // 0, 0.05, 0.012
uniform float uRings;  // 2, 40, 14
uniform float uSplit;  // 0, 1, 0.5

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 c = uv - 0.5;
  c.x *= iResolution.x / iResolution.y;
  float r = length(c);
  float w = sin(r * uRings - iTime * 4.0 - iBeat * 3.14159) * uAmount * (1.0 + iKick * 2.0);
  vec2 dir = c / max(r, 0.0001);
  dir.x *= iResolution.y / iResolution.x;
  vec2 o = dir * w;
  float sp = uSplit * 0.6;
  vec3 col = vec3(texture(iChannel0, uv + o * (1.0 + sp)).r, texture(iChannel0, uv + o).g, texture(iChannel0, uv + o * (1.0 - sp)).b);
  fragColor = vec4(col, 1.0);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
