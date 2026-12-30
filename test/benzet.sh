#!/usr/bin/dash
# Tests the router scripts on the PC against a fake router.   dash test/benzet.sh <NEW work dir, must not exist>
# Three independent groups run at the same time, each in its own directory.
set -u
T="$(cd "$(dirname "$0")" && pwd)"; KIT="$T/../kaynak/router"; SIMK="${1:?work dir}"
[ ! -e "$SIMK" ] || { echo "work dir already exists: $SIMK"; exit 1; }
mkdir -p "$SIMK" && SIMK="$(cd "$SIMK" && pwd)" || exit 1
if [ -z "${2:-}" ]; then
	for g in 1 2 3; do dash "$0" "$SIMK/g$g" $g >"$SIMK/g$g.txt" 2>&1 & done; wait
	cat "$SIMK"/g?.txt; [ "$(grep -c '^GROUP OK' "$SIMK"/g?.txt | grep -c ':1$')" = 3 ] && echo "ALL OK" || { echo "SOME FAILED"; exit 1; }
	exit 0
fi
. "$T/ortam.sh"

hazir() { fabrika; dash "$E/kur.sh" hazirlik >/dev/null; dash "$E/birim.sh" yan >/dev/null; }
idsay() { ls "$SIMK/vols/extroot" | grep -c id; }
if [ "$2" = 1 ]; then
echo "=== normal path"
fabrika
ok "copy without volume refused" "$(dash "$E/kur.sh" hazirlik | tail -1; dash "$E/kopyala.sh" | tail -1)" "TAMAM hazirlik
DUR: extroot birimi yok"
ok "volume yan" "$(dash "$E/birim.sh" yan | tail -1)" "TAMAM birim ubi2"
ok "volume layout" "$(ls "$SIMK/vols" | grep -v leb | tr '\n' ' ')$(cat "$SIMK/vols/extroot.leb")" "app_Wifispot cfg_Wifispot extroot 375"
ok "volume twice refused" "$(dash "$E/birim.sh" yan | tail -1)" "DUR: beklenmeyen birimler: app_Wifispot cfg_Wifispot extroot "
ok "copy" "$(dash "$E/kopyala.sh" | tail -1)" "TAMAM kopya (25 ilk acilis betigi isaretli, extroot henuz kapali)"
ok "second copy refused" "$(dash "$E/kopyala.sh" | cut -c1-35)" "DUR: birimde hazir bir kopya var; i"
ok "second copy forced" "$(dash "$E/kopyala.sh" --uzerine-yaz | tail -1 | cut -c1-11)" "TAMAM kopya"
acil; ok "boot before wrapper is unchanged" "$NEREDE $(cat "$SIMK/out")" "ic REAL extroot"
ok "wrapper install" "$(dash "$E/kur.sh" sarmala)" "TAMAM sarmala (extroot kapali)"
ok "wrapper install twice" "$(dash "$E/kur.sh" hazirlik; dash "$E/kur.sh" sarmala)" "TAMAM hazirlik
TAMAM sarmala (extroot kapali)"
ok "saved block still real" "$(sha256sum <"$E/block" | cut -d' ' -f1)" "$FSHA"
ok "normal call passes" "$(dash "$SIMK/overlay/upper/sbin/block" mount a)" "REAL mount a"
acil; ok "disabled boot" "$NEREDE $(son) log=$(cat "$SIMK/log")" "ic ctroot: not enabled -> internal overlay log="
echo "=== kuru mode: fuse proof"
ctl kuru; acil; ok "dry boot 1" "$NEREDE $(son) log=$(cat "$SIMK/log")" "ic ctroot: dry run, attempt 1 recorded -> internal overlay log="
acil; ok "dry boot 2 skipped" "$NEREDE $(son)" "ic ctroot: SKIPPED, 1 unfinished boot(s), limit 1 -> internal overlay"
ctl onayla >/dev/null; acil; ok "after confirm counts again" "$(son)" "ctroot: dry run, attempt 1 recorded -> internal overlay"
echo "=== trial"
ctl dene; acil; ok "trial boot" "$NEREDE $(son)" "extroot ctroot: using ubi2:extroot (attempt 1, limit 1)"
ok "extroot has the real block" "$(sha256sum <"$SIMK/overlay/upper/sbin/block" | cut -d' ' -f1)" "$FSHA"
ok "auto confirm refused in trial" "$(ctl oto-onay; echo $?) $(cat "$SIMK/vols/rootfs_data/extroot.try")" "1 1"
acil; ok "unconfirmed trial falls back" "$NEREDE $(son)" "ic ctroot: SKIPPED, 1 unfinished boot(s), limit 1 -> internal overlay"
ok "confirm on fallback refused" "$(ctl onayla)" "HATA: bu acilis ic katmanda, onaylanmadi"
ctl dene; acil; ok "trial again" "$NEREDE $(ctl onayla)" "extroot onaylandi"
acil; ok "confirmed trial boots extroot" "$NEREDE" extroot
echo "=== permanent"
ctl kalici; ok "status on extroot" "$(ctl durum | head -2 | tr '\n' '|')" "aktif: extroot|ayar: 3  bitmemis acilis: 0|"
echo yeni >"$SIMK/overlay/upper/etc/config/network"
acil; acil; acil; ok "third unfinished boot still extroot" "$NEREDE $(son)" "extroot ctroot: using ubi2:extroot (attempt 3, limit 3)"
: >"$SIMK/say/no_netifd"; ok "auto confirm needs netifd" "$(ctl oto-onay; echo $?)" 1; rm "${SIMK:?}/say/no_netifd"
acil; ok "fourth falls back" "$NEREDE $(son)" "ic ctroot: SKIPPED, 3 unfinished boot(s), limit 3 -> internal overlay"
ok "old settings on fallback" "$(cat "$SIMK/overlay/upper/etc/config/network")" eski
ctl kalici; acil; ok "back on extroot with new settings" "$NEREDE $(cat "$SIMK/overlay/upper/etc/config/network") $(ctl oto-onay; echo $?) $(ls "$SIMK/vols/rootfs_data" | grep -c try)" "extroot yeni 0 0"
ok "copy script refuses on extroot" "$(dash "$E/kopyala.sh" --uzerine-yaz | cut -c1-31)" "DUR: ic katmanda calismiyor (on"
ok "wrapper script refuses on extroot" "$(dash "$E/kur.sh" sarmala | cut -c1-29)" "DUR: ic katmanda calismiyor ("
ctl kapat; acil; ok "off" "$NEREDE $(son)" "ic ctroot: not enabled -> internal overlay"
elif [ "$2" = 2 ]; then
kurulu
echo "=== failures"
echo R2 >"$SIMK/rom/etc/openwrt_release"; ctl dene; acil; ok "other firmware" "$NEREDE $(son)" "ic ctroot: firmware changed -> internal overlay"; echo R1 >"$SIMK/rom/etc/openwrt_release"
ctl dene; : >"$SIMK/say/insmod"; acil; ok "module refused" "$NEREDE $(son)" "ic ctroot: partition is not writable -> internal overlay"; rm "${SIMK:?}/say/insmod"
ctl dene; : >"$SIMK/say/attach"; acil; ok "attach fails" "$NEREDE $(son)" "ic ctroot: attach failed -> internal overlay"; rm "${SIMK:?}/say/attach"
ctl dene; : >"$SIMK/say/mount"; acil; ok "mount fails" "$NEREDE $(son)" "ic ctroot: mount failed -> internal overlay"; rm "${SIMK:?}/say/mount"
ctl dene; echo x >"$SIMK/vols/extroot/extroot.id"; acil; ok "unmarked volume" "$NEREDE $(son)" "ic ctroot: volume was not prepared for this firmware -> internal overlay"
ctl dene; echo 100 >"$SIMK/sys/class/mtd/mtd10/size"; acil; ok "wrong size" "$NEREDE $(son) log=$(cat "$SIMK/log")" "ic ctroot: no 200 MiB container partition at 0x0ad00000 -> internal overlay log="
kurulu; ctl dene; : >"$SIMK/overlay/extroot.on"; acil; ok "torn state file" "$NEREDE $(son)" "ic ctroot: not enabled -> internal overlay"
kurulu; ctl dene; rm "${SIMK:?}/overlay/upper/lib/extroot/common.sh"; acil; ok "kit incomplete" "$NEREDE" ic
kurulu; ctl dene; rm "${SIMK:?}/overlay/upper/sbin/block"; acil; ok "rescue: wrapper deleted" "$NEREDE" ic
kurulu; ctl kalici; acil; echo yeni >"$SIMK/overlay/upper/etc/config/network"; acil; ok "in use" "$NEREDE" extroot
rm -f "${SIMK:?}/vols/rootfs_data/extroot.on" "${SIMK:?}/vols/rootfs_data/extroot.try"; acil; ok "rescue as in menu 8" "$NEREDE $(cat "$SIMK/overlay/upper/etc/config/network")" "ic eski"
mkdir -p "$SIMK/tmp/sysinfo"; echo tplink,ex520v >"$SIMK/tmp/sysinfo/board_name"; ok "state after the rescue" "$(dash "$E/durum.sh" | head -1)" "HAL: kapali"
ctl kalici; acil; ok "nothing lost after the rescue" "$NEREDE $(cat "$SIMK/overlay/upper/etc/config/network")" "extroot yeni"
kurulu; mkdir -p "$SIMK/tmp/sysinfo" "$SIMK/tmp/kit"; echo tplink,ex520v >"$SIMK/tmp/sysinfo/board_name"; cp "$E"/* "$SIMK/tmp/kit/"
ok "removal without the phrase" "$(dash "$SIMK/tmp/kit/kaldir.sh" | cut -c1-14) $(ls "$SIMK/vols" | grep -c extroot)" "DUR: kullanim: 2"
kenara "$E" "$SIMK/overlay/upper/sbin/block"; ok "removal after a factory reset" "$(dash "$SIMK/tmp/kit/kaldir.sh" HEPSINI-SIL | tail -1) $(ls "$SIMK/vols" | grep -v leb | tr '\n' ' ')" "TAMAM kaldir app_Wifispot cfg_Wifispot "
echo "Linux 6.12.122 test" >"$SIMK/proc/version"; ok "removal on another kernel refused" "$(dash "$SIMK/tmp/kit/kaldir.sh" HEPSINI-SIL | cut -c1-20)" "DUR: cekirdek farkli"
kurulu; cp "$SIMK/overlay/upper/sbin/block" "$E/block"; timeout 10 dash "$SIMK/overlay/upper/sbin/block" mount >/dev/null 2>&1; ok "self-exec loop stopped" "$?" 126
ok "wrapper over broken save refused" "$(dash "$E/kur.sh" sarmala)" "DUR: $E/block gercek program degil; once hazirlik"
ok "hazirlik refuses to save the wrapper" "$(dash "$E/kur.sh" hazirlik)" "DUR: $SIMK/overlay/upper/sbin/block beklenen program degil"
kurulu; ok "kaldir" "$(dash "$E/kur.sh" kaldir) $(sha256sum <"$SIMK/overlay/upper/sbin/block" | cut -d' ' -f1)" "TAMAM kaldir $FSHA"
hazir; rm "${SIMK:?}/overlay/upper/etc/uci-defaults/s7"
ok "missing whiteout refused" "$(dash "$E/kopyala.sh" | tail -1) id=$(idsay)" "DUR: ilk acilis betigi isaretsiz: s7 id=0"
hazir; R=$(command -v tar)
printf '#!/usr/bin/dash\ncase "$*" in *-xf*) "%s" "$@"; echo x >>$SIMK/tmp/ctroot.x/upper/etc/config/network;; *) exec "%s" "$@";; esac\n' "$R" "$R" >"$SIMK/bin/tar"; chmod 755 "$SIMK/bin/tar"
ok "damaged copy refused" "$(dash "$E/kopyala.sh" 2>/dev/null | tail -1) id=$(idsay)" "DUR: izin/sahip/tur farki id=0"
printf '#!/usr/bin/dash\ncase "$*" in *-xf*) cat >/dev/null; mkdir -p $SIMK/tmp/ctroot.x/upper/sbin;; *) exec "%s" "$@";; esac\n' "$R" >"$SIMK/bin/tar"
ok "empty copy refused" "$(dash "$E/kopyala.sh" 2>/dev/null | tail -1) id=$(idsay)" "DUR: izin/sahip/tur farki id=0"; rm "${SIMK:?}/bin/tar"
hazir; s find ':'
ok "empty lists refused" "$(dash "$E/kopyala.sh" 2>/dev/null | tail -1)" "DUR: liste cok kisa, karsilastirma guvenilmez"; rm "${SIMK:?}/bin/find"
else
echo "=== volume failures"
fabrika; : >"$SIMK/say/bitrot"; ok "bad read-back" "$(dash "$E/birim.sh" yan | tail -1)" "DUR: geri okunan veri farkli"
fabrika; : >"$SIMK/say/detach"; ok "detach fails" "$(dash "$E/birim.sh" yan | tail -1)" "DUR: ayrilamadi"
fabrika; echo 400 >"$SIMK/vols/app_Wifispot.leb"; ok "too little space" "$(dash "$E/birim.sh" yan | tail -1) $(ls "$SIMK/vols" | grep -c extroot)" "DUR: bos blok az: 314 0"
fabrika; ok "tam without the phrase" "$(dash "$E/birim.sh" tam | cut -c1-14) $(grep -c ubirmvol "$SIMK/log")" "DUR: kullanim: 0"
ok "tam" "$(dash "$E/birim.sh" tam STOK-VERISI-SILINSIN | tail -1) $(ls "$SIMK/vols" | grep -v leb | tr '\n' ' ')$(cat "$SIMK/vols/extroot.leb")" "TAMAM birim ubi2 extroot 748"
kurulu; ok "tam over an existing extroot refused" "$(dash "$E/birim.sh" tam STOK-VERISI-SILINSIN | cut -c1-24) $(ls "$SIMK/vols" | grep -v leb | tr '\n' ' ')" "DUR: beklenmeyen birimle app_Wifispot cfg_Wifispot extroot "
fi
[ $fail = 0 ] && echo "GROUP OK $2" || echo "GROUP FAILED $2"
