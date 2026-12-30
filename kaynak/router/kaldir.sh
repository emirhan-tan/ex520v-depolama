#!/bin/sh
# kaldir.sh HEPSINI-SIL = remove everything: wrapper, kit and the volume "extroot" WITH ITS CONTENT.
# Runs only on the internal overlay. Stock volumes that were deleted earlier do not come back.
K="${0%/*}"; . "$K/common.sh"
die() { echo "DUR: $*"; exit 1; }
[ "$1" = HEPSINI-SIL ] || die "kullanim: kaldir.sh HEPSINI-SIL"
[ "$(cat /tmp/sysinfo/board_name)" = tplink,ex520v ] || die "bu cihaz EX520v degil"
ic_katman || die "once yeni depoyu kapatip router'i yeniden baslat"
grep -q ' 6\.12\.108 ' /proc/version || die "cekirdek farkli, bu arac yalnizca v1.0.0 icindir"
rm -f /overlay/extroot.on /overlay/extroot.try; sync
# the real program must be back before its saved copy is deleted
# (after a factory reset neither of them exists, only the volume is left)
if [ -e /lib/extroot/block ] && [ "$(sha /sbin/block)" != $BLOK_SHA ]; then sh /lib/extroot/kur.sh kaldir || die "asil block programi geri konamadi"; fi
! grep -qs '^# ctroot:' /sbin/block || die "acilis betigi hala /sbin/block yerinde"
open_container || die "$CT_ERR"
if has_vol "$CT_UBI" extroot; then
	! grep -q "^ubi$CT_UBI:extroot " /proc/mounts || die "depo hala bagli; router'i yeniden baslatip tekrar dene"
	ubirmvol "/dev/ubi$CT_UBI" -N extroot || die "depo silinemedi"
fi
ubidetach -m "$(mtd_of container)" || die "container ayrilamadi"
[ ! -e /lib/extroot ] || rm -r /lib/extroot || die "dosyalar silinemedi"
sync; echo "TAMAM kaldir"
