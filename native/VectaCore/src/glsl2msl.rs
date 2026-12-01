//! GLSL ES 3.00 fragment shader → Metal Shading Language source.
//!
//! Vektur VJ's own translator (no third-party code). It lets users live-code Shadertoy-style GLSL and import
//! ISF shaders (Drambo, VDMX, isf.video …) on iPad: the app turns the GLSL into MSL here, then Metal builds
//! it on the device with `MTLDevice.makeLibrary(source:)` — Apple's public runtime-shader API.
//!
//! How it works
//! - The whole shader becomes one struct (`VJShader`): uniforms, `in`/`out` variables, globals and user
//!   structs are members; user functions are member functions. Metal has no mutable globals, and member
//!   functions can see the members, so GLSL's global state just works.
//! - Samplers can't live in that struct, so every user function gets the shader's textures as extra
//!   parameters (`_t0, _t1 …`) and every call to a user function passes them on.
//! - GLSL names map to MSL through macros and small `glsl_*` helpers (mod, atan(y, x), mix/clamp/min/max with
//!   scalar arguments, texture/texelFetch/textureSize with GL's bottom-left origin, inverse …).
//! - `#line` directives keep Metal's compiler errors on the user's own line numbers.
//!
//! Unsupported (reported by Metal's compiler as normal errors): `inout` on swizzles, matrix constructors from
//! other matrices, multiple render targets and integer textures.

use std::collections::{HashMap, HashSet};
use std::fmt::Write;

#[derive(Clone, Debug, PartialEq)]
enum K {
    Ident,
    Num,
    Punct,
    Directive,
}

#[derive(Clone, Debug)]
struct Tok {
    k: K,
    s: String,
    line: u32,
    /// whitespace before the token (newlines kept so the output stays readable)
    ws: String,
}

impl Tok {
    fn is(&self, s: &str) -> bool { self.k != K::Directive && self.s == s }
    fn ident(&self) -> bool { self.k == K::Ident }
}

/// One uniform in the float buffer the app fills each frame (ints and bools are stored as floats).
#[derive(Clone, Debug, PartialEq)]
pub struct UniformSlot {
    pub name: String,
    pub ty: String,
    pub count: usize,
    pub offset: usize,
}

#[derive(Clone, Debug)]
pub struct Translation {
    pub msl: String,
    /// `_vj_size` (render target size) always comes first, at offset 0.
    pub uniforms: Vec<UniformSlot>,
    /// Sampler uniforms in texture-index order.
    pub textures: Vec<String>,
    pub floats: usize,
}

const RESERVED: &[&str] = &[
    "half", "half2", "half3", "half4", "sample", "kernel", "vertex", "fragment", "constant", "device", "thread", "threadgroup",
    "auto", "char", "short", "long", "union", "class", "new", "delete", "namespace", "using", "template", "typename", "this",
    "operator", "private", "public", "protected", "friend", "virtual", "static", "register", "extern", "signed", "unsigned",
    "goto", "sizeof", "enum", "volatile", "mutable", "explicit", "export", "try", "catch", "throw", "typedef", "default",
    "texture2d", "sampler", "metal", "float2", "float3", "float4", "int2", "int3", "int4", "uint2", "uint3", "uint4",
    "bool2", "bool3", "bool4", "float2x2", "float3x3", "float4x4", "size_t", "ptrdiff_t", "ushort", "uchar", "packed_float3",
    "access", "address", "filter", "coord", "level", "bias", "gradient2d", "array", "vec", "matrix", "uniform_t", "vjS", "U",
    "and", "or", "not", "xor", "bitand", "bitor", "compl", "and_eq", "or_eq", "xor_eq", "not_eq", "nullptr", "true_t",
    "constexpr", "decltype", "noexcept", "static_assert", "thread_local", "alignas", "alignof", "char16_t", "char32_t",
    "visible", "stage_in", "position", "dfdx", "dfdy", "rsqrt", "fmod", "atan2", "saturate", "select", "discard_fragment",
];

const GLSL_TYPES: &[&str] = &[
    "void", "bool", "int", "uint", "float", "vec2", "vec3", "vec4", "ivec2", "ivec3", "ivec4", "uvec2", "uvec3", "uvec4",
    "bvec2", "bvec3", "bvec4", "mat2", "mat3", "mat4", "mat2x2", "mat3x3", "mat4x4", "sampler2D",
];
const QUALIFIERS: &[&str] = &["highp", "mediump", "lowp", "const", "flat", "smooth", "centroid", "invariant", "precise"];

fn type_floats(ty: &str) -> usize {
    match ty {
        "vec2" | "ivec2" | "uvec2" | "bvec2" => 2,
        "vec3" | "ivec3" | "uvec3" | "bvec3" => 3,
        "vec4" | "ivec4" | "uvec4" | "bvec4" | "mat2" | "mat2x2" => 4,
        "mat3" | "mat3x3" => 9,
        "mat4" | "mat4x4" => 16,
        _ => 1,
    }
}

// ---------------------------------------------------------------------------------------- lexer

/// Removes comments, keeping newlines so line numbers stay put.
fn strip_comments(src: &str) -> String {
    let b: Vec<char> = src.chars().collect();
    let mut out = String::with_capacity(src.len());
    let mut i = 0;
    while i < b.len() {
        if b[i] == '/' && i + 1 < b.len() && b[i + 1] == '/' {
            while i < b.len() && b[i] != '\n' { i += 1; }
        } else if b[i] == '/' && i + 1 < b.len() && b[i + 1] == '*' {
            i += 2;
            while i < b.len() && !(b[i] == '*' && i + 1 < b.len() && b[i + 1] == '/') { if b[i] == '\n' { out.push('\n'); } i += 1; }
            i += 2;
            out.push(' ');
        } else { out.push(b[i]); i += 1; }
    }
    out
}

fn lex(src: &str) -> Result<Vec<Tok>, String> {
    let c: Vec<char> = strip_comments(src).chars().collect();
    let mut toks = Vec::new();
    let (mut i, mut phys, mut delta) = (0usize, 1i64, 0i64);
    let mut ws = String::new();
    let mut at_line_start = true;
    let puncts3 = ["<<=", ">>="];
    let puncts2 = ["++", "--", "+=", "-=", "*=", "/=", "%=", "<=", ">=", "==", "!=", "&&", "||", "^^", "<<", ">>", "&=", "|=", "^="];
    while i < c.len() {
        let ch = c[i];
        if ch == '\n' { ws.push('\n'); phys += 1; i += 1; at_line_start = true; continue; }
        if ch.is_whitespace() { ws.push(ch); i += 1; continue; }
        let line = (phys + delta).max(1) as u32;
        if ch == '#' && at_line_start {
            let mut d = String::new();
            while i < c.len() && c[i] != '\n' {
                if c[i] == '\\' && i + 1 < c.len() && c[i + 1] == '\n' { d.push(' '); i += 2; phys += 1; continue; }
                d.push(c[i]); i += 1;
            }
            let t = d.trim().to_string();
            let word: String = t[1..].trim_start().chars().take_while(|x| x.is_alphanumeric()).collect();
            match word.as_str() {
                "line" => {
                    let n: i64 = t[1..].trim_start()[4..].trim().split_whitespace().next().and_then(|x| x.parse().ok()).unwrap_or(1);
                    delta = n - (phys + 1);
                }
                "version" | "extension" | "pragma" => {}
                _ => toks.push(Tok { k: K::Directive, s: t, line, ws: std::mem::take(&mut ws) }),
            }
            continue;
        }
        at_line_start = false;
        let start = i;
        let k;
        if ch.is_ascii_alphabetic() || ch == '_' {
            while i < c.len() && (c[i].is_ascii_alphanumeric() || c[i] == '_') { i += 1; }
            k = K::Ident;
        } else if ch.is_ascii_digit() || (ch == '.' && i + 1 < c.len() && c[i + 1].is_ascii_digit()) {
            if ch == '0' && i + 1 < c.len() && (c[i + 1] == 'x' || c[i + 1] == 'X') {
                i += 2;
                while i < c.len() && c[i].is_ascii_hexdigit() { i += 1; }
            } else {
                while i < c.len() && (c[i].is_ascii_digit() || c[i] == '.') { i += 1; }
                if i < c.len() && (c[i] == 'e' || c[i] == 'E') {
                    let mut j = i + 1;
                    if j < c.len() && (c[j] == '+' || c[j] == '-') { j += 1; }
                    if j < c.len() && c[j].is_ascii_digit() { i = j; while i < c.len() && c[i].is_ascii_digit() { i += 1; } }
                }
            }
            while i < c.len() && matches!(c[i], 'u' | 'U' | 'f' | 'F') { i += 1; }
            k = K::Num;
        } else {
            let rest: String = c[i..(i + 3).min(c.len())].iter().collect();
            if puncts3.iter().any(|p| rest.starts_with(p)) { i += 3; }
            else if puncts2.iter().any(|p| rest.starts_with(p)) { i += 2; }
            else { i += 1; }
            k = K::Punct;
        }
        let mut s: String = c[start..i].iter().collect();
        if k == K::Num {
            // GLSL "1.0F" / "1.0f" are fine in MSL; "1u" too. A bare "1." is legal in both.
            if s.ends_with('F') { s.pop(); s.push('f'); }
        }
        toks.push(Tok { k, s, line, ws: std::mem::take(&mut ws) });
    }
    Ok(toks)
}

// ---------------------------------------------------------------------------------------- items

enum Item {
    Directive(Tok),
    Decl(Vec<Tok>),
    Func(Vec<Tok>),
    Struct(Vec<Tok>),
}

fn split_items(toks: Vec<Tok>) -> Result<Vec<Item>, String> {
    let mut items = Vec::new();
    let mut cur: Vec<Tok> = Vec::new();
    let (mut depth, mut pdepth) = (0i32, 0i32);
    for t in toks {
        if t.k == K::Directive && depth == 0 && pdepth == 0 && cur.is_empty() { items.push(Item::Directive(t)); continue; }
        match t.s.as_str() {
            "{" if t.k == K::Punct => depth += 1,
            "}" if t.k == K::Punct => depth -= 1,
            "(" | "[" if t.k == K::Punct => pdepth += 1,
            ")" | "]" if t.k == K::Punct => pdepth -= 1,
            _ => {}
        }
        if depth < 0 { return Err(format!("{}: unbalanced '}}'", t.line)); }
        let close_brace = t.is("}") && depth == 0;
        let semi = t.is(";") && depth == 0 && pdepth == 0;
        cur.push(t);
        if close_brace {
            if cur.first().map(|x| x.s == "struct").unwrap_or(false) { continue; } // wait for the ';'
            items.push(Item::Func(std::mem::take(&mut cur)));
        } else if semi {
            let mut v = std::mem::take(&mut cur);
            v.pop();
            if v.is_empty() { continue; }
            if v[0].s == "struct" && v.iter().any(|x| x.is("{")) { items.push(Item::Struct(v)); } else { items.push(Item::Decl(v)); }
        }
    }
    if depth != 0 { return Err("unbalanced '{'".into()); }
    if !cur.iter().all(|t| t.k == K::Directive) { return Err(format!("{}: missing ';' at the end of the shader", cur[0].line)); }
    for t in cur { items.push(Item::Directive(t)); }
    Ok(items)
}

/// Splits tokens on commas at bracket depth 0.
fn split_commas(v: &[Tok]) -> Vec<Vec<Tok>> {
    let mut out = vec![Vec::new()];
    let mut d = 0;
    for t in v {
        if t.k == K::Punct {
            match t.s.as_str() { "(" | "[" | "{" => d += 1, ")" | "]" | "}" => d -= 1, _ => {} }
            if t.s == "," && d == 0 { out.push(Vec::new()); continue; }
        }
        out.last_mut().unwrap().push(t.clone());
    }
    out
}

struct Declarator {
    name: String,
    dims: Vec<Tok>,
    init: Option<Vec<Tok>>,
    line: u32,
}

/// `[qualifiers] type d1 [= init], d2 [N] …` → (type tokens, declarators)
fn parse_decl(v: &[Tok]) -> Option<(Vec<Tok>, bool, Vec<Declarator>)> {
    let mut i = 0;
    let mut is_const = false;
    while i < v.len() && v[i].ident() && QUALIFIERS.contains(&v[i].s.as_str()) { if v[i].s == "const" { is_const = true; } i += 1; }
    if i >= v.len() || !v[i].ident() { return None; }
    let mut ty = vec![v[i].clone()];
    i += 1;
    // `vec2[3] name` style
    while i < v.len() && v[i].is("[") { while i < v.len() { ty.push(v[i].clone()); i += 1; if ty.last().unwrap().is("]") { break; } } }
    let mut decls = Vec::new();
    for part in split_commas(&v[i..]) {
        if part.is_empty() || !part[0].ident() { return None; }
        let mut d = Declarator { name: part[0].s.clone(), dims: vec![], init: None, line: part[0].line };
        let mut j = 1;
        while j < part.len() && part[j].is("[") { while j < part.len() { d.dims.push(part[j].clone()); j += 1; if d.dims.last().unwrap().is("]") { break; } } }
        if j < part.len() {
            if !part[j].is("=") { return None; }
            d.init = Some(part[j + 1..].to_vec());
        }
        decls.push(d);
    }
    Some((ty, is_const, decls))
}

/// Metal's `vec *= matrix` (and the other compound operators that are free functions) take the vector by
/// non-const reference, which cannot bind to a swizzle: `rd.xy *= rot2(a)` is legal GLSL but a Metal error.
/// Rewrites `lvalue.swz OP= rhs` as `lvalue.swz = lvalue.swz OP (rhs)` when the lvalue has no side effects.
fn expand_swizzle_compound(v: Vec<Tok>) -> Vec<Tok> {
    let is_swz = |s: &str| s.len() >= 2 && s.len() <= 4
        && (s.chars().all(|c| "xyzw".contains(c)) || s.chars().all(|c| "rgba".contains(c)) || s.chars().all(|c| "stpq".contains(c)));
    let mut out: Vec<Tok> = Vec::with_capacity(v.len());
    let mut i = 0;
    while i < v.len() {
        let t = &v[i];
        let op = match t.s.as_str() { "*=" => "*", "/=" => "/", "+=" => "+", "-=" => "-", _ => "" };
        if op.is_empty() || t.k == K::Directive || out.len() < 3 || !out[out.len() - 1].ident()
            || !is_swz(&out[out.len() - 1].s) || !out[out.len() - 2].is(".") {
            out.push(t.clone()); i += 1; continue;
        }
        // walk back over the lvalue: idents, '.', and [index] groups without side effects
        let mut j = out.len() - 2;
        let mut ok = true;
        loop {
            if j == 0 { ok = false; break; }
            let p = &out[j - 1];
            if p.ident() { j -= 1; if j > 0 && out[j - 1].is(".") { j -= 1; continue; } break; }
            if p.is("]") {
                let mut d = 0i32; let mut k = j - 1;
                loop {
                    let q = &out[k];
                    if q.is("]") { d += 1; } else if q.is("[") { d -= 1; if d == 0 { break; } }
                    else if matches!(q.s.as_str(), "++" | "--" | "=" | "+=" | "-=" | "*=" | "/=" | "(") { ok = false; break; }
                    if k == 0 { ok = false; break; }
                    k -= 1;
                }
                if !ok { break; }
                j = k; continue;
            }
            ok = false; break;
        }
        if !ok || !out[j].ident() { out.push(t.clone()); i += 1; continue; }
        // the right-hand side runs to the ';' / ',' / ')' that closes this expression
        let mut e = i + 1; let mut d = 0i32;
        while e < v.len() {
            let q = &v[e];
            if q.is("(") || q.is("[") || q.is("{") { d += 1; }
            else if q.is(")") || q.is("]") || q.is("}") { if d == 0 { break; } d -= 1; }
            else if d == 0 && (q.is(";") || q.is(",")) { break; }
            e += 1;
        }
        let lv: Vec<Tok> = out[j..].to_vec();
        let mk = |s: &str, ws: &str| Tok { k: K::Punct, s: s.into(), line: t.line, ws: ws.into() };
        out.push(mk("=", " "));
        for (n, q) in lv.iter().enumerate() { let mut q = q.clone(); if n == 0 { q.ws = " ".into(); } out.push(q); }
        out.push(mk(op, " "));
        out.push(mk("(", " "));
        out.extend(v[i + 1..e].iter().cloned());
        out.push(mk(")", ""));
        i = e;
    }
    out
}

fn join(v: &[Tok]) -> String {
    let mut s = String::new();
    for (k, t) in v.iter().enumerate() {
        if k > 0 { s.push_str(if t.ws.is_empty() { "" } else if t.ws.contains('\n') { "\n" } else { " " }); }
        s.push_str(&t.s);
    }
    s
}

/// Keeps the original layout (whitespace and newlines) so `#line` stays accurate inside function bodies.
fn join_layout(v: &[Tok]) -> String {
    let mut s = String::new();
    for (k, t) in v.iter().enumerate() {
        if k > 0 { s.push_str(&t.ws); }
        if t.k == K::Directive { if !s.ends_with('\n') && !s.is_empty() { s.push('\n'); } s.push_str(&t.s); s.push('\n'); } else { s.push_str(&t.s); }
    }
    s
}

// ---------------------------------------------------------------------------------------- translate

struct Ctx {
    user_fns: HashSet<String>,
    structs: HashSet<String>,
    samplers: Vec<String>,
    repeat: HashSet<String>,
    renames: HashMap<String, String>,
    tex_args: String,
}

impl Ctx {
    fn name(&self, s: &str) -> String { self.renames.get(s).cloned().unwrap_or_else(|| s.to_string()) }

    /// Token rewrites for code inside functions and initialisers.
    fn rewrite(&self, v: &[Tok]) -> Vec<Tok> {
        let mut out: Vec<Tok> = Vec::with_capacity(v.len() + 8);
        // stack of open parens: (is_user_call, saw_args, is_ctor_brace)
        let mut stack: Vec<(bool, bool, bool)> = Vec::new();
        let mut i = 0;
        while i < v.len() {
            let t = &v[i];
            if !t.is(")") { if let Some(top) = stack.last_mut() { top.1 = true; } }
            let prev_dot = out.last().map(|p| p.is(".")).unwrap_or(false);
            if t.ident() && !prev_dot {
                // texture lookups on repeat-wrapped channels
                if matches!(t.s.as_str(), "texture" | "textureLod" | "texelFetch")
                    && i + 2 < v.len() && v[i + 1].is("(") && self.repeat.contains(&v[i + 2].s)
                    && t.s != "texelFetch" {
                    let mut n = t.clone(); n.s = if t.s == "texture" { "glsl_texture_rep".into() } else { "glsl_textureLod_rep".into() };
                    out.push(n); i += 1; continue;
                }
                if let Some(k) = self.samplers.iter().position(|s| *s == t.s) {
                    let mut n = t.clone(); n.s = format!("_t{}", k); out.push(n); i += 1; continue;
                }
                // array constructor: type [ N? ] (  →  {
                if (GLSL_TYPES.contains(&t.s.as_str()) || self.structs.contains(&t.s)) && i + 1 < v.len() && v[i + 1].is("[") {
                    let mut j = i + 1;
                    while j < v.len() && !v[j].is("]") { j += 1; }
                    if j + 1 < v.len() && v[j + 1].is("(") {
                        let mut b = v[j + 1].clone(); b.s = "{".into(); b.ws = t.ws.clone();
                        out.push(b); stack.push((false, false, true)); i = j + 2; continue;
                    }
                }
                // struct constructor  Name( … )  →  Name{ … }
                if self.structs.contains(&t.s) && i + 1 < v.len() && v[i + 1].is("(") {
                    let mut n = t.clone(); n.s = self.name(&t.s); out.push(n);
                    let mut b = v[i + 1].clone(); b.s = "{".into(); out.push(b);
                    stack.push((false, false, true)); i += 2; continue;
                }
                let mut n = t.clone();
                if t.s == "main" { n.s = "vj_main".into(); } else { n.s = self.name(&t.s); }
                let user_call = self.user_fns.contains(&t.s) && i + 1 < v.len() && v[i + 1].is("(") && !self.tex_args.is_empty();
                out.push(n);
                if user_call {
                    out.push(v[i + 1].clone());
                    stack.push((true, false, false));
                    i += 2;
                    continue;
                }
                i += 1;
                continue;
            }
            if t.is("(") { stack.push((false, false, false)); }
            if t.is(")") {
                if let Some((user, saw, ctor)) = stack.pop() {
                    if user {
                        let extra = if saw { format!(", {}", self.tex_args) } else { self.tex_args.clone() };
                        out.push(Tok { k: K::Ident, s: extra, line: t.line, ws: String::new() });
                    }
                    if ctor { let mut b = t.clone(); b.s = "}".into(); out.push(b); i += 1; continue; }
                }
            }
            out.push(t.clone());
            i += 1;
        }
        expand_swizzle_compound(out)
    }
}

fn line_directive(n: u32) -> String { format!("\n#line {}\n", n.max(1)) }

pub fn translate(src: &str, repeat: &[&str]) -> Result<Translation, String> {
    let toks = lex(src)?;
    let items = split_items(toks)?;

    // ---- first pass: names
    let mut ctx = Ctx { user_fns: HashSet::new(), structs: HashSet::new(), samplers: vec![], repeat: repeat.iter().map(|s| s.to_string()).collect(), renames: HashMap::new(), tex_args: String::new() };
    let mut idents: HashSet<String> = HashSet::new();
    for it in &items {
        let v = match it { Item::Decl(v) | Item::Func(v) | Item::Struct(v) => v, _ => continue };
        for t in v.iter() { if t.ident() { idents.insert(t.s.clone()); } }
        match it {
            Item::Func(v) => {
                if let Some(p) = v.iter().position(|t| t.is("(")) { if p > 0 && v[p - 1].ident() { ctx.user_fns.insert(v[p - 1].s.clone()); } }
            }
            Item::Struct(v) => { if v.len() > 1 && v[1].ident() { ctx.structs.insert(v[1].s.clone()); } }
            Item::Decl(v) => {
                if v[0].s == "uniform" {
                    if let Some((ty, _, ds)) = parse_decl(&v[1..]) {
                        if ty[0].s == "sampler2D" { for d in ds { ctx.samplers.push(d.name); } }
                    }
                }
            }
            _ => {}
        }
    }
    for r in RESERVED { if idents.contains(*r) { ctx.renames.insert(r.to_string(), format!("_vj_{}", r)); } }
    ctx.tex_args = (0..ctx.samplers.len()).map(|k| format!("_t{}", k)).collect::<Vec<_>>().join(", ");
    let tex_params = (0..ctx.samplers.len()).map(|k| format!("texture2d<float> _t{}", k)).collect::<Vec<_>>().join(", ");

    // ---- second pass: emit
    let mut body = String::new();
    let mut init = String::new();
    let mut uniforms: Vec<UniformSlot> = vec![UniformSlot { name: "_vj_size".into(), ty: "vec2".into(), count: 1, offset: 0 }];
    let mut floats = 2usize;
    let mut late: HashSet<String> = HashSet::new(); // names only valid after _vj_init (uniforms, inputs, late globals)
    let mut out_name = String::from("isf_out");
    let mut inputs: Vec<(String, String)> = vec![];
    let mut has_main = false;

    let ty_str = |ty: &[Tok], ctx: &Ctx| -> String { ty.iter().map(|t| ctx.name(&t.s)).collect::<Vec<_>>().join("") };
    let dims_str = |d: &[Tok], ctx: &Ctx| -> String { join(&ctx.rewrite(d)).replace(' ', "") };

    for it in &items {
        match it {
            Item::Directive(t) => { body.push_str(&line_directive(t.line)); body.push_str(&t.s); body.push('\n'); }
            Item::Struct(v) => {
                body.push_str(&line_directive(v[0].line));
                let r = ctx.rewrite(v);
                body.push_str(&join_layout(&r));
                body.push_str(";\n");
            }
            Item::Decl(v) => {
                let first = v[0].s.as_str();
                if first == "precision" { continue; }
                if first == "uniform" {
                    let (ty, _, ds) = parse_decl(&v[1..]).ok_or_else(|| format!("{}: can't read this uniform", v[0].line))?;
                    let t = ty[0].s.clone();
                    if t == "sampler2D" { continue; }
                    for d in ds {
                        let count = if d.dims.is_empty() { 1 } else { d.dims.iter().find(|x| x.k == K::Num).and_then(|x| x.s.trim_end_matches(|c| c == 'u' || c == 'U').parse().ok()).unwrap_or(1) };
                        body.push_str(&line_directive(d.line));
                        let _ = writeln!(body, "{} {}{};", ctx.name(&t), ctx.name(&d.name), if d.dims.is_empty() { String::new() } else { format!("[{}]", count) });
                        uniforms.push(UniformSlot { name: d.name.clone(), ty: t.clone(), count, offset: floats });
                        floats += type_floats(&t) * count;
                        late.insert(d.name);
                    }
                    continue;
                }
                // in / out / layout(...) out
                let mut j = 0;
                let mut io: Option<&str> = None;
                if first == "layout" { while j < v.len() && !v[j].is(")") { j += 1; } j += 1; }
                while j < v.len() && v[j].ident() && (QUALIFIERS.contains(&v[j].s.as_str()) || ["in", "out", "varying", "attribute"].contains(&v[j].s.as_str())) {
                    if ["in", "varying", "attribute"].contains(&v[j].s.as_str()) { io = Some("in"); }
                    if v[j].s == "out" { io = Some("out"); }
                    j += 1;
                }
                if let Some(kind) = io {
                    let (ty, _, ds) = parse_decl(&v[j..]).ok_or_else(|| format!("{}: can't read this declaration", v[0].line))?;
                    for d in ds {
                        let _ = writeln!(body, "{} {};", ty_str(&ty, &ctx), ctx.name(&d.name));
                        if kind == "out" { out_name = ctx.name(&d.name); } else { inputs.push((ctx.name(&d.name), ty[0].s.clone())); late.insert(d.name); }
                    }
                    continue;
                }
                // prototype: type name ( … )
                let k0 = v.iter().position(|t| !(t.ident() && QUALIFIERS.contains(&t.s.as_str()))).unwrap_or(0);
                if v.len() > k0 + 2 && v[k0].ident() && v[k0 + 1].ident() && v[k0 + 2].is("(") && v.last().map(|t| t.is(")")).unwrap_or(false) { continue; }
                // global variables
                let (mut ty, is_const, mut ds) = parse_decl(v).ok_or_else(|| format!("{}: can't read this declaration", v[0].line))?;
                if ty.len() > 1 { let extra: Vec<Tok> = ty.drain(1..).collect(); for d in ds.iter_mut() { let mut e = extra.clone(); e.extend(d.dims.drain(..)); d.dims = e; } }
                for d in ds {
                    let tys = ty_str(&ty, &ctx);
                    let nm = ctx.name(&d.name);
                    let dims = dims_str(&d.dims, &ctx);
                    body.push_str(&line_directive(d.line));
                    match &d.init {
                        None => { let _ = writeln!(body, "{} {}{};", tys, nm, dims); }
                        Some(iv) => {
                            let int_lit = iv.len() == 1 && iv[0].k == K::Num && !iv[0].s.contains('.') && !iv[0].s.contains('e');
                            let neg_int = iv.len() == 2 && iv[0].is("-") && iv[1].k == K::Num && !iv[1].s.contains('.');
                            if is_const && ty[0].s == "int" && dims.is_empty() && (int_lit || neg_int) {
                                let _ = writeln!(body, "enum : int {{ {} = {} }};", nm, join(iv).replace(' ', ""));
                                continue;
                            }
                            let r = ctx.rewrite(iv);
                            let uses_late = iv.iter().any(|t| t.ident() && (late.contains(&t.s) || ctx.user_fns.contains(&t.s) || t.s == "gl_FragCoord"));
                            if uses_late && dims.is_empty() {
                                let _ = writeln!(body, "{} {};", tys, nm);
                                init.push_str(&line_directive(d.line));
                                let _ = writeln!(init, "{} = {};", nm, join(&r));
                                late.insert(d.name.clone());
                            } else {
                                let _ = writeln!(body, "{} {}{} = {};", tys, nm, dims, join(&r));
                            }
                        }
                    }
                }
            }
            Item::Func(v) => {
                let open = v.iter().position(|t| t.is("(")).ok_or("function without (")?;
                let brace = v.iter().position(|t| t.is("{")).ok_or("function without {")?;
                let name = v[open - 1].s.clone();
                if name == "main" { has_main = true; }
                // return type (drop precision qualifiers)
                let ret: Vec<String> = v[..open - 1].iter().filter(|t| !QUALIFIERS.contains(&t.s.as_str()) || t.s == "const").map(|t| ctx.name(&t.s)).collect();
                // parameters
                let close = (open..brace).rev().find(|&k| v[k].is(")")).ok_or("function without )")?;
                let mut params: Vec<String> = Vec::new();
                for p in split_commas(&v[open + 1..close]) {
                    if p.is_empty() || (p.len() == 1 && p[0].s == "void") { continue; }
                    let mut q = 0;
                    let mut by_ref = false;
                    let mut konst = false;
                    while q < p.len() && p[q].ident() && (QUALIFIERS.contains(&p[q].s.as_str()) || ["in", "out", "inout"].contains(&p[q].s.as_str())) {
                        if p[q].s == "out" || p[q].s == "inout" { by_ref = true; }
                        if p[q].s == "const" { konst = true; }
                        q += 1;
                    }
                    if q >= p.len() { return Err(format!("{}: bad parameter", p[0].line)); }
                    let ty = ctx.name(&p[q].s);
                    let rest = join(&ctx.rewrite(&p[q + 1..]));
                    if by_ref {
                        if rest.contains('[') { params.push(format!("thread {} (&{})", ty, rest.replacen('[', ")[", 1).replace("(&", "(&"))); }
                        else { params.push(format!("thread {}& {}", ty, rest)); }
                    } else { params.push(format!("{}{} {}", if konst { "const " } else { "" }, ty, rest)); }
                }
                if !tex_params.is_empty() { params.push(tex_params.clone()); }
                let fname = if name == "main" { "vj_main".to_string() } else { ctx.name(&name) };
                body.push_str(&line_directive(v[0].line));
                let _ = write!(body, "{} {}({}) ", ret.join(" "), fname, params.join(", "));
                let b = ctx.rewrite(&v[brace..]);
                body.push_str(&join_layout(&b));
                body.push('\n');
            }
        }
    }
    if !has_main { return Err("the shader has no main()".into()); }

    // ---- assemble
    let mut msl = String::new();
    msl.push_str(MSL_PRELUDE);
    msl.push_str("struct VJShader {\nfloat4 gl_FragCoord;\n");
    msl.push_str(&body);
    let _ = writeln!(msl, "\nvoid _vj_init({}) {{{}\n}}\n}};\n", tex_params, init);
    // fragment entry point
    let tex_decl: String = (0..ctx.samplers.len()).map(|k| format!(", texture2d<float> _t{} [[texture({})]]", k, k)).collect();
    // The prelude's `#define texture glsl_texture` would turn the [[texture(k)]] binding attributes below into
    // [[glsl_texture(k)]], which Metal ignores (dropping the explicit bindings). The entry point never calls texture().
    let _ = writeln!(msl, "#undef texture\n#line 100000\nfragment float4 vj_code(VJVOut in [[stage_in]], constant float* U [[buffer(0)]]{}) {{\n    VJShader vjS;", tex_decl);
    let _ = writeln!(msl, "    vjS.gl_FragCoord = float4(in.pos.x, U[1] - in.pos.y, in.pos.z, 1.0);");
    for u in uniforms.iter().skip(1) {
        let nm = ctx.name(&u.name);
        let n = type_floats(&u.ty);
        let val = |o: usize| -> String {
            match u.ty.as_str() {
                "float" => format!("U[{}]", o),
                "int" => format!("int(U[{}])", o),
                "uint" => format!("uint(U[{}])", o),
                "bool" => format!("(U[{}] != 0.0)", o),
                "vec2" | "vec3" | "vec4" => format!("float{}({})", n, (0..n).map(|c| format!("U[{}]", o + c)).collect::<Vec<_>>().join(", ")),
                "ivec2" | "ivec3" | "ivec4" => format!("int{}({})", n, (0..n).map(|c| format!("int(U[{}])", o + c)).collect::<Vec<_>>().join(", ")),
                "bvec2" | "bvec3" | "bvec4" => format!("bool{}({})", n, (0..n).map(|c| format!("U[{}] != 0.0", o + c)).collect::<Vec<_>>().join(", ")),
                "mat2" | "mat2x2" => format!("float2x2(float2(U[{0}], U[{1}]), float2(U[{2}], U[{3}]))", o, o + 1, o + 2, o + 3),
                "mat3" | "mat3x3" => format!("float3x3(float3(U[{}], U[{}], U[{}]), float3(U[{}], U[{}], U[{}]), float3(U[{}], U[{}], U[{}]))", o, o + 1, o + 2, o + 3, o + 4, o + 5, o + 6, o + 7, o + 8),
                _ => format!("float4x4(float4(U[{}], U[{}], U[{}], U[{}]), float4(U[{}], U[{}], U[{}], U[{}]), float4(U[{}], U[{}], U[{}], U[{}]), float4(U[{}], U[{}], U[{}], U[{}]))", o, o + 1, o + 2, o + 3, o + 4, o + 5, o + 6, o + 7, o + 8, o + 9, o + 10, o + 11, o + 12, o + 13, o + 14, o + 15),
            }
        };
        if u.count == 1 { let _ = writeln!(msl, "    vjS.{} = {};", nm, val(u.offset)); }
        else { for k in 0..u.count { let _ = writeln!(msl, "    vjS.{}[{}] = {};", nm, k, val(u.offset + k * n)); } }
    }
    for (nm, ty) in &inputs {
        if ty == "vec2" { let _ = writeln!(msl, "    vjS.{} = in.uv;", nm); }
    }
    let _ = writeln!(msl, "    vjS._vj_init({});\n    vjS.vj_main({});\n    return vjS.{};\n}}", ctx.tex_args, ctx.tex_args, out_name);
    Ok(Translation { msl, uniforms, textures: ctx.samplers.clone(), floats })
}

/// Text form used across the C ABI: "MSL\n//@@VJ-LAYOUT\nname ty count offset\n…\n//@@VJ-TEXTURES\nname\n…"
pub fn translate_to_text(src: &str, repeat: &[&str]) -> Result<String, String> {
    let t = translate(src, repeat)?;
    let mut s = t.msl;
    s.push_str("\n//@@VJ-LAYOUT\n");
    for u in &t.uniforms { let _ = writeln!(s, "{} {} {} {}", u.name, u.ty, u.count, u.offset); }
    s.push_str("//@@VJ-TEXTURES\n");
    for n in &t.textures { let _ = writeln!(s, "{}", n); }
    let _ = writeln!(s, "//@@VJ-FLOATS {}", t.floats);
    Ok(s)
}

pub const MSL_PRELUDE: &str = r#"// Generated by Vektur VJ (GLSL → Metal). Do not edit: edit the GLSL in Code Lab instead.
#include <metal_stdlib>
using namespace metal;
struct VJVOut { float4 pos [[position]]; float2 uv; };
constexpr sampler glsl_smp(address::clamp_to_edge, filter::linear);
constexpr sampler glsl_smp_rep(address::repeat, filter::linear);
// GLSL textures use a bottom-left origin; Vektur VJ's Metal textures are top-left.
inline float4 glsl_texture(texture2d<float> t, float2 uv) { return t.sample(glsl_smp, float2(uv.x, 1.0 - uv.y)); }
inline float4 glsl_texture(texture2d<float> t, float2 uv, float b) { return t.sample(glsl_smp, float2(uv.x, 1.0 - uv.y), bias(b)); }
inline float4 glsl_texture_rep(texture2d<float> t, float2 uv) { return t.sample(glsl_smp_rep, float2(uv.x, 1.0 - uv.y)); }
inline float4 glsl_texture_rep(texture2d<float> t, float2 uv, float b) { return t.sample(glsl_smp_rep, float2(uv.x, 1.0 - uv.y), bias(b)); }
inline float4 glsl_textureLod(texture2d<float> t, float2 uv, float l) { return t.sample(glsl_smp, float2(uv.x, 1.0 - uv.y), level(l)); }
inline float4 glsl_textureLod_rep(texture2d<float> t, float2 uv, float l) { return t.sample(glsl_smp_rep, float2(uv.x, 1.0 - uv.y), level(l)); }
inline float4 glsl_texelFetch(texture2d<float> t, int2 p, int l) {
    int w = int(t.get_width()), h = int(t.get_height());
    return t.read(uint2(uint(clamp(p.x, 0, w - 1)), uint(clamp(h - 1 - p.y, 0, h - 1))));
}
inline int2 glsl_textureSize(texture2d<float> t, int l) { return int2(int(t.get_width()), int(t.get_height())); }
// GLSL maths that differs from MSL
#define GLSL_V(T) inline T glsl_mod(T x, T y) { return x - y * floor(x / y); } \
    inline T glsl_atan(T y, T x) { return atan2(y, x); } inline T glsl_atan(T x) { return atan(x); } \
    inline T glsl_mix(T a, T b, T t) { return mix(a, b, t); } inline T glsl_clamp(T x, T a, T b) { return clamp(x, a, b); } \
    inline T glsl_min(T a, T b) { return min(a, b); } inline T glsl_max(T a, T b) { return max(a, b); } \
    inline T glsl_step(T e, T x) { return step(e, x); } inline T glsl_smoothstep(T a, T b, T x) { return smoothstep(a, b, x); } \
    inline T glsl_radians(T d) { return d * 0.017453292519943295; } inline T glsl_degrees(T r) { return r * 57.29577951308232; }
GLSL_V(float) GLSL_V(float2) GLSL_V(float3) GLSL_V(float4)
#define GLSL_VS(T) inline T glsl_mod(T x, float y) { return x - y * floor(x / y); } \
    inline T glsl_mix(T a, T b, float t) { return mix(a, b, T(t)); } inline T glsl_clamp(T x, float a, float b) { return clamp(x, T(a), T(b)); } \
    inline T glsl_min(T a, float b) { return min(a, T(b)); } inline T glsl_max(T a, float b) { return max(a, T(b)); } \
    inline T glsl_step(float e, T x) { return step(T(e), x); } inline T glsl_smoothstep(float a, float b, T x) { return smoothstep(T(a), T(b), x); } \
    inline T glsl_mix(T a, T b, bool s) { return s ? b : a; }
GLSL_VS(float2) GLSL_VS(float3) GLSL_VS(float4)
inline float glsl_mix(float a, float b, bool s) { return s ? b : a; }
#define GLSL_I(T) inline T glsl_min(T a, T b) { return min(a, b); } inline T glsl_max(T a, T b) { return max(a, b); } \
    inline T glsl_clamp(T x, T a, T b) { return clamp(x, a, b); }
GLSL_I(int) GLSL_I(int2) GLSL_I(int3) GLSL_I(int4) GLSL_I(uint)
#define GLSL_IS(T) inline T glsl_min(T a, int b) { return min(a, T(b)); } inline T glsl_max(T a, int b) { return max(a, T(b)); } \
    inline T glsl_clamp(T x, int a, int b) { return clamp(x, T(a), T(b)); }
GLSL_IS(int2) GLSL_IS(int3) GLSL_IS(int4)
inline int glsl_mod(int a, int b) { return a % b; }
inline float2x2 glsl_inverse(float2x2 m) { float d = m[0][0] * m[1][1] - m[1][0] * m[0][1]; return float2x2(float2(m[1][1], -m[0][1]), float2(-m[1][0], m[0][0])) * (1.0 / d); }
inline float3x3 glsl_inverse(float3x3 m) {
    float3 a = m[0], b = m[1], c = m[2];
    float3 r0 = cross(b, c), r1 = cross(c, a), r2 = cross(a, b);
    float d = dot(a, r0);
    return transpose(float3x3(r0, r1, r2)) * (1.0 / d);
}
inline float4x4 glsl_inverse(float4x4 m) {
    float a00 = m[0][0], a01 = m[0][1], a02 = m[0][2], a03 = m[0][3], a10 = m[1][0], a11 = m[1][1], a12 = m[1][2], a13 = m[1][3];
    float a20 = m[2][0], a21 = m[2][1], a22 = m[2][2], a23 = m[2][3], a30 = m[3][0], a31 = m[3][1], a32 = m[3][2], a33 = m[3][3];
    float b00 = a00 * a11 - a01 * a10, b01 = a00 * a12 - a02 * a10, b02 = a00 * a13 - a03 * a10, b03 = a01 * a12 - a02 * a11;
    float b04 = a01 * a13 - a03 * a11, b05 = a02 * a13 - a03 * a12, b06 = a20 * a31 - a21 * a30, b07 = a20 * a32 - a22 * a30;
    float b08 = a20 * a33 - a23 * a30, b09 = a21 * a32 - a22 * a31, b10 = a21 * a33 - a23 * a31, b11 = a22 * a33 - a23 * a32;
    float d = 1.0 / (b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06);
    return float4x4(
        float4(a11 * b11 - a12 * b10 + a13 * b09, a02 * b10 - a01 * b11 - a03 * b09, a31 * b05 - a32 * b04 + a33 * b03, a22 * b04 - a21 * b05 - a23 * b03) * d,
        float4(a12 * b08 - a10 * b11 - a13 * b07, a00 * b11 - a02 * b08 + a03 * b07, a32 * b02 - a30 * b05 - a33 * b01, a20 * b05 - a22 * b02 + a23 * b01) * d,
        float4(a10 * b10 - a11 * b08 + a13 * b06, a01 * b08 - a00 * b10 - a03 * b06, a30 * b04 - a31 * b02 + a33 * b00, a21 * b02 - a20 * b04 - a23 * b00) * d,
        float4(a11 * b07 - a10 * b09 - a12 * b06, a00 * b09 - a01 * b07 + a02 * b06, a31 * b01 - a30 * b03 - a32 * b00, a20 * b03 - a21 * b01 + a22 * b00) * d);
}
template <typename T, typename U> inline auto glsl_lessThan(T a, U b) { return a < b; }
template <typename T, typename U> inline auto glsl_lessThanEqual(T a, U b) { return a <= b; }
template <typename T, typename U> inline auto glsl_greaterThan(T a, U b) { return a > b; }
template <typename T, typename U> inline auto glsl_greaterThanEqual(T a, U b) { return a >= b; }
template <typename T, typename U> inline auto glsl_equal(T a, U b) { return a == b; }
template <typename T, typename U> inline auto glsl_notEqual(T a, U b) { return a != b; }
template <typename T> inline T _vj_not(T a) { return !a; }
inline float2x2 glsl_matrixCompMult(float2x2 a, float2x2 b) { return float2x2(a[0] * b[0], a[1] * b[1]); }
inline float3x3 glsl_matrixCompMult(float3x3 a, float3x3 b) { return float3x3(a[0] * b[0], a[1] * b[1], a[2] * b[2]); }
inline float4x4 glsl_matrixCompMult(float4x4 a, float4x4 b) { return float4x4(a[0] * b[0], a[1] * b[1], a[2] * b[2], a[3] * b[3]); }
#define vec2 float2
#define vec3 float3
#define vec4 float4
#define ivec2 int2
#define ivec3 int3
#define ivec4 int4
#define uvec2 uint2
#define uvec3 uint3
#define uvec4 uint4
#define bvec2 bool2
#define bvec3 bool3
#define bvec4 bool4
#define mat2 float2x2
#define mat3 float3x3
#define mat4 float4x4
#define mat2x2 float2x2
#define mat3x3 float3x3
#define mat4x4 float4x4
#define sampler2D texture2d<float>
#define highp
#define mediump
#define lowp
#define GL_ES 1
#define texture glsl_texture
#define textureLod glsl_textureLod
#define texelFetch glsl_texelFetch
#define textureSize glsl_textureSize
#define mod glsl_mod
#define atan glsl_atan
#define mix glsl_mix
#define clamp glsl_clamp
#define min glsl_min
#define max glsl_max
#define step glsl_step
#define smoothstep glsl_smoothstep
#define radians glsl_radians
#define degrees glsl_degrees
#define inverse glsl_inverse
#define lessThan glsl_lessThan
#define lessThanEqual glsl_lessThanEqual
#define greaterThan glsl_greaterThan
#define greaterThanEqual glsl_greaterThanEqual
#define equal glsl_equal
#define notEqual glsl_notEqual
#define matrixCompMult glsl_matrixCompMult
#define inversesqrt rsqrt
#define dFdx dfdx
#define dFdy dfdy
#define roundEven rint
#define discard discard_fragment()
"#;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn basic_shadertoy_shape() {
        let src = "#version 300 es\nprecision highp float;\nin vec2 vUv;\nout vec4 isf_out;\nuniform vec3 iResolution;\nuniform float iTime;\nuniform sampler2D iChannel0;\nuniform vec3 iChannelResolution[4];\n#line 1\nconst float PI = 3.14159;\nconst int N = 4;\nfloat g = 0.;\nfloat t0 = iTime * 2.;\nstruct Ray { vec3 o; vec3 d; };\nfloat f(float x);\nvec4 tap(vec2 uv) { return texture(iChannel0, uv); }\nvoid mainImage(out vec4 c, in vec2 p) { Ray r = Ray(vec3(0.), vec3(1.)); float a[N]; float b[3] = float[3](1., 2., 3.); c = tap(p / iResolution.xy) * f(PI) + vec4(b[1] + r.d.x + t0); }\nfloat f(float x) { return mod(x, 2.); }\nvoid main(){ vec4 c=vec4(0.); mainImage(c, gl_FragCoord.xy); isf_out=c; }\n";
        let t = translate(src, &[]).unwrap();
        assert_eq!(t.textures, vec!["iChannel0"]);
        assert!(t.msl.contains("enum : int { N = 4 };"), "{}", t.msl);
        assert!(t.msl.contains("float PI = 3.14159;"));
        assert!(t.msl.contains("t0 = iTime * 2.;"));
        assert!(t.msl.contains("Ray{vec3(0.), vec3(1.)}") || t.msl.contains("Ray{ vec3(0.), vec3(1.)}") || t.msl.contains("Ray{vec3"));
        assert!(t.msl.contains("float b[3] = {1., 2., 3.}") || t.msl.contains("{1., 2., 3.}"));
        assert!(t.msl.contains("thread vec4& c"));
        assert!(t.msl.contains("tap(p / iResolution.xy, _t0)"));
        assert!(t.msl.contains("void vj_main(texture2d<float> _t0)"));
        let names: Vec<_> = t.uniforms.iter().map(|u| (u.name.as_str(), u.offset)).collect();
        assert_eq!(names, vec![("_vj_size", 0), ("iResolution", 2), ("iTime", 5), ("iChannelResolution", 6)]);
        assert_eq!(t.floats, 18);
    }

    #[test]
    fn reserved_names_and_line_numbers() {
        let src = "out vec4 o2;\n#line 1\nfloat half = 0.5;\nvoid main() {\n  float sample = half;\n  o2 = vec4(sample);\n}\n";
        let t = translate(src, &[]).unwrap();
        assert!(t.msl.contains("float _vj_half = 0.5;"));
        assert!(t.msl.contains("float _vj_sample = _vj_half;"));
        assert!(t.msl.contains("#line 2\nvoid  vj_main()") || t.msl.contains("#line 2\nvoid vj_main()"), "{}", t.msl);
        assert!(t.msl.contains("return vjS.o2;"));
    }

    #[test]
    fn repeat_channels_and_errors() {
        let src = "out vec4 isf_out;\nuniform sampler2D iChannel3;\nvoid main(){ isf_out = texture(iChannel3, vec2(0.)); }\n";
        let t = translate(src, &["iChannel3"]).unwrap();
        assert!(t.msl.contains("glsl_texture_rep(_t0, vec2(0.))"));
        assert!(t.msl.contains("#undef texture\n#line 100000\nfragment"), "texture bindings must survive the prelude macro");
        assert!(t.msl.contains("[[texture(0)]]"));
        let t = translate("out vec4 o;\nmat2 r(float a){ return mat2(cos(a), sin(a), -sin(a), cos(a)); }\nvoid main(){ vec3 rd = vec3(1.); float q[2]; rd.xy *= r(0.5); rd.xz /= 2.; q[0] = 1.; o = vec4(rd, q[0]); }\n", &[]).unwrap();
        assert!(t.msl.contains("rd.xy = rd.xy * ( r(0.5))") || t.msl.contains("rd.xy = rd.xy * (r(0.5))"), "{}", t.msl);
        assert!(t.msl.contains("rd.xz = rd.xz / ("), "{}", t.msl);
        assert!(translate("void main() { float x = 1.;", &[]).is_err());
        assert!(translate("float x = 1.;", &[]).is_err());
    }
}
