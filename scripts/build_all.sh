#!/bin/bash
# [AI-GENERATED] 本文件由 AI（WorkBuddy）生成，仅作个人研究记录。
ROOT="/path/to/android-root"
NDK="$ROOT/android-ndk-r29/toolchains/llvm/prebuilt/windows-x86_64/bin/clang.exe"
CLIB=$(ls -d "$ROOT/android-ndk-r29/toolchains/llvm/prebuilt/windows-x86_64/lib/clang/"*/include | head -1)
KH="$ROOT/ksu-attempt/kheaders"
KC="$ROOT/nekosu-src/kernel"
SEL="$ROOT/ksu-attempt/aosp_selinux"
BUILD="$ROOT/ksu-attempt/build"
OBJS="
core/init.c
policy/allowlist.c
policy/app_profile.c
policy/feature.c
feature/sucompat.c
feature/kernel_umount.c
feature/sulog.c
feature/adb_root.c
feature/selinux_hide.c
feature/avc_spoof.c
feature/shell_su_adb_only.c
feature/module_blacklist.c
feature/mount_renumber.c
feature/proc_hide.c
feature/usb_debug_spoof.c
feature/getppid_clamp.c
feature/dynamic_manager.c
hook/setuid_hook.c
hook/syscall_hook_manager.c
hook/syscall_event_bridge.c
hook/tp_marker.c
hook/arm64/syscall_hook.c
hook/arm64/patch_memory.c
manager/apk_sign.c
manager/hidden_manager.c
manager/stealth.c
manager/throne_tracker.c
manager/manager.c
manager/pkg_observer.c
compat/kernel_compat.c
compat/apatch_conflict.c
infra/su_mount_ns.c
infra/seccomp_cache.c
infra/file_wrapper.c
infra/event_queue.c
infra/btf_parser.c
infra/symbol_resolver.c
runtime/boot_event.c
runtime/ksud_integration.c
selinux/selinux.c
selinux/sepolicy.c
selinux/rules.c
sulog/event.c
sulog/fd.c
supercall/dispatch.c
supercall/perm.c
supercall/supercall.c
"
DEFS="-D__KERNEL__ -DMODULE -DKBUILD_MODNAME=\"kernelsu\" -DKBUILD_MODFILE=\"kernelsu\""
DEFS="$DEFS -DCONFIG_KSU_TRACEPOINT_HOOK=1 -DCONFIG_KSU_MULTI_MANAGER_SUPPORT=1 -DKSU_NO_PREINIT=1"
DEFS="$DEFS -DKSU_VERSION=40070 -DKSU_VERSION_FULL=\"v1.0.0-ac155b2e@NekoSU\""
DEFS="$DEFS -DCONFIG_ARM64 -DCONFIG_64BIT -DCONFIG_CC_IS_CLANG -DCONFIG_CLANG_VERSION=110002 -DCONFIG_GCC_VERSION=0"
DEFS="$DEFS -DKSU_COMPAT_HAS_CURRENT_SID -DKSU_COMPAT_HAS_SELINUX_STATE"
DEFS="$DEFS -DKSU_OPTIONAL_KERNEL_READ -DKSU_OPTIONAL_KERNEL_WRITE"
DEFS="$DEFS -DKSU_OPTIONAL_SELINUX_INODE -DKSU_OPTIONAL_SELINUX_CRED"
DEFS="$DEFS -DKSU_UL_HAS_FILE_INODE -DKSU_COMPAT_HAS_NS_GET_PATH -DKSU_COMPAT_HAS_MODERN_DENTRY_OPEN"
DEFS="$DEFS -DKSU_HAS_MODERN_EXT4 -DKSU_HAS_FOP_READ_ITER -DKSU_HAS_ITERATE_DIR"
DEFS="$DEFS -DKSU_HAS_MODERN_STATIC_KEY_INTERFACE -DKSU_HAS_D_INODE -DKSU_HAS_INODE_LOCK_UNLOCK"
DEFS="$DEFS -DKSU_COMPAT_HAS_OVERFLOW_H -DKSU_HAS_MODERN_PROC_NS"
DEFS="$DEFS -DKSU_COMPAT_HAS_POLICYDB_CONFIG_ANDROID_NETLINK_ROUTE -DKSU_COMPAT_HAS_POLICYDB_CONFIG_ANDROID_NETLINK_GETNEIGH"
DEFS="$DEFS -DKSU_COMPAT_HAS_MODERN_POLICYDB -DKSU_COMPAT_HLIST_FOR_SECURITY_HOOK_LIST"
DEFS="$DEFS -DKSU_COMPAT_SETPROCATTR_USE_NEW_PROTOTYPE -DKSU_COMPAT_REQUIRE_PROVIDE_LSM_NAME"
DEFS="$DEFS -DKSU_COMPAT_HAS_EXTENDED_PERMS -DKSU_COMPAT_HAS_CONTEXT_ADD_HASH -DKSU_COMPAT_HAS_STRICTER_MLS_CONTEXT_TO_SID"
DEFS="$DEFS -DKSU_COMPAT_NO_POST_EXECVE_HOOK -DKSU_COMPAT_HAS_KERNEL_PARAM_OPS_FL_NOARG"

INC="-nostdinc -isystem $CLIB -include $KH/include/linux/kconfig.h"
INC="$INC -I $BUILD -I $KH/arch/arm64/include -I $KH/arch/arm64/include/generated"
INC="$INC -I $KH/arch/arm64/include/uapi -I $KH/arch/arm64/include/generated/uapi"
INC="$INC -I $KH/include -I $KH/include/generated -I $KH/include/uapi -I $KH/include/generated/uapi"
INC="$INC -I $KC -I $KC/include -I $SEL"

CFLAGS="-target aarch64-linux-android30 -mno-outline-atomics -mno-implicit-float -Wno-everything"
CFLAGS="$CFLAGS -Wno-error=implicit-function-declaration -Wno-error=int-conversion -Wno-error=incompatible-pointer-types"
CFLAGS="$CFLAGS -mcmodel=large -O2 -fno-pic -fno-pie -mstack-protector-guard=global -fstack-protector-strong -fno-asynchronous-unwind-tables -fno-unwind-tables -fno-omit-frame-pointer"

mkdir -p "$BUILD"
FAIL=0
for f in $OBJS; do
  out="$BUILD/${f%.c}.o"
  mkdir -p "$(dirname "$out")"
  base=$(basename "$f" .c)
  if ! "$NDK" $CFLAGS $DEFS $INC -DKBUILD_BASENAME="\"$base\"" -c "$KC/$f" -o "$out" 2> "$BUILD/${base}.err"; then
    echo "FAIL $f"
    head -12 "$BUILD/${base}.err"
    FAIL=1
  else
    echo "ok   $f"
  fi
done
echo "FAIL=$FAIL"
