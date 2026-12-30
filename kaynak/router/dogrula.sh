#!/bin/sh
# Check a boot that should be running on the extroot. Changes nothing. Last line must be "SONUC: 0 BAD".
# dogrula.sh internetsiz = the router had no internet before the installation either, do not ask for it
K=/lib/extroot; . $K/common.sh
bad=0; I=/tmp/ctroot.d
t() { if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "BAD $1: got [$2] want [$3]"; bad=$((bad + 1)); fi; }
t extroot_active "$(on_extroot && echo y || echo n)" y
t size_over_60M "$([ "$(df -k /overlay | tail -n 1 | awk '{print $2}')" -gt 61440 ] && echo y || echo n)" y
t ubi_devices "$(cat /sys/class/ubi/ubi*/mtd_num | tr '\n' ' ')" "4 2 10 "
t calibration_mounted "$(grep -c ' /tmp/misc_ro ubifs ' /proc/mounts)" 1
t first_boot_scripts_done "$(for f in /rom/etc/uci-defaults/*; do [ -c "/overlay/upper/etc/uci-defaults/${f##*/}" ] || echo "${f##*/}"; done)" ""
t real_block "$(sha /sbin/block)" $BLOK_SHA
mkdir -p $I && mount -t ubifs -o noatime ubi0:rootfs_data $I
for f in network wireless dhcp firewall system dropbear; do t "settings_$f" "$(sha /etc/config/$f)" "$(sha $I/upper/etc/config/$f)"; done
t settings_readable "$([ -s $I/upper/etc/config/network ] && echo y || echo n)" y
umount $I
t lan_bridge "$([ -d /sys/class/net/br-lan ] && echo y || echo n)" y
t ssh_server "$(pidof dropbear >/dev/null && echo y || echo n)" y
if [ "$1" != internetsiz ]; then
# PPPoE and slow lines need a moment after the start: up to about 2 minutes
i=0; while [ $i -lt 24 ] && ! ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1; do sleep 5; i=$((i + 1)); done
t wan_up "$(ubus call network.interface.wan status 2>/dev/null | grep -c '"up": true')" 1
t internet "$(ping -c 2 -W 3 1.1.1.1 >/dev/null 2>&1 && echo y || echo n)" y
fi
echo "INFO $(dmesg | grep 'ctroot:' | tail -n 1)"
echo "INFO wifi: $(for d in /sys/class/net/phy*; do [ -e "$d" ] && echo "${d##*/}=$(cat $d/operstate)"; done | tr '\n' ' ')"
echo "INFO $(df -h /overlay | tail -n 1)"
echo "SONUC: $bad BAD"
