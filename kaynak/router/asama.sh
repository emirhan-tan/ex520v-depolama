#!/bin/sh
# Checks between the restarts. asama.sh kuru1|kuru2|deneme [internetsiz]|kalici|son|vazgec
K=/lib/extroot; . $K/common.sh
T=/root/ex520v-sinama
die() { echo "DUR: $*"; exit 1; }
son() { dmesg | grep 'ctroot:' | tail -n 1 | sed 's/.*ctroot: //'; }
case "$1" in
kuru1)	# the wrapper ran at boot, stored the attempt and stopped
	[ "$(son)" = "dry run, attempt 1 recorded -> internal overlay" ] && ic_katman || die "acilis betigi beklendigi gibi calismadi: $(son)" ;;
kuru2)	# the boot was left unconfirmed on purpose, so this one had to be skipped
	[ "$(son)" = "SKIPPED, 1 unfinished boot(s), limit 1 -> internal overlay" ] && ic_katman || die "otomatik geri donus calismadi: $(son)"
	# the whole mount path once, while the router keeps running on the old storage
	$K/ctl dene || die "ayar yazilamadi"
	PREINIT=1 /overlay/upper/sbin/block extroot || { $K/ctl kapat; die "depo baglanamadi: $(son)"; }
	grep -q '^ubi[0-9]*:extroot /tmp/extroot/overlay ubifs ' /proc/mounts && umount /tmp/extroot/overlay || { $K/ctl kapat; die "depo yanlis yere baglandi"; }
	$K/ctl dene || die "ayar yazilamadi" ;;
deneme) sh $K/dogrula.sh "$2"; exit 0 ;;
kalici)
	on_extroot || die "router su an eski depolamada"
	dd if=/dev/urandom of=$T.bin bs=1M count=16 2>/dev/null && sha $T.bin >$T.txt && sync || die "sinama dosyasi yazilamadi"
	$K/ctl onayla && $K/ctl kalici || die "kalici yapilamadi" ;;
son)
	on_extroot || die "router eski depolamada acildi: $(son)"
	[ -s $T.txt ] && [ "$(sha $T.bin)" = "$(cat $T.txt)" ] || die "sinama dosyasi degismis"
	rm -f $T.bin $T.txt
	i=0; while [ $i -lt 40 ]; do $K/ctl durum | grep -q 'bitmemis acilis: 0$' && break; sleep 5; i=$((i + 1)); done
	$K/ctl durum; [ $i -lt 40 ] || die "acilis onaylanmadi, sayac sifirlanmadi" ;;
vazgec) $K/ctl kapat || die "kapatilamadi" ;;
ac) $K/ctl kalici || die "acilamadi" ;;
*) die "kullanim: asama.sh kuru1|kuru2|deneme|kalici|son|vazgec|ac" ;;
esac
echo "TAMAM $1"
