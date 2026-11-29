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
// Glitch sweep + chromatic split fired by the kick (iKick)
uniform float uSplit; // 0, 0.05, 0.01
uniform float uSweep; // 0, 1, 0.6

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  float k = iKick * uSweep;
  float row = floor(uv.y * 40.0);
  float n = fract(sin(row * 91.7 + floor(iBeat * 4.0) * 13.1) * 43758.5);
  uv.x += (n > 1.0 - k * 0.6) ? (n - 0.5) * 0.2 * k : 0.0;
  float s = uSplit * (1.0 + k * 4.0);
  fragColor = vec4(texture(iChannel0, uv + vec2(s, 0.0)).r, texture(iChannel0, uv).g, texture(iChannel0, uv - vec2(s, 0.0)).b, 1.0);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
