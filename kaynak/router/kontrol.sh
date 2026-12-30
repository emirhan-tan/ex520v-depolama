#!/bin/sh
# READ ONLY check of every assumption before anything is changed. Last line must be "SONUC: 0 BAD".
K="${0%/*}"; . "$K/common.sh"
bad=0
t() { if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "BAD $1: got [$2] want [$3]"; bad=$((bad + 1)); fi; }
has() { command -v "$1" >/dev/null && echo y || echo n; }
m="$(mtd_of container)"; s=/sys/class/mtd/mtd$m
t board "$(cat /tmp/sysinfo/board_name)" tplink,ex520v
t kernel "$(uname -r)" 6.12.108
t cmdline "$(grep -o 'ubi.mtd=[^ ]*' /proc/cmdline | tr '\n' ' ')" "ubi.mtd=ubi0 "
t kernel_volume "$(cat /sys/class/ubi/ubi0_1/name)" kernel
t kernel_sha "$(head -c 4500504 /dev/ubi0_1 | sha256sum | cut -d' ' -f1)" 1b7fc684071d6dd69553fc8e6f97c4c5a6cc1bd803c2cf7da42ae4cb82a76754
t module_reference "$(sha /lib/modules/6.12.108/nf_flow_table_inet.ko)" 89ff10b77dead92e8e3a9353063ddf9394c82bc0fb184a166c035fa842ea896a
t symbols "$(grep -cE ' T (get_mtd_device_nm|put_mtd_device)$' /proc/kallsyms)" 2
t modules_enabled "$(cat /proc/sys/kernel/modules_disabled)" 0
t real_block "$(sha /sbin/block)" $BLOK_SHA
[ -e /sbin/block ] || echo "INFO PAKET-YOK block-mount"
t block_not_in_rom "$([ -e /rom/sbin/block ] && echo y || echo n)" n
t overlay "$(ic_katman && echo y || echo n)" y
t overlay_volume "$(cat /sys/class/ubi/ubi0_3/name)" rootfs_data
t overlay_free_2M "$([ "$(df -k /overlay | tail -n 1 | awk '{print $4}')" -gt 2048 ] && echo y)" y
t container_number "$m" 10
t container_size "$(cat $s/size)" 209715200
t container_offset "$(cat $s/offset)" 181403648
t container_erasesize "$(cat $s/erasesize)" 262144
t container_flags "$(cat $s/flags)" 0x0
t container_bad_blocks "$(cat $s/bad_blocks)" 0
t ubi_devices "$(cat /sys/class/ubi/ubi*/mtd_num | tr '\n' ' ')" "4 2 "
t failsafe_button_module "$(grep -c '^gpio_button_hotplug ' /proc/modules)" 1
t stock_flag_unset "$(fw_printenv -n tp_boot_idx 2>/dev/null)" ""
t trial_flag_unset "$(fw_printenv -n ex520v_trial 2>/dev/null)" ""
t fstab_no_overlay "$(uci -q show fstab | grep -c "target='/overlay'")" 0
t lan_bridge "$([ -d /sys/class/net/br-lan ] && echo y || echo n)" y
t ssh_server "$(pidof dropbear >/dev/null && echo y || echo n)" y
t not_installed_yet "$([ -e /lib/extroot ] || [ -e /overlay/extroot.on ] && echo y || echo n)" n
t first_boot_scripts_done "$(for f in /rom/etc/uci-defaults/*; do [ -c "/overlay/upper/etc/uci-defaults/${f##*/}" ] || echo "${f##*/}"; done)" ""
for c in ubiattach ubidetach ubimkvol ubirmvol insmod tar cmp sync find awk sort wc dd tail pidof sha256sum; do t "tool_$c" "$(has $c)" y; done
echo "INFO panic=$(cat /proc/sys/kernel/panic) panic_on_oops=$(cat /proc/sys/kernel/panic_on_oops) lan1=$(cat /sys/class/net/lan1/carrier 2>/dev/null) lan2=$(cat /sys/class/net/lan2/carrier 2>/dev/null) lan3=$(cat /sys/class/net/lan3/carrier 2>/dev/null)"
echo "INFO wan_up=$(ubus call network.interface.wan status 2>/dev/null | grep -c '"up": true') internet=$(ping -c 2 -W 3 1.1.1.1 >/dev/null 2>&1 && echo y || echo n)"
echo "INFO preinit used block: $(dmesg | grep -c 'loading kmods from internal overlay')"
echo "SONUC: $bad BAD"
