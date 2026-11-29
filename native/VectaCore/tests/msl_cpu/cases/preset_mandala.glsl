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
// Liquid Mandala — folded symmetry with a flowing warp; rings breathe on the beat
uniform float uFolds; // 3, 16, 8
uniform float uFlow;  // 0, 2, 0.6
uniform float uHue;   // 0, 1, 0.85

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  float r = length(uv), a = atan(uv.y, uv.x);
  float seg = 6.2831 / floor(uFolds);
  a = abs(a - seg * floor(a / seg) - seg * 0.5);
  vec2 p = vec2(cos(a), sin(a)) * r * 4.0;
  for (int i = 0; i < 5; i++) {
    p += vec2(sin(p.y * 1.3 + iTime * uFlow), cos(p.x * 1.1 - iTime * uFlow * 0.8)) * 0.35;
  }
  float v = 0.5 + 0.5 * sin(length(p) * 2.0 - iBeat * 1.5);
  vec3 col = 0.5 + 0.5 * cos(6.2831 * (uHue + v * 0.4 + r * 0.3 + vec3(0.0, 0.33, 0.67)));
  col *= smoothstep(1.2, 0.2, r) * (0.4 + v) * (0.8 + iLow * 0.8);
  fragColor = vec4(col, 1.0);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
