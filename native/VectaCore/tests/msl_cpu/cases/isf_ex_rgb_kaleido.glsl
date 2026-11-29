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
uniform sampler2D inputImage;
uniform vec2 _inputImage_imgSize;
uniform float segments;
uniform float split;
uniform vec2 center;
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

vec2 kal(vec2 uv, float n) {
  vec2 p = uv - center; float r = length(p); float a = atan(p.y, p.x);
  float s = 6.28318 / n; a = mod(a, s); a = abs(a - s * 0.5);
  return center + r * vec2(cos(a), sin(a));
}
void main() {
  vec2 uv = kal(isf_FragNormCoord, floor(segments));
  float r = texture(inputImage, uv + vec2(split, 0.0)).r;
  float g = texture(inputImage, uv).g;
  float b = texture(inputImage, uv - vec2(split, 0.0)).b;
  isf_out = vec4(r, g, b, 1.0);
}
