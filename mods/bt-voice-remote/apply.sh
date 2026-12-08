#!/system/bin/sh
# 魔百盒 3A 蓝牙语音遥控器（0x0416:0x0300）一键修复
# 用法：adb push remote.txt libhbgdecode.patched.so apply.sh /data/local/tmp/ && adb shell sh /data/local/tmp/apply.sh
# 前置：root；/vendor 只读需 remount；remote.txt 必须是 CRLF

set -e
TMP=/data/local/tmp

echo "[1/6] 备份出厂文件（仅首次）"
[ -f $TMP/remote.txt.stock ] || cp /vendor/etc/remote.txt $TMP/remote.txt.stock
[ -f $TMP/libhbgdecode.stock.so ] || cp /vendor/lib/libhbgdecode.so $TMP/libhbgdecode.stock.so

echo "[2/6] /vendor 转可写"
mount -o rw,remount /vendor

echo "[3/6] 写入 remote.txt（VID/PID/按键）"
cp $TMP/remote.txt /vendor/etc/remote.txt
chmod 644 /vendor/etc/remote.txt

echo "[4/6] 同步运行期副本 /data/HBG/remote.txt"
cp -f /vendor/etc/remote.txt /data/HBG/remote.txt

echo "[5/6] 替换 libhbgdecode.so（音频帧首字节 0x1E -> 0xFC）"
cp $TMP/libhbgdecode.patched.so /vendor/lib/libhbgdecode.so
chmod 644 /vendor/lib/libhbgdecode.so

echo "[6/6] 重启 audioserver 让 HAL 重读配置"
killall audioserver

echo "--- 结果 ---"
head -c 200 /vendor/etc/remote.txt | tr '\r' ' '
echo ""
md5sum /vendor/etc/remote.txt /data/HBG/remote.txt /vendor/lib/libhbgdecode.so
echo "期望：remote 两处同 md5(325fa791...)，so 为 3826e812..."
echo "完成后按遥控器任意键唤醒，再按住蓝色话筒键测试。"