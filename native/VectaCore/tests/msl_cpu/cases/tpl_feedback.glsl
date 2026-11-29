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
// Feedback loop: iChannel0 = input, iChannel2 = this effect's previous frame
uniform float uZoom;  // 0.9, 1.1, 1.02
uniform float uSwirl; // -1, 1, 0.15
uniform float uDecay; // 0, 0.99, 0.9

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 p = uv - 0.5; float r = length(p);
  float a = uSwirl * (0.5 - r) * (1.0 + iLow * 2.0);
  p = mat2(cos(a), -sin(a), sin(a), cos(a)) * p / uZoom;
  vec4 prev = texture(iChannel2, p + 0.5) * uDecay;
  vec4 cur = texture(iChannel0, uv);
  fragColor = max(cur, prev);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
