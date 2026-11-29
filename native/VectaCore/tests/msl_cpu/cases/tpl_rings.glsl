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
// Spectrum rings — iChannel1 = audio (row 0.25 = spectrum, row 0.75 = waveform, like Shadertoy)
uniform float uRings; // 4, 40, 18
uniform float uSpin;  // -2, 2, 0.3

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  float r = length(uv), a = atan(uv.y, uv.x) + iTime * uSpin;
  float band = floor(r * uRings) / uRings;
  float fft = texture(iChannel1, vec2(band, 0.25)).x;
  float wave = texture(iChannel1, vec2(fract(a / 6.2831), 0.75)).x;
  float ring = smoothstep(0.02, 0.0, abs(fract(r * uRings) - 0.5) - 0.4 + fft * 0.3);
  vec3 col = 0.5 + 0.5 * cos(6.2831 * (band + vec3(0.0, 0.33, 0.67)) + iBeat * 0.5);
  col *= ring * (0.3 + fft * 1.7);
  col += vec3(1.0) * smoothstep(0.01, 0.0, abs(r - 0.15 - (wave - 0.5) * 0.2)) * iLevel * 2.0;
  fragColor = vec4(col, 1.0);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
