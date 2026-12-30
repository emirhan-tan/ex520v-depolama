#!/bin/sh
# READ ONLY. yedek.sh liste = name, size and sha256 of every partition except the running system (ubi0)
#            yedek.sh akis  = the same partitions as one raw stream;  yedek.sh ayar = OpenWrt settings (.tar.gz)
#            yedek.sh ozet  = sha256 of the container partition
K="${0%/*}"; . "$K/common.sh"
P="0 1 2 3 5 6 7 8 9"
# once container is in use it changes all the time, a raw copy would be worthless
[ -n "$(ubi_of_mtd "$(mtd_of container)")" ] || P="$P $(mtd_of container)"
ozet() { sha256sum <"/dev/mtd${1}ro" | cut -d' ' -f1; }
case "$1" in
liste) for i in $P; do echo "PARCA mtd$i $(cat /sys/class/mtd/mtd$i/name) $(cat /sys/class/mtd/mtd$i/size) $(ozet $i)"; done; echo "TAMAM liste" ;;
akis) for i in $P; do cat "/dev/mtd${i}ro" || exit 1; done ;;
ayar) exec sysupgrade -b - ;;
ozet) echo "OZET $(ozet "$(mtd_of container)")" ;;
*) echo "kullanim: yedek.sh liste|akis|ayar|ozet"; exit 1 ;;
esac
