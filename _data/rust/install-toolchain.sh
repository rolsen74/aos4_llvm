#!/bin/sh
set -eu

rustc=$1
cargo=$(command -v "$2")
sysroot=$3
prefix=$4
spec=$5
target=$(basename -- "$spec" .json)

compiler_sysroot=$("$rustc" --print sysroot)
host_libdir=$("$rustc" --print target-libdir)
host_triple=$(basename "$(dirname "$host_libdir")")
target_libdir=$sysroot/lib/rustlib/$target
if ! find "$target_libdir/lib" -maxdepth 1 -name 'libstd-*.rlib' | grep -q .; then
    printf '%s\n' 'Build the target Rust std sysroot first.' >&2
    exit 1
fi
mkdir -p "$prefix/bin" "$prefix/lib/rustlib" "$prefix/share/rust/targets"
stage=$(mktemp -d "$prefix/.rust-install.XXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM
mkdir "$stage/bin" "$stage/lib"
install -m 755 "$rustc" "$stage/bin/rustc"
install -m 755 "$cargo" "$stage/bin/cargo"
cp -L "$compiler_sysroot"/lib/librustc_driver-*.so "$stage/lib/"
cp -RL "$(dirname "$host_libdir")" "$stage/$host_triple"
cp -RL "$target_libdir" "$stage/$target"
install -m 644 "$spec" "$stage/$target.json"

for triple in "$host_triple" "$target"; do
    dest=$prefix/lib/rustlib/$triple
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        mv -T "$dest" "$stage/previous-$triple"
    fi
    if ! mv -T "$stage/$triple" "$dest"; then
        if [ -e "$stage/previous-$triple" ] || [ -L "$stage/previous-$triple" ]; then
            mv -T "$stage/previous-$triple" "$dest"
        fi
        exit 1
    fi
done
mv -f "$stage"/lib/*.so "$prefix/lib/"
mv -f "$stage/$target.json" "$prefix/share/rust/targets/"
mv -f "$stage"/bin/* "$prefix/bin/"
