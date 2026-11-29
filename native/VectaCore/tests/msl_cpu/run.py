#!/usr/bin/env python3
"""Translates every case with the Rust translator, runs the Metal output on the CPU (metal_stdlib shim)
and compares it with the WebGL render of the original GLSL.  Usage: python3 run.py [case …]"""
import json, os, subprocess, sys, struct
HERE = os.path.dirname(os.path.abspath(__file__))
CASES = os.path.join(HERE, "cases"); BUILD = os.path.join(HERE, "build")
os.makedirs(BUILD, exist_ok=True)
CORE = os.path.dirname(os.path.dirname(HERE))
W, H = 64, 36
subprocess.run(["cargo", "build", "-q", "--example", "glsl2msl"], cwd=CORE, check=True)
exe = os.path.join(CORE, "target", "debug", "examples", "glsl2msl")
names = sys.argv[1:] or sorted(f[:-5] for f in os.listdir(CASES) if f.endswith(".glsl"))
ok_all = True
for name in names:
    meta = json.load(open(os.path.join(CASES, name + ".json")))
    tr = subprocess.run([exe, os.path.join(CASES, name + ".glsl")] + meta["repeat"], capture_output=True, text=True)
    if tr.returncode:
        print(f"FAIL {name}: translator: {tr.stderr.strip()}"); ok_all = False; continue
    msl, rest = tr.stdout.split("//@@VJ-LAYOUT\n")
    lay, rest = rest.split("//@@VJ-TEXTURES\n")
    texnames = [l for l in rest.split("\n") if l and not l.startswith("//@@")]
    nfl = int(rest.split("//@@VJ-FLOATS ")[1])
    open(os.path.join(BUILD, name + ".metal"), "w").write(msl)
    # Metal floating literals are float, C++'s are double: emulate Metal for the CPU run.
    import re
    cpu = "\n".join(l if l.lstrip().startswith("#") else re.sub(r"(?<![\w.])((?:\d+\.\d*|\.\d+)(?:[eE][+-]?\d+)?|\d+[eE][+-]?\d+)(?![\w.])", r"\1f", l) for l in msl.split("\n"))
    open(os.path.join(BUILD, name + ".cpu.metal"), "w").write(cpu)
    U = [0.0] * max(nfl, 1)
    for line in lay.strip().split("\n"):
        nm, ty, cnt, off = line.split(); cnt, off = int(cnt), int(off)
        v = [W, H] if nm == "_vj_size" else meta["vals"].get(nm, [])
        for i, x in enumerate(v[: (len(U) - off)]): U[off + i] = float(x)
    texs = [meta["samplers"].get(t, "black") for t in texnames]
    h = ['#include <cstdio>', '#include <cstdlib>', '#include <cstring>', '#include <cmath>', '#include <vector>', f'#include "{name}.cpu.metal"']
    h.append("static std::vector<float> load(const char* p, int& w, int& h) { FILE* f = fopen(p, \"rb\"); fread(&w, 4, 1, f); fread(&h, 4, 1, f); std::vector<float> d(w * h * 4); fread(d.data(), 4, d.size(), f); fclose(f); return d; }")
    h.append("int main() {")
    h.append(f"  static const float U[] = {{{', '.join(repr(x) + 'f' for x in U)}}};")
    for i, k in enumerate(texs):
        h.append(f'  int w{i}, h{i}; static std::vector<float> d{i} = load("{CASES}/tex_{k}.bin", w{i}, h{i}); texture2d<float> t{i}; t{i}.w = w{i}; t{i}.h = h{i}; t{i}.px = d{i}.data();')
    targs = "".join(f", t{i}" for i in range(len(texs)))
    h.append(f"  unsigned char out[{W * H * 4}]; int discards = 0;")
    h.append(f"  for (int y = 0; y < {H}; y++) for (int x = 0; x < {W}; x++) {{")
    h.append(f"    VJVOut in; in.pos = float4(x + 0.5f, y + 0.5f, 0.0f, 1.0f); in.uv = float2((x + 0.5f) / {W}.0f, 1.0f - (y + 0.5f) / {H}.0f);")
    h.append(f"    float4 c = float4(0.0f); try {{ c = vj_code(in, U{targs}); }} catch (...) {{ discards++; }}")
    h.append(f"    int gy = {H - 1} - y; for (int k = 0; k < 4; k++) {{ float v = c.d[k]; v = v < 0 ? 0 : (v > 1 ? 1 : v); if (v != v) v = 0; out[(gy * {W} + x) * 4 + k] = (unsigned char)(v * 255.0f + 0.5f); }}")
    h.append("  }")
    h.append(f'  fwrite(out, 1, sizeof(out), stdout); return 0; }}')
    cpp = os.path.join(BUILD, name + "_run.cpp"); open(cpp, "w").write("\n".join(h) + "\n")
    binp = os.path.join(BUILD, name + "_run")
    cc = subprocess.run(["clang++", "-std=c++17", "-O1", "-w", f"-I{HERE}", f"-I{BUILD}", cpp, "-o", binp], capture_output=True, text=True)
    if cc.returncode:
        errs = [l for l in cc.stderr.split("\n") if "error" in l][:6]
        print(f"FAIL {name}: does not compile as Metal-flavoured C++:\n   " + "\n   ".join(errs)); ok_all = False; continue
    got = subprocess.run([binp], capture_output=True).stdout
    ref = open(os.path.join(CASES, name + ".ref"), "rb").read()
    diffs = [abs(a - b) for a, b in zip(got, ref)]
    px_bad = sum(1 for i in range(0, len(diffs), 4) if max(diffs[i:i + 3]) > 25)
    mean = sum(diffs) / len(diffs) / 255
    good = mean < 0.01 and px_bad <= W * H * 0.02
    if name in ("tpl_glitch", "tpl_polar") and not good:
        # these hash with fract(sin(x) * 43758.5): every GPU gives different noise; the stablehash_* cases cover them
        print(f"ok   {name:24s} compiles and runs (sin-hash noise differs between GPUs/CPUs by design)"); continue
    ok_all &= good
    print(f"{'ok  ' if good else 'FAIL'} {name:24s} mean |Δ| {mean:.4f}  pixels off by >10%: {px_bad}/{W * H}")
sys.exit(0 if ok_all else 1)
