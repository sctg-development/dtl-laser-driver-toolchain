#!/usr/bin/env bash
# Build the self-contained firmware toolchain bundle for the current host.
#
# Usage:
#   scripts/build-toolchain.sh --prefix DIR [--version X.Y.Z] [--work DIR]
#
#   --prefix   Directory that receives the bundle. Must be absent or empty.
#              Its final layout is documented in docs/bundle-layout.md.
#   --version  Bundle version written to VERSION and MANIFEST.json
#              (a leading "v" from a git tag is stripped). Defaults to the
#              repository VERSION file with a "-dev" suffix.
#   --work     Scratch directory (downloads, rustup home, cargo build cache).
#              Defaults to a fresh mktemp directory. It can be deleted after
#              the build; nothing in the bundle points into it.
#
# Design notes (the "why"):
# * rustup is only used to *fetch* the toolchain: it verifies every component
#   against the sha256 values of the signed channel manifest. The resulting
#   toolchain directory is then moved out of RUSTUP_HOME into <prefix>/rust.
#   A rustc sysroot is self-contained (it is derived from the location of the
#   rustc binary), so the bundle needs neither rustup nor network access and
#   can be extracted anywhere.
# * The tools are built from source by the pinned compiler itself, with
#   `cargo install --locked` so that the dependency graph is the one each
#   upstream release was tested with.
# * Host prerequisites: a C compiler (capstone-sys in probe-rs is C), curl,
#   Python >= 3.11. On Windows: the MSVC build tools (present on GitHub
#   runners).
#   No libusb/libudev is needed: probe-rs 0.32 uses the pure-Rust nusb crate
#   and the "basic-udev" backend of hidapi.

set -euo pipefail

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
load_versions

PREFIX=""
VERSION=""
WORK=""
while [ $# -gt 0 ]; do
  case "$1" in
    --prefix)  PREFIX="$2"; shift 2 ;;
    --version) VERSION="$2"; shift 2 ;;
    --work)    WORK="$2"; shift 2 ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[ -n "$PREFIX" ] || die "--prefix is required"
if [ -z "$VERSION" ]; then
  VERSION="$(tr -d ' \r\n' < "$REPO_ROOT/VERSION")-dev"
fi
VERSION="$(normalize_version "$VERSION")"

# Refuse to build on top of an older bundle: leftovers would end up in the
# archive and in its manifest without having been rebuilt.
if [ -d "$PREFIX" ] && [ -n "$(ls -A "$PREFIX")" ]; then
  die "prefix $PREFIX is not empty"
fi
mkdir -p "$PREFIX"
PREFIX="$(cd "$PREFIX" && pwd)"
if [ -z "$WORK" ]; then
  WORK="$(mktemp -d)"
fi
mkdir -p "$WORK"
WORK="$(cd "$WORK" && pwd)"

HOST="$(detect_host)"
EXE="$(exe_suffix "$HOST")"
log "bundle $BUNDLE_NAME $VERSION for $HOST"
log "prefix=$PREFIX work=$WORK"

# ---------------------------------------------------------------------------
# 1. Rust toolchain through a pinned and checksummed rustup-init.
# ---------------------------------------------------------------------------
# Bash 3.2 has no associative arrays: the per-host checksum is looked up by
# indirect expansion of RUSTUP_INIT_SHA256_<triple with dashes as underscores>.
checksum_var="RUSTUP_INIT_SHA256_$(echo "$HOST" | tr '-' '_')"
expected_sha="${!checksum_var:-}"
[ -n "$expected_sha" ] || die "no pinned rustup-init checksum for $HOST"

rustup_init="$WORK/rustup-init$EXE"
log "downloading rustup-init $RUSTUP_VERSION"
curl --proto '=https' --tlsv1.2 -fsSL --retry 5 --retry-delay 5 \
  -o "$rustup_init" \
  "https://static.rust-lang.org/rustup/archive/$RUSTUP_VERSION/$HOST/rustup-init$EXE"
actual_sha="$(sha256_of "$rustup_init")"
[ "$actual_sha" = "$expected_sha" ] \
  || die "rustup-init checksum mismatch: expected $expected_sha, got $actual_sha"
chmod +x "$rustup_init"

# A private RUSTUP_HOME/CARGO_HOME keeps the runner's own Rust installation
# (and any developer's ~/.cargo) out of the build.
RUSTUP_HOME="$(native_path "$WORK/rustup-home")"
CARGO_HOME="$(native_path "$WORK/cargo-home")"
export RUSTUP_HOME CARGO_HOME
# The runners already have rustup in PATH; this only silences the warning
# about a second installation, it does not touch the existing one.
export RUSTUP_INIT_SKIP_PATH_CHECK=yes

log "installing Rust $RUST_VERSION (+ $RUST_COMPONENTS, $RUST_TARGETS)"
"$rustup_init" -y --no-modify-path --profile minimal \
  --default-host "$HOST" \
  --default-toolchain "$RUST_VERSION" \
  --component "$RUST_COMPONENTS" \
  --target "$RUST_TARGETS"

toolchain_dir="$WORK/rustup-home/toolchains/$RUST_VERSION-$HOST"
[ -d "$toolchain_dir" ] || die "rustup did not create $toolchain_dir"
mv "$toolchain_dir" "$PREFIX/rust"

# From here on the bundle's own compiler is used directly (no rustup proxy),
# which also proves that the moved toolchain works.
export PATH="$PREFIX/rust/bin:$PATH"
CARGO_BIN="$PREFIX/rust/bin/cargo$EXE"
RUSTC="$(native_path "$PREFIX/rust/bin/rustc$EXE")"
export RUSTC
unset RUSTUP_TOOLCHAIN
"$CARGO_BIN" --version >&2
"$PREFIX/rust/bin/rustc$EXE" -vV >&2

# ---------------------------------------------------------------------------
# 2. Cargo tools built from crates.io sources.
# ---------------------------------------------------------------------------
# One shared target directory: probe-rs-tools and cargo-binutils share many
# dependencies, so this roughly halves the build time.
CARGO_TARGET_DIR="$(native_path "$WORK/target")"
export CARGO_TARGET_DIR

# Windows: link the C runtime statically so that the tools do not depend on
# the Visual C++ Redistributable being installed on the technician's PC.
# The flags are scoped to the explicit --target so that build scripts and
# proc-macros (compiled for the host "build" platform) are unaffected.
if is_windows "$HOST"; then
  export CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_RUSTFLAGS="-C target-feature=+crt-static"
fi
# macOS: make the binaries run on every macOS still supported by Apple
# hardware we care about instead of only on the runner's macOS version.
case "$HOST" in
  *-apple-darwin) export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-11.0}" ;;
esac

tools_root="$(native_path "$PREFIX/tools")"
install_crate() {
  # $1 = crate name, $2 = exact version, others = extra cargo options.
  local crate="$1" version="$2"
  shift 2
  log "building $crate $version"
  # Run from $WORK so that no .cargo/config.toml of this repository (or of
  # the caller's cwd) influences the build.
  (cd "$WORK" && "$CARGO_BIN" install --locked \
     --root "$tools_root" --target "$HOST" --version "=$version" "$@" "$crate")
}
install_crate flip-link "$FLIP_LINK_VERSION"
install_crate cargo-binutils "$CARGO_BINUTILS_VERSION"
install_crate probe-rs-tools "$PROBE_RS_TOOLS_VERSION"
install_crate elf2uf2-rs "$ELF2UF2_RS_VERSION" --no-default-features

# Ship the licence texts of the top-level crates next to their binaries
# (MIT/Apache-2.0 require the notice to accompany binary distributions).
for crate_src in "$WORK"/cargo-home/registry/src/*/flip-link-"$FLIP_LINK_VERSION" \
                 "$WORK"/cargo-home/registry/src/*/cargo-binutils-"$CARGO_BINUTILS_VERSION" \
                 "$WORK"/cargo-home/registry/src/*/probe-rs-tools-"$PROBE_RS_TOOLS_VERSION" \
                 "$WORK"/cargo-home/registry/src/*/elf2uf2-rs-"$ELF2UF2_RS_VERSION"; do
  [ -d "$crate_src" ] || continue
  dest="$PREFIX/licenses/$(basename "$crate_src")"
  mkdir -p "$dest"
  find "$crate_src" -maxdepth 1 -type f \( -iname 'LICENSE*' -o -iname 'COPYING*' \) \
    -exec cp {} "$dest/" \;
done

# ---------------------------------------------------------------------------
# 3. Activation scripts, metadata and manifest.
# ---------------------------------------------------------------------------
cp "$REPO_ROOT/env/env.sh" "$REPO_ROOT/env/env.ps1" "$REPO_ROOT/env/env.cmd" "$PREFIX/"
cp "$REPO_ROOT/docs/bundle-readme.md" "$PREFIX/README.md"
mkdir -p "$PREFIX/licenses/$BUNDLE_NAME"
cp "$REPO_ROOT/LICENSE" "$PREFIX/licenses/$BUNDLE_NAME/LICENSE"
printf '%s\n' "$VERSION" > "$PREFIX/VERSION"

# Source commit of this repository: git when available, otherwise the value
# injected by CI (the Docker build context has no .git directory).
GIT_COMMIT="${GIT_COMMIT:-$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || echo unknown)}"
export GIT_COMMIT

PYTHON="$(find_python)"
"$PYTHON" "$REPO_ROOT/scripts/write_manifest.py" \
  --bundle "$(native_path "$PREFIX")" \
  --host "$HOST" \
  --version "$VERSION" \
  --git-commit "$GIT_COMMIT" \
  --crate-cache "$(native_path "$WORK/cargo-home/registry/cache")"

# Relocatability guard: an absolute build path inside a text file would break
# the bundle once extracted elsewhere. Binaries are skipped (-I) because the
# compiler embeds harmless source paths in debug info.
if grep -rIl -- "$WORK" "$PREFIX" 2>/dev/null | grep -v 'SHA256SUMS$' | head -n 5 | grep -q .; then
  log "WARNING: build paths found in text files:"
  grep -rIl -- "$WORK" "$PREFIX" | head -n 5 >&2
fi

log "bundle ready in $PREFIX"
