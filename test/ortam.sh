# Sourced by benzet.sh and sahte_ssh.sh. Fake router on the PC: fake /proc /sys /dev, UBI volumes as directories,
# mount_root logic as in fstools 16718b6e. Needs KIT (kaynak/router) and SIMK (work dir).
mkdir -p "$SIMK/bin" "$SIMK/say" "$SIMK/eski"; export SIMK
FB="$SIMK/fakeblock"; printf '#!/bin/sh\nif [ "$1" = info ]; then echo "x: TYPE=\\"ubifs\\""; else echo "REAL $*"; fi\n' >"$FB"; chmod 755 "$FB"
FSHA=$(sha256sum <"$FB" | cut -d' ' -f1)
conv() { perl -pe 's#(?<![A-Za-z0-9_}*%.\])^\$])(/proc/|/sys/class|/dev/ubi|/dev/mtd|/tmp/|/rom/|/overlay|/etc/openwrt_release)#$ENV{SIMK}$1#g; s#\^/dev/ubi0_3 #^$ENV{SIMK}/dev/ubi0_3 #; s#(?<![A-Za-z0-9_}*%.\])^\$])(/lib/extroot|/sbin/block|/etc/config|/root/)#$ENV{SIMK}/overlay/upper$1#g; s#>/dev/kmsg#>>$ENV{SIMK}/dev/kmsg#; s#\[ -c "#[ -e "#' "$1" | sed "s/^BLOK_SHA=.*/BLOK_SHA=$FSHA/"; }
s() { printf '#!/usr/bin/dash\n%s\n' "$2" >"$SIMK/bin/$1"; chmod 755 "$SIMK/bin/$1"; }
# nothing is deleted recursively: old trees are moved to $SIMK/eski under a new number
[ -e "$SIMK/no" ] || printf '0\n' >"$SIMK/no"
s kenara 'n=$(cat ${SIMK:?}/no); for a; do [ -e "$a" ] || continue; n=$((n+1)); mv "$a" "${SIMK:?}/eski/$n"; done; echo $n >${SIMK:?}/no'
s sync ':'; s sleep ':'
s insmod 'echo "insmod ${1##*/}" >>$SIMK/log; [ -e $SIMK/say/insmod ] && exit 1; echo 0x400 >$SIMK/sys/class/mtd/mtd10/flags'
s ubiattach 'echo "ubiattach $*" >>$SIMK/log; [ -e $SIMK/say/attach ] && exit 1; [ "$2" = 10 ] || exit 1; d=$SIMK/sys/class/ubi/ubi2; mkdir -p $d; echo 10 >$d/mtd_num; echo 0 >$d/ro_mode; : >$SIMK/dev/ubi2; i=0; r=0; for v in app_Wifispot cfg_Wifispot extroot; do if [ -d $SIMK/vols/$v ]; then mkdir -p ${d}_$i; echo $v >${d}_$i/name; cat $SIMK/vols/$v.leb >${d}_$i/reserved_ebs; echo 0 >${d}_$i/upd_marker; echo 0 >${d}_$i/corrupted; r=$((r+$(cat $SIMK/vols/$v.leb))); fi; i=$((i+1)); done; echo $((756-r)) >$d/avail_eraseblocks'
s ubidetach 'echo "ubidetach $*" >>$SIMK/log; [ -e $SIMK/say/detach ] && exit 1; kenara $SIMK/sys/class/ubi/ubi2* $SIMK/dev/ubi2'
s ubimkvol 'echo "ubimkvol $*" >>$SIMK/log; [ -e $SIMK/say/mkvol ] && exit 1; mkdir $SIMK/vols/$3 || exit 1; echo $5 >$SIMK/vols/$3.leb; ubiattach -m 10'
s ubirmvol 'echo "ubirmvol $*" >>$SIMK/log; kenara $SIMK/vols/$3 $SIMK/vols/$3.leb $SIMK/sys/class/ubi/ubi2_*; ubiattach -m 10'
s mount 'echo "mount $*" >>$SIMK/log; [ -e $SIMK/say/mount ] && exit 1; d=; for l; do p=$d; d=$l; done; v=${p#*:}; [ -d $SIMK/vols/$v ] || exit 1; rmdir $d && mv $SIMK/vols/$v $d && echo "$p $d ubifs rw,noatime 0 0" >>$SIMK/proc/mounts'
s umount 'p=$(grep " $1 ubifs" $SIMK/proc/mounts | cut -d" " -f1); [ -n "$p" ] || exit 1; echo "umount $1" >>$SIMK/log; [ -e $SIMK/say/bitrot ] && [ -f $1/deneme.bin ] && echo x >>$1/deneme.bin; mv $1 $SIMK/vols/${p#*:}; mkdir -p $1; grep -v " $1 ubifs" $SIMK/proc/mounts >$SIMK/m; cat $SIMK/m >$SIMK/proc/mounts'
s df 'printf "h\nubi 1 170000 1 1 1%% /\n"'
s dd 'for a; do case $a in of=*) echo rastgele >${a#of=} ;; esac; done'
s dmesg 'cat $SIMK/dev/kmsg'
s pidof '[ -e $SIMK/say/no_$1 ] && exit 1; echo 1'
PATH="$SIMK/bin:$PATH"; export PATH
fail=0; NEREDE=""
ok() { if [ "$2" = "$3" ]; then echo "OK   $1"; else echo "FAIL $1"; echo "     got  [$2]"; echo "     want [$3]"; fail=1; fi; }
son() { tail -n 1 "$SIMK/dev/kmsg" 2>/dev/null; }
fabrika() {	# fresh router, internal overlay active
	kenara "$SIMK/proc" "$SIMK/sys" "$SIMK/dev" "$SIMK/tmp" "$SIMK/overlay" "$SIMK/vols" "$SIMK/rom" "$SIMK/etc" "$SIMK/say"
	mkdir -p "$SIMK/say" "$SIMK/proc" "$SIMK/sys/class/mtd/mtd10" "$SIMK/sys/class/ubi/ubi0" "$SIMK/sys/class/ubi/ubi1" "$SIMK/sys/class/net/br-lan" "$SIMK/dev" "$SIMK/tmp" "$SIMK/vols/app_Wifispot" "$SIMK/vols/cfg_Wifispot" "$SIMK/rom/etc/uci-defaults" "$SIMK/etc" "$SIMK/overlay/upper/etc/config" "$SIMK/overlay/upper/etc/uci-defaults" "$SIMK/overlay/upper/sbin" "$SIMK/overlay/upper/lib/extroot"
	printf 'dev:    size   erasesize  name\nmtd1: 00100000 00040000 "u-boot-env"\nmtd4: 02800000 00040000 "ubi0"\nmtd10: 0c800000 00040000 "container"\n' >"$SIMK/proc/mtd"
	echo "Linux 6.12.108 test" >"$SIMK/proc/version"; echo R1 >"$SIMK/rom/etc/openwrt_release"
	echo 209715200 >"$SIMK/sys/class/mtd/mtd10/size"; echo 181403648 >"$SIMK/sys/class/mtd/mtd10/offset"; echo 0x0 >"$SIMK/sys/class/mtd/mtd10/flags"
	echo 4 >"$SIMK/sys/class/ubi/ubi0/mtd_num"; echo 2 >"$SIMK/sys/class/ubi/ubi1/mtd_num"; echo 331 >"$SIMK/vols/app_Wifispot.leb"; echo 42 >"$SIMK/vols/cfg_Wifispot.leb"
	echo "$SIMK/dev/ubi0_3 $SIMK/overlay ubifs rw 0 0" >"$SIMK/proc/mounts"
	for i in $(seq 1 25); do : >"$SIMK/rom/etc/uci-defaults/s$i"; : >"$SIMK/overlay/upper/etc/uci-defaults/s$i"; done
	for i in $(seq 1 30); do echo "v$i" >"$SIMK/overlay/upper/etc/config/c$i"; done; echo eski >"$SIMK/overlay/upper/etc/config/network"
	cp "$FB" "$SIMK/overlay/upper/sbin/block"
	for f in $(ls "$KIT"); do conv "$KIT/$f" >"$SIMK/overlay/upper/lib/extroot/$f"; done; chmod 755 "$SIMK/overlay/upper/lib/extroot/"*
	: >"$SIMK/log"; : >"$SIMK/dev/kmsg"
}
E="$SIMK/overlay/upper/lib/extroot"
acil() {	# reboot with mount_root logic
	if grep -q ":extroot $SIMK/overlay " "$SIMK/proc/mounts"; then mv "$SIMK/overlay" "$SIMK/vols/extroot"; mv "$SIMK/vols/rootfs_data" "$SIMK/overlay"; fi
	kenara "$SIMK/tmp" "$SIMK/sys/class/ubi/ubi2"* "$SIMK/dev/ubi2"; mkdir -p "$SIMK/tmp" "$SIMK/tmp/extroot"; : >"$SIMK/proc/mounts"; : >"$SIMK/log"; echo 0x0 >"$SIMK/sys/class/mtd/mtd10/flags"
	mv "$SIMK/overlay" "$SIMK/tmp/overlay"
	if [ -f "$SIMK/tmp/overlay/upper/sbin/block" ]; then
		# preinit sees the scripts under /tmp/overlay, exactly as mount_root calls them
		PREINIT=1 dash "$SIMK/tmp/overlay/upper/sbin/block" extroot >"$SIMK/out" 2>&1; rc=$?
	else rc=255; fi
	if [ $rc = 0 ] && grep -q " $SIMK/tmp/extroot/overlay " "$SIMK/proc/mounts"; then
		mv "$SIMK/tmp/extroot/overlay" "$SIMK/overlay"; mv "$SIMK/tmp/overlay" "$SIMK/vols/rootfs_data"; echo "ubi2:extroot $SIMK/overlay ubifs rw 0 0" >"$SIMK/proc/mounts"; NEREDE=extroot
	else mv "$SIMK/tmp/overlay" "$SIMK/overlay"; echo "$SIMK/dev/ubi0_3 $SIMK/overlay ubifs rw 0 0" >"$SIMK/proc/mounts"; NEREDE=ic; fi
}
ctl() { dash "$E/ctl" "$@"; }
kurulu() { fabrika; dash "$E/birim.sh" yan >/dev/null; dash "$E/kur.sh" hazirlik >/dev/null; dash "$E/kopyala.sh" >/dev/null; dash "$E/kur.sh" sarmala >/dev/null; }

