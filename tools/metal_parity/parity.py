#!/usr/bin/env python3
"""Metal ↔ WebGL parity for the generated shader library: compiles Shaders.generated.metal as C++ with the
metal_stdlib shim, renders every case on the CPU at 64x36 and compares with the WebGL render."""
import json, re, subprocess, sys, os, base64
ROOT = "/home/claude/VectaVJ"; SHIM = ROOT + "/native/VectaCore/tests/msl_cpu"; HERE = os.environ.get("PARITY_OUT", "/tmp/vektur_parity"); os.makedirs(HERE, exist_ok=True)
cases = json.load(open(sys.argv[1])); web = json.load(open(sys.argv[2]))
W, H = 64, 36
src = open(ROOT + "/native/Shared/Engine/Shaders.generated.metal").read().replace("#include <metal_stdlib>", '#include "metal_stdlib"')
src = "\n".join(l if l.lstrip().startswith("#") else re.sub(r"(?<![\w.])((?:\d+\.\d*|\.\d+)(?:[eE][+-]?\d+)?|\d+[eE][+-]?\d+)(?![\w.])", r"\1f", l) for l in src.split("\n"))
# keep only the functions under test (faster compile)
keys = {("gen_" if c["kind"] == "gen" else "fx_") + c["key"] for c in cases}
# drop functions not under test: cut at each "fragment float4 name(" up to the next one
pieces = re.split(r"(?=^fragment float4 )", src, flags=re.M)
out = [pieces[0]]
for pc in pieces[1:]:
    nm = re.match(r"fragment float4 (\w+)\(", pc).group(1)
    if nm in keys:
        out.append(pc)
    else:  # keep trailing non-function text (comments) only
        out.append("\n")
open(HERE + "/lib.cpp", "w").write("".join(out))
inpx = web["inPx"]
m = ['#include <cstdio>', '#include "lib.cpp"', f"static float INP[{W*H*4}] = {{{','.join(f'{v/255:.5f}f' for v in inpx)}}};",
     f"static float BLK[{W*H*4}] = {{0}};", "int main() {", "  texture2d<float> tin; tin.w=64; tin.h=36; tin.px=INP; texture2d<float> tpv; tpv.w=64; tpv.h=36; tpv.px=BLK;", "  static float SP[64] = {0}; static float WV[256] = {0};"]
for i, (c, o) in enumerate(zip(cases, web["outs"])):
    U = [W, H, 3.7, c["t"], 5.3, .4, .5, .3, .2, .4, 0, 0, 0] + o["P"]
    fn = ("gen_" if c["kind"] == "gen" else "fx_") + c["key"]
    prev = c["kind"] == "fx" and re.search(r"fragment float4 " + fn + r"\(FX_ARGS, texture2d", src) is not None
    call = f"{fn}(in, U{i}, SP, WV)" if c["kind"] == "gen" else (f"{fn}(in, U{i}, tin, tpv)" if prev else f"{fn}(in, U{i}, tin)")
    m.append(f"  {{ static const float U{i}[] = {{{', '.join(repr(float(x)) + 'f' for x in U)}}}; for (int y=0;y<{H};y++) for (int x=0;x<{W};x++) {{ VOut in; in.pos=float4(x+.5f,y+.5f,0.f,1.f); in.uv=float2((x+.5f)/{W}.f,1.f-(y+.5f)/{H}.f);")
    m.append(f"    float4 c=float4(0.f); try {{ c={call}; }} catch(...) {{}} for(int k=0;k<4;k++){{ float v=c.d[k]; v=v<0?0:(v>1?1:v); if(v!=v) v=0; putchar((int)(v*255.f+.5f)); }} }} }}")
m.append("  return 0; }")
open(HERE + "/run.cpp", "w").write("\n".join(m))
r = subprocess.run(["clang++", "-std=c++17", "-O1", "-w", "-I" + SHIM, "-I" + HERE, HERE + "/run.cpp", "-o", HERE + "/run"], capture_output=True, text=True)
if r.returncode: print("\n".join(l for l in r.stderr.split("\n") if "error" in l)[:3000]); sys.exit(1)
got = subprocess.run([HERE + "/run"], capture_output=True).stdout
n = W * H * 4; bad = 0
for i, (c, o) in enumerate(zip(cases, web["outs"])):
    g = got[i * n:(i + 1) * n]; ref = o["px"]
    diffs = [abs(a - b) for a, b in zip(g, ref)]
    pxbad = sum(1 for k in range(0, n, 4) if max(diffs[k:k + 3]) > 40)
    mean = sum(diffs) / n / 255
    ok = mean < .02 and pxbad <= W * H * .04
    if not ok: bad += 1
    print(("ok  " if ok else "DIFF") + f" {c['name']:<34} mean {mean:.4f} px>40: {pxbad}")
    # images for inspection
    open(HERE + f"/img_{i}.raw", "wb").write(bytes(g) + bytes(ref))
print(f"{len(cases) - bad}/{len(cases)} match")
