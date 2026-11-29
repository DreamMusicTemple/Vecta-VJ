//! glsl2msl <file.glsl> [repeat-sampler …] — prints the Metal translation (and its uniform layout).
fn main() {
    let args: Vec<String> = std::env::args().collect();
    let src = std::fs::read_to_string(&args[1]).expect("read");
    let rep: Vec<&str> = args[2..].iter().map(|s| s.as_str()).collect();
    match vecta_core::glsl2msl::translate_to_text(&src, &rep) {
        Ok(s) => print!("{}", s),
        Err(e) => { eprintln!("error: {}", e); std::process::exit(1); }
    }
}
