#!/system/bin/sh
# 核验语音助手是否在位并接管话筒键（在盒子上执行）
# 用法：adb push verify.sh /data/local/tmp/ && adb shell sh /data/local/tmp/verify.sh

PKG=com.android.cmremote

echo "===== 1. 包是否安装 ====="
pm list packages -f | grep -i cmremote || echo "!! 未安装：这就是话筒键失效的直接原因"

echo ""
echo "===== 2. 语音服务是否在跑 ====="
dumpsys activity services $PKG 2>/dev/null | grep -E "ServiceRecord|isForeground|startRequested" || echo "!! 服务未运行"

echo ""
echo "===== 3. 进程 ====="
ps -A | grep -i cmremote | grep -v grep || echo "!! 进程不存在"

echo ""
echo "===== 4. 关键权限 ====="
dumpsys package $PKG 2>/dev/null | grep -E "BLUETOOTH:|BLUETOOTH_ADMIN:|ACCESS_FINE_LOCATION:|FOREGROUND_SERVICE:|SYSTEM_ALERT_WINDOW:" | head -8

echo ""
echo "===== 5. 语音引擎在位（夏杰）====="
pm list packages | grep -i aispeech || echo "!! com.peasun.aispeech 缺失"

echo ""
echo "===== 6. 最近一次识别 ====="
logcat -d -v time | grep -E "Final Recognize Result|aimic action msg:asr.aimic.voice.keydown" | tail -4

echo ""
echo "===== 7. 手动投递测试（会立刻弹出语音窗口，属正常）====="
am start-foreground-service -n com.peasun.aispeech/com.peasun.aispeech.aimic.AIMicService \
    --es asr.aimic.action asr.aimic.voice.keydown
sleep 1
echo "若上面弹出了语音窗口，说明目标服务可被唤起；若按键仍无效，问题在 cmremote 的蓝牙事件没到。"