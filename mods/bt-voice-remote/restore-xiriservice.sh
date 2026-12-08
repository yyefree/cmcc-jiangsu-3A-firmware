#!/system/bin/sh
# 恢复讯飞 xiriservice（话筒键转发员）：rc 文件名改回 + 立即拉起 + 自检
# 用法：adb push restore-xiriservice.sh /data/local/tmp/ && adb shell sh /data/local/tmp/restore-xiriservice.sh

RC=/system/etc/init/xiriservice.rc
RC_OFF=/system/etc/init/xiriservice.rc.off

echo "===== 0. 当前状态 ====="
ls -l $RC $RC_OFF 2>/dev/null
getprop init.svc.xiriservice

echo ""
echo "===== 1. 恢复 rc 文件名（确保重启后自启）====="
if [ -f "$RC_OFF" ]; then
    mount -o rw,remount /system
    mv -f $RC_OFF $RC
    sync
    mount -o ro,remount /system
    echo "已把 xiriservice.rc.off 改回 xiriservice.rc"
elif [ -f "$RC" ]; then
    echo "rc 文件名本来就正确"
else
    echo "!! 两个文件都不存在，需从 /data/local/tmp/ifly_backup/system_etc_init/xiriservice.rc 拷回"
    if [ -f /data/local/tmp/ifly_backup/system_etc_init/xiriservice.rc ]; then
        mount -o rw,remount /system
        cp -f /data/local/tmp/ifly_backup/system_etc_init/xiriservice.rc $RC
        chmod 644 $RC
        sync
        mount -o ro,remount /system
        echo "已从备份拷回 rc"
    fi
fi

echo ""
echo "===== 2. 检查二进制与库 ====="
for f in /system/bin/xiriservice_All /system/lib/libiflyblesvc_xiri_d.so /system/lib/libxdriver_xiri_d.so; do
    if [ -f "$f" ]; then
        ls -l "$f"
    else
        echo "!! 缺失 $f（可从 /data/local/tmp/ifly_backup/ 拷回）"
    fi
done

echo ""
echo "===== 3. 拉起服务 ====="
setprop ctl.start xiriservice
sleep 3
getprop init.svc.xiriservice
ps -A | grep xirisvc | grep -v grep

echo ""
echo "===== 4. 结论 ====="
if ps -A | grep -q xirisvc2; then
    echo "OK：xirisvc 已在运行。现在按住遥控器蓝色话筒键测试，应出现“您好，请吩咐”并出字。"
else
    echo "!! 仍未运行。试：setprop ctl.stop xiriservice; sleep 1; setprop ctl.start xiriservice"
    echo "   若仍失败，logcat -d | grep -i xiri 看初始化报错"
fi