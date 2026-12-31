#!/bin/bash
# [AI-GENERATED] 本文件由 AI（WorkBuddy）生成，仅作个人研究记录。
# usage: compile_one.sh <src.c> <out.o>
set -e
NDK="/path/to/android-root/android-ndk-r29/toolchains/llvm/prebuilt/windows-x86_64/bin/clang.exe"
CLIB=$(ls -d "/path/to/android-root/android-ndk-r29/toolchains/llvm/prebuilt/windows-x86_64/lib/clang/"*/include | head -1)
KH="/path/to/android-root/ksu-attempt/kheaders"
KC="/path/to/android-root/nekosu-src/kernel"
SEL="/path/to/android-root/ksu-attempt/aosp_selinux"
SRC="$1"; OUT="$2"
BASE=$(basename "$SRC" .c)
"$NDK" --target=aarch64-linux-android30 -nostdinc -isystem "$CLIB" \
  -D__KERNEL__ -DMODULE -DKBUILD_MODNAME='"kernelsu"' -DKBUILD_BASENAME="\"$BASE\"" -DKBUILD_MODFILE='"kernelsu"' \
  -DCONFIG_KSU_TRACEPOINT_HOOK=1 -DCONFIG_KSU_MULTI_MANAGER_SUPPORT=1 \
  -DKSU_VERSION=40070 -DKSU_VERSION_FULL='"v1.0.0-ac155b2e@NekoSU"' \
  -DCONFIG_ARM64 -DCONFIG_64BIT -DCONFIG_CC_IS_CLANG -DCONFIG_CLANG_VERSION=110002 -DCONFIG_GCC_VERSION=0 \
  -include "$KH/include/linux/kconfig.h" \
  -I "$KH/arch/arm64/include" -I "$KH/arch/arm64/include/generated" \
  -I "$KH/arch/arm64/include/uapi" -I "$KH/arch/arm64/include/generated/uapi" \
  -I "$KH/include" -I "$KH/include/generated" -I "$KH/include/uapi" -I "$KH/include/generated/uapi" \
  -I "$KC" -I "$KC/include" -I "$SEL" \
  -mno-outline-atomics -mno-implicit-float -Wno-everything \
  -O2 -fno-pic -fno-pie -fstack-protector-strong -fno-asynchronous-unwind-tables -fno-unwind-tables \
  -fno-omit-frame-pointer -c "$SRC" -o "$OUT"
