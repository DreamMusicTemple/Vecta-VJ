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
// Raymarched 3D shape — Vektur VJ Code Lab (Shadertoy-style GLSL)
// Controls: one uniform per line, comment = min, max, default (add "color" for colour pickers)
uniform float uSize;   // 0.2, 1.5, 0.8
uniform float uTwist;  // 0, 3, 1
uniform float uGlow;   // 0, 1, 0.5
uniform vec3 uTint;    // color 1.0, 0.45, 0.15

mat2 rot2(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float sdBox(vec3 p, vec3 b) { vec3 q = abs(p) - b; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0); }
float map(vec3 p) {
  p.xz *= rot2(iTime * 0.4);
  p.xy *= rot2(p.z * uTwist * 0.3 + iBeat * 0.25);
  float s = uSize * (1.0 + iKick * 0.25);
  return mix(length(p) - s, sdBox(p, vec3(s * 0.75)), 0.5 + 0.5 * sin(iTime * 0.7));
}
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  vec3 ro = vec3(0.0, 0.0, -3.0), rd = normalize(vec3(uv, 1.5));
  float t = 0.0, glow = 0.0;
  for (int i = 0; i < 90; i++) {
    float d = map(ro + rd * t);
    glow += 0.02 / (0.05 + abs(d));
    if (d < 0.001 || t > 10.0) break;
    t += d;
  }
  vec3 col = vec3(0.0);
  if (t < 10.0) {
    vec3 p = ro + rd * t; vec2 e = vec2(0.001, 0.0);
    vec3 n = normalize(vec3(map(p + e.xyy) - map(p - e.xyy), map(p + e.yxy) - map(p - e.yxy), map(p + e.yyx) - map(p - e.yyx)));
    float dif = clamp(dot(n, normalize(vec3(0.6, 0.8, -0.5))), 0.0, 1.0);
    col = uTint * (0.15 + dif) + pow(1.0 - abs(dot(n, rd)), 3.0) * 0.8;
  }
  col += uTint * glow * uGlow * 0.03 * (1.0 + iLow * 2.0);
  fragColor = vec4(col, 1.0);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
