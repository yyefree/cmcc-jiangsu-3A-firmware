#!/system/bin/sh
# 修复后核验：配置值 / 一致性 / 库 md5 / 相关进程 / 当前已识别的设备节点
# 用法：adb shell sh /data/local/tmp/verify.sh

echo "===== 1. remote.txt 四个关键值 ====="
grep -aE 'VENDOR_ID|PRODUCT_ID|AUDIOKEY_REPORTID|AUDIOKEY_VALUE|DYNAMIC_BLE|CMD_REPORTID' /vendor/etc/remote.txt
echo "期望：0x0416 / 0x0300 / 0x01 / 0x003E"

echo ""
echo "===== 2. 换行符（应看到 \\r \\n）====="
od -c /vendor/etc/remote.txt | head -3

echo ""
echo "===== 3. 主本与运行期副本一致性 ====="
md5sum /vendor/etc/remote.txt /data/HBG/remote.txt
ls -l /data/vendor/HBG/remote.txt

echo ""
echo "===== 4. 音频库补丁 ====="
md5sum /vendor/lib/libhbgdecode.so
echo "期望 3826e81250faa877ed6c07977abd26d5（补丁版）"

echo ""
echo "===== 5. hidraw 节点（重要：必须是 c 开头字符设备）====="
ls -l /dev/hidraw* 2>/dev/null || echo "无节点：遥控器在休眠，按任意键唤醒即可"

echo ""
echo "===== 6. 相关进程 ====="
ps -A | grep -E 'cmremote|aispeech|xirisvc|hardware.audio' | grep -v grep

echo ""
echo "===== 7. HAL 是否已读到新配置 ====="
logcat -d -v brief | grep -E 'config vendor|config product|config report_id|config key value' | tail -8

echo ""
echo "===== 8. 最近一次识别结果 ====="
logcat -d -v brief | grep -E 'Final Recognize Result|AIMicService onStartCommand' | tail -5

echo ""
echo "===== 9. xiriservice（话筒键转发员，必须在跑）====="
ls -l /system/etc/init/xiriservice.rc 2>/dev/null || ls -l /system/etc/init/xiriservice.rc.off 2>/dev/null || echo "!! rc 文件丢失"
getprop init.svc.xiriservice
ps -A | grep xirisvc | grep -v grep || echo "!! xirisvc 未运行：setprop ctl.start xiriservice"
echo "期望：init.svc.xiriservice = running，rc 文件名为 xiriservice.rc（不是 .off）"