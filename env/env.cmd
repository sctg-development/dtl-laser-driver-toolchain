@echo off
rem Activate the DTL laser driver firmware toolchain in the current
rem cmd.exe window:   call C:\path\to\the\bundle\env.cmd
rem
rem Same contract as env.sh / env.ps1: rust\bin and tools\bin are prepended
rem to PATH so that a rustup installation cannot shadow the pinned compiler,
rem CARGO_HOME is left untouched and the root/version are exported.
rem No setlocal on purpose: the variables must survive the end of the script.

rem %~dp0 is the directory of this script with a trailing backslash; strip it
rem so that the variable looks like the one exported by env.sh and env.ps1.
set "DTL_TOOLCHAIN_ROOT=%~dp0"
if "%DTL_TOOLCHAIN_ROOT:~-1%"=="\" set "DTL_TOOLCHAIN_ROOT=%DTL_TOOLCHAIN_ROOT:~0,-1%"
set /p DTL_TOOLCHAIN_VERSION=<"%DTL_TOOLCHAIN_ROOT%\VERSION"
set "PATH=%DTL_TOOLCHAIN_ROOT%\rust\bin;%DTL_TOOLCHAIN_ROOT%\tools\bin;%PATH%"
set "RUSTUP_TOOLCHAIN="
