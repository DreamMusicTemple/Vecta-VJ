// Vektur VJ — Metal shaders. Generators (gen_*), effects (fx_*), compositing.
// Every pass draws one full-screen triangle. Uniforms arrive as a float array:
//   0,1 res  2 time  3 clipTime  4 beatPhase  5 beatPulse  6 low  7 mid  8 high  9 level
//   10 historyHead  11 opacity  12 mode  13..20 effect/generator parameters
// Coordinates follow the web build: vUv.y = 0 at the bottom of the image.
#include <metal_stdlib>
using namespace metal;

struct VOut { float4 pos [[position]]; float2 uv; };

vertex VOut vj_vertex(uint vid [[vertex_id]]) {
    float2 p = float2(float((vid << 1) & 2), float(vid & 2));
    VOut o; o.uv = p; o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
    return o;
}

constexpr sampler smp(address::clamp_to_edge, filter::linear);

#define vUv in.uv
#define uRes float2(U[0], U[1])
#define uTime U[2]
#define uT U[3]
#define uPhase U[4]
#define uBeat U[5]
#define uLow U[6]
#define uMid U[7]
#define uHigh U[8]
#define uLevel U[9]
#define uHead U[10]
#define uOpacity U[11]
#define uMode U[12]
#define P(i) U[13 + (i)]

#define GEN_ARGS VOut in [[stage_in]], constant float *U [[buffer(0)]], constant float *SPEC [[buffer(1)]], constant float *WAVE [[buffer(2)]]
#define FX_ARGS VOut in [[stage_in]], constant float *U [[buffer(0)]], texture2d<float> uTex [[texture(0)]]

inline float4 S(texture2d<float> t, float2 uv) { return t.sample(smp, float2(uv.x, 1.0 - uv.y)); }
inline float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
inline float3 hsv2rgb(float3 c) {
    float3 p = abs(fract(c.xxx + float3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(float3(1.0), clamp(p - 1.0, 0.0, 1.0), float3(c.y));
}
inline float3 rgb2hsv(float3 c) {
    float4 K = float4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    float4 p = mix(float4(c.bg, K.wz), float4(c.gb, K.xy), step(c.b, c.g));
    float4 q = mix(float4(p.xyw, c.r), float4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y); float e = 1.0e-10;
    return float3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
inline float gmod(float x, float y) { return x - y * floor(x / y); }
inline float2 gmod(float2 x, float2 y) { return x - y * floor(x / y); }
inline float rad(float d) { return d * 0.017453292; }
inline float2x2 rot(float a) { return float2x2(float2(cos(a), -sin(a)), float2(sin(a), cos(a))); }
inline bool outside(float2 p) { return p.x < 0.0 || p.y < 0.0 || p.x > 1.0 || p.y > 1.0; }

// ======================================================================= utility passes
fragment float4 vj_blit(FX_ARGS) { return S(uTex, vUv); }
// vertical flip: Metal (top-left origin) <-> OpenGL ES (bottom-left origin) for the ISF bridge
fragment float4 vj_blit_flipy(FX_ARGS) { return uTex.sample(smp, vUv); }

fragment float4 vj_clear(VOut in [[stage_in]]) { return float4(0, 0, 0, 1); }

// final output: master hue shift P0 and saturation P1, master opacity (uOpacity) and strobe flash (uMode)
// P2 Pulsate zoom · P3 Warp amount, P4 seed, P5 seconds since the press (same maths as the web build's OUT_WARP)
// P6 fish-eye (0…1), P7 explode (0…1), P8 explode seed
fragment float4 vj_out(FX_ARGS) {
    float2 uv = vUv; if (P(2) > 0.0) uv = 0.5 + (uv - 0.5) / (1.0 + P(2));
    float lensDark = 1.0;
    if (P(6) > 0.0) {   // fish-eye: the middle bulges towards you, the edges curve away and darken
        float f = P(6), ar = uRes.x / max(uRes.y, 1.0);
        float2 q = (uv - 0.5) * float2(ar, 1.0); float rn = length(q) / (0.5 * length(float2(ar, 1.0)));
        q *= pow(max(rn, 1e-4), f * 1.6) * (1.0 - 0.15 * f);
        uv = 0.5 + q / float2(ar, 1.0);
        lensDark = 1.0 - f * smoothstep(0.75, 1.15, rn);
    }
    bool gap = false;
    if (P(7) > 0.0) {   // explode: the picture breaks into tiles that fly outwards, turn and shrink apart
        float e = P(7), sd = P(8);
        float2 n = float2(12.0, 7.0), cell = floor(uv * n), cc = (cell + 0.5) / n;
        float h1 = hash(cell + sd * 17.0), h2 = hash(cell.yx + sd * 31.0);
        float2 dir = cc - 0.5 + (float2(h1, h2) - 0.5) * 0.35;
        float2 local = (uv - cc) * n;                                        // −0.5…0.5 inside the tile
        float ang = (h1 - 0.5) * 3.0 * e; float cs = cos(ang), sn = sin(ang);
        local = float2(cs * local.x - sn * local.y, sn * local.x + cs * local.y) / (1.0 - 0.45 * e);
        if (abs(local.x) > 0.5 || abs(local.y) > 0.5) gap = true;
        uv = cc + local / n - dir * e * (0.35 + 0.5 * h2);
    }
    float4 c; float w = P(3);
    if (w > 0.0) {
        float s = P(4), t = P(5); float2 q = uv - 0.5; float r = length(q);
        float sw = w * (0.6 + 0.9 * s) * sin(t * 0.9 + s * 6.283) * (1.25 - r); float cs = cos(sw), sn = sin(sw); q = float2(cs * q.x - sn * q.y, sn * q.x + cs * q.y);
        q += w * 0.05 * float2(sin(q.y * (7.0 + s * 9.0) + t * 2.1 + s * 11.0), sin(q.x * (6.0 + s * 7.0) - t * 1.7 + s * 5.0));
        q *= 1.0 + w * 0.07 * sin(r * (14.0 + s * 12.0) - t * 4.5);
        if (s > 0.7) { q = q + (abs(q) - q) * w; }
        float2 off = q * w * (0.045 + 0.025 * sin(t * 3.1));
        float2 ua = 1.0 - abs(1.0 - fract((q + 0.5 + off) * 0.5) * 2.0), ub = 1.0 - abs(1.0 - fract((q + 0.5) * 0.5) * 2.0), uc = 1.0 - abs(1.0 - fract((q + 0.5 - off) * 0.5) * 2.0);
        c = float4(S(uTex, ua).r, S(uTex, ub).g, S(uTex, uc).b, 1.0);
        float3 hw = rgb2hsv(c.rgb); hw.x = fract(hw.x + w * 0.18 * sin(t * 1.4 + s * 6.283) + w * r * 0.25); hw.y = clamp(hw.y * (1.0 + w * 0.35), 0.0, 1.0); c.rgb = hsv2rgb(hw);
    } else c = S(uTex, uv);
    if (gap || any(uv < 0.0) || any(uv > 1.0)) c = (P(7) > 0.0 || P(6) > 0.0) ? float4(0, 0, 0, 1) : c;
    c.rgb *= lensDark;
    if (P(0) != 0.0 || P(1) != 1.0) {
        float3 h = rgb2hsv(c.rgb); h.x = fract(h.x + P(0)); h.y = clamp(h.y * P(1), 0.0, 1.0); c.rgb = hsv2rgb(h);
    }
    return float4(mix(c.rgb, float3(1.0), uMode) * uOpacity, 1.0);
}

// clip transition: uTex = incoming clip, uPrev = outgoing clip, uOpacity = progress, uMode 0 fade 1 wipe 2 luma 3 glitch
fragment float4 vj_transition(FX_ARGS, texture2d<float> uPrev [[texture(1)]]) {
    float4 b = S(uTex, vUv), a = S(uPrev, vUv);
    float m = clamp(uOpacity, 0.0, 1.0); int md = int(uMode + 0.5); float w = m;
    if (md == 1) { float e = m * 1.3 - 0.15; w = smoothstep(e + 0.08, e - 0.08, vUv.x + (vUv.y - 0.5) * 0.15); }
    else if (md == 2) { float th = 1.0 - m * 1.25 + 0.05; w = smoothstep(th - 0.1, th + 0.1, dot(b.rgb, float3(0.333))); }
    else if (md == 3) {
        float k = floor(m * 14.0); float bl = hash(float2(floor(vUv.y * 18.0), k)); w = step(bl, m);
        float sh = (hash(float2(k, floor(vUv.y * 9.0))) - 0.5) * 0.08 * (1.0 - abs(2.0 * m - 1.0));
        b = S(uTex, vUv + float2(sh, 0.0)); a = S(uPrev, vUv - float2(sh, 0.0));
    }
    return mix(a, b, w);
}

// Reaction-Diffusion step (Gray-Scott, Du 1, Dv 0.5) on an rg16Float state texture (r = A, g = B), read texel-exact.
// P0 feed, P1 kill, P2/P3 drop position, P4 drop radius, P5 reset
fragment float4 vj_rd_step(FX_ARGS) {
    int w = int(uTex.get_width()), h = int(uTex.get_height());
    int2 ip = int2(in.pos.xy);
    #define RDT(dx, dy) uTex.read(uint2((ip.x + (dx) + w) % w, (ip.y + (dy) + h) % h)).rg
    float2 s = RDT(0, 0);
    float2 L = -s + 0.2 * (RDT(1, 0) + RDT(-1, 0) + RDT(0, 1) + RDT(0, -1)) + 0.05 * (RDT(1, 1) + RDT(-1, 1) + RDT(1, -1) + RDT(-1, -1));
    #undef RDT
    float A = s.x, B = s.y, abb = A * B * B;
    float nA = A + (L.x - abb + P(0) * (1.0 - A));
    float nB = B + (0.5 * L.y + abb - (P(1) + P(0)) * B);
    float2 uv = (float2(ip) + 0.5) / float2(w, h);
    float2 d = (uv - float2(P(2), 1.0 - P(3))) * float2(float(w) / float(h), 1.0);
    if (P(4) > 0.0 && length(d) < P(4)) { nB = max(nB, 0.9); nA = min(nA, 0.3); }
    if (P(5) > 0.5) {
        nA = 1.0;
        nB = step(0.985, hash(floor(float2(ip) / 3.0))) + step(length((uv - 0.5) * float2(float(w) / float(h), 1.0)), 0.04);
    }
    return float4(clamp(nA, 0.0, 1.0), clamp(nB, 0.0, 1.0), 0.0, 1.0);
}

// video / image / camera / text: P0 size, P1 tint hue (<0 = none), P2 beat pulse, P3 media aspect ÷ output aspect
fragment float4 vj_media(FX_ARGS) {
    float2 p = vUv - 0.5;
    float s = max(P(0) * (1.0 + P(2) * uBeat * 0.15), 0.01);
    p /= s;
    float ar = P(3);
    if (ar > 1.0) p.y *= ar; else p.x /= ar;
    float2 uv = p + 0.5;
    float4 c = outside(uv) ? float4(0, 0, 0, 1) : S(uTex, uv);
    if (P(1) >= 0.0) c.rgb *= hsv2rgb(float3(P(1), 0.65, 1.0));
    return float4(c.rgb, 1.0);
}

// Motion path: moves the clip's picture. P0, P1 offset (−1…1, +y up), P2 size, P3 rotation (radians); outside is black.
fragment float4 vj_motion(FX_ARGS) {
    float ar = uRes.x / max(uRes.y, 1.0);
    float2 p = vUv - 0.5 - float2(P(0), -P(1)) * 0.5;
    p.x *= ar;
    float c = cos(P(3)), s = sin(P(3));
    p = float2(c * p.x + s * p.y, -s * p.x + c * p.y);
    p.x /= ar;
    float2 uv = p / max(P(2), 0.01) + 0.5;
    return outside(uv) ? float4(0, 0, 0, 1) : S(uTex, uv);
}

// SVG clips (drawn on the CPU by MediaManager): P0 glow, P1 tint hue (<0 = the file's colours), P2 mask
// (0 off, 1 mask, 2 inverted), P3 feather. Same as P.svg in the web build.
fragment float4 vj_svg(FX_ARGS) {
    float2 asp = float2(uRes.y / uRes.x, 1.0);
    float3 base = S(uTex, vUv).rgb, g = float3(0.0), fb = float3(0.0);
    float rg = 0.006 + 0.03 * P(0), rf = 0.04 * P(3);
    for (int i = 0; i < 16; i++) {
        float a = float(i) * 2.39996, r = sqrt((float(i) + 0.5) / 16.0);
        float2 d = float2(cos(a), sin(a)) * r * asp;
        g += S(uTex, vUv + d * rg).rgb; fb += S(uTex, vUv + d * rf).rgb;
    }
    g /= 16.0; fb /= 16.0;
    float3 c = (P(3) > 0.0 ? fb : base) + g * P(0) * 1.6;
    if (P(1) >= 0.0) c = float3(max(c.r, max(c.g, c.b))) * hsv2rgb(float3(P(1), 0.75, 1.0));
    int md = int(P(2) + 0.5); float m = clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0);
    if (md == 1) c = float3(m); else if (md == 2) c = float3(1.0 - m);
    return float4(clamp(c, 0.0, 1.0), 1.0);
}

// Advanced Output slices: one vertex = stage x, stage y, composition u, composition v (0…1, y down), opacity.
struct SliceVert { float2 pos; float2 uv; float a; };
struct SliceOut { float4 pos [[position]]; float2 uv; float a; };
vertex SliceOut vj_slice_vertex(uint vid [[vertex_id]], const device float *V [[buffer(0)]]) {
    uint b = vid * 5;
    SliceOut o; o.pos = float4(V[b] * 2.0 - 1.0, 1.0 - V[b + 1] * 2.0, 0.0, 1.0); o.uv = float2(V[b + 2], V[b + 3]); o.a = V[b + 4];
    return o;
}
fragment float4 vj_slice_fragment(SliceOut in [[stage_in]], texture2d<float> uTex [[texture(0)]]) {
    return float4(uTex.sample(smp, in.uv).rgb * in.a, 1.0);
}

// layer compositing: uTex = layer, uBase = composition so far, uMode = blend mode
fragment float4 vj_composite(VOut in [[stage_in]], constant float *U [[buffer(0)]],
                             texture2d<float> uTex [[texture(0)]], texture2d<float> uBase [[texture(1)]]) {
    float4 b = S(uBase, vUv), s = S(uTex, vUv);
    float a = s.a * uOpacity;
    float3 r = s.rgb;
    int m = int(uMode + 0.5);
    if (m == 1) r = b.rgb + s.rgb;
    else if (m == 2) r = 1.0 - (1.0 - b.rgb) * (1.0 - s.rgb);
    else if (m == 3) r = b.rgb * s.rgb;
    else if (m == 4) r = max(b.rgb, s.rgb);
    else if (m == 5) r = min(b.rgb, s.rgb);
    else if (m == 6) r = abs(b.rgb - s.rgb);
    else if (m == 7) r = mix(2.0 * b.rgb * s.rgb, 1.0 - 2.0 * (1.0 - b.rgb) * (1.0 - s.rgb), step(0.5, b.rgb));
    return float4(clamp(mix(b.rgb, r, a), 0.0, 1.0), 1.0);
}

// ======================================================================= generators
fragment float4 gen_mandala(GEN_ARGS) {
    float2 p = (vUv - 0.5) * float2(uRes.x / uRes.y, 1.0) * 2.0;
    float r = length(p), a = atan2(p.y, p.x);
    float k = abs(cos(a * P(0) * 0.5 + uT * 0.3));
    float ring = sin(r * P(1) * 6.2831 - uT * 2.0 + uLow * 4.0);
    float v = 1.0 - smoothstep(0.0, 0.08, abs(ring * k) - 0.02);
    float glow = P(3) * 0.02 / max(abs(r - 0.5 - 0.15 * sin(uT + a * P(0))), 1.0e-3);
    float3 col = hsv2rgb(float3(P(2) + r * 0.3 + uT * 0.02, 0.7, 1.0)) * (v + glow) * (1.0 - smoothstep(0.3, 1.3, r));
    return float4(col, 1.0);
}

fragment float4 gen_chladni(GEN_ARGS) {
    float2 p = (vUv - 0.5) * float2(uRes.x / uRes.y, 1.0) * 2.0;
    float n = P(0) + sin(uT * 0.2) * 0.5 + uLow * 1.5, m = P(1) + cos(uT * 0.15) * 0.5 + uMid;
    const float PI = 3.14159;
    float v = cos(n * PI * p.x) * cos(m * PI * p.y) - cos(m * PI * p.x) * cos(n * PI * p.y);
    float line = 1.0 - smoothstep(0.0, 0.04 + P(3) * 0.12, abs(v));
    return float4(hsv2rgb(float3(P(2) + v * 0.08, 0.55, 1.0)) * line, 1.0);
}

fragment float4 gen_tunnel(GEN_ARGS) {
    float2 p = (vUv - 0.5) * float2(uRes.x / uRes.y, 1.0);
    float r = length(p) + 1.0e-4, a = atan2(p.y, p.x);
    float z = 0.3 * P(3) / r + uT;
    float u = a / 6.2831 * floor(P(1)) + P(0) * z * 0.2;
    float s = abs(sin(z * 6.2831)) * abs(sin(u * 6.2831 * 2.0));
    return float4(hsv2rgb(float3(P(2) + z * 0.02, 0.8, 1.0)) * s * min(1.0, r * 3.0) * (1.0 + uBeat * 0.6), 1.0);
}

fragment float4 gen_plasma(GEN_ARGS) {
    float2 p = vUv * P(0) * float2(uRes.x / uRes.y, 1.0);
    float v = sin(p.x + uT) + sin(p.y + uT * 0.7) + sin(p.x + p.y + uT * 1.3) + sin(length(p - P(0) * 0.5) * 2.0 - uT);
    float b = mix(0.6, 0.5 + 0.5 * sin(v * 3.14159), P(2));
    return float4(hsv2rgb(float3(P(1) + v * 0.08, 0.7, b)), 1.0);
}

fragment float4 gen_rings(GEN_ARGS) {
    float2 p = (vUv - 0.5) * float2(uRes.x / uRes.y, 1.0);
    float r = length(p);
    float w = fract(r * P(0) - uT * 0.5);
    float ring = smoothstep(0.0, 0.02, w) * (1.0 - smoothstep(P(2) * 0.5, P(2) + uBeat * 0.2, w));
    return float4(hsv2rgb(float3(P(1) + r * 0.2, 0.7, 1.0)) * ring * (0.35 + uBeat), 1.0);
}

fragment float4 gen_lattice(GEN_ARGS) {
    float2 p = (vUv - 0.5) * float2(uRes.x / uRes.y, 1.0) * P(0);
    p = rot(uT * 0.2 * P(2)) * p;
    float2 g = float2(1.0, 1.732);
    float2 q1 = gmod(p, g) - g * 0.5, q2 = gmod(p - g * 0.5, g) - g * 0.5;
    float2 q = dot(q1, q1) < dot(q2, q2) ? q1 : q2;
    float d = abs(length(q) - 0.5 - 0.05 * sin(uT + uMid * 3.0));
    return float4(hsv2rgb(float3(P(1) + length(p) * 0.03, 0.5, 1.0)) * (1.0 - smoothstep(0.0, 0.035, d)), 1.0);
}

fragment float4 gen_spiral(GEN_ARGS) {
    float2 p = (vUv - 0.5) * float2(uRes.x / uRes.y, 1.0);
    float r = length(p), a = atan2(p.y, p.x);
    float v = sin(a * floor(P(0)) + log(r + 1.0e-3) * P(1) * 4.0 - uT * 3.0);
    return float4(hsv2rgb(float3(P(2) + r, 0.8, 1.0)) * smoothstep(0.0, 0.2, v) * (1.0 - smoothstep(0.3, 0.9, r) * 0.6), 1.0);
}

fragment float4 gen_stars(GEN_ARGS) {
    float3 col = float3(0.0);
    float2 p = (vUv - 0.5) * float2(uRes.x / uRes.y, 1.0);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float z = fract(uT * 0.1 + fi * 0.25);
        float sc = mix(20.0, 1.0, z) * P(0);
        float2 q = p * sc; float2 id = floor(q); float2 f = fract(q) - 0.5;
        float h = hash(id + fi * 7.0);
        float2 off = float2(hash(id + 1.3), hash(id + 2.7)) - 0.5;
        float d = length(f - off * 0.7);
        float tw = 1.0 - P(2) * 0.5 * (1.0 + sin(uT * 6.0 + h * 40.0));
        col += hsv2rgb(float3(P(1) + h * 0.2, 0.4, 1.0)) * (1.0 - smoothstep(0.0, 0.05 * (0.3 + z) + uHigh * 0.03, d)) * z * step(0.6, h) * tw;
    }
    return float4(col, 1.0);
}

inline float specAt(constant float *SPEC, float x) {
    float f = clamp(x, 0.0, 1.0) * 63.0; int i = int(f); int j = min(i + 1, 63);
    return mix(SPEC[i], SPEC[j], fract(f));
}
inline float waveAt(constant float *WAVE, float x) {
    float f = clamp(x, 0.0, 1.0) * 255.0; int i = int(f); int j = min(i + 1, 255);
    return mix(WAVE[i], WAVE[j], fract(f));
}

fragment float4 gen_spectrum(GEN_ARGS) {
    float n = floor(P(0)); float i = floor(vUv.x * n);
    float v = specAt(SPEC, (i + 0.5) / n);
    float y = P(2) > 0.5 ? abs(vUv.y - 0.5) * 2.0 : vUv.y;
    float bar = step(y, v * 0.95) * step(0.12, fract(vUv.x * n));
    return float4(hsv2rgb(float3(P(1) + i / n * 0.4, 0.7, 1.0)) * bar, 1.0);
}

fragment float4 gen_scope(GEN_ARGS) {
    float s = waveAt(WAVE, vUv.x) * 2.0 - 1.0;
    float y = 0.5 + s * 0.4 * P(0);
    float d = abs(vUv.y - y);
    float line = 1.0 - smoothstep(0.0, 0.006 * P(1), d);
    float glow = 0.0025 / (d + 0.002);
    return float4(hsv2rgb(float3(P(2), 0.7, 1.0)) * (line + glow * 0.4), 1.0);
}

// ======================================================================= effects
fragment float4 fx_transform(FX_ARGS) {
    float2 p = vUv - 0.5; float ar = uRes.x / uRes.y; p.x *= ar;
    p = rot(rad(P(1))) * p; p /= P(0); p.x /= ar; p += 0.5 - float2(P(2), P(3)) * 0.5;
    return outside(p) ? float4(0.0) : S(uTex, p);
}

fragment float4 fx_shifty(FX_ARGS) {
    float a = rad(P(1)); float2 d = float2(cos(a), sin(a)) * P(0);
    float4 c = S(uTex, vUv);
    return float4(S(uTex, vUv + d).r, c.g, S(uTex, vUv - d).b, c.a);
}

fragment float4 fx_warper(FX_ARGS) {
    float2 uv = vUv;
    uv.x += sin(uv.y * P(1) + uTime * P(2)) * P(0);
    uv.y += cos(uv.x * P(1) * 0.8 + uTime * P(2) * 1.3) * P(0);
    return S(uTex, uv);
}

fragment float4 fx_shake(FX_ARGS) {
    float t = floor(uTime * P(1));
    float2 off = (float2(hash(float2(t, 1.0)), hash(float2(t, 7.0))) - 0.5) * 2.0 * P(0);
    return S(uTex, vUv + off);
}

fragment float4 fx_crop(FX_ARGS) {
    bool inside = vUv.x > P(0) && vUv.x < 1.0 - P(1) && vUv.y < 1.0 - P(2) && vUv.y > P(3);
    return inside ? S(uTex, vUv) : float4(0.0);
}

fragment float4 fx_spin3d(FX_ARGS) {
    float ax = rad(P(0)), ay = rad(P(1)) + uTime * P(3); float ar = uRes.x / uRes.y;
    float2 p = (vUv - 0.5) * float2(ar, 1.0);
    float3 ro = float3(0.0, 0.0, -1.2 / P(2)); float3 rd = normalize(float3(p, 1.2));
    float3x3 rx = float3x3(float3(1, 0, 0), float3(0, cos(ax), sin(ax)), float3(0, -sin(ax), cos(ax)));
    float3x3 ry = float3x3(float3(cos(ay), 0, -sin(ay)), float3(0, 1, 0), float3(sin(ay), 0, cos(ay)));
    float3x3 R = ry * rx; float3 n = R * float3(0, 0, -1); float den = dot(rd, n);
    float t = dot(-ro, n) / den; float3 hit = ro + rd * t; float3 l = transpose(R) * hit;
    float2 uv = l.xy / float2(ar, 1.0) + 0.5;
    return (t < 0.0 || abs(den) < 1.0e-4 || outside(uv)) ? float4(0.0) : S(uTex, uv);
}

fragment float4 fx_kaleido(FX_ARGS) {
    float2 p = vUv - 0.5; float ar = uRes.x / uRes.y; p.x *= ar;
    float r = length(p) / P(2); float a = atan2(p.y, p.x) + uTime * P(1) + uBeat * P(4) * 0.8;
    float s = 6.28318 / max(floor(P(0)), 1.0); a = gmod(a, s); a = abs(a - s * 0.5);
    p = r * float2(cos(a), sin(a)); p.x /= ar;
    float2 uv = p + 0.5 + float2(sin(uTime * 0.31), cos(uTime * 0.23)) * 0.18 * P(3);
    uv = 1.0 - abs(1.0 - gmod(uv, float2(2.0)));
    return S(uTex, uv);
}

fragment float4 fx_mirror(FX_ARGS) {
    float2 uv = vUv; float m = floor(P(0) + 0.5);
    if (m < 0.5 || m > 1.5) uv.x = 0.5 - abs(uv.x - 0.5);
    if (m > 0.5) uv.y = 0.5 - abs(uv.y - 0.5);
    return S(uTex, uv);
}

fragment float4 fx_reducto(FX_ARGS) {
    float2 px = P(0) / uRes; float2 uv = floor(vUv / px) * px + px * 0.5;
    float4 c = S(uTex, uv); c.rgb = floor(c.rgb * P(1) + 0.5) / P(1);
    return c;
}

fragment float4 fx_vhs(FX_ARGS) {
    float2 uv = vUv;
    uv.x += sin(uv.y * 40.0 + uTime * 3.0) * P(3) * hash(float2(floor(uv.y * 60.0), floor(uTime * 10.0)));
    float4 c0 = S(uTex, uv);
    float3 c = float3(S(uTex, uv + float2(P(1), 0)).r, c0.g, S(uTex, uv - float2(P(1), 0)).b);
    c *= 1.0 - P(0) * 0.5 * (0.5 + 0.5 * sin(vUv.y * uRes.y * 1.5));
    c += (hash(vUv * uRes + fract(uTime)) - 0.5) * P(2) * 0.4;
    return float4(c, c0.a);
}

fragment float4 fx_tva(FX_ARGS) {
    float2 b = floor(vUv * float2(P(1), P(1) * 0.6)); float t = floor(uTime * 12.0); float2 uv = vUv;
    if (hash(b + t) < P(0) * 0.5) uv.x += (hash(b + t + 3.0) - 0.5) * 0.3 * P(0);
    float4 c = S(uTex, uv);
    if (hash(b * 1.7 + t) < P(0) * 0.15) c.rgb = 1.0 - c.rgb;
    if (hash(float2(t, 2.0)) < P(0) * 0.08) c.rgb = c.gbr;
    return c;
}

fragment float4 fx_vignette(FX_ARGS) {
    float4 c = S(uTex, vUv); float d = distance(vUv, float2(0.5)) * 1.414;
    c.rgb *= mix(1.0, 1.0 - smoothstep(1.0 - P(1), 1.0, d), P(0));
    return c;
}

fragment float4 fx_goo(FX_ARGS) {
    float n = sin(vUv.x * P(1) + uTime * P(2)) * cos(vUv.y * P(1) * 1.3 - uTime * P(2));
    float2 d = float2(n, sin(n * 3.0 + uTime)) * P(0);
    float4 c = float4(0.0);
    for (int i = 0; i < 5; i++) c += S(uTex, vUv + d * float(i) / 4.0);
    return c / 5.0;
}

fragment float4 fx_colorize(FX_ARGS) {
    float4 c = S(uTex, vUv); float3 h = rgb2hsv(c.rgb);
    h.x = fract(h.x + P(0)); h.y = clamp(h.y * P(1), 0.0, 1.0);
    float3 r = hsv2rgb(h) * P(2); r = (r - 0.5) * P(3) + 0.5;
    return float4(clamp(r, 0.0, 1.0), c.a);
}

fragment float4 fx_strobe(FX_ARGS) {
    float4 c = S(uTex, vUv); float on = step(0.5, fract(uPhase * P(0)));
    return float4(mix(c.rgb, float3(1.0), on * P(1)), max(c.a, on * P(1)));
}

fragment float4 fx_feedback(FX_ARGS, texture2d<float> uPrev [[texture(1)]]) {
    float4 c = S(uTex, vUv); float2 p = vUv - 0.5;
    p = rot(rad(P(2))) * p / P(1);
    float4 f = S(uPrev, p + 0.5);
    float3 h = rgb2hsv(f.rgb); h.x = fract(h.x + P(3)); f.rgb = hsv2rgb(h) * P(0);
    return float4(max(c.rgb, f.rgb), max(c.a, f.a * P(0)));
}

fragment float4 fx_slitscan(VOut in [[stage_in]], constant float *U [[buffer(0)]], texture2d_array<float> uHist [[texture(3)]]) {
    float k = P(1) < 0.5 ? vUv.y : vUv.x;
    float idx = gmod(uHead - floor(k * P(0)) + 32.0, 32.0);
    return uHist.sample(smp, float2(vUv.x, 1.0 - vUv.y), uint(idx));
}

// Beat Stutter: uMode 1 = replay captured frame uHead (see Renderer.stutterTick), P4 mix
fragment float4 fx_stutter(FX_ARGS, texture2d_array<float> uHist [[texture(3)]]) {
    float4 c = S(uTex, vUv);
    if (uMode < 0.5) return c;
    float4 h = uHist.sample(smp, float2(vUv.x, 1.0 - vUv.y), uint(uHead));
    return mix(c, h, P(4));
}

// Reaction-Diffusion colouring (the state texture rg = A, B is simulated by vj_rd_step)
fragment float4 gen_reactdiff(FX_ARGS) {
    float2 sz = float2(uTex.get_width(), uTex.get_height()); float2 px = 1.0 / sz;
    float B = S(uTex, vUv).g;
    float gx = (S(uTex, vUv + float2(px.x, 0)).g - S(uTex, vUv - float2(px.x, 0)).g) * 0.5;
    float gy = (S(uTex, vUv + float2(0, px.y)).g - S(uTex, vUv - float2(0, px.y)).g) * 0.5;
    float3 n = normalize(float3(-gx * 6.0 * P(8), -gy * 6.0 * P(8), 0.25));
    float lit = 0.55 + 0.45 * dot(n, normalize(float3(-0.4, 0.5, 0.75)));
    float spec = pow(max(dot(n, normalize(float3(-0.2, 0.3, 1.0))), 0.0), 24.0) * P(8);
    float t = clamp(B * 2.6, 0.0, 1.0); int pal = int(P(7) + 0.5); float3 c;
    if (pal == 0) c = hsv2rgb(float3(P(6) + t * 0.45, 0.85, smoothstep(0.02, 0.45, t))) + hsv2rgb(float3(P(6) + 0.5, 0.7, 1.0)) * smoothstep(0.06, 0.0, abs(t - 0.3)) * 0.6;
    else if (pal == 1) c = clamp(float3(t * 2.2, t * 2.2 - 0.7, t * 3.0 - 2.0), 0.0, 1.0) + hsv2rgb(float3(P(6), 0.8, 0.15)) * (1.0 - t);
    else { float bd = fract(t * 3.0 + n.x * 0.5); c = float3(0.05) + float3(0.95) * smoothstep(0.45, 0.5, bd) * (1.0 - smoothstep(0.85, 0.9, bd)); c *= hsv2rgb(float3(P(6), 0.35, 1.0)); }
    return float4(c * mix(1.0, lit, P(8)) + float3(spec), 1.0);
}

fragment float4 fx_particles(FX_ARGS) {
    float4 c = S(uTex, vUv); float2 p = vUv * float2(uRes.x / uRes.y, 1.0) * 12.0; float3 acc = float3(0.0);
    for (int l = 0; l < 3; l++) {
        float fl = float(l); float2 q = p * (1.0 + fl * 0.6); q.y -= uTime * P(2) * (1.0 + fl * 0.4) * 2.0;
        float2 id = floor(q); float2 f = fract(q) - 0.5; float h = hash(id + fl * 13.0);
        if (h < P(0)) {
            float2 off = float2(hash(id + 3.0) - 0.5, hash(id + 9.0) - 0.5) * 0.6; float d = length(f - off);
            float s = 0.03 * P(1) * (1.0 + uLow * 2.0);
            acc += hsv2rgb(float3(P(3) + h * 0.3 + uTime * 0.05, 0.6, 1.0)) * (1.0 - smoothstep(0.0, s, d));
        }
    }
    return float4(c.rgb + acc, max(c.a, min(1.0, length(acc))));
}

fragment float4 fx_lumamask(FX_ARGS) {
    float4 c = S(uTex, vUv); float l = dot(c.rgb, float3(0.299, 0.587, 0.114));
    float m = smoothstep(P(0) - P(1), P(0) + P(1) + 1.0e-4, l); if (P(2) > 0.5) m = 1.0 - m;
    return float4(c.rgb, c.a * m);
}

fragment float4 fx_rgbmask(FX_ARGS) {
    float4 c = S(uTex, vUv);
    return float4(c.r * P(0), c.g * P(1), c.b * P(2), c.a);
}

fragment float4 fx_alphamask(FX_ARGS) {
    float4 c = S(uTex, vUv); float2 p = (vUv - 0.5) * float2(uRes.x / uRes.y, 1.0);
    float m = 1.0 - smoothstep(P(0) * 0.6, P(0) * 0.6 + P(1), length(p));
    return float4(c.rgb, c.a * m);
}
