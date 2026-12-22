//! Make `memory.x` visible to the linker.
//!
//! cortex-m-rt's `link.x` does `INCLUDE memory.x`; the linker only finds it
//! if its directory is on the search path. Copying it to OUT_DIR (instead
//! of pointing at the crate root) is the pattern used by the cortex-m and
//! embassy templates, and it lets cargo rebuild when the file changes.

use std::{env, fs, path::PathBuf};

fn main() {
    let out = PathBuf::from(env::var_os("OUT_DIR").expect("cargo sets OUT_DIR"));
    fs::copy("memory.x", out.join("memory.x")).expect("memory.x is readable");
    println!("cargo:rustc-link-search={}", out.display());
    println!("cargo:rerun-if-changed=memory.x");
    println!("cargo:rerun-if-changed=build.rs");
}
