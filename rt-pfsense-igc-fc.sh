#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# Cycles each port igc[0123] (or specified port index) to clear CTRL.RFCE and CTRL.TFCE
# Triggers:
#   - shellcmd:                  /root/rt-pfsense-igc-fc.sh
#   - inside                     /root/rt-pfsense-wan-check.sh
#   - inside                     /root/rt-pfsense-linklayer-check.sh

DNL='/dev/null'
LCK="/var/run/igc-fc.lck"

if [ -z "$IFL" ]; then export IFL=1;exec lockf -s -k -t 30 "$LCK" "$0" "$@";fi
[ "$#" -gt 0 ] && PTS="$*" || PTS="0 1 2 3"
rfc() { local r=0;sysctl "dev.igc.${1}.fc=3" > $DNL 2>&1 || r=1;sysctl "dev.igc.${1}.fc=0" > $DNL 2>&1 || r=1;return "$r"; }
tfc() { ifconfig "igc${1}" 2>$DNL | grep -q "status: active"; }
cfc() { local n e;e=0;for n;do if tfc "$n";then rfc "$n" || e=1;else PND="${PND:+$PND }$n";fi;done;return "$e"; } 

e=0
PND="";cfc $PTS || e=1;PTS="$PND"
w=0;while [ -n "$PTS" ] && [ "$w" -lt 15 ];do sleep 1;w=$((w + 1));PND="";cfc $PTS || e=1;PTS="$PND";done
for n in $PND;do rfc "$n" || e=1;done
exit "$e"
