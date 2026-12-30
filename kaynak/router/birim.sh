#!/bin/sh
# birim.sh yan                       = volume "extroot" in the free space of container, stock volumes stay
# birim.sh tam STOK-VERISI-SILINSIN  = delete the two stock volumes first, use the whole partition
# Then proves the area with a 32 MiB write, detach, attach and read back.
K="${0%/*}"; . "$K/common.sh"
T=/tmp/ctroot.t
die() { echo "DUR: $*"; umount $T 2>/dev/null; exit 1; }
case "$1 $2" in "yan ") N=375 ;; "tam STOK-VERISI-SILINSIN") N=748 ;; *) die "kullanim: birim.sh yan | birim.sh tam STOK-VERISI-SILINSIN" ;; esac
ic_katman || die "ic katmanda calismiyor"
bagla() {
	open_container || die "$CT_ERR"
	U=$CT_UBI; S=/sys/class/ubi/ubi$U
	[ -n "$U" ] && [ "$(cat $S/mtd_num)" = "$(mtd_of container)" ] || die "yanlis UBI aygiti"
	bekle /dev/ubi$U || die "/dev/ubi$U yok"
}
bagla
ad="$(cat ${S}_*/name 2>/dev/null | sort | tr '\n' ' ')"
case "$1:$ad" in "yan:app_Wifispot cfg_Wifispot "|"yan:"|"tam:app_Wifispot cfg_Wifispot "|"tam:cfg_Wifispot "|"tam:") ;; *) die "beklenmeyen birimler: $ad" ;; esac
if [ "$1" = tam ]; then
	for v in app_Wifispot cfg_Wifispot; do if has_vol $U $v; then ubirmvol /dev/ubi$U -N $v || die "$v silinemedi"; fi; done
fi
[ "$(cat $S/avail_eraseblocks)" -ge $((N + 4)) ] || die "bos blok az: $(cat $S/avail_eraseblocks)"
ubimkvol /dev/ubi$U -N extroot -S $N || die "birim olusturulamadi"
has_vol $U extroot || die "birim gorunmuyor"
mkdir -p $T
mount -t ubifs -o noatime ubi$U:extroot $T || die "ilk baglama"
dd if=/dev/urandom of=$T/deneme.bin bs=1M count=32 2>/dev/null || die "yazma"
sync; a="$(sha $T/deneme.bin)"; [ ${#a} = 64 ] || die "ozet alinamadi"
umount $T && ubidetach -m "$(mtd_of container)" || die "ayrilamadi"
[ ! -e $S ] || die "ubi$U hala bagli"
bagla
mount -t ubifs -o noatime ubi$U:extroot $T || die "ikinci baglama"
[ "$(sha $T/deneme.bin)" = "$a" ] || die "geri okunan veri farkli"
rm $T/deneme.bin; sync; df -h $T; umount $T || die "umount"
for v in ${S}_*; do echo "${v##*/} $(cat $v/name) reserved=$(cat $v/reserved_ebs) upd_marker=$(cat $v/upd_marker) corrupted=$(cat $v/corrupted)"; done
echo "TAMAM birim ubi$U"
