//! C ABI. Every function tolerates a null handle. Handles are not thread-safe:
//! use one analyzer from one thread (the render thread).

use crate::analyzer::{mod_apply, Analyzer, Features, ModSource, SyncMode};

pub struct VCAnalyzer(Analyzer);

#[no_mangle]
pub extern "C" fn vc_analyzer_new(sample_rate: f32) -> *mut VCAnalyzer {
    Box::into_raw(Box::new(VCAnalyzer(Analyzer::new(sample_rate))))
}

/// # Safety
/// `a` must come from `vc_analyzer_new` and not be used afterwards.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_free(a: *mut VCAnalyzer) {
    if !a.is_null() {
        drop(Box::from_raw(a));
    }
}

/// Replaces the analyzer when the stream sample rate changes.
/// # Safety
/// `a` must be a valid handle or null.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_set_sample_rate(a: *mut VCAnalyzer, sample_rate: f32) {
    if let Some(h) = a.as_mut() {
        if (h.0.sample_rate() - sample_rate).abs() > 0.5 {
            let keep = h.0.features;
            let sync = h.0.sync();
            h.0 = Analyzer::new(sample_rate);
            h.0.set_bpm(keep.bpm);
            h.0.set_sync(sync);
        }
    }
}

/// # Safety
/// `samples` must point to `n` floats.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_push(a: *mut VCAnalyzer, samples: *const f32, n: u32) {
    if let (Some(h), false) = (a.as_mut(), samples.is_null()) {
        h.0.push(std::slice::from_raw_parts(samples, n as usize));
    }
}

/// # Safety
/// `out` must point to a writable `VCFeatures`.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_process(a: *mut VCAnalyzer, dt: f32, out: *mut Features) {
    if let Some(h) = a.as_mut() {
        let f = h.0.process(dt);
        if let Some(o) = out.as_mut() {
            *o = f;
        }
    }
}

/// # Safety
/// `a` must be a valid handle or null.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_set_bpm(a: *mut VCAnalyzer, bpm: f32) {
    if let Some(h) = a.as_mut() {
        h.0.set_bpm(bpm);
    }
}

/// mode: 0 internal, 1 follow audio beat, 2 host musical context.
/// # Safety
/// `a` must be a valid handle or null.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_set_sync(a: *mut VCAnalyzer, mode: i32) {
    if let Some(h) = a.as_mut() {
        h.0.set_sync(SyncMode::from_i32(mode));
    }
}

/// # Safety
/// `a` must be a valid handle or null.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_set_host_beat(a: *mut VCAnalyzer, beat_position: f64, tempo: f64) {
    if let Some(h) = a.as_mut() {
        h.0.set_host_beat(beat_position, tempo);
    }
}

/// # Safety
/// `a` must be a valid handle or null.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_tap(a: *mut VCAnalyzer, time_seconds: f64) {
    if let Some(h) = a.as_mut() {
        h.0.tap(time_seconds);
    }
}

/// # Safety
/// `a` must be a valid handle or null.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_set_gain(a: *mut VCAnalyzer, gain: f32) {
    if let Some(h) = a.as_mut() {
        h.0.set_gain(gain);
    }
}

/// # Safety
/// `a` must be a valid handle or null.
#[no_mangle]
pub unsafe extern "C" fn vc_analyzer_set_sensitivity(a: *mut VCAnalyzer, sens: f32) {
    if let Some(h) = a.as_mut() {
        h.0.set_sensitivity(sens);
    }
}

/// Returns base + amount × source × (max − min), clamped. Source numbering is
/// 0 none, 1 low, 2 mid, 3 high, 4 level, 5 beat, 6 lfo.
/// # Safety
/// `f` must point to a valid `VCFeatures` or be null.
#[no_mangle]
pub unsafe extern "C" fn vc_mod_apply(f: *const Features, base: f32, min: f32, max: f32, amount: f32, source: i32) -> f32 {
    match f.as_ref() {
        Some(f) => mod_apply(f, base, min, max, amount, ModSource::from_i32(source)),
        None => base,
    }
}

/// Detects tempo and first-beat offset of a whole mono track (call off the main thread).
/// # Safety
/// `samples` must point to `n` floats.
#[no_mangle]
pub unsafe extern "C" fn vc_detect_tempo(samples: *const f32, n: u64, sample_rate: f32) -> crate::tempo::TempoResult {
    if samples.is_null() || n == 0 {
        return crate::tempo::TempoResult { bpm: 120.0, offset: 0.0, confidence: 0.0 };
    }
    crate::tempo::detect_tempo(std::slice::from_raw_parts(samples, n as usize), sample_rate)
}

/// Energy envelope of a whole mono track for section detection: 3 floats (bass, all, treble) per 100 ms frame.
/// Writes at most `max_frames` frames to `out` and returns how many were written.
/// # Safety
/// `samples` must point to `n` floats and `out` to `3 * max_frames` floats.
#[no_mangle]
pub unsafe extern "C" fn vc_energy_envelope(samples: *const f32, n: u64, sample_rate: f32, out: *mut f32, max_frames: u32) -> u32 {
    if samples.is_null() || out.is_null() || n == 0 {
        return 0;
    }
    let env = crate::sections::energy_envelope(std::slice::from_raw_parts(samples, n as usize), sample_rate);
    let m = env.len().min(max_frames as usize);
    let o = std::slice::from_raw_parts_mut(out, m * 3);
    for (i, e) in env.iter().take(m).enumerate() {
        o[i * 3..i * 3 + 3].copy_from_slice(e);
    }
    m as u32
}

/// Song sections from an envelope made by `vc_energy_envelope`: writes the first bar of each section to `out`
/// (bar 0 first) and returns how many. `count` 0 = automatic, otherwise the number of sections wanted.
/// # Safety
/// `env` must point to `3 * frames` floats and `out` to `max_out` u32s.
#[no_mangle]
pub unsafe extern "C" fn vc_detect_sections(env: *const f32, frames: u32, hop: f32, bpm: f32, offset: f32, count: u32, out: *mut u32, max_out: u32) -> u32 {
    if env.is_null() || out.is_null() || max_out == 0 {
        return 0;
    }
    let flat = std::slice::from_raw_parts(env, frames as usize * 3);
    let e: Vec<[f32; 3]> = flat.chunks_exact(3).map(|c| [c[0], c[1], c[2]]).collect();
    let r = crate::sections::detect_sections(&e, hop, bpm, offset, count as usize);
    let m = r.len().min(max_out as usize);
    std::slice::from_raw_parts_mut(out, m).copy_from_slice(&r[..m]);
    m as u32
}

#[no_mangle]
pub extern "C" fn vc_core_version() -> u32 {
    10300
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ffi_round_trip() {
        unsafe {
            let a = vc_analyzer_new(44_100.0);
            let buf: Vec<f32> = (0..4410).map(|i| (i as f32 * 0.05).sin() * 0.3).collect();
            vc_analyzer_push(a, buf.as_ptr(), buf.len() as u32);
            let mut f = Features::default();
            vc_analyzer_set_bpm(a, 90.0);
            vc_analyzer_process(a, 1.0 / 60.0, &mut f);
            assert!(f.level > 0.0);
            assert!((f.bpm - 90.0).abs() < 1e-3);
            vc_analyzer_set_sample_rate(a, 48_000.0);
            vc_analyzer_process(a, 1.0 / 60.0, &mut f);
            assert!((f.bpm - 90.0).abs() < 1e-3);
            vc_analyzer_free(a);
            vc_analyzer_free(std::ptr::null_mut());
            vc_analyzer_push(std::ptr::null_mut(), buf.as_ptr(), 10);
            assert_eq!(vc_mod_apply(std::ptr::null(), 0.3, 0.0, 1.0, 1.0, 1), 0.3);
        }
    }
}

// ---------------------------------------------------------------- GLSL → Metal

/// Translates a GLSL ES 3.00 fragment shader to Metal source. `repeat_csv` lists sampler names that wrap
/// (e.g. "iChannel3"). Returns a malloc'd UTF-8 string the caller frees with `vc_string_free`:
/// either the translation (see glsl2msl::translate_to_text) or "ERROR:<message>".
#[no_mangle]
pub unsafe extern "C" fn vc_glsl_to_msl(src: *const std::os::raw::c_char, repeat_csv: *const std::os::raw::c_char) -> *mut std::os::raw::c_char {
    use std::ffi::{CStr, CString};
    if src.is_null() { return std::ptr::null_mut(); }
    let s = CStr::from_ptr(src).to_string_lossy();
    let rep_s = if repeat_csv.is_null() { String::new() } else { CStr::from_ptr(repeat_csv).to_string_lossy().into_owned() };
    let rep: Vec<&str> = rep_s.split(',').map(|x| x.trim()).filter(|x| !x.is_empty()).collect();
    let out = match crate::glsl2msl::translate_to_text(&s, &rep) { Ok(t) => t, Err(e) => format!("ERROR:{}", e) };
    CString::new(out.replace('\0', " ")).map(|c| c.into_raw()).unwrap_or(std::ptr::null_mut())
}

/// Frees a string returned by `vc_glsl_to_msl`.
#[no_mangle]
pub unsafe extern "C" fn vc_string_free(s: *mut std::os::raw::c_char) {
    if !s.is_null() { drop(std::ffi::CString::from_raw(s)); }
}
