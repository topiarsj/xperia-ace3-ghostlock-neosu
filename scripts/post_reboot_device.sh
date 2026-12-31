#!/system/bin/sh
# [AI-GENERATED] 本文件由 AI（WorkBuddy）生成，仅作个人研究记录。
# 设备端自动恢复脚本（供 Shizuku / 无线调试 shell 域调用，无需 PC）
# 用法：在 Shizuku 授权的自动化 App 中执行 sh /data/local/tmp/post_reboot_device.sh
D=/data/local/tmp
PKG=com.nekosu
LOG=$D/auto_recover_device.log

echo "[$(date)] start" >> "$LOG"

# 1. 若 kernelsu 已加载，只做管理器/SELinux 收尾
if ! grep -q kernelsu /proc/modules; then
  # 2. GhostLock 提权（必须 uid=2000 shell 域）
  (cd "$D" && \
    KSNITCH_DBG=1 READINESS_PAUSE=1 READINESS_PTE_MB=4096 READINESS_WATCHDOG=1 \
    EXPLOIT_ATTEMPTS=1 P0_ATTEMPT_TIMEOUT_SEC=180 EXPLOIT_ATTEMPT_TIMEOUT_SEC=240 \
    LD_PRELOAD=$D/ghostlock-pdx226.so /system/bin/id) >> "$LOG" 2>&1
  # 3. 加载自编译内核模块
  $D/cve-2026-43499-root -c "echo 1 > /proc/sys/kernel/kptr_restrict; $D/replicate_load $D/kernelsu_fixed.ko" >> "$LOG" 2>&1
fi

# 4. 注册动态管理器签名、恢复强制模式、重启管理器
APK=$(pm path "$PKG" | head -1 | sed 's/^package://')
$D/cve-2026-43499-root -c "/data/adb/ksud kernel dynamic-manager set-apk $APK; setenforce 1; am force-stop $PKG; am start -n $PKG/.ui.MainActivity >/dev/null 2>&1" >> "$LOG" 2>&1

echo "[$(date)] check: $(su -c id 2>&1)" >> "$LOG"
