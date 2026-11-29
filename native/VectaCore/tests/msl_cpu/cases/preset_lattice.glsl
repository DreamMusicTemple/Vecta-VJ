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
// Hyperspace Lattice — an endless neon lattice, flying forward and lurching on the beat
uniform float uSpeed;  // 0, 4, 1.2
uniform float uGap;    // 1.5, 5, 2.6
uniform float uThick;  // 0.02, 0.3, 0.07
uniform float uHue;    // 0, 1, 0.55

mat2 rot2(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 pal(float t) { return 0.5 + 0.5 * cos(6.2831 * (t + vec3(0.0, 0.33, 0.67))); }
float map(vec3 p) {
  vec3 q = p - uGap * floor(p / uGap) - 0.5 * uGap;
  float bx = length(q.yz), by = length(q.xz), bz = length(q.xy);
  return min(min(bx, by), bz) - uThick * (1.0 + iKick * 0.6);
}
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  vec3 ro = vec3(0.3, 0.2, iTime * uSpeed * 1.5 + iBeat * 0.4);
  vec3 rd = normalize(vec3(uv, 1.2));
  rd.xy *= rot2(iTime * 0.1);
  rd.xz *= rot2(sin(iTime * 0.2) * 0.4);
  float t = 0.0, glow = 0.0;
  for (int i = 0; i < 80; i++) {
    float d = map(ro + rd * t);
    glow += 0.015 / (0.02 + abs(d));
    if (d < 0.001 || t > 30.0) break;
    t += d * 0.8;
  }
  vec3 col = pal(uHue + t * 0.03 + iTime * 0.02) * glow * 0.06 * (1.0 + iLow);
  col *= exp(-t * 0.05);
  fragColor = vec4(col, 1.0);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
