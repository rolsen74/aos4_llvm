# LLVM 23.1.8 for AmigaOS 4 PowerPC

This repository builds Linux-hosted Clang, LLD, and LLVM tools with X86
and PowerPC backends and patches for AmigaOS 4. The Makefile uses the LLVM
23.1.8 release archive and applies the patches in
`_data/patch_llvm-23.1.8/`.

## Build

Install GNU Make, CMake, Clang (`clang` and `clang++`), Python 3, wget,
tar with xz support, patch, and sha256sum. Set up the AmigaOS 4 GCC and
SDK described below, then run

```sh
make JOBS=8
```

`JOBS` controls build parallelism. `BUILD_TYPE` defaults to `Release`.
The default build installs LLVM with the `X86;PowerPC` backends, then
builds and installs Rust. Set `BUILD_RUST=0` for LLVM only. Combine it
with `LLVM_TARGETS=PowerPC` for a PowerPC-only LLVM build.
The default build removes `_temp/` after a successful install. Use
`KEEP_TEMP=1` to keep the build directory for incremental builds.
Failed builds leave `_temp/` available for troubleshooting.

CMake 3.31 or newer avoids the upcoming minimum-version warning. The
Makefile uses `_download/tools/cmake/bin/cmake` when present and otherwise
uses `cmake` from `PATH`. Set `CMAKE=/path/to/cmake` to choose another
installation.

- `make sdk` stages the SDK on its own.
- `make archive_llvm` fetches and verifies the LLVM archive.
- `make prepare` also extracts the archive and applies the patches.
- `make configure` also generates the CMake build files.
- `make clean` removes `_temp/` and the LLVM build stamp. Cached
  downloads and installed tools are kept.

| Path | Contents |
| --- | --- |
| `_download/llvm-project-23.1.8.src.tar.xz` | Cached source archive |
| `_temp/amigaos4/llvm-project-23.1.8/` | Patched LLVM source |
| `_temp/amigaos4/build/` | CMake build directory |
| `cross_amigaos4/` | Install prefix. Override with `CROSSDIR`. |
| `_touch/` | Makefile stamps |

After installation, check the installed tools with

```sh
cross_amigaos4/bin/clang --version
cross_amigaos4/bin/ld.lld --version
```

Use `aos4-clang`, `aos4-clang++`, and prefixed LLVM tools such as
`aos4-llvm-ar` when both AmigaOS toolchains are on `PATH`. The Clang
aliases default to `powerpc-unknown-amigaos4`. Run `make tool-aliases`
to add these names to an existing installation.

## AmigaOS 4 SDK

To compile and link AmigaOS 4 applications, provide a PowerPC AmigaOS 4
SDK with clib4 and matching GCC runtimes.
With `ppc-amigaos-gcc` on your `PATH`, run `make sdk` to stage the
SDK separately. Staging uses `ppc-amigaos-ar` from that GCC installation.
Set `AMIGAOS4_GCC` or `AMIGAOS4_SDK` to choose another installation,
such as a toolchain built with
[amy_gcc](https://github.com/rolsen74/amy_gcc).

Clang discovers `sdk/` alongside its `bin/` directory. The default
installation uses this layout.

```text
cross_amigaos4/
├── bin/
└── sdk/
    ├── amigaos4/
    │   ├── include/  # OS and network headers
    │   └── lib/      # AmigaOS SDK libraries, if supplied
    ├── clib4/
    │   ├── include/  # C runtime headers
    │   └── lib/      # C runtime, startup files, and GCC runtime
    └── user/
        ├── include/  # Your headers
        └── lib/      # Your libraries
```

To link a single-threaded C program from `hello.c`, run

```sh
make sdk
cross_amigaos4/bin/clang --target=powerpc-unknown-amigaos4 \
  -fuse-ld=lld hello.c -o Hello
cross_amigaos4/bin/llvm-readobj --file-headers Hello
```

Rerunning `make sdk` preserves files under `sdk/user/`. Use
`--sysroot=/path/to/SDK` to select an external SDK. The driver also
supports existing installations under `ppc-amigaos/SDK`.

Clang uses `ppc-amigaos-ld` by default. Select LLD with `-fuse-ld=lld`,
as in the example and when using `-flto` or `-flto=thin`. Executables use
static import archives by default. Use `-dynamic` for programs that load
shared objects and `-shared` to build a shared object. On AmigaOS 4, make
the matching `clib4.library` and any required shared libraries available.

## Rust cross-compilation

The Rust targets build a Linux x86-64 compiler and a Rust sysroot for
`powerpc-unknown-amigaos4`. The Makefile downloads and verifies the
Rust `2026-12-30` nightly source archive. Rust's bootstrap uses the
beta `rustc` and Cargo pinned in the archive's `src/stage0` to build
the Linux-hosted compiler. Install curl if the bootstrap needs to
download those tools. Clang and LLD link the AmigaOS 4 executables.

With LLVM already installed, `make rust` builds just the Rust portion
and stages the SDK. You can point it at an unpacked source tree with
vendored library dependencies and an installed beta bootstrap.

```sh
make rust JOBS=4 \
  AMIGAOS4_RUST_SRC=/path/to/rust-nightly-src \
  AMIGAOS4_RUST_BOOTSTRAP=/path/to/rust-beta
make amigaos4-rust-check
```

`make rust` builds the host compiler, stages clib4 and the GCC runtime
used by Rust, and builds and installs the target Rust libraries. To
reuse a matching, patched stage1 compiler, set `AMIGAOS4_RUSTC` and
`AMIGAOS4_CARGO` to their executable paths and supply that compiler's
Rust source tree with `AMIGAOS4_RUST_SRC`.
`make amigaos4-rust-check` builds a Rust program offline with the
installed tools and checks its PowerPC ELF header. It removes the test
executable afterward. The target JSON and smoke project live in
[`_data/rust-amigaos4/`](_data/rust-amigaos4/).

With the installed compiler on `PATH`, build a Cargo project from its
directory.

```sh
prefix=/path/to/aos4_llvm/cross_amigaos4
export PATH="$prefix/bin:$PATH"
RUSTC_BOOTSTRAP=1 cargo -Z json-target-spec build \
  --target "$prefix/share/rust/targets/powerpc-unknown-amigaos4.json"
```

### Run a Rust program on AmigaOS 4

Save this as `hello.rs` in the repository root.

```rust
fn main() {
    println!("Hello from Rust");
}
```

From the repository root, build the executable.

```sh
prefix="$PWD/cross_amigaos4"
export PATH="$prefix/bin:$PATH"
rustc -Z unstable-options --edition=2024 \
  --target "$prefix/share/rust/targets/powerpc-unknown-amigaos4.json" \
  hello.rs -o Hello
```

Copy `Hello` to AmigaOS 4 and run it from the Shell. It prints
`Hello from Rust`.

The target uses clib4 and aborts on panic. Its `std` supports allocation,
collections, console I/O, arguments, and clocks on the main thread.
Thread creation, filesystem and socket APIs, subprocesses, and the Rust
test harness still require AmigaOS 4 support.

## AmigaOS 4 C interfaces

Clang supports `__attribute__((linearvarargs))` on AmigaOS 4 PowerPC.
Apply it to variadic declarations and function pointer types that use
the SDK's stack-only layout for unnamed arguments. Implementations use
the ordinary `va_start()` and `va_arg()` macros.

Clang also supports the SDK's `APICALL` interface declarations and
`<inline4/...>` macros. Define `__USE_INLINE__` before including the
SDK's `<proto/...>` headers to enable those macros. For a call such as
`IIntuition->CloseWindow(window)`, `libcall` supplies `IIntuition` as
the first argument. Variadic `libcall` methods use the linear varargs ABI.
`libcall2` also supplies the interface pointer and uses ordinary varargs.
When calling a function pointer copied out of an interface, pass `Self`
explicitly along with the other arguments.

## Amiga TagItem APIs

Clang's `<amiga_taglists.h>` provides C calls for Exec, Intuition,
Utility, DOS, and ASL through the PowerPC interfaces. Include it before
other Amiga SDK headers.

Open the libraries with `OpenLibrary()`, obtain their interfaces with
`GetInterface()`, and set the interface pointers used by the calls.
Initialize `IIntuition` before calling `open_example_window()`.

```c
#include <amiga_taglists.h>

struct Window *open_example_window(void)
{
    const struct TagItem tags[] = {
        { WA_Width, 320 },
        { WA_Height, 100 },
        { WA_Title, (ULONG)"Hello from Clang" },
        { TAG_DONE, 0 }
    };
    return OpenWindowTagList(0, tags);
}
```

- Intuition includes window and screen open/close calls,
  `SetWindowPointerA()`, and the BOOPSI calls `NewObjectA()`,
  `DisposeObject()`, `SetAttrsA()`, and `SetGadgetAttrsA()`.
  AmigaOS 4 also has `SetWindowAttrsA()`.
- Utility includes `FindTagItem()`, `GetTagData()`, and
  `NextTagItem()`.
- DOS includes `AllocDosObject()`, `AllocDosObjectTagList()`, and
  `FreeDosObject()`.
- ASL includes `AllocAslRequest()`, `AslRequest()`, and
  `FreeAslRequest()`.

`OpenWindowTags()` and `OpenScreenTags()` also accept individual
tag/value arguments. Pass tags as `Tag` and values as `ULONG`,
including pointer values. End the arguments with `TAG_DONE` or
with `TAG_MORE` followed by a pointer to another tag list.
