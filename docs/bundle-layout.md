# Bundle layout and design decisions

## Layout

```
dtl-laser-driver-toolchain-<version>-<host>/
├── env.sh  env.ps1  env.cmd   activation scripts (PATH, DTL_TOOLCHAIN_*)
├── VERSION                    bundle version (X.Y.Z, or X.Y.Z-dev.<sha> for CI builds)
├── MANIFEST.json              versions, sources and sha256 of every component
├── SHA256SUMS                 sha256 of every file of the bundle (sha256sum -c format)
├── README.md                  end-user quick start (docs/bundle-readme.md)
├── rust/                      Rust toolchain = a complete rustc sysroot
│   ├── bin/                   rustc, cargo, rustdoc, rustfmt, cargo-fmt, clippy-driver, cargo-clippy
│   └── lib/rustlib/           host + thumbv6m-none-eabi std, llvm-tools, rust-src,
│                              multirust-channel-manifest.toml, components
├── tools/
│   ├── bin/                   flip-link, probe-rs, cargo-flash, cargo-embed,
│   │                          cargo-{objcopy,objdump,size,nm,strip,...}, rust-*, elf2uf2-rs
│   └── .crates2.json          cargo install ledger (read by the manifest writer)
└── licenses/                  licence texts of the shipped tools
```

## Why there is no rustup in the bundle

rustup is used at build time only, to download the pinned toolchain and verify
each component against the sha256 values of the channel manifest. The
toolchain directory is then moved to `rust/`. A rustc sysroot is located
relative to the `rustc` binary, so it works from any directory. Without
rustup:

- nothing can be auto-installed or updated behind the user's back (offline,
  reproducible);
- a `rust-toolchain.toml` in a firmware repository is ignored by the bundle
  (it still applies to developers who use rustup, which is why the smoke-test
  project carries one that `scripts/check-pins.sh` keeps in sync);
- `rustup target add` is not available: the bundle contains exactly the host
  standard library and `thumbv6m-none-eabi`.

## Why CARGO_HOME is not set

The activation scripts leave `CARGO_HOME` alone. The crate registry cache and
`cargo install` therefore keep using `~/.cargo`, and the bundle directory can
stay read-only and shared (for example in `/opt` or `C:\Program Files`).

## MANIFEST.json

| Key | Meaning |
|-----|---------|
| `version`, `host` | bundle version and Rust host triple |
| `build.git_commit`, `build.ci_run`, `build.date` | provenance of the build (the signed attestation is the authoritative version) |
| `rustup_init` | version and pinned sha256 of the installer used at build time |
| `rust.version`, `rust.channel_manifest_sha256` | rustc release and digest of the channel manifest rustup verified against |
| `rust.components[]` | each installed component: name, target, upstream URL, upstream sha256 |
| `tools[]` | each tool: version, source (crates.io), crate sha256, sha256 of every shipped binary |

## Host-specific notes

- **Windows**: the tools are linked with a static C runtime (no Visual C++
  Redistributable needed). cargo itself still needs the MSVC linker to link build
  scripts and proc-macros of the firmware's dependencies.
- **macOS**: binaries target macOS 11 or later (`MACOSX_DEPLOYMENT_TARGET`).
  They are not notarised: remove the quarantine attribute after a browser
  download (`xattr -dr com.apple.quarantine <dir>`).
- **Linux**: built on Ubuntu 26.04 LTS, therefore linked against its glibc;
  older distributions may refuse to run the tools. Use the Docker image there.
  probe-rs needs no libusb/libudev at run time, but USB access for non-root
  users requires the udev rules from https://probe.rs/docs/getting-started/probe-setup/.
