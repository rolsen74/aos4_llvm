#
ROOTDIR				:= $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
CROSSDIR			:= $(ROOTDIR)/cross_amigaos4
DOWNLOADDIR			:= $(ROOTDIR)/_download
TOUCHDIR			:= $(ROOTDIR)/_touch
TMPDIR				:= $(ROOTDIR)/_temp
DATADIR				:= $(ROOTDIR)/_data

# Archives
LLVM_VERSION		:= 23.1.8
ARCHIVE_LLVM		:= llvm-project-$(LLVM_VERSION).src.tar.xz
LLVM_URL			:= https://github.com/llvm/llvm-project/releases/download/llvmorg-$(LLVM_VERSION)/$(ARCHIVE_LLVM)
LLVM_SHA256			:= 3c29e3e3f31b01df916fabbbf3590bb1901e6e88f96daa1891f9722a33916433

# git repos
CLIB4_URL			:= https://github.com/AmigaLabs/clib4
CLIB4_SHA1			:= HEAD

# LLVM build
WORKDIR				?= $(TMPDIR)/amigaos4
LLVM_SOURCE			:= $(WORKDIR)/llvm-project-$(LLVM_VERSION)
LLVM_BUILD			:= $(WORKDIR)/build
LLVM_PATCHDIR		:= $(DATADIR)/patch_llvm-$(LLVM_VERSION)
LLVM_PATCHES		:= $(sort $(wildcard $(LLVM_PATCHDIR)/*.patch))
LLVM_TARGETS		?= X86;PowerPC

CMAKE				?= $(or $(wildcard $(DOWNLOADDIR)/tools/cmake/bin/cmake),cmake)
CLANG				?= clang
CLANGXX				?= clang++
BUILD_TYPE			?= Release
JOBS				?=
KEEP_TEMP			?= 0
V				?= 0

ifeq ($(V),1)
LLVM_BUILD_COMMAND		= $(CMAKE) --build "$(LLVM_BUILD)" --verbose
else
MAKEFLAGS			+= --no-print-directory
LLVM_BUILD_COMMAND		= @bash "$(DATADIR)/build-progress.sh" $(CMAKE) --build "$(LLVM_BUILD)"
endif

# AmigaOS 4 SDK
AMIGAOS4_GCC				?= ppc-amigaos-gcc
AMIGAOS4_GCC_PATH			= $(shell command -v "$(AMIGAOS4_GCC)")
AMIGAOS4_SDK				?= $(abspath $(dir $(AMIGAOS4_GCC_PATH))/../ppc-amigaos/SDK)
AMIGAOS4_TARGET				:= powerpc-unknown-amigaos4

# Rust cross compiler
BUILD_RUST					?= 1
RUST_NIGHTLY				:= 2026-12-30
ARCHIVE_RUST				:= rustc-nightly-src-$(RUST_NIGHTLY).tar.xz
RUST_URL					:= https://static.rust-lang.org/dist/$(RUST_NIGHTLY)/rustc-nightly-src.tar.xz
RUST_SHA256					:= 1c7c06fbe22a34f21cda1a52dce0b047e3cbf91429f349aaf7e2bb54ca0ade7f
AMIGAOS4_RUST_SRC			?= $(TMPDIR)/amigaos4-rust-src
AMIGAOS4_RUST_BUILD			?= $(TMPDIR)/amigaos4-rust-build
AMIGAOS4_RUST_BOOTSTRAP		?=
AMIGAOS4_RUST_LLVM_CONFIG	?= $(abspath $(CROSSDIR))/bin/llvm-config
AMIGAOS4_RUSTC				?= $(AMIGAOS4_RUST_BUILD)/x86_64-unknown-linux-gnu/stage1/bin/rustc
AMIGAOS4_CARGO				?= $(if $(AMIGAOS4_RUST_BOOTSTRAP),$(AMIGAOS4_RUST_BOOTSTRAP)/bin/cargo,$(AMIGAOS4_RUST_BUILD)/x86_64-unknown-linux-gnu/stage0/bin/cargo)
AMIGAOS4_STD_SYSROOT		?= $(WORKDIR)/rust-std-sysroot
AMIGAOS4_RUST_SMOKE			:= $(WORKDIR)/rust-smoke
AMIGAOS4_RUST_TARGET		:= $(DATADIR)/rust-amigaos4/$(AMIGAOS4_TARGET).json

.PHONY: all
all: run_build

# clean
.PHONY: clean
clean:
	rm -rf "$(TMPDIR)"
	rm -f "$(TOUCHDIR)/build_llvm"

######################################################################
# Build / Patch / Install

$(LLVM_SOURCE)/.prepared: $(TOUCHDIR)/archive_llvm $(LLVM_PATCHDIR) $(LLVM_PATCHES) $(ROOTDIR)/makefile | $(WORKDIR)
	@echo "Preparing Cross : LLVM $(LLVM_VERSION)"
	@set -e; \
	stage=$$(mktemp -d "$(WORKDIR)/llvm.XXXXXX"); \
	trap 'rm -rf "$$stage"' EXIT; \
	trap 'exit 1' HUP INT TERM; \
	tar -xmJf "$(DOWNLOADDIR)/$(ARCHIVE_LLVM)" -C "$$stage" --strip-components=1; \
	for patch_file in $(foreach patch_file,$(LLVM_PATCHES),"$(patch_file)"); do \
		echo "Applying $$patch_file"; \
		patch --batch --forward -d "$$stage" -p1 < "$$patch_file"; \
	done; \
	test -f "$$stage/llvm/CMakeLists.txt"; \
	rm -rf "$(LLVM_SOURCE)"; \
	mv "$$stage" "$(LLVM_SOURCE)"; \
	touch "$@"

.PHONY: prepare
prepare: $(LLVM_SOURCE)/.prepared

.PHONY: configure
configure: prepare
	$(CMAKE) -S "$(LLVM_SOURCE)/llvm" -B "$(LLVM_BUILD)" \
		-DLLVM_ENABLE_PROJECTS="clang;lld" \
		-DLLVM_TARGETS_TO_BUILD="$(LLVM_TARGETS)" \
		-DLLVM_INCLUDE_TESTS=OFF \
		-DLLVM_INCLUDE_EXAMPLES=OFF \
		-DLLVM_INCLUDE_BENCHMARKS=OFF \
		-DLLVM_ENABLE_RUNTIMES="" \
		-DLLVM_ENABLE_ASSERTIONS=ON \
		-DLLVM_APPEND_VC_REV=OFF \
		-DCMAKE_BUILD_TYPE="$(BUILD_TYPE)" \
		-DCMAKE_C_COMPILER="$(CLANG)" \
		-DCMAKE_CXX_COMPILER="$(CLANGXX)" \
		-DCMAKE_COLOR_MAKEFILE=OFF \
		-DCMAKE_INSTALL_MESSAGE=$(if $(filter 1,$(V)),ALWAYS,NEVER) \
		-DCMAKE_INSTALL_PREFIX="$(abspath $(CROSSDIR))"

$(TOUCHDIR)/build_llvm: configure
	@echo "Building Cross : LLVM $(LLVM_VERSION)"
	@rm -f "$@"
	$(LLVM_BUILD_COMMAND) $(if $(JOBS),--parallel $(JOBS))
	@printf '  %-10s %s\n' Installing LLVM
	$(if $(filter 1,$(V)),,@)$(CMAKE) --install "$(LLVM_BUILD)"
	@$(MAKE) tool-aliases
	@touch "$@"

.PHONY: tool-aliases
tool-aliases:
	@set -e; \
	bin="$(abspath $(CROSSDIR))/bin"; \
	test -x "$$bin/clang"; \
	install -m 755 "$(DATADIR)/tool-alias.sh" "$$bin/.aos4-tool"; \
	for file in "$$bin"/clang* "$$bin"/llvm-* "$$bin"/ld* "$$bin"/lld* "$$bin"/llc "$$bin"/lli "$$bin"/opt; do \
		[ -f "$$file" ] && [ -x "$$file" ] || continue; \
		ln -sfn ".aos4-tool" "$$bin/aos4-$${file##*/}"; \
	done

.PHONY: do_build
do_build: $(TOUCHDIR)/build_llvm
	@echo "Build complete"

.PHONY: run_build
run_build: do_build
ifeq ($(KEEP_TEMP),0)
	@rm -rf -- "$(TMPDIR)"
endif
	@echo "Building done"

ifeq ($(BUILD_RUST),1)
ifneq ($(filter all run_build,$(or $(MAKECMDGOALS),all)),)
run_build: rust
amigaos4-rustc amigaos4-rust-std: | do_build
endif
endif

######################################################################
# Download

# Download LLVM
.PHONY: archive_llvm
archive_llvm: $(TOUCHDIR)/archive_llvm

$(DOWNLOADDIR)/$(ARCHIVE_LLVM): | $(DOWNLOADDIR)
	@echo "Downloading Cross : LLVM $(LLVM_VERSION)"
	@set -e; \
	archive=$$(mktemp "$@.XXXXXX"); \
	trap 'rm -f "$$archive"' EXIT; \
	trap 'exit 1' HUP INT TERM; \
	wget -O "$$archive" "$(LLVM_URL)"; \
	printf '%s  %s\n' "$(LLVM_SHA256)" "$$archive" | sha256sum --check; \
	mv -f "$$archive" "$@"

$(TOUCHDIR)/archive_llvm: $(DOWNLOADDIR)/$(ARCHIVE_LLVM) | $(TOUCHDIR)
	@printf '%s  %s\n' "$(LLVM_SHA256)" "$<" | sha256sum --check
	@touch "$@"

# Download clib4
$(TOUCHDIR)/git_clib4: | $(DOWNLOADDIR) $(TOUCHDIR)
	@echo "Downloading Cross : clib4 git repo"
	@rm -rf $(DOWNLOADDIR)/clib4
	@cd $(DOWNLOADDIR) && ( git clone $(CLIB4_URL) clib4 || true ) && cd clib4 && git checkout $(CLIB4_SHA1)
	@touch $@

# Download SDK 54.16 archive
$(TOUCHDIR)/archive_sdk: | $(DOWNLOADDIR) $(TOUCHDIR)
	@echo "Downloading Cross : SDK 54.16 archive"
	@rm -f $(DOWNLOADDIR)/SDK_54.16.lha
	@wget "https://www.hyperion-entertainment.biz/index.php?option=com_registration&amp;view=download&amp;format=raw&amp;file=127" -O $(DOWNLOADDIR)/SDK_54.16.lha
	@touch $@

.PHONY: do_download
do_download:	archive_llvm \
				$(TOUCHDIR)/archive_sdk \
				$(TOUCHDIR)/git_clib4
	@echo "Downloading done"

$(DOWNLOADDIR) $(TOUCHDIR) $(WORKDIR):
	@mkdir -p "$@"

.PHONY: do_make_dirs
do_make_dirs: $(DOWNLOADDIR) $(TOUCHDIR) $(WORKDIR)
	@mkdir -p "$(CROSSDIR)/bin"

.PHONY: run_update
run_update: do_download

######################################################################
# SDK

.PHONY: sdk
sdk:
	@echo "Staging Cross : AmigaOS 4 SDK"
	@set -eu; \
	gcc="$(AMIGAOS4_GCC)"; \
	sdk="$(AMIGAOS4_SDK)"; \
	prefix="$(abspath $(CROSSDIR))"; \
	dest="$$prefix/sdk"; \
	if [ -d "$$sdk/amigaos4" ]; then \
		os_sdk="$$sdk/amigaos4"; \
		os_include="$$os_sdk/include"; \
	else \
		os_sdk="$$sdk/include"; \
		os_include="$$os_sdk/include_h"; \
	fi; \
	if ! gcc_path=$$(command -v "$$gcc"); then \
		printf '%s\n' 'Set AMIGAOS4_GCC to an AmigaOS 4 GCC with clib4 support.' >&2; \
		exit 1; \
	fi; \
	libgcc=$$("$$gcc" -mcrt=clib4 -print-libgcc-file-name); \
	case "$$libgcc" in \
		*/clib4/libgcc.a) gcc_lib=$${libgcc%/*} ;; \
		*) printf '%s\n' 'AmigaOS 4 GCC has no clib4 libgcc multilib.' >&2; exit 1 ;; \
	esac; \
	for file in "$$os_include/exec/types.h" "$$sdk/clib4/include/stdio.h" \
		"$$sdk/clib4/lib/libc.a" "$$sdk/clib4/lib/crtbegin.o" "$$sdk/clib4/lib/crt0.o" \
		"$$sdk/clib4/lib/crtend.o" "$$libgcc" "$$gcc_lib/libgcc_eh.a" \
		"$$gcc_lib/gthr-amigaos-single.o"; do \
		if [ ! -f "$$file" ]; then \
			printf 'Missing AmigaOS 4 SDK or runtime file: %s\n' "$$file" >&2; \
			exit 1; \
		fi; \
	done; \
	ar=$$(dirname "$$gcc_path")/ppc-amigaos-ar; \
	if [ ! -x "$$ar" ]; then \
		ar="$$prefix/bin/llvm-ar"; \
	fi; \
	if [ ! -x "$$ar" ]; then \
		printf '%s\n' 'Install ppc-amigaos-ar alongside GCC or llvm-ar in the install prefix.' >&2; \
		exit 1; \
	fi; \
	runtime="$$dest/clib4/lib"; \
	mkdir -p "$$runtime" "$$dest/amigaos4/include" "$$dest/amigaos4/lib" \
		"$$dest/user/include" "$$dest/user/lib"; \
	if [ "$$(realpath "$$sdk")" != "$$(realpath "$$dest")" ]; then \
		cp -a "$$sdk/clib4/include" "$$dest/clib4/"; \
		if [ -d "$$sdk/clib4/lib/gcc" ]; then \
			cp -a "$$sdk/clib4/lib/gcc/." "$$runtime/"; \
		fi; \
		for entry in "$$sdk"/clib4/lib/*; do \
			if [ "$${entry##*/}" != gcc ]; then \
				cp -a "$$entry" "$$runtime/"; \
			fi; \
		done; \
		if [ -d "$$os_sdk/netinclude" ]; then \
			cp -a "$$os_sdk/netinclude/." "$$dest/amigaos4/include/"; \
		fi; \
		cp -a "$$os_include/." "$$dest/amigaos4/include/"; \
		if [ -d "$$os_sdk/lib" ]; then \
			cp -a "$$os_sdk/lib/." "$$dest/amigaos4/lib/"; \
		fi; \
	fi; \
	install -m 644 "$$libgcc" "$$gcc_lib/libgcc_eh.a" "$$runtime/"; \
	stage=$$(mktemp -d "$$runtime/.sdk.XXXXXX"); \
	trap 'rm -rf "$$stage"' EXIT; \
	trap 'exit 1' HUP INT TERM; \
	"$$ar" rcs "$$stage/libgthr-amigaos-single.a" "$$gcc_lib/gthr-amigaos-single.o"; \
	mv -f "$$stage/libgthr-amigaos-single.a" "$$runtime/"

######################################################################
# Rust

.PHONY: rust rust-sdk amigaos4-rustc amigaos4-rust-std amigaos4-rust-install amigaos4-rust-check

$(DOWNLOADDIR)/$(ARCHIVE_RUST): | $(DOWNLOADDIR)
	@echo "Downloading Cross : Rust nightly $(RUST_NIGHTLY)"
	@set -e; \
	archive=$$(mktemp "$@.XXXXXX"); \
	trap 'rm -f "$$archive"' EXIT; \
	trap 'exit 1' HUP INT TERM; \
	wget -O "$$archive" "$(RUST_URL)"; \
	printf '%s  %s\n' "$(RUST_SHA256)" "$$archive" | sha256sum --check; \
	mv -f "$$archive" "$@"

ifeq ($(origin AMIGAOS4_RUST_SRC),file)
ifeq ($(wildcard $(AMIGAOS4_RUST_SRC)/src/version),)
$(AMIGAOS4_RUST_SRC)/src/version: | $(DOWNLOADDIR)/$(ARCHIVE_RUST)
	@echo "Preparing Cross : Rust nightly $(RUST_NIGHTLY)"
	@set -e; \
	printf '%s  %s\n' "$(RUST_SHA256)" "$(DOWNLOADDIR)/$(ARCHIVE_RUST)" | sha256sum --check; \
	mkdir -p "$(TMPDIR)"; \
	stage=$$(mktemp -d "$(TMPDIR)/rust-src.XXXXXX"); \
	trap 'rm -rf "$$stage"' EXIT; \
	trap 'exit 1' HUP INT TERM; \
	tar -xmJf "$(DOWNLOADDIR)/$(ARCHIVE_RUST)" -C "$$stage" --strip-components=1; \
	test -f "$$stage/src/version"; \
	mv -T "$$stage" "$(AMIGAOS4_RUST_SRC)"

amigaos4-rustc amigaos4-rust-std: | $(AMIGAOS4_RUST_SRC)/src/version
endif
endif

rust-sdk: sdk

amigaos4-rustc:
	sh "$(DATADIR)/rust/build-amiga-rustc.sh" "$(abspath $(AMIGAOS4_RUST_SRC))" \
		"$(abspath $(AMIGAOS4_RUST_LLVM_CONFIG))" "$(abspath $(AMIGAOS4_RUST_BUILD))" \
		"$(if $(AMIGAOS4_RUST_BOOTSTRAP),$(abspath $(AMIGAOS4_RUST_BOOTSTRAP)))" "$(JOBS)"

ifeq ($(origin AMIGAOS4_RUSTC),file)
amigaos4-rust-std: amigaos4-rustc
endif

amigaos4-rust-std: rust-sdk
	sh "$(DATADIR)/rust/build-amiga-std.sh" "$(AMIGAOS4_CARGO)" "$(AMIGAOS4_RUSTC)" \
		"$(abspath $(CROSSDIR))/bin/clang" "$(abspath $(AMIGAOS4_RUST_SRC))" \
		"$(abspath $(AMIGAOS4_STD_SYSROOT))" "$(abspath $(AMIGAOS4_RUST_SMOKE))" "$(AMIGAOS4_RUST_TARGET)"

rust: amigaos4-rust-std

rust amigaos4-rust-install:
	sh "$(DATADIR)/rust/install-toolchain.sh" "$(AMIGAOS4_RUSTC)" "$(AMIGAOS4_CARGO)" \
		"$(abspath $(AMIGAOS4_STD_SYSROOT))" "$(abspath $(CROSSDIR))" "$(AMIGAOS4_RUST_TARGET)"

amigaos4-rust-check:
	@set -e; \
	work=$$(mktemp -d); \
	trap 'rm -rf "$$work"' EXIT; \
	trap 'exit 1' HUP INT TERM; \
	cp -R "$(dir $(AMIGAOS4_RUST_TARGET))rust-std-smoke" "$$work/project"; \
	export PATH="$(abspath $(CROSSDIR))/bin:$$PATH"; \
	export CARGO_HOME="$$work/cargo"; \
	export RUSTC="$(abspath $(CROSSDIR))/bin/rustc" RUSTC_BOOTSTRAP=1; \
	"$(abspath $(CROSSDIR))/bin/cargo" -Z json-target-spec build --offline \
		--manifest-path "$$work/project/Cargo.toml" --target-dir "$$work/build" \
		--target "$(abspath $(CROSSDIR))/share/rust/targets/$(AMIGAOS4_TARGET).json"; \
	"$(abspath $(CROSSDIR))/bin/llvm-readobj" --file-headers \
		"$$work/build/$(AMIGAOS4_TARGET)/debug/amigaos4-rust-std-smoke" > "$$work/headers"; \
	grep -Fx 'Format: elf32-powerpc' "$$work/headers"; \
	grep -F 'DataEncoding: BigEndian' "$$work/headers"

######################################################################
