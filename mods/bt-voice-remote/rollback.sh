#!/system/bin/sh
# 回滚到出厂状态（遥控器语音键会重新变成"按了没反应"）
# 用法：adb shell sh /data/local/tmp/rollback.sh

set -e
TMP=/data/local/tmp

mount -o rw,remount /vendor

if [ -f $TMP/remote.txt.stock ]; then
  cp $TMP/remote.txt.stock /vendor/etc/remote.txt
else
  echo "无备份，写回出厂值 0x1d5a / 0xc081 / 0x03 / 0x0221"
  printf 'VENDOR_ID:0x1d5a\r\nPRODUCT_ID:0xc081\r\nAUDIOKEY_REPORTID:0x03\r\nAUDIOKEY_VALUE:0x0221\r\nDYNAMIC_BLE:1\r\nSTART_RADIO:SNTK\r\nSTOP_RADIO:SNTK\r\nDEBUG_LOG:1\r\nFORMAT_AU:1\r\nCMD_REPORTID:0x01\r\n' > /vendor/etc/remote.txt
fi
chmod 644 /vendor/etc/remote.txt
cp -f /vendor/etc/remote.txt /data/HBG/remote.txt

if [ -f $TMP/libhbgdecode.stock.so ]; then
  cp $TMP/libhbgdecode.stock.so /vendor/lib/libhbgdecode.so
  chmod 644 /vendor/lib/libhbgdecode.so
fi

killall audioserver

md5sum /vendor/etc/remote.txt /data/HBG/remote.txt /vendor/lib/libhbgdecode.so
echo "回滚完成。出厂 so md5 = a7faf0982963a0c5d78d9ffa691341ec"