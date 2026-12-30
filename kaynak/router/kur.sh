#!/bin/sh
# kur.sh hazirlik = save the real block program and the firmware id (boot unchanged)
# kur.sh sarmala  = put the wrapper at /sbin/block (extroot stays off)
# kur.sh kaldir   = put the real block program back
K=/lib/extroot; . $K/common.sh
die() { echo "DUR: $*"; exit 1; }
geri() { cp -p $K/block /sbin/block.yeni && [ "$(sha /sbin/block.yeni)" = $BLOK_SHA ] && sync && mv /sbin/block.yeni /sbin/block && sync; }
ic_katman || die "ic katmanda calismiyor (once: ctl kapat, sonra reboot)"
if [ "$1" != hazirlik ]; then [ "$(sha $K/block)" = $BLOK_SHA ] || die "$K/block gercek program degil; once hazirlik"; fi
case "$1" in
hazirlik)
	# never overwrite a good saved copy, never save anything but the known program
	if [ "$(sha $K/block)" != $BLOK_SHA ]; then
		[ "$(sha /sbin/block)" = $BLOK_SHA ] || die "/sbin/block beklenen program degil"
		cp -p /sbin/block $K/block.yeni && [ "$(sha $K/block.yeni)" = $BLOK_SHA ] || die "block kopyasi bozuk"
		mv $K/block.yeni $K/block
	fi
	yaz $K/rom-id "$(rom_id)" || die "rom-id yazilamadi"
	[ "$(wc -c <$K/rom-id)" -eq 65 ] || die "rom-id bozuk"
	$K/block info | grep -q 'TYPE="ubifs"' || die "kaydedilen block calismiyor"
	echo "TAMAM hazirlik" ;;
sarmala)
	[ "$(rom_id)" = "$(cat $K/rom-id)" ] || die "rom-id uyusmuyor"
	[ ! -e /overlay/extroot.on ] || die "extroot acik; once ctl kapat"
	rm -f /overlay/extroot.try
	$K/block info >/tmp/ctroot.b1
	cp $K/block-wrapper.sh /sbin/block.yeni && chmod 755 /sbin/block.yeni && cmp $K/block-wrapper.sh /sbin/block.yeni || die "sarmalayici kopyalanamadi"
	sync; mv /sbin/block.yeni /sbin/block; sync
	/sbin/block info >/tmp/ctroot.b2
	if ! grep -q 'TYPE="ubifs"' /tmp/ctroot.b2 || ! cmp /tmp/ctroot.b1 /tmp/ctroot.b2; then geri; die "sarmalayici ile block farkli davrandi, geri alindi"; fi
	echo "TAMAM sarmala (extroot kapali)" ;;
kaldir) geri || die "geri konamadi"; echo "TAMAM kaldir" ;;
*) die "kullanim: kur.sh hazirlik|sarmala|kaldir" ;;
esac
