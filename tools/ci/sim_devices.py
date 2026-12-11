#!/usr/bin/env python3
"""Lists the iPad simulators on this Xcode image (newest iOS runtime), one per model, and picks those for the UI tests:
the smallest screen, the largest, then the rest, up to N. Writes $RUNNER_TEMP/ipads.txt and ui-ipads.txt ("udid name")."""
import json, os, subprocess, sys
n_ui = int(sys.argv[1]) if len(sys.argv) > 1 else 3
out = os.environ.get("RUNNER_TEMP", "/tmp")
d = json.loads(subprocess.run(["xcrun", "simctl", "list", "devices", "available", "-j"], capture_output=True, text=True, check=True).stdout)
rts = sorted([r for r in d["devices"] if "iOS" in r], key=lambda r: [int(x) for x in r.rsplit("iOS-", 1)[-1].split("-") if x.isdigit()])
if not rts: sys.exit("no iOS simulator runtime")
seen, ipads = set(), []
for rt in reversed(rts):
    for dev in d["devices"][rt]:
        if "iPad" in dev["name"] and dev["name"] not in seen:
            seen.add(dev["name"]); ipads.append((dev["udid"], dev["name"], rt.rsplit(".", 1)[-1]))
    if ipads: break
def size(name):
    n = name.lower()
    return 0 if "mini" in n else 3 if "13" in n or "12.9" in n else 2 if "pro" in n else 1
ipads.sort(key=lambda x: size(x[1]))
ui = ([ipads[0], ipads[-1]] + ipads[1:-1])[:max(1, n_ui)] if len(ipads) > 1 else ipads
open(os.path.join(out, "ipads.txt"), "w").write("".join(f"{u} {n}\n" for u, n, _ in ipads))
open(os.path.join(out, "ui-ipads.txt"), "w").write("".join(f"{u} {n}\n" for u, n, _ in ui))
print(f"### iPad simulators ({ipads[0][2] if ipads else '-'})")
for u, n, r in ipads: print(f"- {n}{' · UI tests' if (u, n, r) in ui else ''}")
