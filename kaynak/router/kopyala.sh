#!/bin/sh
# Copies the internal overlay into the volume "extroot", proves the copy from flash, then marks it usable.
# Writes only inside that volume. An existing copy is replaced only with: kopyala.sh --uzerine-yaz
K=/lib/extroot; . $K/common.sh
M=/tmp/ctroot.x; W=/tmp/ctroot.w
die() { echo "DUR: $*"; umount $M 2>/dev/null; exit 1; }
bagla() {
	mkdir -p $M; ! grep -q " $M " /proc/mounts || die "$M zaten bagliydi, tekrar dene"
	mount -t ubifs -o noatime "ubi$CT_UBI:extroot" $M || die "baglanamadi"
	grep -q "^ubi$CT_UBI:extroot $M ubifs " /proc/mounts || die "yanlis birim bagli"
}
ic_katman || die "ic katmanda calismiyor (once: ctl kapat, sonra reboot)"
[ ! -e /overlay/extroot.on ] || die "extroot acik; once ctl kapat"
[ "$(rom_id)" = "$(cat $K/rom-id)" ] || die "rom-id uyusmuyor"
[ "$(sha $K/block)" = $BLOK_SHA ] || die "$K/block gercek program degil"
open_container || die "$CT_ERR"
has_vol "$CT_UBI" extroot || die "extroot birimi yok"
bagla
[ ! -e $M/extroot.id ] || [ "$1" = --uzerine-yaz ] || die "birimde hazir bir kopya var; icindeki paket ve ayarlar silinir. Bilerek yapiyorsan: kopyala.sh --uzerine-yaz"
rm -rf "${M:?}/extroot.id" "${M:?}/upper" "${M:?}/work" || die "eski icerik silinemedi"
sync
tar -C /overlay -cf - upper | tar -C $M -xf - || die "kopya"
cp -p $K/block $M/upper/sbin/block || die "block"
mkdir -p $M/work
# unmount and mount again so that the comparison reads the flash, not the page cache
sync; umount $M || die "umount"; bagla
# Not compared: the overlayfs attribute "opaque". A ROM directory that was deleted and created again shows its ROM files again.
meta() { ( cd "$1" && find . ! -path ./sbin/block -exec ls -ldn {} \; ) | awk '{ if ($1 ~ /^[bc]/) { s = $5 $6; i = 7 } else { s = $5; i = 6 }
	if ($1 ~ /^d/) s = "-"; n = ""; for (k = i + 3; k <= NF; k++) n = n " " $k; print $1, $3, $4, s n }' | sort; }
sums() { ( cd "$1" && find . -type f ! -path ./sbin/block -exec sha256sum {} \; ) | sort -k 2; }
mkdir -p $W
meta /overlay/upper >$W/m1; meta $M/upper >$W/m2
sums /overlay/upper >$W/s1; sums $M/upper >$W/s2
a=$(wc -l <$W/m1); b=$(wc -l <$W/s1)
echo "girdi: $a  dosya: $b  silinmis-isareti: $(grep -c '^c' $W/m1)"
[ "$a" -ge 60 ] && [ "$b" -ge 30 ] || die "liste cok kisa, karsilastirma guvenilmez"
cmp $W/m1 $W/m2 || die "izin/sahip/tur farki"
cmp $W/s1 $W/s2 || die "icerik farki"
[ "$(sha $M/upper/sbin/block)" = $BLOK_SHA ] || die "block farki"
# every first-boot script of the ROM must be marked as done, or Wi-Fi and WAN settings would be reset
n=0
for f in /rom/etc/uci-defaults/*; do
	[ -c "$M/upper/etc/uci-defaults/${f##*/}" ] || die "ilk acilis betigi isaretsiz: ${f##*/}"
	n=$((n + 1))
done
[ $n -ge 20 ] || die "ilk acilis betikleri bulunamadi ($n)"
mkdir -p $M/upper/etc/init.d $M/upper/etc/rc.d
cp $K/extroot-ok.init $M/upper/etc/init.d/extroot-ok && chmod 755 $M/upper/etc/init.d/extroot-ok || die "init"
ln -sf ../init.d/extroot-ok $M/upper/etc/rc.d/S99extroot-ok || die "rc.d"
sync; cp $K/rom-id $M/extroot.id && cmp $K/rom-id $M/extroot.id || die "isaret"
sync; umount $M || die "umount"
echo "TAMAM kopya ($n ilk acilis betigi isaretli, extroot henuz kapali)"
