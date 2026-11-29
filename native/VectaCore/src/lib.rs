//! Vektur VJ core (Rust). See `include/vecta_core.h` for the C interface used by
//! the Swift app, the AUv3 extension and the C++ realtime kernel.

pub mod analyzer;
pub mod fft;
pub mod glsl2msl;
pub mod pitch;
pub mod sections;
pub mod tempo;
mod ffi;

pub use tempo::{detect_tempo, TempoResult};
pub use sections::{detect_sections, energy_envelope};
pub use analyzer::{mod_apply, mod_value, Analyzer, Features, ModSource, SyncMode};
