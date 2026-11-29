#!/usr/bin/env python3
"""Inlines web/tempo.js and web/features.js into web/vecta-vj.html (single-file build)."""
import os, re
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
html_p = os.path.join(ROOT, "web/vecta-vj.html")
s = open(html_p).read()
tempo = open(os.path.join(ROOT, "web/tempo.js")).read()
tempo = tempo[tempo.index("/* TEMPO:BEGIN */"):tempo.index("/* TEMPO:END */") + len("/* TEMPO:END */")]
PARTS = ["features.js", "text.js", "svg.js", "mapping.js", "perform.js", "modifiers.js", "codelab.js", "patch.js", "guide.js", "gridmenu.js", "banks.js", "outwin.js", "spectra-dsp.js", "drums-dsp.js", "synth.js", "drums.js", "sound-presets.js", "presets.js", "fonts-import.js", "drum-samples.js", "param-list.js", "vlink-presets.js", "vlink.js"]
feat = "\n".join(open(os.path.join(ROOT, "web", f)).read() for f in PARTS if os.path.exists(os.path.join(ROOT, "web", f)))
block = "/* FEATURES:BEGIN — inlined from web/tempo.js and web/" + ", ".join(PARTS) + " by tools/build_web.py */\n" + tempo + "\n" + feat + "\n/* FEATURES:END */"
if "/* FEATURES:BEGIN" in s:
    s = re.sub(r"/\* FEATURES:BEGIN.*?/\* FEATURES:END \*/", lambda m: block, s, flags=re.S)
else:
    anchor = "/* ============================================================ self-test"
    assert anchor in s
    s = s.replace(anchor, block + "\n\n" + anchor, 1)
open(html_p, "w").write(s)
print("web build updated")
