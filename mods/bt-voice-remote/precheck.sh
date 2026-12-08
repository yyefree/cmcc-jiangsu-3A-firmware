#!/system/bin/sh
# 换一台盒子前的"能不能照搬"预检
# 用法：adb shell sh /data/local/tmp/precheck.sh
# 结论只看最后一段 PASS / WARN / FAIL 三项

echo "===== 1. 盒子身份（是否同一固件版本）====="
getprop ro.product.model
getprop ro.product.device
getprop ro.build.version.release
getprop ro.build.display.id
getprop ro.build.fingerprint

echo ""
echo "===== 2. 是否为 BLEAudioDrive_HV402 方案（本修复的前提）====="
if ls /vendor/lib/libhbgdecode.so >/dev/null 2>&1; then
  echo "OK  /vendor/lib/libhbgdecode.so 存在"
  md5sum /vendor/lib/libhbgdecode.so /vendor/lib/libhbg.so 2>/dev/null
else
  echo "FAIL 没有 libhbgdecode.so —— 这台不是 HV402 BLE 音频方案，本修复不适用"
fi
ls /vendor/etc/remote.txt >/dev/null 2>&1 && echo "OK  /vendor/etc/remote.txt 存在" || echo "FAIL 没有 remote.txt"

echo ""
echo "===== 3. 当前 remote.txt 出厂值（换遥控器时要按它改）====="
grep -aE 'VENDOR_ID|PRODUCT_ID|AUDIOKEY_REPORTID|AUDIOKEY_VALUE|CMD_REPORTID|FORMAT_AU|START_RADIO|STOP_RADIO|DYNAMIC_BLE|DEBUG_LOG' /vendor/etc/remote.txt 2>/dev/null

echo ""
echo "===== 4. 遥控器实际 VID/PID（与第 3 段对比即知要不要改）====="
for f in /sys/class/hidraw/hidraw*/device/uevent; do
  [ -f "$f" ] || continue
  echo "-- $f"
  grep -aE 'HID_ID|HID_NAME' "$f"
done
echo "（无输出 = 遥控器在休眠，按任意键唤醒后重跑本段）"

echo ""
echo "===== 5. 音频库现状（判断该不该推补丁）====="
md5sum /vendor/lib/libhbgdecode.so 2>/dev/null
echo "  出厂原版 a7faf0982963a0c5d78d9ffa691341ec  -> 可推补丁"
echo "  已打补丁 3826e81250faa877ed6c07977abd26d5  -> 无需再推"
echo "  其他值    -> 版本不同，禁止直接推补丁（用 libhbgdecode.stock.so 比对后再定）"

echo ""
echo "===== 6. 语音链路组件是否齐====="
pm list packages 2>/dev/null | grep -E 'cmremote|aispeech|sharjeck|xiri' || echo "WARN 没看到 CMCC 遥控器插件 / 语音 App"
ls /vendor/usr/keylayout/Vendor_0416_Product_0300.kl >/dev/null 2>&1 && echo "OK  keylayout 存在" || echo "WARN 没有 Vendor_0416_Product_0300.kl"
grep -a 'key 63' /vendor/usr/keylayout/Vendor_0416_Product_0300.kl 2>/dev/null

echo ""
echo "===== 7. hidraw 节点状态（必须是 c 开头字符设备）====="
ls -l /dev/hidraw* 2>/dev/null || echo "无节点（遥控器休眠，正常）"

echo ""
echo "===== 结论 ====="
echo "PASS 条件：第 1 段机型相同 + 第 2 段 libhbgdecode.so 存在 + 第 4 段 VID/PID 与本仓库一致(0416:0300)"
echo "WARN 条件：第 5 段 md5 为出厂原版（可推补丁）但第 4 段 VID/PID 不同（需改 remote.txt 四项）"
echo "FAIL 条件：第 2 段缺 libhbgdecode.so（方案不同，本修复无效）"