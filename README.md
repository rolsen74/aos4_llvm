# LLVM 23.1.8 for AmigaOS 4

This toolchain builds Clang, LLD, and LLVM tools for PowerPC AmigaOS 4. AmigaOS 4 uses clib4 as its C runtime. The default build also compiles the Rust cross-compiler and its target libraries. The LLVM patches are in [`_data/patch_llvm-23.1.8/`](_data/patch_llvm-23.1.8/).

## Build

On Linux, install GNU Make, CMake, Clang (`clang` and `clang++`), Python 3, Bash, awk, wget, tar with xz support, patch, and sha256sum. Rust may also need curl to download its bootstrap compiler. Put an AmigaOS 4 GCC toolchain such as [aos4_gcc](https://github.com/rolsen74/aos4_gcc), with clib4 support, on `PATH` for SDK staging.

```sh
make JOBS=4
```

Tools go into `cross_amigaos4/bin`. Use `make BUILD_RUST=0 JOBS=4` to build LLVM on its own, `make sdk` to stage the SDK separately, or `make rust` to add Rust to an existing LLVM installation. Set `KEEP_TEMP=1` to keep the build directory.
Set `V=1` to show the full LLVM build commands.

## SDK

`make sdk` stages the AmigaOS 4 headers, clib4, and matching GCC runtime into `cross_amigaos4/sdk/`. It finds the SDK beside `ppc-amigaos-gcc` by default. Set `AMIGAOS4_GCC` or `AMIGAOS4_SDK` to select another installation. Put your own headers and libraries under `cross_amigaos4/sdk/user/`.

## Compile a program

```sh
export PATH="$PWD/cross_amigaos4/bin:$PATH"
aos4-clang -fuse-ld=lld hello.c -o Hello
```

`aos4-clang` and `aos4-clang++` default to `powerpc-unknown-amigaos4`. Run `make tool-aliases` to add the `aos4-` names to an existing installation. Use `-fuse-ld=lld` for LLVM linking and LTO. Make the matching `clib4.library` available when running the program on AmigaOS 4.

## Rust

Build from a Cargo project directory. Replace the prefix with the location of your toolchain.

```sh
prefix=/path/to/aos4_llvm/cross_amigaos4
export PATH="$prefix/bin:$PATH"
RUSTC_BOOTSTRAP=1 cargo -Z json-target-spec build \
  --target "$prefix/share/rust/targets/powerpc-unknown-amigaos4.json"
```

Rust’s `std` supports allocation, collections, console I/O, arguments, and clocks on the main thread. Panics abort.
