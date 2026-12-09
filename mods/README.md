---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: 09f8934c4e2b37dbc283faae4b8c58a5_d4ee2dade10211f189bc525400248c00
    ReservedCode1: JRYJY5v2n7msb8NP/4yNQMG4kyTV3oXw1BYGia3K3TuFrsZUTF+P3qgAwK7wmhem9j50WKaJyP+j4IWXfIcLUCxFVImPjql+rwt8PbIVoq5H1ggVGz52Eww0m6gIsyPltiPhFS6Kbj+f0V/70s52irrOjplowv2Shom7PplUER/Up1lJzCueIM5buHA=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: 09f8934c4e2b37dbc283faae4b8c58a5_d4ee2dade10211f189bc525400248c00
    ReservedCode2: JRYJY5v2n7msb8NP/4yNQMG4kyTV3oXw1BYGia3K3TuFrsZUTF+P3qgAwK7wmhem9j50WKaJyP+j4IWXfIcLUCxFVImPjql+rwt8PbIVoq5H1ggVGz52Eww0m6gIsyPltiPhFS6Kbj+f0V/70s52irrOjplowv2Shom7PplUER/Up1lJzCueIM5buHA=
---

# mods/ — 系统改动脚本

本目录存放对原厂系统的全部改动脚本，**均在设备上实测通过**。完整说明见 [docs/system-mods.md](../docs/system-mods.md)。

## pcdn/ — 清理 PCDN 挖矿组件

执行顺序**不可颠倒**，`systemcore` 是看护进程，先杀它再删文件：

```bash
adb push pcdn/block_pcdn.sh pcdn/clean_pcdn2.sh pcdn/purge_all.sh /data/local/tmp/
adb push pcdn/hosts.orig /data/local/tmp/hosts.orig      # 可选，原厂 hosts 备份

adb shell su -c "sh /data/local/tmp/block_pcdn.sh"    # [1] hosts 屏蔽 32 条 + 卸载宿主 APK
adb shell su -c "sh /data/local/tmp/clean_pcdn2.sh"   # [2] 杀载荷进程 + 删数据侧目录
adb shell su -c "sh /data/local/tmp/purge_all.sh"     # [3] 删 system 侧二进制与 rc

adb reboot                                            # 必须重启后验证
```

| 文件 | 作用 |
|---|---|
| `block_pcdn.sh` | 备份 `/system/etc/hosts`，追加 27 条 `0.0.0.0`；卸载 `com.jushi.yingyuan.h` |
| `clean_pcdn2.sh` | 追加 `meet1314.cn` 家族 5 条；清 `plugin_task_list`；杀 18 个载荷进程名；删 `/data` 侧与 `/sdcard` 侧载荷 |
| `purge_all.sh` | 三轮杀进程 + 删 `/system/bin/{systemcore,serveprocess,fhversio}`、`Bluetooth.rc`、`fhversio.rc` |
| `hosts.orig` | 原厂 `/system/etc/hosts` 原始内容（58 字节），用于还原 |

日志：`/data/local/tmp/pcdn_block.log`、`pcdn_clean2.log`

> 重启验证通过后再 `mount -o ro,remount /system` 固化只读。

## keylayout/ — 恢复遥控器电源键

```bash
adb push keylayout/fix-power-key.sh /data/local/tmp/
adb shell su -c "sh /data/local/tmp/fix-power-key.sh"
adb reboot
```

改动：`/vendor/usr/keylayout/Vendor_0416_Product_0300.kl` 第 138 行
`#key 116   POWER` → `key 116   POWER`（仅此一行，其余 427 行不变）。
脚本会自动把原文件备份到 `/data/local/tmp/Vendor_0416_Product_0300.kl.bak`，已存在则不覆盖。

## bt-voice-remote/ — 修复蓝牙语音遥控器话筒键

网购公版"智能遥控器"（`0x0416:0x0300`）蓝色话筒键不工作——按了 LED 不亮、语音 App 回"您好像没有说话"。
根因是 BLE 音频 HAL 按 `/vendor/etc/remote.txt` 的 VID/PID 认设备，而出厂值写的是另一款 `HV402（0x1d5a:0xc081）`。

```bash
adb push bt-voice-remote/remote.txt bt-voice-remote/libhbgdecode.patched.so bt-voice-remote/apply.sh /data/local/tmp/
adb shell sh /data/local/tmp/apply.sh      # 备份 + remount + 写配置 + 同步副本 + 打补丁 + 重启 audioserver
adb shell sh /data/local/tmp/verify.sh     # 可选，逐项核验
```

| 文件 | 作用 |
|---|---|
| `remote.txt` | 修好的主配置（CRLF，179 字节），四项值与出厂不同 |
| `libhbgdecode.patched.so` | 音频帧首字节 `0x1E`→`0xFC` 补丁版 |
| `libhbgdecode.stock.so` | 出厂库，回滚用 |
| `apply.sh` | 一键应用，首次会备份到 `/data/local/tmp/*.stock` |
| `precheck.sh` | 换到别的盒子前先跑，判断能否照搬、该改哪几项 |
| `verify.sh` | 配置值、md5、hidraw 节点、进程、日志一次看全 |
| `restore-xiriservice.sh` | 误停 `xiriservice` 后一键救回（rc 改名 + 拉起 + 自检） |
| `rollback.sh` | 一键回滚 |

重启后配置仍在（`/vendor` 分区持久化），`com.android.cmremote` 由 `BootReceiver` 自动拉起，无需人工干预。
完整根因、排障速查表、踩坑清单见 [bt-voice-remote/README.md](bt-voice-remote/README.md)。

> 提示一：`/data/HBG/remote.txt` 每次开机都会从 `/vendor/etc/` 重拷，只改副本没意义。
>
> **提示二：`xiriservice` 不能删、不能停**。它是把话筒键转成 `asr.aimic.voice.keydown` 的转发员，
> 停掉后话筒键立刻全哑（LED 不亮、回"您好像没有说话"）。误停请跑 `restore-xiriservice.sh`。

## voice-assistant-app/ — 语音助手 APK（`com.android.cmremote`）

话筒键到语音引擎之间**唯一的转发员**，**卸载/冻结即话筒键全哑**，且没有任何报错。
它把按键转成 `Intent{ act=asr.aimic.action, extra=asr.aimic.voice.keydown }` 投给
`com.peasun.aispeech/.aimic.AIMicService`（注意 action 是放在 Bundle 里的 extra，不是 `Intent.setAction()`）。

```bash
sh voice-assistant-app/install.sh 192.168.1.2    # 装 + 拉起 + 提示重启
adb reboot                                       # 必须重启，靠 BootReceiver 初始化蓝牙事件
adb push voice-assistant-app/verify.sh /data/local/tmp/ && adb shell sh /data/local/tmp/verify.sh
```

| 文件 | 作用 |
|---|---|
| `cmremote-1.0.0.2.apk` | 原版 APK（2566402 字节，包名 `com.android.cmremote`），唯一备份 |
| `install.sh` | PC 侧一键重装 |
| `verify.sh` | 盒子上核验包/服务/进程/权限/识别实绩 + 手动投递测试 |

详见 [voice-assistant-app/README.md](voice-assistant-app/README.md)。

## 彩蛋：遥控器开 ADB

无需脚本，直接在遥控器上按 **上 上 下 下 左 右 左 右 菜单**（KeyCode `19,19,20,20,21,22,21,22,82`）。
详见 [docs/system-mods.md#3-遥控器彩蛋开启-adb原厂内置无需改动](../docs/system-mods.md)。
*（内容由AI生成，仅供参考）*
