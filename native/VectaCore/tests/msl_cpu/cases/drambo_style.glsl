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
uniform int mode;
uniform bool invert;
uniform float amount;
uniform vec4 tint;
uniform vec2 center;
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

in vec2 texOffset;
void main() {
  vec2 px = isf_FragNormCoord * RENDERSIZE;
  vec4 c = texture(inputImage, (px + vec2(1.0, 0.0)) / _inputImage_imgSize);
  vec2 sz = _inputImage_imgSize;
  float f = texture(fft, vec2(isf_FragNormCoord.x, 0.5)).r;
  if (mode == 1) c.rgb = mix(c.rgb, tint.rgb * f * 2.0, amount);
  if (invert) c.rgb = 1.0 - c.rgb;
  c.rgb *= smoothstep(0.7, 0.0, distance(isf_FragNormCoord, center)) + 0.2 * sz.x / 64.0;
  isf_out = vec4(c.rgb, 1.0);
}
