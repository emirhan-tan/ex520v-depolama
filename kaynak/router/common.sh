# ctroot: shared helpers. The caller sets K = directory of this kit (needed only by open_container).
BLOK_SHA=774680db8832d712fb24318e4fc9a5099864eb881b92579dc0e2e7de1a319174
say() { echo "ctroot: $*" >/dev/kmsg; }
sha() { [ -f "$1" ] && sha256sum <"$1" | cut -d' ' -f1; }
# power-cut safe one-line file write, read back
yaz() { echo "$2" >"$1.yeni" && mv "$1.yeni" "$1" && sync && [ "$(cat "$1")" = "$2" ]; }
bekle() { local i=0; while [ ! -e "$1" ] && [ $i -lt 10 ]; do sleep 1; i=$((i + 1)); done; [ -e "$1" ]; }
rom_id() {
	local r=/rom/etc/openwrt_release
	[ -f "$r" ] || r=/etc/openwrt_release
	cat /proc/version "$r" | sha256sum | cut -d' ' -f1
}
mtd_of() { sed -n "s/^mtd\([0-9][0-9]*\): .* \"$1\"\$/\1/p" /proc/mtd; }
ubi_of_mtd() {
	local d
	[ -n "$1" ] || return 1
	for d in /sys/class/ubi/ubi*; do
		[ -r "$d/mtd_num" ] && [ "$(cat "$d/mtd_num")" = "$1" ] && { echo "${d##*/ubi}"; return 0; }
	done
	return 1
}
has_vol() { [ -n "$1" ] && grep -qx "$2" /sys/class/ubi/ubi"$1"_*/name 2>/dev/null; }
# make "container" writable (RAM only, no flash write) and attach it; sets CT_UBI, or CT_ERR and returns 1
open_container() {
	local m s
	CT_UBI=""; CT_ERR=""
	m="$(mtd_of container)"; s="/sys/class/mtd/mtd$m"
	[ -n "$m" ] && [ "$(cat "$s/size") $(cat "$s/offset")" = "209715200 181403648" ] || { CT_ERR="no 200 MiB container partition at 0x0ad00000"; return 1; }
	[ "$(cat "$s/flags")" = 0x400 ] || insmod "$K/ctrw.ko"
	[ "$(cat "$s/flags")" = 0x400 ] || { CT_ERR="partition is not writable"; return 1; }
	CT_UBI="$(ubi_of_mtd "$m")" || { ubiattach -m "$m" >/dev/null 2>&1; CT_UBI="$(ubi_of_mtd "$m")"; } || { CT_ERR="attach failed"; return 1; }
	[ "$(cat "/sys/class/ubi/ubi$CT_UBI/ro_mode")" = 0 ] || { CT_ERR="UBI is read-only"; return 1; }
}
on_extroot() { grep -q '^ubi[0-9]*:extroot /overlay ubifs ' /proc/mounts; }
ic_katman() { grep -q '^/dev/ubi0_3 /overlay ubifs ' /proc/mounts; }
