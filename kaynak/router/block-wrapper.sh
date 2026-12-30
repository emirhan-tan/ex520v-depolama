#!/bin/sh
# ctroot: installed as /sbin/block in the INTERNAL overlay only. mount_root runs it in preinit as
# /tmp/overlay/upper/sbin/block extroot. Exit code != 0 always means "keep using the internal overlay".
# <internal overlay>/extroot.on: kuru = count and stop, 1 = trial (one strike), 3 = permanent (three strikes)
B=""; case "$0" in */sbin/block) B="${0%/sbin/block}" ;; esac
K="$B/lib/extroot"
if [ "$1" != extroot ] || [ -z "$PREINIT" ]; then
	# exec keeps the PID: seeing our own PID here means "block" is this script again, not the real program
	[ "$CTROOT_PID" != "$$" ] || { echo "ctroot: $K/block is not the real program" >&2; exit 126; }
	export CTROOT_PID=$$
	exec "$K/block" "$@"
fi
. "$K/common.sh"
O="${B%/upper}"; M=/tmp/extroot/overlay
off() { say "$* -> internal overlay"; exit 1; }
mode="$(cat "$O/extroot.on" 2>/dev/null)"
case "$mode" in kuru) max=1 ;; 1|3) max=$mode ;; *) off "not enabled" ;; esac
id="$(rom_id)"
[ -n "$id" ] && [ "$id" = "$(cat "$K/rom-id")" ] || off "firmware changed"
n="$(cat "$O/extroot.try" 2>/dev/null)"; case "$n" in ''|*[!0-9]*) n=0 ;; esac
[ "$n" -lt "$max" ] || off "SKIPPED, $n unfinished boot(s), limit $max"
# stored before anything risky: if this boot hangs or crashes, the next one sees it
n=$((n + 1)); yaz "$O/extroot.try" "$n" || off "cannot record the attempt"
[ "$mode" != kuru ] || off "dry run, attempt $n recorded"
open_container || off "$CT_ERR"
has_vol "$CT_UBI" extroot || off "no extroot volume"
mkdir -p "$M"
mount -t ubifs -o noatime "ubi$CT_UBI:extroot" "$M" || off "mount failed"
if [ -d "$M/upper" ] && [ "$(cat "$M/extroot.id" 2>/dev/null)" = "$id" ]; then
	say "using ubi$CT_UBI:extroot (attempt $n, limit $max)"
	exit 0
fi
umount "$M"
off "volume was not prepared for this firmware"
