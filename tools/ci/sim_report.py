#!/usr/bin/env python3
"""Summarises every .xcresult in a folder (passed / failed / skipped per bundle, each failure with its message, the
performance metrics) and exports the screenshots, for the run summary and the uploaded report."""
import glob, json, os, subprocess, sys
src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
def x(*a):
    r = subprocess.run(["xcrun", "xcresulttool", *a], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None
print("### Test results")
lines = []
for b in sorted(glob.glob(os.path.join(src, "*.xcresult"))):
    name = os.path.basename(b)[:-9]
    s = x("get", "test-results", "summary", "--path", b, "--format", "json")
    if not s: print(f"- **{name}**: no results"); continue
    j = json.loads(s)
    print(f"- **{name}**: {j.get('result')} · {j.get('passedTests', 0)} passed, {j.get('failedTests', 0)} failed, {j.get('skippedTests', 0)} skipped")
    for f in j.get("testFailures", [])[:20]:
        print(f"  - ✗ {f.get('testName')}: {(f.get('failureText') or '')[:300]}")
    t = x("get", "test-results", "tests", "--path", b, "--format", "json")
    if t:
        def walk(n, out):
            if n.get("nodeType") == "Test Case": out.append(n)
            for c in n.get("children", []): walk(c, out)
        cases = []
        for n in json.loads(t).get("testNodes", []): walk(n, cases)
        for c in cases: lines.append(f"{name}\t{c.get('name')}\t{c.get('result')}\t{c.get('duration', '')}")
    m = x("get", "test-results", "metrics", "--path", b, "--format", "json")
    if m:
        for test in json.loads(m):
            for run in test.get("testRuns", []):
                for met in run.get("metrics", []):
                    vals = met.get("measurements", [])
                    if vals: print(f"  - {test.get('testIdentifier')}: {met.get('displayName')} ≈ {sum(vals) / len(vals):.3f} {met.get('unitOfMeasurement', '')}")
    shots = os.path.join(dst, "screenshots", name)
    os.makedirs(shots, exist_ok=True)
    x("export", "attachments", "--path", b, "--output-path", shots)
open(os.path.join(dst, "cases.tsv"), "w").write("\n".join(lines) + "\n")
