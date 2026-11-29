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
// exercises the translator
uniform float uAmt; // 0, 1, 0.7
const int N = 5;
const float PI = 3.14159265;
const vec3 W = vec3(0.299, 0.587, 0.114);
float gState = 0.0;
float tStart = 0.0;
struct Hit { float d; vec3 col; };
float sdCircle(vec2 p, float r);
Hit scene(vec2 p) {
  Hit h = Hit(1e9, vec3(0.0));
  for (int i = 0; i < N; i++) {
    float fi = float(i);
    vec2 c = vec2(cos(fi * 2.0 * PI / float(N) + tStart), sin(fi * 2.0 * PI / float(N))) * 0.3;
    float d = sdCircle(p - c, 0.08 + 0.02 * fi);
    if (d < h.d) { h.d = d; h.col = 0.5 + 0.5 * cos(vec3(0.0, 2.0, 4.0) + fi); }
  }
  gState += 1.0;
  return h;
}
float sdCircle(vec2 p, float r) { return length(p) - r; }
void accumulate(inout vec3 acc, in vec3 c, out float lum) { acc += c; lum = dot(c, W); }
mat2 rot(float a) { float s = sin(a), c = cos(a); return mat2(c, -s, s, c); }
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  p = rot(0.3) * p;
  tStart = iTime * 0.5;
  Hit h = scene(p);
  vec3 acc = vec3(0.0); float lum;
  vec3 tex = texture(iChannel0, uv).rgb;
  accumulate(acc, mix(tex, h.col, smoothstep(0.01, 0.0, h.d) * uAmt), lum);
  float arr[3] = float[3](0.2, 0.5, 0.8);
  int k = int(mod(floor(uv.x * 9.0), 3.0));
  acc *= 0.6 + arr[k] * 0.5;
  mat3 m = mat3(1.0, 0.1, 0.0, 0.0, 1.0, 0.1, 0.1, 0.0, 1.0);
  acc = inverse(m) * (m * acc);
  vec4 tf = texelFetch(iChannel0, ivec2(fragCoord) / 2, 0);
  ivec2 ts = textureSize(iChannel0, 0);
  acc += tf.rgb * 0.1 * float(ts.x) / 64.0;
  float a = atan(p.y, p.x);
  acc += 0.05 * step(0.0, sin(a * 6.0)) * clamp(lum, 0.0, 1.0);
  acc = max(acc, 0.0) * (gState > 0.5 ? 1.0 : 0.0);
  fragColor = vec4(min(acc, vec3(1.0)), 1.0);
}

void main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }
