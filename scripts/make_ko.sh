#!/bin/bash
# [AI-GENERATED] 本文件由 AI（WorkBuddy）生成，仅作个人研究记录。
# Link already-compiled objects into kernelsu.ko and apply symbol name fixes
set -e
ROOT="/path/to/android-root"
BIN="$ROOT/android-ndk-r29/toolchains/llvm/prebuilt/windows-x86_64/bin"
NDK="$BIN/clang.exe"
CLIB=$(ls -d "$ROOT/android-ndk-r29/toolchains/llvm/prebuilt/windows-x86_64/lib/clang/"*/include | head -1)
KH="$ROOT/ksu-attempt/kheaders"
KC="$ROOT/nekosu-src/kernel"
SEL="$ROOT/ksu-attempt/aosp_selinux"
BUILD="$ROOT/ksu-attempt/build"

DEFS='-D__KERNEL__ -DMODULE -DKBUILD_MODNAME="kernelsu" -DKBUILD_MODFILE="kernelsu" -DCONFIG_KSU_TRACEPOINT_HOOK=1 -DCONFIG_KSU_MULTI_MANAGER_SUPPORT=1 -DKSU_NO_PREINIT=1 -DKSU_VERSION=40070 -DKSU_VERSION_FULL="v1.0.0-ac155b2e@NekoSU" -DCONFIG_ARM64 -DCONFIG_64BIT -DCONFIG_CC_IS_CLANG -DCONFIG_CLANG_VERSION=110002 -DCONFIG_GCC_VERSION=0 -DKSU_COMPAT_HAS_CURRENT_SID -DKSU_COMPAT_HAS_SELINUX_STATE -DKSU_OPTIONAL_KERNEL_READ -DKSU_OPTIONAL_KERNEL_WRITE -DKSU_OPTIONAL_SELINUX_INODE -DKSU_OPTIONAL_SELINUX_CRED -DKSU_UL_HAS_FILE_INODE -DKSU_COMPAT_HAS_NS_GET_PATH -DKSU_COMPAT_HAS_MODERN_DENTRY_OPEN -DKSU_HAS_MODERN_EXT4 -DKSU_HAS_FOP_READ_ITER -DKSU_HAS_ITERATE_DIR -DKSU_HAS_MODERN_STATIC_KEY_INTERFACE -DKSU_HAS_D_INODE -DKSU_HAS_INODE_LOCK_UNLOCK -DKSU_COMPAT_HAS_OVERFLOW_H -DKSU_HAS_MODERN_PROC_NS -DKSU_COMPAT_HAS_POLICYDB_CONFIG_ANDROID_NETLINK_ROUTE -DKSU_COMPAT_HAS_POLICYDB_CONFIG_ANDROID_NETLINK_GETNEIGH -DKSU_COMPAT_HAS_MODERN_POLICYDB -DKSU_COMPAT_HLIST_FOR_SECURITY_HOOK_LIST -DKSU_COMPAT_SETPROCATTR_USE_NEW_PROTOTYPE -DKSU_COMPAT_REQUIRE_PROVIDE_LSM_NAME -DKSU_COMPAT_HAS_EXTENDED_PERMS -DKSU_COMPAT_HAS_CONTEXT_ADD_HASH -DKSU_COMPAT_HAS_STRICTER_MLS_CONTEXT_TO_SID -DKSU_COMPAT_NO_POST_EXECVE_HOOK -DKSU_COMPAT_HAS_KERNEL_PARAM_OPS_FL_NOARG'
INC="-nostdinc -isystem $CLIB -include $KH/include/linux/kconfig.h -I $BUILD -I $KH/arch/arm64/include -I $KH/arch/arm64/include/generated -I $KH/arch/arm64/include/uapi -I $KH/arch/arm64/include/generated/uapi -I $KH/include -I $KH/include/generated -I $KH/include/uapi -I $KH/include/generated/uapi -I $KC -I $KC/include -I $SEL"
CF="-target aarch64-linux-android30 -mno-outline-atomics -mno-implicit-float -Wno-everything -Wno-error=implicit-function-declaration -mcmodel=large -O2 -fno-pic -fno-pie -mstack-protector-guard=global -fstack-protector-strong -fno-asynchronous-unwind-tables -fno-unwind-tables -fno-omit-frame-pointer"

"$NDK" $CF $DEFS $INC -DKBUILD_BASENAME='"mod"' -c "$BUILD/mod.c" -o "$BUILD/mod.o"
"$NDK" -target aarch64-linux-android30 -Wno-everything -c "$BUILD/cfi_stub.c" -o "$BUILD/cfi_stub.o"

cd "$ROOT/ksu-attempt"
"$BIN/ld.lld.exe" -r -m aarch64linux -o "$BUILD/kernelsu.ko" "$BUILD/mod.o" "$BUILD/cfi_stub.o" \
  $(cd "$BUILD" && ls core/*.o policy/*.o feature/*.o hook/*.o hook/arm64/*.o manager/*.o compat/*.o infra/*.o runtime/*.o selinux/*.o sulog/*.o supercall/*.o | sed "s|^|$BUILD/|" | tr '\n' ' ')
python patch_symbols.py "$BUILD/kernelsu.ko" "$BUILD/kernelsu_fixed.ko"
ls -la "$BUILD/kernelsu_fixed.ko"
