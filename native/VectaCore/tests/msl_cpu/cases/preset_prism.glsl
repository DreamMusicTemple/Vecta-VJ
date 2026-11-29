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
// Prism Shift — the picture seen through a spinning glass prism, facets split on the kick (iChannel0 = input)
uniform float uFacets; // 2, 12, 6
uniform float uShift;  // 0, 0.1, 0.03
uniform float uSpin;   // -2, 2, 0.4

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 c = uv - 0.5;
  float n = floor(uFacets);
  float a = atan(c.y, c.x) + iTime * uSpin;
  float k = (a / 6.2831 + 0.5) * n;
  float ang = floor(k) / n * 6.2831;
  vec2 o = vec2(cos(ang), sin(ang)) * uShift * (0.5 + iKick);
  vec3 col = vec3(texture(iChannel0, uv + o).r, texture(iChannel0, uv).g, texture(iChannel0, uv - o).b);
  float edge = abs(fract(k) - 0.5);
  col *= 0.75 + 0.5 * smoothstep(0.5, 0.42, edge);
  fragColor = vec4(col, 1.0);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
