# Activate the DTL laser driver firmware toolchain in the current
# PowerShell session. Dot-source it so that the changes stay in your session:
#
#     . C:\tools\dtl-laser-driver-toolchain-X.Y.Z-x86_64-pc-windows-msvc\env.ps1
#
# Same contract as env.sh: rust\bin and tools\bin are prepended to PATH (so a
# rustup installation cannot shadow the pinned compiler), CARGO_HOME is left
# untouched (the bundle stays read-only) and the root/version are exported.
# If script execution is blocked, run once:
#     Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
# Note: cargo still needs the MSVC linker (Build Tools for Visual Studio,
# "Desktop development with C++") to link build scripts and proc-macros.

$root = $PSScriptRoot
$env:DTL_TOOLCHAIN_ROOT = $root
$env:DTL_TOOLCHAIN_VERSION = (Get-Content -Raw (Join-Path $root 'VERSION')).Trim()

$rustBin = Join-Path $root 'rust\bin'
$toolsBin = Join-Path $root 'tools\bin'
# Idempotence: only prepend when the directory is not already in PATH.
if (-not (($env:Path -split ';') -contains $rustBin)) {
    $env:Path = "$rustBin;$toolsBin;$env:Path"
}

# See env.sh: avoids confusing rustup diagnostics if a proxy is ever reached.
Remove-Item Env:RUSTUP_TOOLCHAIN -ErrorAction SilentlyContinue
