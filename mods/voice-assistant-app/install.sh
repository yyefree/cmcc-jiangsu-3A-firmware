#!/bin/sh
# 重装语音助手 com.android.cmremote 并验证（在 PC 上执行，需 adb 已连接盒子）
# 用法：sh install.sh [盒子IP]
#   例：sh install.sh 192.168.1.2

set -e
IP="${1:-192.168.1.2}"
ADB="${ADB:-adb}"
APK="$(dirname "$0")/cmremote-1.0.0.2.apk"
SER="$IP:5555"

echo "===== 1. 连接盒子 $SER ====="
"$ADB" connect "$SER" >/dev/null 2>&1 || true
"$ADB" -s "$SER" shell 'getprop ro.product.device' || { echo "!! 连不上，检查 IP 与 ADB 网络调试是否开启"; exit 1; }

echo ""
echo "===== 2. 是否已经装过 ====="
"$ADB" -s "$SER" shell 'pm list packages -f | grep cmremote' || echo "（当前未安装）"

echo ""
echo "===== 3. 安装 APK ====="
"$ADB" -s "$SER" push "$APK" /data/local/tmp/cmremote.apk
"$ADB" -s "$SER" shell 'pm install -r -d -g /data/local/tmp/cmremote.apk'

echo ""
echo "===== 4. 拉起语音服务 ====="
"$ADB" -s "$SER" shell 'am start-foreground-service -n com.android.cmremote/com.VoiceAssistService'
sleep 2
"$ADB" -s "$SER" shell 'ps -A | grep cmremote | grep -v grep'

echo ""
echo "===== 5. 结论 ====="
if "$ADB" -s "$SER" shell 'pm list packages | grep -q com.android.cmremote'; then
    echo "已安装。请现在【重启盒子】一次（必须重启，让它走 BootReceiver 初始化蓝牙事件）。"
    echo "重启命令：$ADB -s $SER reboot"
    echo "重启后按住蓝色话筒键说话，应出现“您好，请吩咐”并出字。"
else
    echo "!! 安装失败，检查 APK 路径与盒子 /data 空间"
    exit 1
fi