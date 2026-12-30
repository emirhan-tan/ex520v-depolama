#!/bin/sh
# kurulum.sh yan <sha256 of container>                       (stock volumes stay, about 82 MB)
# kurulum.sh tam <sha256 of container> STOK-VERISI-SILINSIN  (stock volumes deleted, about 166 MB)
# Creates and tests the volume, copies the system, installs the wrapper in dry-run mode. Does not reboot.
K="${0%/*}"; . "$K/common.sh"
die() { echo "DUR: $*"; exit 1; }
case "$1:$3" in yan:|tam:STOK-VERISI-SILINSIN) ;; *) die "kullanim: kurulum.sh yan|tam <ozet> [onay]" ;; esac
sh "$K/kontrol.sh" >/tmp/ctroot.k; [ "$(tail -n 1 /tmp/ctroot.k)" = "SONUC: 0 BAD" ] || { grep '^BAD' /tmp/ctroot.k; die "on kontrol gecmedi, hicbir sey yazilmadi"; }
# the backup on the PC must be a backup of THIS router in THIS state
[ ${#2} = 64 ] && [ "$(sha256sum <"/dev/mtd$(mtd_of container)ro" | cut -d' ' -f1)" = "$2" ] || die "bilgisayardaki yedek bu router'in su anki haline ait degil, hicbir sey yazilmadi"
# from here on the router counts as "yarim" until everything is done
mkdir -p /lib/extroot && cp "$K"/* /lib/extroot/ && sync || die "dosyalar kopyalanamadi"
for f in "$K"/*; do cmp "$f" "/lib/extroot/${f##*/}" || die "${f##*/} bozuk kopyalandi"; done
K=/lib/extroot
insmod $K/ctrw.ko || die "modul yuklenemedi"
for d in /sys/class/mtd/mtd*; do
	case "$d" in *ro) continue ;; esac
	case "$(cat $d/name):$(cat $d/flags)" in container:0x400|ubi0:0x400|u-boot-env:0x400|*:0x0) ;; *) die "beklenmeyen yazma izni: $(cat $d/name)" ;; esac
done
sh $K/birim.sh "$1" ${3:+"$3"} | tee /tmp/ctroot.b; case "$(tail -n 1 /tmp/ctroot.b)" in "TAMAM birim"*) ;; *) die "depo olusturulamadi" ;; esac
sh $K/kur.sh hazirlik && sh $K/kopyala.sh && sh $K/kur.sh sarmala && $K/ctl kuru || die "kurulum yarim kaldi"
echo "TAMAM kurulum"
