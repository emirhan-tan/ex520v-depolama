#!/bin/sh
# READ ONLY. First line: HAL: acik | deneme | kapali | yarim | yok | yabanci
K="${0%/*}"; . "$K/common.sh"
if [ "$(cat /tmp/sysinfo/board_name)" != tplink,ex520v ]; then echo "HAL: yabanci"; echo "Bu cihaz EX520v degil: $(cat /tmp/sysinfo/board_name)"; exit 0; fi
if on_extroot; then case "$(/lib/extroot/ctl durum)" in *"ayar: 1 "*) echo "HAL: deneme" ;; *) echo "HAL: acik" ;; esac
elif ! ic_katman; then echo "HAL: yabanci"; echo "/overlay beklenen yerde degil"
elif grep -qs '^# ctroot:' /sbin/block && [ -x /lib/extroot/ctl ]; then echo "HAL: kapali"
elif [ -e /lib/extroot ] || [ -e /overlay/extroot.on ]; then echo "HAL: yarim"
else echo "HAL: yok"; fi
[ ! -x /lib/extroot/ctl ] || /lib/extroot/ctl durum
df -h /overlay | tail -n 1
dmesg | grep 'ctroot:' | tail -n 1
