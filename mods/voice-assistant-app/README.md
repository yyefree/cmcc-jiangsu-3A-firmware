# voice-assistant-app — 语音助手 APK（`com.android.cmremote`）

**一句话：这个 APK 绝对不能卸。卸了之后蓝色话筒键立刻全哑，而且没有任何报错，只会看到框架层空转。**

## 一、它为什么必需

它不是一个"设置界面"，而是话筒键到语音引擎之间**唯一的转发员**。反汇编它的 `classes.dex` 可以清楚看到：

```
// com.sharjeck.voiceplus.aimic.AudioTransfer.voiceKeyDown(Context)
//   → q0.a.a(Context, String, int)
const-string v1, "asr.aimic.action"                          // Bundle 的 key
const-string v3, "com.peasun.aispeech.aimic.AIMicService"     // 目标组件
putString("asr.aimic.action", "asr.aimic.voice.keydown")
setClassName("com.peasun.aispeech", "com.peasun.aispeech.aimic.AIMicService")
addFlags(0x14000000)
startService(...)        // SDK>=26 走 startForegroundService
```

它的 `VoiceAssistService` 内部用 `Handler` 收 `what=3`（按下）/`what=4`（松手）两条消息，
分别调用 `voiceKeyDown()` / `voiceKeyUp()`，把上面那条 Intent 投给夏杰语音（`com.peasun.aispeech`）。

链路全貌：

```
遥控器话筒键 → 蓝牙音频流建立（HAL 日志 "HBG remote is active!"）
   └─ com.android.cmremote / VoiceAssistService 收到音频流开始事件
        └─ AudioTransfer.voiceKeyDown()
             └─ Intent{ act=asr.aimic.action, extra=asr.aimic.voice.keydown }
                  → com.peasun.aispeech/.aimic.AIMicService
                       └─ AIMonitorService → AsrRecogService → "Final Recognize Result: ..."
```

关键特征：**这条 Intent 的 "action" 是放在 Bundle 里的 extra，而不是 `Intent.setAction()`**。
所以用 `am broadcast -a asr.aimic.voice.keydown` 之类的写法永远不会生效，必须写成：

```bash
am start-foreground-service -n com.peasun.aispeech/com.peasun.aispeech.aimic.AIMicService \
    --es asr.aimic.action asr.aimic.voice.keydown
```

## 二、卸载后的症状（对照用）

| 现象 | 说明 |
|---|---|
| 按话筒键 LED 不亮、无提示音 | 正常 |
| `logcat` 里只有 `MediaSessionService: voice-based interactions: about to use ACTION_WEB_SEARCH` | 框架在找语音 Activity，本机无任何 Activity 声明该 action → `No activity found` |
| `cmd package resolve-activity -a android.speech.action.WEB_SEARCH` → `No activity found` | 同上 |
| `AsrRecogService` 完全没有日志 | 因为 keydown Intent 从未被发出 |
| `xirisvc` 一直在刷 `server scanning again / read server name error` | 与本案无关，属正常噪音 |

## 三、恢复步骤

```bash
adb connect <盒子IP>:5555
adb push cmremote-1.0.0.2.apk /data/local/tmp/cmremote.apk
adb shell pm install -r -d -g /data/local/tmp/cmremote.apk
adb shell am start-foreground-service -n com.android.cmremote/com.VoiceAssistService
adb reboot        # 强烈建议：装完必须重启一次，让它走 BootReceiver 正常初始化
```

装完确认：

```bash
adb shell pm list packages -f | grep cmremote
adb shell dumpsys activity services com.android.cmremote | grep -E "ServiceRecord|isForeground"
```

期望看到 `com.android.cmremote/com.VoiceAssistService` 且 `isForeground=true`。

## 四、为什么"装完不重启不行"

实测过：不重启、只手动 `am startservice` 拉起服务，按键仍然无效；
重启后由 `BootReceiver`（监听 `BOOT_COMPLETED`、`ACL_CONNECTED`、`BOND_STATE_CHANGED`、
`ACL_DISCONNECTED`、`SCREEN_ON`）启动，才正常。

原因：它的按键触发依赖蓝牙链路建立事件（`ACL_CONNECTED`）+ 音频流开始。
手动拉起时蓝牙侧的 ACL 已经建立过，事件不会重放，所以拿不到触发点。

## 五、版本与签名

| 项 | 值 |
|---|---|
| 包名 | `com.android.cmremote` |
| versionName | `1.0.0.2`（versionCode 1002） |
| 文件大小 | 2566402 字节 |
| Application 类 | `com.SmartControlApplication`，`android:persistent="true"` |
| 组件 | `com.MainActivity`、`com.TranslucentActivity`（接收 `com.sharjeck.voiceplus.start`）、`com.VoiceAssistService`（exported）、`com.BootReceiver` |
| 原生库 | `libmycodec.so`（讯飞 ICO 编解码） |
| dex 关键串 | `asr.aimic.voice.keydown`、`asr.aimic.voice.keyup`、`asr.aimic.action`、`ICO_DECODER`、`AudioTransfer` |

## 六、注意

- 它装在 `/data/app`（用户区），**恢复出厂 / 双清会丢**。本仓库保存了原始 APK，丢了用第三节命令重装即可。
- 不要用"停用/冻结"代替卸载——冻结同样会导致话筒键失效。
- 与本仓库 `bt-voice-remote/` 的关系：`bt-voice-remote` 解决的是"麦克风打不开、LED 不亮、回您好像没有说话"（`remote.txt` + `libhbgdecode.so`）；
  本目录解决的是"麦克风能开但没人投递语音指令"（App 缺失）。两者缺一不可。

*（内容由AI生成，仅供参考）*