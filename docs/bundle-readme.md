# DTL laser driver firmware toolchain

Self-contained toolchain for the firmware of the DTL laser driver board
(RP2040, Rust target `thumbv6m-none-eabi`). It needs no rustup and no network access once
extracted. Exact versions and checksums: `MANIFEST.json`.

## Activate

| Shell              | Command                              |
|--------------------|--------------------------------------|
| bash / zsh         | `. /path/to/this/directory/env.sh`   |
| PowerShell         | `. C:\path\to\this\directory\env.ps1` |
| cmd.exe            | `call C:\path\to\this\directory\env.cmd` |

The script puts `rust/bin` and `tools/bin` first in `PATH`.

## Contents

- `rust/`: Rust compiler and Cargo, with rustfmt, clippy, llvm-tools,
  rust-src and the `thumbv6m-none-eabi` standard library.
- `tools/bin/`: flip-link, probe-rs, cargo-flash, cargo-embed,
  cargo-binutils (`cargo objcopy`, `cargo size`, `rust-*`) and elf2uf2-rs.
- `licenses/`: licence texts of the shipped tools.

## Host requirements

The toolchain links build scripts and proc-macros with the host's system
linker: Xcode Command Line Tools on macOS, `gcc` (or `cc`) on Linux, and
Build Tools for Visual Studio ("Desktop development with C++") on Windows.

## Check the files

    sha256sum -c SHA256SUMS          # Linux, Git Bash
    shasum -a 256 -c SHA256SUMS      # macOS

Full documentation:
https://github.com/sctg-development/dtl-laser-driver-toolchain
