#!/bin/sh
set -eu

cargo=$1
export RUSTC=$2
clang=$3
rust_source=$4
sysroot=$5
output=$6
inputs=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
target=$7
triple=$(basename -- "$target" .json)
platform=${triple##*-}
fixture=$platform-rust-std-smoke

host_libdir=$("$RUSTC" --print target-libdir)
if ! find "$host_libdir" -maxdepth 1 -name 'libstd-*.rlib' | grep -q .; then
    printf '%s\n' 'Build the patched compiler and its host std first.' >&2
    exit 1
fi
mkdir -p "$sysroot" "$output"
stage=$(mktemp -d "$sysroot/.std.XXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM
cp -R "$(dirname -- "$target")/rust-std-smoke" "$stage/project"
export RUSTC_BOOTSTRAP=1
export CARGO_HOME="$stage/cargo-home"
separator=$(printf '\037')
export CARGO_ENCODED_RUSTFLAGS="-Clinker=$clang"

"$cargo" -Z json-target-spec -Z build-std=std,panic_abort \
    -Z build-std-features=backtrace-trace-only \
    --config 'source.crates-io.replace-with="amiga-vendor"' \
    --config "source.amiga-vendor.directory=\"$rust_source/library/vendor\"" \
    build --release --offline --target "$target" \
    --manifest-path "$stage/project/Cargo.toml" --target-dir "$stage/build-std" \
    --message-format=json-render-diagnostics > "$stage/artifacts.jsonl"
python3 "$inputs/install-std-archives.py" \
    "$stage" "$sysroot" "$triple" "$fixture"

CARGO_ENCODED_RUSTFLAGS="--sysroot$separator$sysroot${separator}-Clinker=$clang"
"$cargo" -Z json-target-spec build --release --offline --target "$target" \
    --manifest-path "$stage/project/Cargo.toml" --target-dir "$stage/smoke"
mv -f "$stage/smoke/$triple/release/$fixture" "$output/RustStd"
