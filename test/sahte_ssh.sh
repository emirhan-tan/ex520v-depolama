#!/usr/bin/dash
# Stands in for ssh.exe: runs what the .bat sends to "sh -s" on the fake router in $SIMK.
set -u
T="$(cd "$(dirname "$0")" && pwd)"; KIT="$T/../kaynak/router"; KUR=0
. "$T/ortam.sh"
D="$SIMK/tmp/ex520v-kit"
sed "s#/tmp/ex520v-kit#$D#g" >"$SIMK/gelen.sh"
son=$(tail -n 1 "$SIMK/gelen.sh"); sed '$d' "$SIMK/gelen.sh" >"$SIMK/ac.sh"
kenara "$D"; dash "$SIMK/ac.sh" || exit 1
for f in "$D"/*; do case $f in *.ko) ;; *) conv "$f" >"$SIMK/c" && cat "$SIMK/c" >"$f" ;; esac; done
# these two ask for real hardware; the rest runs unchanged
sed 's#/size) #/boy) #' "$D/yedek.sh" >"$SIMK/c" && cat "$SIMK/c" >"$D/yedek.sh"
printf '#!/bin/sh\necho "OK  sahte"\n[ -e %s/say/paketyok ] && { echo "BAD real_block: got [] want [x]"; echo "INFO PAKET-YOK block-mount"; echo "SONUC: 1 BAD"; exit; }\n[ -e %s/say/kontrol ] && { echo "BAD kernel: got [x] want [y]"; echo "SONUC: 1 BAD"; exit; }\necho "INFO wan_up=1 internet=y"\necho "SONUC: 0 BAD"\n' "$SIMK" "$SIMK" >"$D/kontrol.sh"
printf '#!/bin/sh\nK=%s; . $K/common.sh\n[ ! -e %s/say/dogrula ] && on_extroot && echo "SONUC: 0 BAD" || echo "SONUC: 1 BAD"\n' "$D" "$SIMK" >"$D/dogrula.sh"
echo "$son" | cut -c1-200 | sed "s#$SIMK##g" >>"$SIMK/komutlar"
case "$son" in *"asama.sh deneme"*) [ ! -e "$SIMK/say/kopuk" ] || { rm "${SIMK:?}/say/kopuk"; exit 255; } ;; esac
printf '%s\n' "$son" >"$SIMK/son.sh"; dash "$SIMK/son.sh"
