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
uniform float rings;
uniform vec4 tint;
uniform sampler2D fft;
uniform vec2 _fft_imgSize;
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

void main() {
  vec2 p = (isf_FragNormCoord - 0.5) * vec2(RENDERSIZE.x / RENDERSIZE.y, 1.0);
  float r = length(p), a = atan(p.y, p.x);
  float z = 0.4 / max(r, 0.001) + TIME * speed;
  float level = texture(fft, vec2(fract(a / 6.2831 + 0.5), 0.5)).r;
  float ring = smoothstep(0.35, 0.5, abs(fract(z * rings * 0.1) - 0.5) * 2.0);
  vec3 col = tint.rgb * ring * (0.3 + level * 2.0) * min(1.0, r * 4.0);
  isf_out = vec4(col, 1.0);
}
