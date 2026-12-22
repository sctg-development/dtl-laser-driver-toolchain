#!/usr/bin/env bash
# Smoke-test an *extracted* toolchain bundle.
#
# Usage: scripts/smoke-test.sh BUNDLE_DIR
#
# CI runs this on the archive after extracting it to a different directory
# than the one it was built in: that is the cheapest proof that the bundle is
# relocatable and complete (nothing is silently picked up from the runner's
# own Rust installation, because the checks assert *which* binaries run).
#
# Network: the integrity, compiler and tool checks are offline. Only the
# firmware build (step 4) downloads three small crates (cortex-m-rt,
# panic-halt and rp2040-boot2, pinned by smoke-test/Cargo.lock) into a throw-away CARGO_HOME.

set -euo pipefail

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
load_versions

[ $# -eq 1 ] || die "usage: $0 BUNDLE_DIR"
BUNDLE="$(cd "$1" && pwd)"
HOST="$(detect_host)"
TMP="$(mktemp -d)"
# Clean the scratch directory whatever the outcome; the bundle is never
# modified by this script.
trap 'rm -rf "$TMP"' EXIT

# --- 1. Integrity ------------------------------------------------------------
# Every file of the bundle must match SHA256SUMS (written at build time).
log "verifying SHA256SUMS"
if command -v sha256sum >/dev/null 2>&1; then
  (cd "$BUNDLE" && sha256sum -c --quiet SHA256SUMS)
else
  (cd "$BUNDLE" && shasum -a 256 -c --quiet SHA256SUMS)
fi

# --- 2. Activation and compiler identity ----------------------------------------
# shellcheck source=../env/env.sh
. "$BUNDLE/env.sh"
[ "$DTL_TOOLCHAIN_ROOT" = "$BUNDLE" ] || die "env.sh resolved the wrong root"

# `command -v` must point into the bundle, otherwise a runner-provided rustc
# or cargo would make every following check meaningless.
for tool in rustc cargo rustfmt cargo-clippy flip-link probe-rs cargo-flash cargo-embed \
            cargo-objcopy rust-objcopy elf2uf2-rs; do
  found="$(command -v "$tool" || true)"
  case "$found" in
    "$BUNDLE"/*) ;;
    *) die "$tool resolves to '${found:-nothing}', not inside the bundle" ;;
  esac
done

log "checking rustc identity"
rustc_info="$(rustc -vV | tr -d '\r')"
printf '%s\n' "$rustc_info" >&2
echo "$rustc_info" | grep -qx "release: $RUST_VERSION" || die "unexpected rustc release"
echo "$rustc_info" | grep -qx "commit-hash: $RUST_COMMIT_HASH" || die "unexpected rustc commit"
echo "$rustc_info" | grep -qx "host: $HOST" || die "unexpected rustc host"
cargo --version >&2
cargo fmt --version >&2
cargo clippy --version >&2

# --- 3. Offline cross-compilation without any dependency --------------------
# Proves that the thumbv6m-none-eabi core/alloc are present in the sysroot.
log "offline no_std compilation for $RUST_TARGETS"
printf '#![no_std]\npub fn triple(x: u32) -> u32 { x.wrapping_mul(3) }\n' > "$TMP/probe.rs"
rustc --edition 2024 --crate-type rlib --target "$RUST_TARGETS" -O \
  -o "$(native_path "$TMP/libprobe.rlib")" "$(native_path "$TMP/probe.rs")"

# --- 4. Firmware build through flip-link + cargo-binutils --------------------
log "building the smoke-test firmware"
cp -R "$REPO_ROOT/smoke-test" "$TMP/fw"
rm -rf "$TMP/fw/target"
CARGO_HOME="$(native_path "$TMP/cargo-home")"
export CARGO_HOME
(
  cd "$TMP/fw"
  cargo fmt --check
  # -D warnings: the bundle's clippy must accept the reference project.
  cargo clippy --locked --release -- -D warnings
  cargo build --locked --release
  cargo size --locked --release -- -A
  cargo objcopy --locked --release -- -O binary "$(native_path "$TMP/fw.bin")"
)
[ -s "$TMP/fw.bin" ] || die "cargo objcopy produced an empty image"

ELF="$TMP/fw/target/$RUST_TARGETS/release/smoke-rp2040"
rust-readobj --file-headers "$(native_path "$ELF")" | grep -q 'Machine: EM_ARM' \
  || die "the firmware ELF is not an ARM binary"

# flip-link check: the first word of the vector table is the initial stack
# pointer. Without flip-link it is the end of the main RAM of the RP2040
# (0x20040000); with flip-link the stack sits below .bss/.data, so the value
# must be lower. `od -tx4` prints the word in host byte order, which is
# little-endian on every supported host, like the Cortex-M0+.
rust-objcopy -O binary --only-section=.vector_table \
  "$(native_path "$ELF")" "$(native_path "$TMP/vectors.bin")"
initial_sp="$(od -An -tx4 -N4 "$TMP/vectors.bin" | tr -d ' \r\n')"
log "initial stack pointer: 0x$initial_sp"
case "$initial_sp" in
  20040000) die "flip-link was not applied (stack starts at the end of RAM)" ;;
  2000???? | 2001???? | 2002???? | 2003????) ;;
  *) die "unexpected initial stack pointer 0x$initial_sp" ;;
esac

# --- 5. Flashing tools -----------------------------------------------------------
log "checking flashing tools"
probe-rs --version >&2
cargo flash --version >&2
cargo embed --version >&2
# The target database is compiled into probe-rs: no probe is needed to ask
# for the chip description, and a missing entry would make the tool useless.
probe-rs chip info RP2040 >/dev/null || die "probe-rs does not know RP2040"
# The .uf2 file is what a user copies on the board. Every block of 512 bytes
# starts with the same two magic words; the first ones are enough to know that
# the converter ran and accepted the memory layout of the program.
elf2uf2-rs "$(native_path "$ELF")" "$(native_path "$TMP/fw.uf2")" >&2
magic="$(od -An -tx4 -N8 "$TMP/fw.uf2" | tr -d ' \r\n')"
[ "$magic" = "0a3246559e5d5157" ] || die "elf2uf2-rs wrote an invalid file ($magic)"

log "smoke test passed for $DTL_TOOLCHAIN_VERSION on $HOST"
