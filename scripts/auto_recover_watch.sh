#!/bin/bash
# [AI-GENERATED] 本文件由 AI（WorkBuddy）生成，仅作个人研究记录。
# Windows 常驻监听：设备一上线就自动执行 post_reboot.sh
# 用法： bash auto_recover_watch.sh
# 保持 PC 与手机 USB 连接；手机每次重启后无需人工输入命令。
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG="$DIR/auto_recover.log"
MAX_CYCLE=5
cycle=0

log() { echo "[$(date '+%F %T')] $*" | tee -a "$LOG"; }

log "watch started"
while true; do
  # 等待 adb 设备出现（USB 插拔/重启会自动重新枚举）
  MSYS_NO_PATHCONV=1 adb wait-for-device >/dev/null 2>&1

  # 等待系统开机完成
  ready=0
  for i in $(seq 1 100); do
    bc=$(MSYS_NO_PATHCONV=1 adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r\n')
    if [ "$bc" = "1" ]; then ready=1; break; fi
    MSYS_NO_PATHCONV=1 adb wait-for-device >/dev/null 2>&1
    sleep 2
  done
  if [ "$ready" != "1" ]; then
    log "boot not completed, wait again"
    sleep 10
    continue
  fi

  # 若 kernelsu 已加载则跳过
  loaded=$(MSYS_NO_PATHCONV=1 adb shell "grep -c kernelsu /proc/modules 2>/dev/null" | tr -d '\r\n')
  if [ "$loaded" != "0" ]; then
    log "kernelsu already loaded, skip"
    sleep 30
    continue
  fi

  cycle=$((cycle+1))
  log "=== recovery cycle $cycle start ==="
  bash "$DIR/post_reboot.sh" >> "$LOG" 2>&1
  rc=$?
  sleep 3
  loaded=$(MSYS_NO_PATHCONV=1 adb shell "grep -c kernelsu /proc/modules 2>/dev/null" | tr -d '\r\n')
  suid=$(MSYS_NO_PATHCONV=1 adb shell "su -c id 2>/dev/null" | tr -d '\r\n')
  if [ "$loaded" != "0" ] && echo "$suid" | grep -q "uid=0"; then
    log "=== recovery OK (cycle=$cycle) ==="
    cycle=0
  else
    log "=== recovery FAILED (cycle=$cycle rc=$rc loaded=$loaded su='$suid') ==="
    if [ "$cycle" -ge "$MAX_CYCLE" ]; then
      log "reached MAX_CYCLE=$MAX_CYCLE; if device is hung, long-press power to reboot, then watcher will retry"
    fi
  fi
  sleep 20
done
