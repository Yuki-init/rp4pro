#!/bin/bash
# Read-only: proves the build targets aarch64 and lists the installed cross tools.
O=/root/rp4/kbuild
echo "== pacman packages"; pacman -Q aarch64-linux-gnu-gcc aarch64-linux-gnu-binutils aarch64-linux-gnu-glibc clang lld llvm android-tools qemu-user-static dtc bc cpio
echo "== .config arch"; grep -E "^CONFIG_(ARM64|X86_64|X86)=|^CONFIG_CC_VERSION_TEXT|^CONFIG_CLANG_VERSION" $O/.config
echo "== compiler target in build cmd"; f=$(ls $O/init/.main.o.cmd 2>/dev/null) && grep -oE "\-\-target=[a-z0-9_-]+" $f | head -1
echo "== object files"; for f in $O/init/main.o $O/vmlinux $O/arch/arm64/boot/Image /root/rp4/out/busybox; do [ -e "$f" ] && file -b "$f" | cut -c1-90 | sed "s|^|$(basename $f): |"; done
