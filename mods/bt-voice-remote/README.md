# 蓝牙语音遥控器（蓝色话筒键）修复 —— 经验总结

适用机型：魔百盒 3A（`model=3A` / `device=cmcc_jiangsu` / Amlogic S905L3A / Android 9）
遥控器：`CMCC_Voice_Remote`，公版"智能遥控器"，HID `0x0416:0x0300`，UniqueId `0c:f3:de:ce:f9:a1`
测试日期：2026-12-09（含断电重启复验）

---

## 一、根因（一句话）

盒子的 BLE 音频 HAL 启动时读 `/vendor/etc/remote.txt`，用里面的 **VID/PID** 去 `/dev/hidraw0~7` 里认遥控器；
找到后它才下发开麦指令、才开始收音频。该文件出厂是给 `HV402（0x1d5a:0xc081）` 那款遥控器写的，
与本机的 `0x0416:0x0300` 不匹配 → HAL 永远认不出 → **不下开麦指令** → 遥控器 LED 不亮、麦克风不开 →
语音 App 只能收到空流 → 屏幕回一句"您好像没有说话"。

> 这是纯软件配置问题，**不需要换遥控器、不需要换硬件**。

## 二、为什么"重启前好用、重启后失灵"

`/vendor/etc/remote.txt` 有一份运行期副本：

| 路径 | 性质 |
|---|---|
| `/vendor/etc/remote.txt` | 主本，真正被 HAL 读的那份 |
| `/data/vendor/HBG/remote.txt` | 符号链接 → 主本（改主本即同步） |
| `/data/HBG/remote.txt` | **独立副本**，每次开机从 `/vendor/etc/` 重新拷贝 |

只改副本、或者只改内存里的值，一重启就被出厂值覆盖回来 —— 这正是所有"重启后又不行了"的来源。
所以必须改 **`/vendor/etc/remote.txt`**（`/vendor` 只读，要先 `mount -o rw,remount /vendor`）。

## 三、整条音频链路（理解这个才排得动障）

```
遥控器蓝色话筒键（kernel scan code 63）
   └─ HID Report 0x01 键盘报文 01 00 00 3E ...  →  keylayout 映射为 HEADSETHOOK(79)
        └─ 常驻进程 xirisvc2.5.0.11258（xiriservice_All）读 /dev/hidraw0，
           把按键转成 asr.aimic.voice.keydown / keyup 投给夏杰 com.peasun.aispeech
             └─ 拉起 com.android.cmremote / VoiceAssistService（把话音递给 com.peasun.aispeech）
             └─ 开麦指令由 HAL 内部下发（不是主机通过 HID 输出发的）
                  └─ 遥控器开始推 Report 0xFC 音频帧（20 字节/包，每帧拆 3 包）
                       └─ android.hardware.audio@2.0-service（TAG: BLEAudioDrive_HV402 / audio_so_hv_306）
                            └─ /vendor/lib/libhbgdecode.so 取帧 → libmycodec.so（讯飞 ICO 解码，16k/320样本/40字节帧）
                                 └─ AIMicService → AsrRecogService → "Final Recognize Result: ..."
```

关键结论：**"开麦"这一步完全由 HAL 完成，HID 协议层没有厂商自定义输出报告**。
所以往 `/dev/hidraw0` 里灌各种"开麦指令帧"是方向性错误（描述符里根本没有这条通道）。

## 四、改了什么（只有 2 个文件 + 1 条同步命令）

### 1. `/vendor/etc/remote.txt`

```
VENDOR_ID:0x0416
PRODUCT_ID:0x0300
AUDIOKEY_REPORTID:0x01
AUDIOKEY_VALUE:0x003E
DYNAMIC_BLE:1
START_RADIO:SNTK
STOP_RADIO:SNTK
DEBUG_LOG:1
FORMAT_AU:1
CMD_REPORTID:0x01
```

- 前四项与出厂不同（出厂：`0x1d5a / 0xc081 / 0x03 / 0x0221`），后六项保持出厂值不动。
- **换行必须是 CRLF**（`od -c` 能看到 `\r \n`）。纯 LF 会被解析失败。
- 写完同步副本：`cp -f /vendor/etc/remote.txt /data/HBG/remote.txt`

### 2. `/vendor/lib/libhbgdecode.so`（音频帧首字节）

HAL 的 `hidraw_read_task` 只认首字节 `0x1E`，本遥控器的音频帧首字节是 `0xFC`，需打 1 字节补丁：

| 版本 | md5 | 说明 |
|---|---|---|
| 出厂 | `a7faf0982963a0c5d78d9ffa691341ec` | `libhbgdecode.stock.so`（仓库内） |
| 补丁 | `3826e81250faa877ed6c07977abd26d5` | `libhbgdecode.patched.so`（仓库内） |

### 3. 不要动的东西（动了反而坏）

- 键值映射 `/vendor/usr/keylayout/Vendor_0416_Product_0300.kl` 里 `key 63 HEADSETHOOK` —— 本就是对的。
- `com.android.cmremote` 的 `VoiceAssistService`、`BootReceiver` —— 本就正常，开机自动起。
- 插件里的 `libmycodec.so`（讯飞 ICO 编解码器）—— 保持原样。
- **`xiriservice`（`xiriservice_All` + `xiriservice.rc` + `libiflyblesvc_xiri_d.so` + `libxdriver_xiri_d.so`）—— 绝对不能删、不能停**。
  它是把 hidraw 上的话筒键转成 `asr.aimic.voice.keydown/keyup` 的那一环，删掉后按键只会在框架层空转，
  LED 不亮、麦克风不开、语音 App 回"您好像没有说话"。完整教训见第十四节。

## 五、操作步骤

```bash
# 0) 连上（盒子需先开 adb：遥控器按 上上下下左右左右 菜单）
adb connect 192.168.1.2:5555
adb shell id          # 应为 uid=0(root)

# 1) 推文件
adb push remote.txt /data/local/tmp/remote.txt
adb push libhbgdecode.patched.so /data/local/tmp/libhbgdecode.patched.so
adb push apply.sh /data/local/tmp/btvoice_apply.sh
adb push verify.sh /data/local/tmp/btvoice_verify.sh

# 2) 一键应用（内含备份、remount、写主本、同步副本、打补丁、重启 audioserver）
adb shell sh /data/local/tmp/btvoice_apply.sh

# 3) 核验
adb shell sh /data/local/tmp/btvoice_verify.sh
```

`apply.sh` 做的事，逐条等价于：

```bash
mount -o rw,remount /vendor
cp /vendor/etc/remote.txt /data/local/tmp/remote.txt.stock      # 首次备份
cp /data/local/tmp/remote.txt /vendor/etc/remote.txt
chmod 644 /vendor/etc/remote.txt
cp -f /vendor/etc/remote.txt /data/HBG/remote.txt               # 同步运行期副本
cp /vendor/lib/libhbgdecode.so /data/local/tmp/libhbgdecode.stock.so   # 首次备份
cp /data/local/tmp/libhbgdecode.patched.so /vendor/lib/libhbgdecode.so
chmod 644 /vendor/lib/libhbgdecode.so
killall audioserver                                             # 让 HAL 重读配置（5~6 秒后自起）
```

## 六、验证

HAL 重读配置后，日志里必然出现这四行（值对就说明配置生效）：

```
I/BLEAudioDrive_HV402: config vendor : 0x416
I/BLEAudioDrive_HV402: config product : 0x300
I/BLEAudioDrive_HV402: config report_id : 1
I/BLEAudioDrive_HV402: config key value : 3e 0
```

然后按遥控器测试：先按一下普通键唤醒重连 → 按住蓝色话筒键（LED 亮）→ 说"今天天气怎么样"→ 松手。

```
adb logcat -s AsrRecogService:* AIMicService:*
```

成功标志：

```
12-09 01:24:56.742 I/AsrRecogService: Final Recognize Result:今天天气怎么样
```

## 七、重启持久性（本机实测）

重启后逐项核对，全部存活：

| 检查项 | 重启后结果 |
|---|---|
| `remote.txt` 四项值 | 仍是 `0x0416 / 0x0300 / 0x01 / 0x003E`，CRLF 未变 |
| 主本与 `/data/HBG/` 副本 md5 | 两者相同 `325fa79111521007b0d4479c95f11562`，未被出厂值覆盖 |
| `libhbgdecode.so` md5 | 仍是 `3826e812…`（补丁版） |
| `com.android.cmremote` 进程 | 开机自动拉起，无需手动 `am startservice` |
| 开机日志 | 仍打印 `config vendor : 0x416` 等四行 |

## 八、排障速查表

| 现象 | 先查什么 |
|---|---|
| 按话筒键 LED 完全不亮，且日志里没有 `receive aimic action msg:asr.aimic.voice.keydown` | **先查 `xirisvc` 是否在跑**：`ps -A \| grep xirisvc`。不在 → `setprop ctl.start xiriservice`，并把 `/system/etc/init/xiriservice.rc` 改回原名（否则重启不启动）；仍是 `.rc.off` 就说明被停用过 |
| 按话筒键 LED 完全不亮 | ① `ls -l /dev/hidraw*` 有没有节点（没有就按任意键唤醒遥控器）；② 节点如果是 `-rw-…` 普通文件而不是 `c` 字符设备，见下方"坑 1"；③ 配置四项值是否被重启打回出厂 |
| LED 亮，但回"您好像没有说话" | ① `logcat` 有没有 `config vendor : 0x416`；没有 → 配置没被读到，`killall audioserver`；② 有 → 查 `libhbgdecode.so` md5 是否被还原成出厂 |
| 日志只有 `HBG remote is active!` + `vendor: 0x…`，没有 `product` | 卡在 VID 比对，说明 PID 那行不对（或 CRLF 丢失导致整行解析失败） |
| 出字但一直"网络错误" | 与遥控器无关，是讯飞 ASR 云端访问问题 |
| 遥控器空闲十几秒就断连、`/dev/hidraw0` 消失 | 正常省电行为，按任意键即重连；不要在此期间往节点写数据 |

## 九、踩过的坑（最值钱的部分）

1. **往不存在的 `/dev/hidraw0` 写数据，shell 会新建一个同名普通文件**。此后所有写入写到空文件、所有读取读到 EOF，症状是"指令全部 rc=0 但一点反应没有"，白扫了好几轮 256 种取值。
   判定：`ls -l /dev/hidraw0`，开头是 `c`（`crw-rw---- system audio 241,0`）才对，是 `-` 就错了。
   修法：`rm -f /dev/hidraw0` 后 `svc bluetooth disable; sleep 3; svc bluetooth enable`，节点会重建。
2. **不要试图从 HID 输出通道发"开麦指令"**。该遥控器描述符里输出报告只有 1 字节（键盘 LED 位），没有厂商自定义输出报告、没有 Feature 报告。开麦是 HAL 内部动作。
3. **必须改 `/vendor/etc/remote.txt`，不是 `/data/HBG/remote.txt`**。后者开机被重拷，改它等于没改。
4. **CRLF 不能丢**。用 `od -c` 复核，需看到 `\r \n`。
5. **`/vendor` 只读**，写前必须 `mount -o rw,remount /vendor`；改完可 `mount -o ro,remount /vendor` 收尾。
6. **改完必须 `killall audioserver`**，否则 HAL 仍用旧配置；约 5~6 秒后 `android.hardware.audio@2.0-service` 自行重启。
7. **`adb shell` 退出会带走后台进程**。想在设备上常驻，用 `nohup`/`setsid` 仍可能被回收，需外层（如 `Start-Process`）托住。
8. **`pkill -f xxx` 会把自己杀掉**（命令串里含匹配串），表现为 `exit 143`。
9. **脚本末行不能带 `\r`**，否则 `sh` 报 `syntax error: unmatched 'while'`；批量修可用 `tr -d "\015"`。

## 十、已证伪的路线（别再走一遍）

- 把音频流当标准 IMA-ADPCM / PCM16 / A-law / μ-law 解 —— 全部白噪或饱和。真实编码是**讯飞 ICO**。
- 往 hidraw 灌 `01 F1`、`F8 82 03 01`、各种 20 字节私有帧 —— 协议上不存在这条开麦通道。
- `libmycodec` 的 `initCodec(16000)` —— 参数是位标志，`16000` 解出来全是 false；传 `3`（bit0 解码 + bit1 编码）才成功。
- 用 48 / 32 / 64 字节帧长喂 ICO —— 只有 40 字节（16+16+8，来自 `FC` 报文 part0/part1/part2）能解。
- 对 `xirisvc2.5.0.11258` 做 strace 附加 —— 日志只有十几字节，拿不到有用信息。
- ~~恢复讯飞 `xiriservice_All` / `libiflyblesvc_xiri_d.so` 无用~~ —— **这条结论是错的，已推翻**。
  实测：`xiriservice` 是话筒键必需件，停掉后按键彻底哑掉；恢复后即正常。详见第十四节。

## 十一、回滚

```bash
adb push rollback.sh /data/local/tmp/btvoice_rollback.sh
adb shell sh /data/local/tmp/btvoice_rollback.sh
```

内容等价于：把 `/data/local/tmp/remote.txt.stock` 与 `/data/local/tmp/libhbgdecode.stock.so` 拷回去，
同步副本，`killall audioserver`。若备份不存在，则用仓库内 `libhbgdecode.stock.so`，
`remote.txt` 手写回出厂值 `0x1d5a / 0xc081 / 0x03 / 0x0221`（其余六行不变）。

## 十二、文件清单

| 文件 | 说明 | md5 |
|---|---|---|
| `remote.txt` | 修好的主配置（CRLF，179 字节） | `325fa79111521007b0d4479c95f11562` |
| `libhbgdecode.stock.so` | 出厂库，回滚用 | `a7faf0982963a0c5d78d9ffa691341ec` |
| `libhbgdecode.patched.so` | 首字节 `0x1E`→`0xFC` 补丁版 | `3826e81250faa877ed6c07977abd26d5` |
| `apply.sh` | 一键应用（含备份） | — |
| `precheck.sh` | 换盒子前的预检（判断能不能照搬） | — |
| `restore-xiriservice.sh` | 误停讯飞后一键救回 | — |
| `verify.sh` | 一键核验 | — |
| `rollback.sh` | 一键回滚 | — |

## 十三、移植到另一台盒子能不能直接用

结论：**同一机型 + 同一固件版本 + 同一款遥控器 → 可以整包照搬；三项里任意一项变了，就要按下面分档处理。**

| 变的是什么 | 能不能照搬 | 要改什么 |
|---|---|---|
| 只有盒子序列号不同，机型/固件/遥控器全同 | ✅ 整套直接用 | 什么都不用改 |
| 遥控器换了（VID/PID 不同） | ⚠️ 只改配置 | `remote.txt` 四项按新遥控器改：VID/PID 取自 `/sys/class/hidraw/hidraw*/device/uevent` 的 `HID_ID`；`AUDIOKEY_VALUE` 取话筒键按下时键盘报告的第 4~5 字节；`AUDIOKEY_REPORTID` 通常仍是 `0x01`。**补丁库不要盲目推**，见下条 |
| 遥控器换了且音频帧首字节不是 `0xFC` | ⚠️ 补丁要重打 | 补丁是为"本遥控器音频报告 ID = 0xFC"而打的；新遥控器若是 `0x1E` 则**不需要**补丁，若是别的值就按同法改 1 字节。判据：抓一份 raw，看音频帧首字节 |
| 固件版本不同（`libhbgdecode.so` md5 不是 `a7faf098…`） | ❌ 禁止直接推补丁 | 偏移可能不同，推错会让音频 HAL 崩。必须先 `md5sum` 比对本仓库 `libhbgdecode.stock.so`，一致才敢推 |
| 根本不是 HV402 方案（没有 `libhbgdecode.so`） | ❌ 本修复无效 | 那类盒子走讯飞 `xiriservice` 路线，属于另一套问题 |

换盒子前先跑预检，一段输出就能判定属于哪一档：

```bash
adb push precheck.sh /data/local/tmp/
adb shell sh /data/local/tmp/precheck.sh
```

预检会打印：机型/固件指纹、是否 HV402 方案、当前 `remote.txt` 十个键值、遥控器真实 `HID_ID`、
`libhbgdecode.so` 现状 md5、语音链路组件、hidraw 节点状态。

**最稳的做法**：新盒子上先只推 `remote.txt`（不动库），`killall audioserver` 后测试；
若 LED 亮但不出字，再考虑补丁。反过来（先推库不改配置）不解决问题。

## 十四、xiriservice 到底是什么（一次误判的完整复盘）

### 结论先说

`xiriservice`（进程 `xirisvc2.5.0.11258`）**是话筒键的必需件，不是可以清理的累赘**。
它在整条链路里干的是"转发员"的活：读 `/dev/hidraw0` 上的键盘报文 → 转成
`asr.aimic.voice.keydown` / `asr.aimic.voice.keyup` → 投给 `com.peasun.aispeech`。

少了它，按键只会在框架层空转：`WindowManager interceptKeyTi keyCode=79` 一路累积，
随后 `MediaSessionService` 去发 `android.speech.action.WEB_SEARCH`，而本机
`cmd package resolve-activity -a android.intent.action.WEB_SEARCH` 返回 `No activity found`，
于是 LED 不亮、麦克风不开、语音窗口不弹。

### 当初为什么会误判

它的常驻日志噪音很大，反复打印：

```
XIRI_driver: server connect... / read server name error.
now 1796750903 from 1796750819, duration 84
```

看起来像在空转，加上它和 BLE 音频 HAL 同时持有 `/dev/hidraw0`，就被判成"冗余进程、清掉省内存"。
实际上 `duration` 那行是它在**计算按键按住时长** —— 正是它在工作的证据。

### 停用后怎么救回来

停用方式（当时执行过，**不建议**）：

```bash
mv /system/etc/init/xiriservice.rc /system/etc/init/xiriservice.rc.off
setprop ctl.stop xiriservice
```

注意：单纯 `kill <pid>` 没用，init 会立刻重启它；而只改 rc 文件名对已加载的 init 定义无效，
必须配合 `ctl.stop` 才真正停住。

救回（已在本机验证）：

```bash
mount -o rw,remount /system
mv /system/etc/init/xiriservice.rc.off /system/etc/init/xiriservice.rc   # 恢复开机自启
sync; mount -o ro,remount /system
setprop ctl.start xiriservice                                            # 立即拉起当前这次
ps -A | grep xirisvc                                                     # 应看到 xirisvc2.5.0.11258
```

### 实测对照表（同一台盒子，同一天）

| 时间 | `com.iflytek.bt.auto` | `xirisvc` | 按话筒键结果 |
|---|---|---|---|
| 01:28 / 01:29 | 活（随后自杀） | 活 | ✅ `Final Recognize Result:播放音乐` |
| 01:45 / 01:49 | 死 | **被停掉** | ❌ 全哑，LED 不亮，无 keydown 广播 |
| 01:51 | 活（关开蓝牙拉起） | 活 | ✅ `Final Recognize Result:今天天气怎么样` |
| 01:53 | 死 | 活 | ✅ 开麦、LED 亮（未说话 → `no voice detect!!`） |
| 01:55 | 死 | 活 | ✅ `Final Recognize Result:今天天气怎么样` |

结论：**必需件是 `xirisvc`；`com.iflytek.bt.auto` 可有可无。**

### `com.iflytek.bt.auto` 是什么（可忽略，但也别删）

`/system/app/BtAutoConn_release_9.0_V1.0_19_20210827_chinamobile/`，只有 `BootStartReceiver`
（监听 `BOOT_COMPLETED` 与 `android.bluetooth.adapter.action.STATE_CHANGED`），用一次就
`System.exit(0)`。它还会尝试拉 `com.iflytek.xiri/.guide.bluetoothmatch.BtMatchServer`，
而 `com.iflytek.xiri` 本机从未安装，所以打印 `not found` 后退出——这是原设计缺件，不影响使用。

它的实际用途只是"蓝牙状态变化时补一次唤醒动作"。按键长期不灵时，可用它做救急：

```bash
svc bluetooth disable; sleep 3; svc bluetooth enable
```

之后约 12 秒会看到 `Start proc ...:com.iflytek.bt.auto for broadcast .BootStartReceiver`。
但如上表 01:53 / 01:55 所示，它不在也能正常识别，所以**不需要给它装看门狗**。

*（内容由AI生成，仅供参考）*