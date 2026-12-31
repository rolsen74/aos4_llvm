#!/bin/sh
set -eu

source_dir=$1
llvm_config=$2
build_dir=$3
bootstrap=$4
jobs=$5
inputs=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)

if [ ! -f "$source_dir/src/version" ] || [ "$(cat "$source_dir/src/version")" != 1.103.0 ]; then
    printf '%s\n' 'Use the unpacked Rust source from nightly 2026-12-30.' >&2
    exit 1
fi
if [ ! -x "$llvm_config" ] || ! "$llvm_config" --link-static --libs \
    asmparser bitreader bitwriter coverage instrumentation ipo linker lto powerpc x86 >/dev/null; then
    printf '%s\n' 'Build LLVM with LLVM_TARGETS=X86;PowerPC, or set AMIGAOS4_RUST_LLVM_CONFIG.' >&2
    exit 1
fi
apply_source_patch() {
    if patch --dry-run --silent --forward -p1 -d "$source_dir" < "$1" >/dev/null 2>&1; then
        patch --batch --forward -p1 -d "$source_dir" < "$1"
    elif ! patch --dry-run --silent --reverse -p1 -d "$source_dir" < "$1" >/dev/null 2>&1; then
        printf 'Cannot apply %s to %s.\n' "$1" "$source_dir" >&2
        exit 1
    fi
}

apply_source_patch "$inputs/amiga-std.patch"

mkdir -p "$build_dir"
config="$build_dir/bootstrap.toml"
cat > "$config" <<EOF_CONFIG
change-id = "ignore"

[build]
build-dir = "$build_dir"
docs = false
EOF_CONFIG
if [ -n "$bootstrap" ]; then
    cat >> "$config" <<EOF_CONFIG
rustc = "$bootstrap/bin/rustc"
cargo = "$bootstrap/bin/cargo"
EOF_CONFIG
fi
cat >> "$config" <<EOF_CONFIG

[rust]
channel = "nightly"
download-rustc = false
optimize = 1
incremental = true
lld = false
llvm-tools = false
codegen-tests = false

[llvm]
download-ci-llvm = false

[target.x86_64-unknown-linux-gnu]
llvm-config = "$llvm_config"
EOF_CONFIG

cd "$source_dir"
if [ -n "$jobs" ]; then
    set -- --jobs "$jobs"
else
    set --
fi
exec python3 x.py build --config "$config" --set rust.deny-warnings=false \
    --stage 1 "$@" compiler/rustc library/std
