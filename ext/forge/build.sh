#!/bin/bash
# Reproducible build of the Forge native extension for Windows x86_64 and Linux x86_64.
#   ext/forge/build.sh [windows|linux|all]     (default: all)
# Needs only bash, git, curl, unzip/tar and python3 (for pip). Everything else is fetched, checksum-verified or
# pinned by tag into $TOOLCHAIN (default: <repo>/.tools/toolchain, else ~/.forge-toolchain); nothing is installed system-wide.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"; [[ "$REPO" == */.tools/work/* ]] && REPO="${REPO%%/.tools/work/*}"
TC="${TOOLCHAIN:-$REPO/.tools/toolchain}"; [ -d "$REPO/.tools" ] || TC="${TOOLCHAIN:-$HOME/.forge-toolchain}"
OUT_DIR="$HERE/../../game/addons/forge"
ZIG_VER=0.15.2
GODOT_CPP_TAG=godot-4.5-stable
MANIFOLD_TAG=v3.5.5
VHACD_TAG=v4.1.0
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) HOST=windows;; *) HOST=linux;; esac
mkdir -p "$TC/dl" "$TC/src" "$TC/bin"

# ---- Zig (portable clang toolchain, can cross-compile) ----
if [ "$HOST" = windows ]; then ZIG_ARCHIVE="zig-x86_64-windows-$ZIG_VER.zip"; ZIG_SHA=3a0ed1e8799a2f8ce2a6e6290a9ff22e6906f8227865911fb7ddedc3cc14cb0c
else ZIG_ARCHIVE="zig-x86_64-linux-$ZIG_VER.tar.xz"; ZIG_SHA=02aa270f183da276e5b5920b1dac44a63f1a49e55050ebde3aecc9eb82f93239; fi
ZIG_DIR="$TC/${ZIG_ARCHIVE%.zip}"; ZIG_DIR="${ZIG_DIR%.tar.xz}"
if [ ! -d "$ZIG_DIR" ]; then
  [ -f "$TC/dl/$ZIG_ARCHIVE" ] || curl -sSL -o "$TC/dl/$ZIG_ARCHIVE" "https://ziglang.org/download/$ZIG_VER/$ZIG_ARCHIVE"
  echo "$ZIG_SHA  $TC/dl/$ZIG_ARCHIVE" | sha256sum -c - || { echo "zig checksum mismatch"; exit 1; }
  if [ "$HOST" = windows ]; then unzip -q -o "$TC/dl/$ZIG_ARCHIVE" -d "$TC"; else tar -xf "$TC/dl/$ZIG_ARCHIVE" -C "$TC"; fi
fi
ZIG="$ZIG_DIR/zig"; [ "$HOST" = windows ] && ZIG="$ZIG_DIR/zig.exe"

# ---- cmake + ninja from the official PyPI wheels, into the toolchain folder only ----
if [ ! -x "$TC/py/bin/cmake" ] && [ ! -x "$TC/py/bin/cmake.exe" ]; then
  PY=python3; command -v python3 >/dev/null || PY=python
  $PY -m pip install -q --target "$TC/py" cmake ninja
fi
export PATH="$TC/py/bin:$PATH"; export PYTHONPATH="$TC/py"

# ---- pinned sources (licences: godot-cpp MIT, Manifold Apache-2.0 + Clipper2 BSL-1.0, V-HACD BSD-3) ----
fetch() { [ -d "$TC/src/$1" ] || git clone -q --depth 1 --branch "$3" "$2" "$TC/src/$1"; }
fetch godot-cpp https://github.com/godotengine/godot-cpp $GODOT_CPP_TAG
fetch manifold https://github.com/elalish/manifold $MANIFOLD_TAG
fetch v-hacd https://github.com/kmammou/v-hacd $VHACD_TAG

# ---- compiler wrappers (zig cc needs the target on every call) ----
wrapper() { # name, zig subcommand, target
  local f="$TC/bin/$1-$3"
  if [ "$HOST" = windows ]; then
    printf '@"%s" %s %s %%*\r\n' "$(cygpath -w "$ZIG")" "$2" "$4" > "$f.cmd"; echo "$f.cmd"
  else
    printf '#!/bin/sh\nexec "%s" %s %s "$@"\n' "$ZIG" "$2" "$4" > "$f"; chmod +x "$f"; echo "$f"
  fi
}
build_one() { # os, zig target, library file name
  local os=$1 tgt=$2 lib=$3 B="$TC/build/$1"
  local cc cxx ar ranlib
  cc=$(wrapper zcc "cc" $os "-target $tgt"); cxx=$(wrapper zcxx "c++" $os "-target $tgt")
  ar=$(wrapper zar "ar" $os ""); ranlib=$(wrapper zranlib "ranlib" $os "")
  local sysname=Windows; [ $os = linux ] && sysname=Linux
  local p=pwd; [ "$HOST" = windows ] && p="cygpath -m"
  mkdir -p "$B"
  cmake -S "$HERE" -B "$B" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=$sysname -DCMAKE_SYSTEM_PROCESSOR=x86_64 \
    -DCMAKE_C_COMPILER="$($p "$cc")" -DCMAKE_CXX_COMPILER="$($p "$cxx")" -DCMAKE_AR="$($p "$ar")" -DCMAKE_RANLIB="$($p "$ranlib")" \
    -DCMAKE_MAKE_PROGRAM="$($p "$(command -v ninja)")" -DFORGE_SRC="$($p "$TC/src")" -DFORGE_OUT="$($p "$B/out")" \
    -DCMAKE_EXE_LINKER_FLAGS="" -DCMAKE_SHARED_LINKER_FLAGS="-s" -DCMAKE_CXX_FLAGS="-fno-sanitize=undefined" -DCMAKE_C_FLAGS="-fno-sanitize=undefined"
  cmake --build "$B" --target forge -j "$(nproc 2>/dev/null || echo 4)"
  mkdir -p "$OUT_DIR"
  cp "$B/out/$lib" "$OUT_DIR/$lib"
  ls -l "$OUT_DIR/$lib"
}
WHAT="${1:-all}"
[ "$WHAT" = windows ] || [ "$WHAT" = all ] && build_one windows x86_64-windows-gnu libforge.dll
[ "$WHAT" = linux ] || [ "$WHAT" = all ] && build_one linux x86_64-linux-gnu.2.28 libforge.so
true
