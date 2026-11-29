#!/bin/sh
# C++ ↔ JavaScript parity for Vektur Spectra. Needs a C++17 compiler and Node.
set -e
cd "$(dirname "$0")"
python3 scenario.py
c++ -std=c++17 -O2 -w run_cpp.cpp -o /tmp/vs_run_cpp && /tmp/vs_run_cpp events.txt
c++ -std=c++17 -O2 -ffast-math -w run_cpp.cpp -o /tmp/vs_run_cpp_fm && /tmp/vs_run_cpp_fm events.txt >/dev/null && mv out_cpp.f32 out_cpp_fm.f32
/tmp/vs_run_cpp events.txt >/dev/null
node run_js.js
rm -f out_cpp.f32 out_cpp_fm.f32 out_js.f32
