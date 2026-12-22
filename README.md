# DTL laser driver firmware toolchain

Pinned, attested and self-contained toolchain for the firmware of the
**DTL laser driver**, the laser and TEC driver board of
[rust-photoacoustic](https://github.com/sctg-development/rust-photoacoustic),
built around an RP2040 (two Arm Cortex-M0+, Rust target `thumbv6m-none-eabi`).
The firmware is written in Rust (embassy-rp).

The point of this repository is that every developer, every CI job and every
maintenance laptop builds and flashes the firmware with **exactly the same
compiler and tools**, downloaded as one archive that:

- works offline once extracted, from any directory, without rustup;
- lists the version, origin and sha256 of every component (`MANIFEST.json`)
  and of every file (`SHA256SUMS`);
- carries a signed SLSA build-provenance attestation that ties it to the
  GitHub Actions run and the commit of this repository that produced it.

## Contents

| Component | Version | Why it is in the bundle |
|-----------|---------|-------------------------|
| Rust (rustc, cargo, std) | 1.100.1 | Latest stable when pinned. Host std + `thumbv6m-none-eabi` std |
| rustfmt, clippy | with Rust | Formatting and lints in the developer loop and in firmware CI |
| llvm-tools | with Rust | Back-end of cargo-binutils (objcopy, size, nm, objdump) |
| rust-src | with Rust | Lets rust-analyzer index `core`; enables `-Zbuild-std` if ever needed |
| [flip-link](https://github.com/knurling-rs/flip-link) | 0.1.12 | Stack overflow protection; the linker used by the embassy templates |
| [probe-rs-tools](https://probe.rs) | 0.32.0 | `probe-rs`, `cargo flash`, `cargo embed`: SWD flashing, debugging, RTT/defmt |
| [cargo-binutils](https://github.com/rust-embedded/cargo-binutils) | 0.4.0 | `cargo objcopy` (.bin/.hex images), `cargo size` (flash/RAM budget) |
| [elf2uf2-rs](https://github.com/JoNil/elf2uf2-rs) | 2.2.0 | Makes the `.uf2` file copied on the board when it shows up as a USB disk, without an SWD probe |

All pins live in [`toolchain/versions.env`](toolchain/versions.env). The
cargo tools are compiled from their crates.io sources by the pinned compiler
with `cargo install --locked`.

Deliberately **not** included: rustup (see [docs/bundle-layout.md](docs/bundle-layout.md)),
rust-analyzer (use your editor's), the firmware's crate dependencies (use
`cargo vendor` in the firmware repository for fully offline builds),
defmt-print (probe-rs decodes defmt itself), OpenOCD/GDB.

## Supported hosts

| Host | Rust triple | CI runner | Archive |
|------|-------------|-----------|---------|
| macOS Intel | `x86_64-apple-darwin` | `macos-15-intel` | `.tar.xz` |
| macOS Apple silicon | `aarch64-apple-darwin` | `macos-latest` | `.tar.xz` |
| Windows x64 | `x86_64-pc-windows-msvc` | `windows-latest` | `.zip` |
| Linux x64 (Ubuntu 26.04 LTS) | `x86_64-unknown-linux-gnu` | `ubuntu-26.04` | `.tar.xz` |
| Linux arm64 (Ubuntu 26.04 LTS) | `aarch64-unknown-linux-gnu` | `ubuntu-26.04-arm` | `.tar.xz` |
| Docker linux/amd64 + linux/arm64 | (Linux triples above) | `ubuntu-26.04`, `ubuntu-26.04-arm` | `sctg/dtl-laser-driver-toolchain` |

Archive names: `dtl-laser-driver-toolchain-<version>-<triple>.{tar.xz,zip}`,
each with a `.sha256` file; the release also has a combined `SHA256SUMS`.

Host prerequisites: the system linker used by cargo for build scripts and
proc-macros. Xcode Command Line Tools (macOS), `gcc` or `cc` (Linux), Build
Tools for Visual Studio with "Desktop development with C++" (Windows). No
libusb or libudev is needed: probe-rs 0.32 talks to USB in pure Rust.

## Install

Download the archive for your host from the
[releases](https://github.com/sctg-development/dtl-laser-driver-toolchain/releases),
verify it (next section), extract it anywhere, then activate it in your shell.

```sh
# macOS / Linux
V=0.1.0
T=aarch64-apple-darwin        # see the table above
gh release download "v$V" -R sctg-development/dtl-laser-driver-toolchain \
  -p "dtl-laser-driver-toolchain-$V-$T.tar.xz*"
mkdir -p ~/opt && tar -xJf "dtl-laser-driver-toolchain-$V-$T.tar.xz" -C ~/opt
. ~/opt/dtl-laser-driver-toolchain-$V-$T/env.sh
rustc -vV && probe-rs --version && elf2uf2-rs --help | head -1
```

```powershell
# Windows (PowerShell), after extracting the zip to C:\tools
. C:\tools\dtl-laser-driver-toolchain-0.1.0-x86_64-pc-windows-msvc\env.ps1
# cmd.exe: call C:\tools\...\env.cmd
```

macOS: the binaries are not notarised. After a *browser* download, run
`xattr -dr com.apple.quarantine <extracted dir>` (downloads made with `gh` or
`curl` are not quarantined). Linux: install the
[probe-rs udev rules](https://probe.rs/docs/getting-started/probe-setup/) to
use a probe without root.

## Verify

```sh
# 1. Provenance: the archive was built by this repository's CI.
gh attestation verify dtl-laser-driver-toolchain-0.1.0-aarch64-apple-darwin.tar.xz \
  --repo sctg-development/dtl-laser-driver-toolchain

# 2. Integrity of the download (Linux: sha256sum, macOS: shasum -a 256).
sha256sum -c dtl-laser-driver-toolchain-0.1.0-aarch64-apple-darwin.tar.xz.sha256

# 3. Integrity of every extracted file.
cd ~/opt/dtl-laser-driver-toolchain-0.1.0-aarch64-apple-darwin && sha256sum -c --quiet SHA256SUMS

# Docker image (multi-platform manifest digest).
gh attestation verify oci://index.docker.io/sctg/dtl-laser-driver-toolchain:0.1.0 \
  --repo sctg-development/dtl-laser-driver-toolchain
```

Add `--signer-workflow sctg-development/dtl-laser-driver-toolchain/.github/workflows/ci.yml`
to `gh attestation verify` to also pin the workflow file that signed it.

## Use in the firmware repository

```toml
# .cargo/config.toml
[build]
target = "thumbv6m-none-eabi"

[target.thumbv6m-none-eabi]
linker = "flip-link"
runner = "probe-rs run --chip RP2040"
rustflags = ["-C", "link-arg=-Tlink.x", "-C", "link-arg=-Tdefmt.x"]
```

Copy [`smoke-test/rust-toolchain.toml`](smoke-test/rust-toolchain.toml) too,
so that developers who use rustup instead of the bundle get the same
compiler. [`smoke-test/`](smoke-test) is a minimal, working example of the
layout (`memory.x`, `build.rs`, `.cargo/config.toml`).

Flashing without a probe: hold the BOOTSEL button during a reset, the board
shows up as a USB disk, then copy the program on it:

```sh
elf2uf2-rs target/thumbv6m-none-eabi/release/firmware firmware.uf2
```

## Docker

```sh
docker run --rm -v "$PWD":/work sctg/dtl-laser-driver-toolchain:0.1.0 \
  cargo build --release
```

Tags: `X.Y.Z` (one per release) and `latest`. The image is Ubuntu 26.04 with
the bundle in `/opt/dtl-laser-driver-toolchain`, already on
`PATH`, plus gcc for build scripts. To flash from a Linux container, pass the
USB bus: `--device /dev/bus/usb` (probe).
Docker Desktop on macOS/Windows cannot pass USB devices: flash from the host.

## Versioning

The bundle follows [Semantic Versioning](https://semver.org), independently
of the Rust version (which `MANIFEST.json` records):

- **MAJOR**: a change that can break a firmware build (Rust edition or
  behaviour change requiring code changes, a tool removed or renamed, layout
  of the bundle changed);
- **MINOR**: a component upgraded or added (new Rust stable, new probe-rs, ...);
- **PATCH**: packaging or CI fixes with identical component versions.

CI builds of non-tag commits are versioned `X.Y.Z-dev.<short sha>` and kept
as workflow artifacts only (they are attested too, except for pull requests).

## How to release

1. Bump the pins in `toolchain/versions.env` (and the `channel` of
   `smoke-test/rust-toolchain.toml` for a new Rust), update `VERSION` and add
   a `## [X.Y.Z] - YYYY-MM-DD` section to `CHANGELOG.md`.
2. Commit, push to `main` and wait for the CI to be green on the five hosts.
3. Tag and push:
   ```sh
   git tag -a vX.Y.Z -m "DTL laser driver toolchain X.Y.Z"
   git push origin vX.Y.Z
   ```
4. The tag pipeline rebuilds and smoke-tests every host, attests every
   archive, creates the GitHub release (notes taken from `CHANGELOG.md`),
   then builds, pushes and attests the Docker image (`X.Y.Z` and `latest`).
   It refuses to run if the tag, `VERSION` and `CHANGELOG.md` disagree.

Requirements: the organisation secrets `DOCKER_USERNAME` and `DOCKER_PAT`
(Docker Hub token with read/write access to `sctg/dtl-laser-driver-toolchain`)
must be available to this repository.

## Build locally

```sh
scripts/build-toolchain.sh --prefix "$PWD/bundle" --work "$PWD/work"
scripts/package.sh "$PWD/bundle" dist
scripts/smoke-test.sh "$PWD/bundle"
```

Prerequisites: a C compiler, curl and Python 3.11+ (and on Windows, Git Bash).
The build takes 15 to 40 minutes, mostly for probe-rs.

## CI actions (versions looked up on 2026-12-21)

Every action is pinned to a full commit SHA; Dependabot proposes updates.

| Action | Version | Commit |
|--------|---------|--------|
| actions/checkout | v7.0.1 | `3d3c42e5aac5ba805825da76410c181273ba90b1` |
| actions/upload-artifact | v7.0.2 | `cf430e030ddbb5b0abf93d22962f4752f3646cd9` |
| actions/download-artifact | v8.0.2 | `9000827ccba6bdab643e8b6fd33ac0654aef8333` |
| actions/attest-build-provenance | v4.2.2 | `4d101475d8b20a2381f78447822ac1eab6504dd8` |
| docker/login-action | v4.8.0 | `8aa5831fb8d48d8f76594c7ddde61ae58019f550` |
| sctg-development/build-multi-arch-docker-action (reusable workflow) | v2 | `23672aaf1d55a3e02da758eeac1cdd0a59f65da8` |

The GitHub release is created with the preinstalled `gh` CLI rather than a
third-party release action.

## Repository layout

| Path | Role |
|------|------|
| `toolchain/versions.env` | every pinned version and checksum |
| `scripts/build-toolchain.sh` | builds the bundle for the current host |
| `scripts/write_manifest.py` | writes `MANIFEST.json` and `SHA256SUMS` |
| `scripts/package.sh` | creates the archive and its `.sha256` |
| `scripts/smoke-test.sh` | tests an extracted bundle |
| `scripts/check-pins.sh` | fast consistency gate (pins, tag, VERSION, CHANGELOG) |
| `env/` | activation scripts copied into each bundle |
| `smoke-test/` | minimal RP2040 firmware used by the smoke test |
| `Dockerfile` | multi-platform image built from the same scripts |
| `.github/workflows/ci.yml` | build, test, attest, release, Docker |
| `docs/` | design notes ([index](docs/README.md)) |

## License

The scripts of this repository are under the [MIT licence](LICENSE). The
bundles redistribute Rust (MIT/Apache-2.0), flip-link, probe-rs and
cargo-binutils (MIT/Apache-2.0) and elf2uf2-rs (0BSD).
