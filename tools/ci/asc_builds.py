#!/usr/bin/env python3
"""Prints the newest Vektur VJ builds in App Store Connect with their processing and TestFlight state (read-only).
Same API key as asc_signing.py (ASC_KEY_ID, ASC_ISSUER_ID, KEY_PATH)."""
import sys, json
sys.path.insert(0, __import__("os").path.dirname(__file__))
from asc_signing import call

apps = call("GET", "/apps?filter[bundleId]=com.dreammusictemple.vekturvj&limit=1")["data"]
if not apps: sys.exit("app not found")
b = call("GET", f"/builds?filter[app]={apps[0]['id']}&sort=-uploadedDate&limit=4")
for d in b["data"]:
    a = d["attributes"]
    try: bd = call("GET", f"/builds/{d['id']}/buildBetaDetail")["data"]["attributes"]
    except Exception as e: bd = {"error": str(e)[:120]}
    try: groups = [g["attributes"].get("name") for g in call("GET", f"/builds/{d['id']}/betaGroups")["data"]]
    except Exception as e: groups = [str(e)[:80]]
    print(f"build {a.get('version')}: processing={a.get('processingState')} encryption={a.get('usesNonExemptEncryption')} "
          f"internal={bd.get('internalBuildState')} external={bd.get('externalBuildState')} autoNotify={bd.get('autoNotifyEnabled')} groups={groups} {bd.get('error','')}")
