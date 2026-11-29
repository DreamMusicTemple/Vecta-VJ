# Metal ↔ WebGL parity check (development only)

Runs generated library shaders twice — in WebGL (headless Chromium) and as Metal compiled to C++ with the
`native/VectaCore/tests/msl_cpu/metal_stdlib` shim on the CPU — and compares the 64×36 pictures.

    node tools/metal_parity/web.js web/vecta-vj.html cases.json web.json
    python3 tools/metal_parity/parity.py cases.json web.json

`cases.json` lists `{name, kind: "gen"|"fx", key, params, t}`. Shaders that use the sine `hash` differ in the
last bits between any two processors; for an exact comparison replace `43758.5453` with `3.7` in both the page
and `Shaders.generated.metal` (a precision-stable hash) before running. Not shipped in the app.
