# CMCC 语音遥控器（CMCC_Voice_Remote）音频通道逆向结论

> 目标机型：江苏移动魔百盒 3A（`device=cmcc_jiangsu`，Android 9 / SDK 28，已 root，SELinux Permissive）
> 遥控器：`CMCC_Voice_Remote`，`0C:F3:DE:CE:F9:A1`，HID `bus 0005 / vendor 0416 / product 0300`
> 结论时间：2026-12-10

本文只记录**被实测证伪或证实的结论**，用于避免后续重复踩坑。

---

## 一、遥控器 HID 接口（唯一权威依据：report descriptor）

来源：`/sys/class/hidraw/hidraw0/device/report_descriptor`

| Report ID | 长度 | 用途 |
|---|---|---|
| 0x01 | 9 B | 键盘修饰键 1 B + 保留 1 B + 按键数组 6 B（麦克风键 usage = `0x3E`） |
| 0x01 (output) | 2 B | LED / 状态输出（`FB 01` 开麦，`FB 00` 关麦） |
| 0x03 | 3 B | Consumer 16 位 usage（0..0x29C） |
| 0x04 | 20 B | 厂商自定义输入（实测静默） |
| **0xFC** | **20 B** | **厂商自定义输入——语音唯一通道** |
| 0xF8 | 20 B | 厂商自定义输入（实测静默） |
| 0xF9 | 1 B | 厂商自定义输入（实测静默） |

实测抓包（5 秒、按住语音键）：只有 `0xFC`，共 **899 帧 ≈ 180 帧/秒**，每帧 `FC + 20 B`。
20 B 结构：`seq(2 B) + seg(2 B, 轮转 00/01/02) + 16 B 负载`。
有效码率 = 180 × 16 ≈ **2.9 kB/s**。

## 二、系统侧配置文件 `/vendor/etc/remote.txt`

```
VENDOR_ID:0x0416 PRODUCT_ID:0x0300 AUDIOKEY_REPORTID:0x01 AUDIOKEY_VALUE:0x003E
DYNAMIC_BLE:1 START_RADIO:SNTK STOP_RADIO:SNTK DEBUG_LOG:1 FORMAT_AU:1 CMD_REPORTID:0x01
```

调试期需注意：`/data/vendor/HBG/remote.txt` 原为指向 `/vendor/etc` 的**符号链接**，
原厂库打开时会因权限/标签失败，需替换为**实体副本**并 `chmod 666`。

## 三、被证伪的路线（不要再试）

| # | 路线 | 结果 |
|---|---|---|
| 1 | 裸 IMA ADPCM 各变体（reset=1/6/12/无、nibble 高低序、raw8、4bit 累加） | 全部不可听 |
| 2 | 偏移 0–15 × 密钥 0–255 共 4096 组合穷举 | 最低削顶率 **44.4%**，无一可用 |
| 3 | 直接写 `/dev/hidraw0` 的 `01 F1` | 内核报 `no matching report` |
| 4 | 作第二 GATT 客户端订阅 HID 报告 CCCD | 4 s 超时；盒子弹「只允许一个蓝牙语音遥控器连接」 |
| 5 | 订阅厂商 `FD02`、写 `FD01` 命令矩阵 | `status=0` 但无任何反应 |
| 6 | `AudioRecord` 各 source（1/5/6/7） | 全 `rms=0` |
| 7 | `/data/HBG/*fifo` | FIFO 从未被创建 |
| 8 | app 内 `dlopen /vendor/lib/libhbgdecode.so` | 命名空间被拒（只能打进 APK） |
| 9 | 原厂库整链路（见第四节） | 能读出数据但**全 0**，且原厂自认「遥控器已关机」 |
| 10 | 直调原厂内部解码函数 + 40 种对齐扫描（见第五节） | 削顶率恒 46–48%，纯噪声 |

## 四、原厂库（libhbg.so + libhbgdecode.so）为什么注定失败

接口全部打通：`hbg_init=0`、`registerAudioDataCB=0`、`startReceiveAudioData=0`、
`in_hbg_read` 稳定返回 1024 点/次，`is_hidraw_valid("hidraw0")` 实为**返回 0 = 成功**（-1 才是失败）。

但日志给出死结：

```
HBG remote is powerdown!
send stop to remote fail: Bad file descriptor
mRegAudioCB[].ptr == NULL
```

原厂库依赖它自己的 **SNTK / BLE 控制通道**去确认遥控器在线与开麦状态。
没有这条通道，它永远认为遥控器处于 powerdown，因此不读数据、不回调 → `in_hbg_read` 只吐 0。
这不是权限问题（root 下 `exec 3<>/dev/hidraw0` 读写均正常），也不是配置问题（配置已正确解析为 `vendor 0x416 / product 0x300`）。

## 五、直调原厂解码器的实验结果

原厂 `adpcm_decoder1`（偏移 `0x862c`，Thumb 调用需 `+1`）签名：

```c
int adpcm_decoder1(unsigned char *in20, short *out, int bytes, int state[2]);
// 每 20 B 输入 → 40 个 int16 采样；内部自带 Decryption(0x32, ...) 原地解密
// state 为 IMA 状态机 {predictor, step_index}
```

调用方式（绕过原厂传输层）：

```c
Dl_info info;
dladdr(dlsym(hdl, "hbg_init"), &info);
dec_t dec = (dec_t)((unsigned char *)info.dli_fbase + 0x862d);
```

对 `voice3.raw`（2176 帧）做 **2 种取载方式 × 20 种偏移 = 40 组**扫描：

| 指标 | 全部 40 组的结果 |
|---|---|
| 削顶率 | 0.461 – 0.480（恒定） |
| 峰值 | 32768（满幅） |
| 末态状态机 | step=32767、idx=88（跑飞至上限） |

与我们 Python 复现的 `Decryption + IMA` 结果（44.4%）完全一致
→ **说明我们对密钥算法（0x32）与置换表的还原是正确的，是这 20 字节本身解不出语音**。
合理推断：`0xFC` 通道的负载不是本地可解格式，真正的音频走 BLE 侧私有 GATT（配置里 `DYNAMIC_BLE:1` 即此意）。

## 六、当前可用的能力边界

| 能力 | 状态 | 实现方式 |
|---|---|---|
| 语音键识别 | ✅ | `/dev/input/event4`，扫描码 63 → HEADSETHOOK → 框架键 79 |
| 开麦 / 关麦 | ✅ | 写 `/dev/hidraw0`：`FB 01` / `FB 00` |
| 遥控器 LED | ✅ | 随开麦指令点亮 |
| 唤醒小智云端对话 | ✅ | `wss://api.tenclass.net/xiaozhi/v1/`，已绑定 xiaozhi.me |
| 上行语音音质 | ❌ | 遥控器音频通道不可本地解码（本文结论） |
| 权限守护 | ✅ | `/system/bin/xzperm.sh` + `/system/etc/init/xzperm.rc`，每 2 s `chmod 0666 /dev/hidraw* /dev/input/event*` |

## 七、后续唯一可行方向

1. **逆向 BLE 私有 GATT 音频通道**（工作量大，需要抓 BLE 空中包）；
2. 或放弃遥控器上行，改为盒子上外接 USB 麦克风 / 用手机端推送音频；
3. 或接受「按键触发 + 文本交互」，不做语音上行。

---

### 附：调试用工具（均在 `/data/local/tmp/`）

| 文件 | 作用 |
|---|---|
| `hbgdump` | root 下 dlopen 原厂库，打印各 API 返回值并导 PCM（用于证明全 0） |
| `dec120` | 直调 `adpcm_decoder1` 解码一个 raw 抓包 |
| `dec_scan` | 2×20 对齐扫描，输出削顶率对比表 |
| `voice3.raw` | 2176 帧 `0xFC` 抓包（数数十个数） |