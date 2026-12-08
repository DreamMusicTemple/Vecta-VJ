#!/usr/bin/env python3
"""Check the App Store Connect API key before spending 10 minutes on an archive.

    asc_check.py KEY_PATH KEY_ID ISSUER_ID BUNDLE_ID

Signs a short-lived ES256 token with the .p8 key (via openssl, no Python
packages needed) and calls the App Store Connect API. Explains the likely
cause in plain words when Apple refuses the key, and says whether the app
record for BUNDLE_ID exists yet. Exits 1 only when the key itself is refused.
"""
import base64, json, subprocess, sys, time, urllib.error, urllib.parse, urllib.request

key_path, key_id, issuer, bundle_id = sys.argv[1:5]


def b64(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def der_to_raw(der):
    """ECDSA signature: DER SEQUENCE{INTEGER r, INTEGER s} -> 64-byte r||s (what JWT ES256 wants)."""
    def read_int(buf, i):
        assert buf[i] == 0x02
        n = buf[i + 1]
        v = buf[i + 2:i + 2 + n]
        return v.lstrip(b"\x00").rjust(32, b"\x00"), i + 2 + n
    assert der[0] == 0x30
    i = 3 if der[1] & 0x80 else 2
    r, i = read_int(der, i)
    s, _ = read_int(der, i)
    return r + s


def fail(msg):
    print(f"::error::{msg}")
    sys.exit(1)


# 1. The key file must be a readable EC private key.
chk = subprocess.run(["openssl", "pkey", "-in", key_path, "-noout"], capture_output=True, text=True)
if chk.returncode:
    fail("The private key secret is not a valid .p8 key. Paste the whole AuthKey_<KeyID>.p8 file text, "
         "including the -----BEGIN PRIVATE KEY----- and -----END PRIVATE KEY----- lines.")

import re
if key_id != key_id.strip() or issuer != issuer.strip():
    fail("The Key ID or Issuer ID secret has a space or line break before or after it. Re-paste just the value.")
if len(key_id) != 10 or not key_id.isalnum():
    fail(f"The Key ID secret is {len(key_id)} characters; App Store Connect key IDs are exactly 10 letters/digits "
         "(the KEY ID column of the Team Keys list).")
if not re.fullmatch(r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}", issuer):
    fail(f"The Issuer ID secret is {len(issuer)} characters and is not a UUID (8-4-4-4-12). Copy the Issuer ID shown "
         "above the Team Keys list. Individual keys have no Issuer ID and cannot be used here.")
# 2. Sign a token.
now = int(time.time())
header = b64(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
claims = b64(json.dumps({"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}).encode())
signing_input = f"{header}.{claims}".encode()
sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path], input=signing_input, capture_output=True)
if sig.returncode:
    fail("openssl could not sign with the private key: " + sig.stderr.decode(errors="replace").strip())
token = f"{header}.{claims}.{b64(der_to_raw(sig.stdout))}"

# 3. Ask Apple.
url = "https://api.appstoreconnect.apple.com/v1/apps?" + urllib.parse.urlencode({"filter[bundleId]": bundle_id, "fields[apps]": "bundleId,name"})
req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
try:
    with urllib.request.urlopen(req, timeout=30) as r:
        data = json.load(r)
except urllib.error.HTTPError as e:
    body = e.read().decode(errors="replace")[:400]
    if e.code == 401:
        fail("Apple refused the API key (401 NOT_AUTHORIZED). The Key ID, Issuer ID and .p8 text do not belong "
             "together, or the key was revoked. In App Store Connect → Users and Access → Integrations → "
             "App Store Connect API, check that the key is still Active, that its Key ID matches the Key ID secret, "
             "and copy the Issuer ID shown above the keys list into the Issuer ID secret. " + body)
    if e.code == 403:
        fail("Apple accepted the key but it lacks permission (403). Cloud-managed signing needs a key with the "
             "Admin role (Users and Access → Integrations). " + body)
    fail(f"App Store Connect API returned HTTP {e.code}: {body}")
except Exception as e:  # network trouble: don't block the archive on it
    print(f"::warning::Could not reach the App Store Connect API to check the key ({e}); continuing.")
    sys.exit(0)

print("API key accepted by App Store Connect.")
apps = [a for a in data.get("data", []) if a.get("attributes", {}).get("bundleId") == bundle_id]
if apps:
    print(f"App record found: {apps[0]['attributes'].get('name')} ({bundle_id}).")
else:
    print(f"::warning::No App Store Connect app for {bundle_id} yet. The archive can still register the bundle ID, "
          "but the upload will stop until you create the app (Apps → + → New App, iOS, that bundle ID).")
