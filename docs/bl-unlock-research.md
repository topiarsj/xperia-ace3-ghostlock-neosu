> **⚠️ AI-GENERATED NOTICE**：本文由 AI（WorkBuddy）生成并整理，已隐去个人隐私信息，仅作研究记录。

# A203SO (Xperia Ace III / PDX-226, Y!mobile, SM4350 holi) BL 解锁方案调研
调研时间：2026-12-31 · 基于 Sony 官方文档、bootloader-unlock-wall-of-shame、xperable 项目、Qualcomm 论坛与社区资料

## 一、结论速览

| 路径 | 可行性 | 说明 |
|---|---|---|
| A. Sony 官方解锁 | ❌（待自检确认） | 日版运营商机型 `Bootloader unlock allowed` 出厂即 No，官方解锁码服务器按 IMEI 签发，日版机型不在支持名单 |
| B. qUnlockTool 等付费改 TA | ⚠️ 不建议 | 只在 Xperia 1 II (SOG01)/5 II (SOG02) 有成功报告，SM4350/PDX-226 无任何案例，纯赌 credits（$21-35） |
| C. 社区 ABL 漏洞（xperable / CVE-2021-1931） | ❌ | 仅支持 Yoshino(MSM8998)/Tama(SDM845)，无 holi 目标代码 |
| D. EDL firehose（9008） | ❌ | firehose 需 OEM 签名，Sony 签名的 SM4350 programmer 无公开版本 |
| E. 已有 live root 改 vbmeta+boot 绕 AVB | ⚠️ 唯一可尝试 | 依赖 S1 Boot 是否尊重 vbmeta 验证关闭标志，失败可用 Newflasher 刷回官方固件救砖 |
| F. 保持现状（GhostLock + LKM 自动恢复） | ✅ 已实现 | `auto_recover_watch.sh` + `post_reboot.sh`，USB 常连即可自动恢复 |

## 二、自检（零风险，先做）

1. 拨号 `*#*#7378423#*#*` → Service info → Configuration → Rooting Status
   - `Bootloader unlock allowed: Yes` → 可走官方流程（日版几乎不可能，但必须确认）
   - `No` 或菜单缺失 → 官方路径关闭
2. 关机后按住音量上+插 USB 进入 fastboot（蓝灯），PC `fastboot getvar all` 记录输出（只读，安全）

## 三、路径 E 详细方案（唯一值得动手的尝试）

原理：利用现有 GhostLock live root，直接在运行中的系统里用 dd 写块设备（BL 只在启动时校验，不校验来自内核的写入）。尝试顺序：

### 第 0 步：准备救砖兜底（必做）
- 官方固件已有：`<本地官方固件目录 A203SO_Y-mobile_JP_63.2.D.1.151>`
- 下载 Newflasher（Sony 官方 flash 工具的开源版，锁定 BL 也能刷官方固件，绿灯模式）
- root 下备份关键分区到 PC：
  ```
  /data/local/tmp/cve-2026-43499-root -c 'mkdir /data/local/tmp/backup; cd /dev/block/bootdevice/by-name; for p in boot_a boot_b vbmeta_a vbmeta_b vbmeta_system_a vbmeta_system_b vendor_boot_a vendor_boot_b; do dd if=$p of=/data/local/tmp/backup/$p.img; done; chmod -R 755 /data/local/tmp/backup'
  ```
  然后 `adb pull` 到本地。

### 第 1 步：改 vbmeta 关闭验证
- 用 avbtool 给 vbmeta_a/b 置位 `AVB_VBMETA_IMAGE_FLAGS_VERIFICATION_DISABLED`（ionavbtool/avbtool `--disable-verity --disable-verification` 重签或直接改 header flags 位 0x3）
- dd 写回 vbmeta 分区，重启观察：
  - 能开机 → S1 Boot 尊重标志位，进第 2 步
  - 卡 logo / 拒绝启动 → 用 Newflasher 刷回官方 boot+vbmeta（救砖），E 路线终结

### 第 2 步：刷 Magisk 修补的 boot
- 从固件提取 boot_a.img，Magisk App 修补后写回 → 重启 → 开机出现 Magisk 即持久 root
- 注意：修补 boot 会让 Play Integrity 的 hardware attestation 失效（银行 App 等），且此时 BL 仍显示 locked

### 风险与代价
- 失败场景可恢复（Newflasher 官方固件刷写不依赖 BL 解锁），但 userdata 可能需格式化
- 不擦 TA/DRM（没有解锁动作），相机/Widevine 理论上无损——前提是不走 fastboot oem unlock
- 全程不要执行 `fastboot oem unlock`（会擦 TA 且日版会被拒）

## 四、建议

1. 先做第二节自检并回传 Rooting Status 截图。
2. 日常使用保持 F 路线（已就绪的自动恢复脚本）。
3. 想要持久化时按第三节执行第 0/1 步（先备份+先改 vbmeta，先不动 boot），确认能开机再进第 2 步。
4. 不要花钱买 qUnlockTool 类服务，不要拆机短接 EDL（无签名 firehose，写不进去）。
