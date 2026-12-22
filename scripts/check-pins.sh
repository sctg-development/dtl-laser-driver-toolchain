#!/usr/bin/env bash
# Consistency checks that do not need a build (fast CI gate).
#
# Usage: scripts/check-pins.sh [TAG]
#
# * smoke-test/rust-toolchain.toml must name the same Rust version as
#   toolchain/versions.env: the firmware repository copies that file, and a
#   drift would mean "works with the bundle, breaks with rustup" (or the
#   opposite) for the developers who do not use the bundle.
# * With TAG (e.g. v1.2.3, as given by a release): the tag must equal the
#   VERSION file and CHANGELOG.md must have a section for it, so that a
#   release can never be cut with stale metadata or empty release notes.

set -euo pipefail

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
load_versions

toolchain_channel="$(sed -n 's/^channel = "\(.*\)"$/\1/p' "$REPO_ROOT/smoke-test/rust-toolchain.toml")"
[ "$toolchain_channel" = "$RUST_VERSION" ] \
  || die "smoke-test/rust-toolchain.toml pins $toolchain_channel, versions.env pins $RUST_VERSION"

version="$(tr -d ' \r\n' < "$REPO_ROOT/VERSION")"
echo "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || die "VERSION '$version' is not X.Y.Z"

if [ $# -ge 1 ] && [ -n "$1" ]; then
  tag_version="$(normalize_version "$1")"
  [ "$tag_version" = "$version" ] || die "tag $1 does not match VERSION $version"
  grep -q "^## \[$version\]" "$REPO_ROOT/CHANGELOG.md" \
    || die "CHANGELOG.md has no '## [$version]' section"
fi

log "pins are consistent (bundle $version, Rust $RUST_VERSION)"
