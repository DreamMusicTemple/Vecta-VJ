#!/usr/bin/env python3
"""Prints the newest Vektur VJ builds in App Store Connect with their processing state (read-only).
Same API key as asc_signing.py (ASC_KEY_ID, ASC_ISSUER_ID, KEY_PATH)."""
import sys
sys.path.insert(0, __import__("os").path.dirname(__file__))
from asc_signing import call

apps = call("GET", "/apps?filter[bundleId]=com.dreammusictemple.vekturvj&limit=1")["data"]
if not apps: sys.exit("app not found")
b = call("GET", f"/builds?filter[app]={apps[0]['id']}&sort=-uploadedDate&limit=5&include=buildBetaDetail")
beta = {x["id"]: x["attributes"] for x in b.get("included", []) if x["type"] == "buildBetaDetails"}
for d in b["data"]:
    a = d["attributes"]; bd = beta.get(d["relationships"]["buildBetaDetail"]["data"]["id"], {}) if d["relationships"].get("buildBetaDetail", {}).get("data") else {}
    print(f"build {a.get('version')}: processing={a.get('processingState')} uploaded={a.get('uploadedDate')} expired={a.get('expired')} "
          f"internal={bd.get('internalBuildState')} external={bd.get('externalBuildState')}")
