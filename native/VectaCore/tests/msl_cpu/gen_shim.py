#!/usr/bin/env python3
"""Generates metal_stdlib — a tiny C++17 stand-in for Metal's standard library (vectors with swizzles,
matrices, maths, texture2d/sampler) so translated shaders can be executed on the CPU and compared
pixel-by-pixel with WebGL. Test-only; never shipped."""
import itertools, sys

OUT = sys.argv[1]
SETS = ["xyzw", "rgba", "stpq"]
SC = {"float": "float", "int": "int", "uint": "unsigned"}

L = []
w = L.append
w("#pragma once\n#include <cmath>\n#include <cstdint>\n#include <algorithm>\n#include <stdexcept>")
w("#define thread\n#define constant const\n#define device\n#define fragment\n#define vertex")
w("namespace metal {")
w("typedef unsigned uint;")
w("template<class T, int N> struct V;")
for t in ["float", "int", "uint"]:
    for n in (2, 3, 4):
        name = f"{t}{n}"
        w(f"struct {name};")
w("template<class T, int N> struct VT;")
for t in ["float", "int", "uint"]:
    for n in (2, 3, 4):
        w(f"template<> struct VT<{SC[t]}, {n}> {{ typedef {t}{n} type; }};")
w("template<class T> struct VT<T, 1> { typedef T type; };")
# swizzle proxy
w("""template<class T, int N, int... I> struct Swz {
  T d[N];
  static constexpr int M = sizeof...(I);
  typedef typename VT<T, M>::type R;
  R get() const { R r; int k = 0; T* p = reinterpret_cast<T*>(&r); ((p[k++] = d[I]), ...); return r; }
  operator R() const { return get(); }
  Swz& operator=(const R& v) { const T* p = reinterpret_cast<const T*>(&v); int k = 0; ((d[I] = p[k++]), ...); return *this; }
  Swz& operator=(const Swz& o) { return *this = o.get(); }
  template<class U> Swz& operator+=(const U& v) { return *this = R(get() + v); }
  template<class U> Swz& operator-=(const U& v) { return *this = R(get() - v); }
  template<class U> Swz& operator*=(const U& v) { return *this = R(get() * v); }
  template<class U> Swz& operator/=(const U& v) { return *this = R(get() / v); }
};
template<class T, int N, int I> struct Swz<T, N, I> {
  T d[N];
  operator T() const { return d[I]; }
  Swz& operator=(T v) { d[I] = v; return *this; }
  Swz& operator=(const Swz& o) { d[I] = o.d[I]; return *this; }
  Swz& operator+=(T v) { d[I] += v; return *this; } Swz& operator-=(T v) { d[I] -= v; return *this; }
  Swz& operator*=(T v) { d[I] *= v; return *this; } Swz& operator/=(T v) { d[I] /= v; return *this; }
};""")
# component flattening
w("""template<class T> struct Flat { T* p; int k; void put(double v) { p[k++] = (T)v; }
  void add(float v) { put(v); } void add(double v) { put(v); } void add(int v) { put(v); } void add(unsigned v) { put(v); } void add(bool v) { put(v); }
  template<class X, int N, int... I> void add(const Swz<X, N, I...>& s) { add(s.get()); }
  template<class X, int N, int I> void add(const Swz<X, N, I>& s) { put((X)s); }
  template<class V2> auto add(const V2& v) -> decltype(v.d[0], void()) { for (int i = 0; i < (int)(sizeof(v.d) / sizeof(v.d[0])); i++) put(v.d[i]); }
};""")
for t in ["float", "int", "uint"]:
    T = SC[t]
    for n in (2, 3, 4):
        name = f"{t}{n}"
        w(f"struct {name} {{")
        w("  union {")
        w(f"    {T} d[{n}];")
        seen = set()
        for s in SETS:
            comps = s[:n]
            for m in range(1, 5):
                for combo in itertools.product(range(n), repeat=m):
                    nm = "".join(comps[c] for c in combo)
                    if nm in seen: continue
                    seen.add(nm)
                    w(f"    Swz<{T}, {n}, {', '.join(map(str, combo))}> {nm};")
        w("  };")
        w(f"  {name}() {{ for (int i = 0; i < {n}; i++) d[i] = 0; }}")
        w(f"  {name}(const {name}& o) {{ for (int i = 0; i < {n}; i++) d[i] = o.d[i]; }}")
        w(f"  {name}& operator=(const {name}& o) {{ for (int i = 0; i < {n}; i++) d[i] = o.d[i]; return *this; }}")
        w(f"  explicit {name}(double s) {{ for (int i = 0; i < {n}; i++) d[i] = ({T})s; }}")
        w(f"  {name}(float s) {{ for (int i = 0; i < {n}; i++) d[i] = ({T})s; }}")
        w(f"  {name}(int s) {{ for (int i = 0; i < {n}; i++) d[i] = ({T})s; }}")
        w(f"  {name}(unsigned s) {{ for (int i = 0; i < {n}; i++) d[i] = ({T})s; }}")
        w(f"  template<class A, class B, class... R> {name}(const A& a, const B& b, const R&... r) {{ Flat<{T}> f{{d, 0}}; f.add(a); f.add(b); (f.add(r), ...); }}")
        for o in ("float", "int", "uint"):
            if o != t:
                w(f"  explicit {name}(const {o}{n}& v);")
        w(f"  {T}& operator[](int i) {{ return d[i]; }} const {T}& operator[](int i) const {{ return d[i]; }}")
        for op in "+-*/":
            w(f"  {name}& operator{op}=(const {name}& o) {{ for (int i = 0; i < {n}; i++) d[i] {op}= o.d[i]; return *this; }}")
            w(f"  {name}& operator{op}=({T} s) {{ for (int i = 0; i < {n}; i++) d[i] {op}= s; return *this; }}")
        w("};")
for t in ["float", "int", "uint"]:
    for n in (2, 3, 4):
        for o in ("float", "int", "uint"):
            if o != t:
                w(f"inline {t}{n}::{t}{n}(const {o}{n}& v) {{ for (int i = 0; i < {n}; i++) d[i] = ({SC[t]})v.d[i]; }}")
# operators (non-template so proxies convert)
for t in ["float", "int", "uint"]:
    T = SC[t]
    for n in (2, 3, 4):
        V = f"{t}{n}"
        for op in "+-*/":
            w(f"inline {V} operator{op}({V} a, {V} b) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = a.d[i] {op} b.d[i]; return r; }}")
            w(f"inline {V} operator{op}({V} a, {T} b) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = a.d[i] {op} b; return r; }}")
            w(f"inline {V} operator{op}({T} a, {V} b) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = a {op} b.d[i]; return r; }}")
        if t != "float":
            for op in ["%", "&", "|", "^", "<<", ">>"]:
                w(f"inline {V} operator{op}({V} a, {V} b) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = a.d[i] {op} b.d[i]; return r; }}")
                w(f"inline {V} operator{op}({V} a, {T} b) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = a.d[i] {op} b; return r; }}")
        w(f"inline {V} operator-({V} a) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = -a.d[i]; return r; }}")
        w(f"inline {V} operator+({V} a) {{ return a; }}")
        w(f"inline bool operator==({V} a, {V} b) {{ for (int i = 0; i < {n}; i++) if (a.d[i] != b.d[i]) return false; return true; }}")
        w(f"inline bool operator!=({V} a, {V} b) {{ return !(a == b); }}")
# maths (float)
F1 = ["sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "tanh", "exp", "exp2", "log", "log2", "sqrt", "floor", "ceil", "fabs", "trunc", "round", "rint"]
for f in F1:
    w(f"inline float {f}(float x) {{ return std::{f}(x); }}")
w("inline float abs(float x) { return std::fabs(x); } inline int abs(int x) { return x < 0 ? -x : x; }")
w("inline float fract(float x) { return x - std::floor(x); } inline float rsqrt(float x) { return 1.0f / std::sqrt(x); }")
w("inline float sign(float x) { return x > 0 ? 1.0f : (x < 0 ? -1.0f : 0.0f); } inline float saturate(float x) { return x < 0 ? 0 : (x > 1 ? 1 : x); }")
w("inline float atan2(float y, float x) { return std::atan2(y, x); } inline float pow(float a, float b) { return std::pow(a, b); } inline float fmod(float a, float b) { return std::fmod(a, b); }")
w("inline float min(float a, float b) { return std::fmin(a, b); } inline float max(float a, float b) { return std::fmax(a, b); }")
w("inline int min(int a, int b) { return a < b ? a : b; } inline int max(int a, int b) { return a > b ? a : b; } inline unsigned min(unsigned a, unsigned b) { return a < b ? a : b; } inline unsigned max(unsigned a, unsigned b) { return a > b ? a : b; }")
w("inline float clamp(float x, float a, float b) { return std::fmin(std::fmax(x, a), b); } inline int clamp(int x, int a, int b) { return min(max(x, a), b); } inline unsigned clamp(unsigned x, unsigned a, unsigned b) { return min(max(x, a), b); }")
w("inline float mix(float a, float b, float t) { return a + (b - a) * t; } inline float step(float e, float x) { return x < e ? 0.0f : 1.0f; }")
w("inline float smoothstep(float a, float b, float x) { float t = clamp((x - a) / (b - a), 0.0f, 1.0f); return t * t * (3 - 2 * t); }")
w("inline float dfdx(float) { return 0; } inline float dfdy(float) { return 0; } inline float fwidth(float) { return 0; }")
w("inline bool isnan(float x) { return std::isnan(x); } inline bool isinf(float x) { return std::isinf(x); }")
w("inline float fma(float a, float b, float c) { return a * b + c; }")
for n in (2, 3, 4):
    V = f"float{n}"
    for f in F1 + ["abs", "fract", "rsqrt", "sign", "saturate", "dfdx", "dfdy", "fwidth"]:
        w(f"inline {V} {f}({V} x) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = {f}(x.d[i]); return r; }}")
    for f in ["atan2", "pow", "fmod", "min", "max", "step"]:
        w(f"inline {V} {f}({V} a, {V} b) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = {f}(a.d[i], b.d[i]); return r; }}")
    for f in ["clamp", "mix", "smoothstep"]:
        w(f"inline {V} {f}({V} a, {V} b, {V} c) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = {f}(a.d[i], b.d[i], c.d[i]); return r; }}")
    w(f"inline {V} fma({V} a, {V} b, {V} c) {{ return a * b + c; }}")
    w(f"inline float dot({V} a, {V} b) {{ float s = 0; for (int i = 0; i < {n}; i++) s += a.d[i] * b.d[i]; return s; }}")
    w(f"inline float length({V} a) {{ return std::sqrt(dot(a, a)); }} inline float distance({V} a, {V} b) {{ return length(a - b); }}")
    w(f"inline {V} normalize({V} a) {{ return a * (1.0f / length(a)); }}")
    w(f"inline {V} reflect({V} i, {V} n) {{ return i - 2.0f * dot(n, i) * n; }}")
    w(f"inline {V} refract({V} i, {V} n, float eta) {{ float k = 1 - eta * eta * (1 - dot(n, i) * dot(n, i)); return k < 0 ? {V}(0.0f) : eta * i - (eta * dot(n, i) + std::sqrt(k)) * n; }}")
    w(f"inline {V} faceforward({V} n, {V} i, {V} r) {{ return dot(r, i) < 0 ? n : -n; }}")
    I = f"int{n}"
    for f in ["min", "max"]:
        w(f"inline {I} {f}({I} a, {I} b) {{ {I} r; for (int i = 0; i < {n}; i++) r.d[i] = {f}(a.d[i], b.d[i]); return r; }}")
    w(f"inline {I} clamp({I} x, {I} a, {I} b) {{ return min(max(x, a), b); }}")
    w(f"inline {I} abs({I} x) {{ {I} r; for (int i = 0; i < {n}; i++) r.d[i] = abs(x.d[i]); return r; }}")
w("inline float3 cross(float3 a, float3 b) { return float3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x); }")
# matrices
for n in (2, 3, 4):
    M = f"float{n}x{n}"; V = f"float{n}"
    w(f"struct {M} {{ {V} c[{n}];")
    w(f"  {M}() {{}}")
    w(f"  explicit {M}(float s) {{ for (int i = 0; i < {n}; i++) {{ c[i] = {V}(0.0f); c[i].d[i] = s; }} }}")
    w(f"  {M}(int s) : {M}((float)s) {{}}")
    w(f"  {M}(double s) : {M}((float)s) {{}}")
    args = ", ".join(f"{V} a{i}" for i in range(n))
    w(f"  {M}({args}) {{ " + " ".join(f"c[{i}] = a{i};" for i in range(n)) + " }")
    sargs = ", ".join(f"float s{i}" for i in range(n * n))
    w(f"  {M}({sargs}) {{ float s[] = {{{', '.join(f's{i}' for i in range(n * n))}}}; for (int i = 0; i < {n}; i++) for (int j = 0; j < {n}; j++) c[i].d[j] = s[i * {n} + j]; }}")
    w(f"  {V}& operator[](int i) {{ return c[i]; }} const {V}& operator[](int i) const {{ return c[i]; }}")
    w(f"  {M}& operator*=(const {M}& o);")
    w(f"  {M}& operator*=(float s) {{ for (int i = 0; i < {n}; i++) c[i] *= s; return *this; }}")
    w("};")
    w(f"inline {V} operator*({M} m, {V} v) {{ {V} r(0.0f); for (int i = 0; i < {n}; i++) r = r + m.c[i] * v.d[i]; return r; }}")
    w(f"inline {V} operator*({V} v, {M} m) {{ {V} r; for (int i = 0; i < {n}; i++) r.d[i] = dot(v, m.c[i]); return r; }}")
    w(f"inline {M} operator*({M} a, {M} b) {{ {M} r; for (int i = 0; i < {n}; i++) r.c[i] = a * b.c[i]; return r; }}")
    w(f"inline {M} operator*({M} a, float s) {{ {M} r; for (int i = 0; i < {n}; i++) r.c[i] = a.c[i] * s; return r; }}")
    w(f"inline {M} operator*(float s, {M} a) {{ return a * s; }}")
    w(f"inline {M} operator+({M} a, {M} b) {{ {M} r; for (int i = 0; i < {n}; i++) r.c[i] = a.c[i] + b.c[i]; return r; }}")
    w(f"inline {M} operator-({M} a, {M} b) {{ {M} r; for (int i = 0; i < {n}; i++) r.c[i] = a.c[i] - b.c[i]; return r; }}")
    w(f"inline {M}& {M}::operator*=(const {M}& o) {{ *this = *this * o; return *this; }}")
    w(f"inline {M} transpose({M} m) {{ {M} r; for (int i = 0; i < {n}; i++) for (int j = 0; j < {n}; j++) r.c[i].d[j] = m.c[j].d[i]; return r; }}")
    w(f"inline {V}& operator*=({V}& v, const {M}& m) {{ v = v * m; return v; }}")
w("inline float determinant(float2x2 m) { return m[0][0] * m[1][1] - m[1][0] * m[0][1]; }")
w("inline float determinant(float3x3 m) { return dot(m[0], cross(m[1], m[2])); }")
# bool vectors (rarely needed) as structs
for n in (2, 3, 4):
    w(f"struct bool{n} {{ bool d[{n}]; bool{n}() {{}} template<class... A> bool{n}(A... a) {{ bool v[] = {{(bool)a...}}; for (int i = 0; i < {n}; i++) d[i] = v[sizeof...(A) == 1 ? 0 : i]; }} }};")
    w(f"inline bool any(bool{n} b) {{ for (int i = 0; i < {n}; i++) if (b.d[i]) return true; return false; }}")
    w(f"inline bool all(bool{n} b) {{ for (int i = 0; i < {n}; i++) if (!b.d[i]) return false; return true; }}")
# textures
w("""enum class address { clamp_to_edge, repeat };
enum class filter { nearest, linear };
struct sampler { address a; constexpr sampler(address a_, filter) : a(a_) {} };
struct bias { float v; explicit bias(float x) : v(x) {} };
struct level { float v; explicit level(float x) : v(x) {} };
struct discard_exception {};
inline void discard_fragment() { throw discard_exception(); }
template<class T> struct texture2d {
  int w = 1, h = 1; const float* px = nullptr; // RGBA, row 0 = top (Metal convention)
  unsigned get_width() const { return (unsigned)w; } unsigned get_height() const { return (unsigned)h; }
  float4 texel(int x, int y, address a) const {
    if (a == address::repeat) { x = ((x % w) + w) % w; y = ((y % h) + h) % h; } else { x = std::min(std::max(x, 0), w - 1); y = std::min(std::max(y, 0), h - 1); }
    if (!px) return float4(0.0f, 0.0f, 0.0f, 1.0f);
    const float* p = px + 4 * (y * w + x); return float4(p[0], p[1], p[2], p[3]);
  }
  float4 sample(sampler s, float2 uv) const {
    float fx = uv.x * w - 0.5f, fy = uv.y * h - 0.5f; int x0 = (int)std::floor(fx), y0 = (int)std::floor(fy); float tx = fx - x0, ty = fy - y0;
    float4 a = texel(x0, y0, s.a), b = texel(x0 + 1, y0, s.a), c = texel(x0, y0 + 1, s.a), d = texel(x0 + 1, y0 + 1, s.a);
    return mix(mix(a, b, float4(tx)), mix(c, d, float4(tx)), float4(ty));
  }
  float4 sample(sampler s, float2 uv, bias) const { return sample(s, uv); }
  float4 sample(sampler s, float2 uv, level) const { return sample(s, uv); }
  float4 read(uint2 p) const { return texel((int)p.x, (int)p.y, address::clamp_to_edge); }
};""")
w("} // namespace metal")
open(OUT, "w").write("\n".join(L) + "\n")
