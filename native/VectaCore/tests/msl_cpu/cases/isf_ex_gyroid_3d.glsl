#version 300 es
precision highp float;
precision highp int;
in vec2 vUv;
out vec4 isf_out;
#define isf_FragNormCoord vUv
uniform float TIME;
uniform float TIMEDELTA;
uniform vec2 RENDERSIZE;
uniform int PASSINDEX;
uniform int FRAMEINDEX;
uniform vec4 DATE;
uniform float speed;
uniform float thickness;
uniform float hue;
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

vec3 hsv(vec3 c) { vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0); return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y); }
float map(vec3 p) { return abs(dot(sin(p), cos(p.yzx))) / 1.5 - thickness; }
void main() {
  vec2 uv = (isf_FragNormCoord - 0.5) * vec2(RENDERSIZE.x / RENDERSIZE.y, 1.0);
  vec3 ro = vec3(0.0, 0.0, TIME * speed);
  vec3 rd = normalize(vec3(uv, 1.0));
  float t = 0.0, g = 0.0;
  for (int i = 0; i < 80; i++) {
    vec3 p = ro + rd * t;
    float d = map(p * 2.0) * 0.5;
    g += 0.01 / (0.02 + abs(d));
    if (d < 0.001) break;
    t += d;
    if (t > 20.0) break;
  }
  vec3 col = hsv(vec3(hue + t * 0.03, 0.6, 1.0)) * (g * 0.05) * exp(-t * 0.12);
  isf_out = vec4(col, 1.0);
}
