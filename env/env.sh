# shellcheck shell=bash
# Activate the DTL laser driver firmware toolchain in the current
# shell (bash or zsh; also Git Bash on Windows). Source it, do not execute it:
#
#     . /path/to/dtl-laser-driver-toolchain-X.Y.Z-<host>/env.sh
#
# What it does and why:
# * Prepends rust/bin (rustc, cargo, rustfmt, clippy) and tools/bin
#   (flip-link, probe-rs, cargo-flash, cargo-embed, cargo-objcopy & co,
#   elf2uf2-rs) to PATH. Prepending guarantees that a rustup installation
#   already in PATH (~/.cargo/bin) cannot shadow the pinned compiler.
# * Does NOT set CARGO_HOME: the crate registry cache stays in ~/.cargo, so
#   the bundle directory remains read-only and can be shared between users.
# * Exports DTL_TOOLCHAIN_ROOT/VERSION so that build scripts and the
#   firmware's CI can assert which bundle they run with.
# * Idempotent: sourcing it twice does not duplicate PATH entries.

# Locate this file. BASH_SOURCE works in bash; zsh exposes the sourced file
# through the %x prompt escape. The zsh-only expansion is evaluated only when
# running under zsh, so bash never sees it at run time.
if [ -n "${BASH_VERSION:-}" ]; then
  _dtl_self="${BASH_SOURCE[0]}"
elif [ -n "${ZSH_VERSION:-}" ]; then
  # shellcheck disable=SC2296
  _dtl_self="${(%):-%x}"
else
  _dtl_self="${DTL_TOOLCHAIN_ROOT:-.}/env.sh"
fi

DTL_TOOLCHAIN_ROOT="$(cd "$(dirname "$_dtl_self")" && pwd)"
DTL_TOOLCHAIN_VERSION="$(cat "$DTL_TOOLCHAIN_ROOT/VERSION")"
export DTL_TOOLCHAIN_ROOT DTL_TOOLCHAIN_VERSION

case ":$PATH:" in
  *":$DTL_TOOLCHAIN_ROOT/rust/bin:"*) ;;
  *) PATH="$DTL_TOOLCHAIN_ROOT/rust/bin:$DTL_TOOLCHAIN_ROOT/tools/bin:$PATH" ;;
esac
export PATH

# A RUSTUP_TOOLCHAIN inherited from the caller would only matter if a rustup
# proxy were reached; unsetting it avoids confusing diagnostics in that case.
unset RUSTUP_TOOLCHAIN _dtl_self
