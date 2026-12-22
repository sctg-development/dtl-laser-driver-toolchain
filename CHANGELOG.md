# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/) (see "Versioning" in README.md).
The release workflow publishes the section whose heading matches the tag.

## [0.1.0] - 2026-12-22

### Added

- First toolchain bundle for the DTL laser driver board (RP2040,
  `thumbv6m-none-eabi`).
- Rust 1.100.1 with rustfmt, clippy, llvm-tools, rust-src and the
  `thumbv6m-none-eabi` standard library, without rustup.
- flip-link 0.1.12, probe-rs-tools 0.32.0 (probe-rs, cargo-flash,
  cargo-embed), cargo-binutils 0.4.0 and elf2uf2-rs 2.2.0, built from source
  with `--locked`.
- `MANIFEST.json` and `SHA256SUMS` in every bundle; activation scripts for
  bash/zsh, PowerShell and cmd.exe.
- CI on macOS Intel and Apple silicon, Windows x64, Ubuntu 26.04 x64 and
  arm64, with smoke tests of the extracted archives and build-provenance
  attestations.
- Multi-platform Docker image `sctg/dtl-laser-driver-toolchain`
  (linux/amd64, linux/arm64), attested.

[0.1.0]: https://github.com/sctg-development/dtl-laser-driver-toolchain/releases/tag/v0.1.0
