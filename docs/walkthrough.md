# 今天的完整思路与步骤（2026-12-31 ~ 2027-01-01）

> 本文由 AI 生成（见仓库根目录 NOTICE.md），记录在 **Xperia Ace III（A203SO，BL 锁定，SM4350）**
> 上完成「GhostLock 免解锁提权 → 自编译 NekoSU KernelSU LKM → late-load 激活管理器 →
> 重启后一键恢复」的全过程，包括所有踩过的坑和根因分析。

---

## 0. 起点与目标

- 设备：Xperia Ace III（A203SO / PDX-226，SM4350 holi），Android 14 `63.2.D.1.151`，内核 `5.4.289-qgki`，BL 锁定。
- 初始只有 `adb shell`（`uid=2000 shell`）。
- 目标：拿 root、装 KernelSU 并让管理器真正工作（越狱模式/late-load，因为 BL 锁上没法刷 boot）。
- 用户已明确：不要求开机自动生效（BL 锁定下做不到），接受「每次重启手动/半自动恢复」。
- 约束：不能动 boot 分区，不接受通过「解锁 BL」的方案。

---

## 1. 阶段 A：GhostLock（CVE-2026-43499）拿到瞬时 root 通道

### 用法（在设备端以 shell uid 运行）

```bash
cd /data/local/tmp && \
KSNITCH_DBG=1 READINESS_PAUSE=1 READINESS_PTE_MB=4096 READINESS_WATCHDOG=1 \
EXPLOIT_ATTEMPTS=1 P0_ATTEMPT_TIMEOUT_SEC=180 EXPLOIT_ATTEMPT_TIMEOUT_SEC=240 \
LD_PRELOAD=/data/local/tmp/ghostlock-pdx226.so /system/bin/id
```

### 成功标志

```
[OVERLAY] readiness-cow ret=... overlay=1 ...
[+] pipe physrw pid=... done=1 root=1 kaslr=1 read_ok=1 write_ok=1 rw64=1/1 uid=2000->0
[+] stability keeper pid=... retaining reclaimed kernel pages
[+] exploit completed attempt=1/1
```

### 关键性质（今天反复验证得到的经验）

1. **所有 root 命令通过 keeper 通道执行**：
   `/data/local/tmp/cve-2026-43499-root -c '...'` 可以拿到
   `uid=0(root) context=u:r:kernel:s0`。需要先 `echo 1 > /proc/sys/kernel/kptr_restrict`。
2. **keeper 通道是「短命」的**：exploit 成功后的几秒内 `-c` 还能用（可连做 2~3 条），
   之后统一报 `su: connect daemon: Permission denied`。
   → 所以后续要做的事必须**合并**，见阶段 E。
3. **概率性失败，分两种**：
   - **干净失败**：`exploit failed status=1`、`root=0`，设备一切正常，还能继续试；
   - **挂死**：日志停在半截、`adb` 掉线、屏幕没反应，只能**长按电源键强制重启**。
4. **模块已加载的状态下重跑 GhostLock 基本不稳定**（连续干净失败或挂死），
   所以恢复流程一定要在「重启后的干净状态」先跑 exploit，再去加载模块。

---

## 2. 阶段 B：为什么预编译的 `android11-5.4_kernelsu.ko` 不能用

最初尝试直接加载 NekoSU 发布的 `android11-5.4_kernelsu.ko`（5.4.302 预编译），遇到四连坑：

| # | 现象 | 根因 | 结论 |
|---|---|---|---|
| 1 | `cfi_failure (target: kernelsu_init+0x0/0x170)` 直接 panic | 设备 `CONFIG_CFI_CLANG=y`，内核 `cfi_init()` 无条件用 `find_kallsyms_symbol_value(mod,"__cfi_check")` 覆盖 `mod->cfi_check`；模块不带该符号时慢路径校验失败 | 必须提供**页对齐的 `__cfi_check` 符号**（`.text` 段） |
| 2 | v4.ko 把桩塞在 `cfi_check` 偏移 0x108 无效 | 同上，`cfi_init()` 会覆盖，不能用「填字段」的捷径 | 老路作废 |
| 3 | `phys_from_virt` 读 `init_mm+0x40` 越界 panic | 设备 `struct mm_struct.pgd` 在 **0x48**，预编译 KO 里按 0x40 编 | 结构/偏移必须按设备真实内核来 |
| 4 | `__this_module` / `init` 偏移错位 | 设备 `struct module` 因 `CONFIG_CFI_CLANG` 多了 `cfi_check` 字段：实测 `init=0x178`、`exit=0x338`、`cfi_check=0x108`、`sizeof=0x380`；预编译 KO 是 `init=0x170` | **决定自编译** |

### 怎么拿到设备真实布局

用设备上的 `/sys/kernel/kheaders.tar.xz`（内核头文件）解出 `kheaders/`，
配合 NDK clang 编译 `offsetof` 探针（`module_offsets.c` / `module_offsets2.c` / `mm_probe.c`），
读 `.rodata` 拿到 `struct module`、`mm_struct` 等关键偏移。

---

## 3. 阶段 C：用设备 kheaders + NekoSU 源码自编译 `kernelsu.ko`

### 源与工具

- 内核模块源码：NekoSU 仓库 `kernel/` 下 40+ 个 `.c`；
- 头文件：从设备 `/sys/kernel/kheaders.tar.xz` 解出的 `kheaders/`；
- 编译器：Android NDK r29 clang；链接：`ld.lld -r`。

### 编译参数（关键几项）

```
-mcmodel=large -fno-pic -fno-pie -O2 \
-fstack-protector-strong -mstack-protector-guard=global \
-CONFIG_CFI_CLANG -DCONFIG_CFI_CLANG_SHADOW \  (与 kheaders 自动生成配置一致)
```

- `-mstack-protector-guard=global`：默认 android 目标是 per-thread 保护，会引用设备不存在的
  `__stack_chk_guard`，改成 global 才正常（否则加载后访问 `__stack_chk_guard` panic）。
- 宏定义：`KSU_VERSION=40070`、`KSU_VERSION_FULL="v1.0.0-ac155b2e@NekoSU"`、
  `CONFIG_KSU_TRACEPOINT_HOOK=1`、`CONFIG_KSU_MULTI_MANAGER_SUPPORT=1`、`KSU_NO_PREINIT=1`、一批 `KSU_COMPAT_*`。
- compat syscall 头：`build/compat/syscall_no.h` 由 AOSP `unistd32.h` 生成（`__NR_compat32_*`）。
- SELinux 内部头：`gen_selinux_headers.py` 从 AOSP 5.4 源生成 `flask.h` / `av_permissions.h`。

### 让模块加载器接受的补丁（`build/cfi_stub.c`、`build/mod.c`）

1. **CFI 桩**：`.text.cfistub` 段，`.balign 4096`，符号 `__cfi_check: ret`（页对齐）。
2. **`__versions` 空段**：`CONFIG_MODVERSIONS=y` 下模块必须有 `__versions`；为空时
   `check_version()` 只 `warn_once("no symbol version for module_layout")` 并放行。
3. **`.plt` / `.init.plt` 空段**：arm64 模块加载器会检查（否则报 `module PLT section(s) missing`）。
4. **`__this_module`**：标准 `.gnu.linkonce.this_module` 段，指向 `init_module` / `cleanup_module`。
5. **符号名修补**（`patch_symbols.py`）：3 个设备 kallsyms 里不存在的 undefined 符号在 `.strtab`
   里原地改名：
   - `strncpy_from_user_nofault` → `strncpy_from_unsafe_user`
   - `copy_from_user_nofault` → `probe_user_read`
   - `copy_to_user_nofault` → `probe_user_write`

### 链接与加载

- `make_ko.sh`：`ld.lld -r *.o -o build/kernelsu.ko` + `python patch_symbols.py`。
- 加载器 `replicate_load`（C 源码在 `scripts/replicate_load.c`）：
  1. 读 `/proc/kallsyms`（需 root 先 `echo 1 > /proc/sys/kernel/kptr_restrict`）；
  2. 把模块里 227 个 `SHN_UNDEF` 符号绑成 `SHN_ABS` + 真实地址；
  3. `syscall(105 /* init_module */, buf, size, "allow_shell=1 block_modules=vr,vklp,oplus_secure_guard,oplus_secure_guard_new,mkp")`。
- 加载成功后 `grep kernelsu /proc/modules` 显示 `kernelsu ... Live`。

### 一个确认过的内核行为（解释为什么不能用 `initsize=0` 判断 init 是否跑过）

`do_init_module` 里 `if (mod->init != NULL) ret = do_one_initcall(mod->init);`
无论成功与否都会把 `init_layout.size` 清零，所以看 `initsize=0` 区分不了「跑了」与「init=NULL」。

---

## 4. 阶段 D：late-load / 越狱模式与「管理器未激活」

### 现象

模块加载、`su` 正常（`uid=0 context=u:r:ksu:s0`）之后，NekoSU 管理器界面仍显示
「**NekoSU 未激活 — 未检测到活动的 KernelSU 管理器**」。

### 根因

- 内核内置的管理器签名只有官方两套（tiann 官方、KOWX712），本机的 `NekoSU.apk` 是第三方签名
  （证书 318 字节 / `0x13e`，sha256 `e6b68402…d84d0`），内核不认识 → 管理器调
  `GET_MANAGER` 类 ioctl 失败（`is_manager()` 为 false）→ 显示「未激活」。
- 解法：**动态管理器**（`CONFIG_KSU_MULTI_MANAGER_SUPPORT=1`）。`ksud kernel dynamic-manager set-apk <apk>`
  走 `KSU_IOCTL_DYNAMIC_MANAGER`，权限 `only_root`。注册后内核：
  ```
  KernelSU: Crowning manager: com.nekosu uid=10280, signature_index=255
  KernelSU: dynamic manager added: size=0x13e, hash=e6b6840253ef5c04
  ```
  配置落盘 `/data/adb/ksu/.dynamic_manager`，下次 late-load 的 `booted_load()` 自动恢复。

### 顺带发现的「su 报 ENOENT」真相

- 内核 sucompat 在 shell 域访问 `/system/bin/su` 时把它重定向到 `/data/adb/ksud`；
  `/system/bin/su` 这个「文件」只是 stat/faccess/execve 重定向的幻影（`ls -l` 能看到，
  `cat` 报 `No such file or directory`）。
- 当 `/data/adb/ksud` 不存在（全新开机还没跑过 late-load）时重定向没有目标 → `su` 报 ENOENT。
- 但此时 `allow_shell=1` 已让 shell 域通过 `GRANT_ROOT`（`allowed_for_su`）授权，
  所以可以：
  ```bash
  printf 'id\nexit\n' | /data/local/tmp/neko_ksud debug su
  # → uid=0(root) context=u:r:ksu:s0
  ```
  拿一个不依赖系统 `su` / `ksud` 的 **root shell 管道**——这是最终版收尾脚本的基石。

---

## 5. 阶段 E：`post_reboot.sh` 的演化与最终版

### 演化（每一步都是被失败推到下一个）

1. v1：分开调用 exploit → `cve -c` 验证 → `cve -c` 加载 → `su -c` 收尾。
   - 问题：keeper 通道随时死，第 4 步 `su: connect daemon: Permission denied` 或干脆空输出。
2. v2：把 `setenforce` 提前、`su` 改成 shell 域直调 `ksud`。
   - 问题：ksud 路径 `/data/adb/ksud` 不存在（`inaccessible or not found`）。
3. **最终版（合并版）** 解决上面所有：
   - **exploit 和 `replicate_load` 放进同一条 `adb shell` 调用**；
   - 收尾统一用 `rosh()`（`neko_ksud debug su` 管道）→ 自动 `cp neko_ksud /data/adb/ksud`、
     `ln -sf`、`set-apk`、`setenforce 1`、重启管理器；
   - 失败重试策略：干净失败可直接重跑；挂死就长按电源键重启后再跑。

### 最终脚本执行的顺序（`scripts/post_reboot.sh`）

```
[0] 可选 --reboot：adb reboot → adb wait-for-device
[1] 等 sys.boot_completed=1
[2] 一条 adb shell 里：GhostLock exploit；然后 cve -c 'id; kptr_restrict=1;
    replicate_load kernelsu_fixed.ko; grep kernelsu /proc/modules'
[3] 检查模块已加载
[4] 检查 su（全新开机时可能 ENOENT，属预期，不影响）
[5] rosh()：装 ksud → 建软链 → ksud kernel dynamic-manager set-apk $APK
    → setenforce 1 → 重启管理器 → dynamic-manager get
[6] 验证：su -c 'id; getenforce'
```

成功输出示例（脱敏）：

```
[+] pipe physrw pid=... done=1 root=1 kaslr=1 read_ok=1 write_ok=1 rw64=1/1 uid=2000->0
[+] exploit completed attempt=1/1
uid=0(root) gid=0(root) context=u:r:kernel:s0
kernelsu 462848 0 - Live
size: 318, hash: e6b68402…d84d0
uid=0(root) context=u:r:ksu:s0
Enforcing
```

### 用法

```bash
bash post_reboot.sh            # 设备已在线
bash post_reboot.sh --reboot   # 先 adb reboot 再自动跑
```

> 注：脚本头部注释与部分中间步骤（如第 4 步的 su 检查）是为兼容/可观测性保留的，
> 新版收尾不依赖系统 `su`。

---

## 6. 自动触发（重启后不用手敲）

BL 锁定 + 无持久化 root 的前提下，系统侧没有能在开机瞬间自动跑 GhostLock 的入口
（改不了 `init.rc`，普通 App 也没有 `u:r:shell:s0` 权限）。所以只有两条现实路线：

- **方案 A（推荐，已实现）**：`scripts/auto_recover_watch.sh`——PC 常驻监听
  `adb wait-for-device` → 等开机完成 → 无模块则调 `post_reboot.sh` → 验证 su → 记日志。
  可放进 Windows 启动文件夹 / 任务计划。局限：PC 要开着、USB 要连着；
  GhostLock 挂死时需要人长按电源键。
- **方案 B**：Shizuku（设备端 shell 域）+ 自动化 App 开机触发 `scripts/post_reboot_device.sh`。
  局限：Shizuku 在 BL 锁定的机器上通常开机后需手动点一次启动。
- 方案 C（真正开机即生效）需要解 BL 刷修补 boot，与前提冲突，仅作记录，见 `bl-unlock-research.md`。

---

## 7. 今天踩过的坑（速查表）

| 现象 | 根因 | 处置 |
|---|---|---|
| `cfi_failure (target: kernelsu_init+0x0/0x170)` | 缺页对齐 `__cfi_check` 符号 | 自编译 + `cfi_stub.c` |
| v4 把桩写入 `cfi_check` 字段无效 | `cfi_init()` 会覆盖 | 放弃该捷径 |
| `phys_from_virt` 读 `init_mm+0x40` panic | `mm_struct.pgd` 偏移 0x48 vs 0x40 | 用设备 kheaders 探针校准 |
| `Internal error`/`User memory` 访问 `__stack_chk_guard` | 默认栈保护引用外部符号 | `-mstack-protector-guard=global` |
| `module PLT section(s) missing` | 缺 `.plt`/`.init.plt`/`__versions` | `cfi_stub.c` 补空段 |
| undefined 符号加载失败 | 3 个符号设备不存在 | `patch_symbols.py` 改名 |
| `su: connect daemon: Permission denied` | keeper 通道已死 / 调用太晚 | 合并进同一条 shell 调用 |
| 管理器「未激活」 | 第三方签名没注册为动态管理器 | `ksud kernel dynamic-manager set-apk` |
| `su: No such file or directory` | `/data/adb/ksud` 不存在，重定向无目标 | `printf ... \| neko_ksud debug su` 管道 |
| `cve -c` 加载模块时 `inaccessible or not found` | `/data/adb/ksud` 不在路径 | 用 `/data/local/tmp/neko_ksud` 本地副本 |
| GhostLock 卡死 / adb 掉线 | 概率性失败 | 长按电源键重启 → 重跑脚本 |
| 模块加载后 GhostLock 连续失败 | 钩子干扰 | 重启回干净状态先 exploit |
| 误操作 `neko_ksud unload` / 触发 `kernelsu_exit` | CFI panic | **绝对不要做** |
| `dmesg` 正常读不到 | 无权限 | `su -c dmesg` 或 `-c` 清空后抓 |

---

## 8. 安全与合规提醒

- 本记录只是**自己设备**的折腾笔记，CVE 环境依赖强、成功率非 100%。
- 不要把这套东西用于他人设备；操作前确认自己有权这么做。
- 相关第三方项目（GhostLock、NekoSU、KernelSU）请遵守其各自许可证与免责声明。
- 本文与仓库内全部文件均由 AI 生成（见 `NOTICE.md`），仅供参考，按此操作风险自负。
