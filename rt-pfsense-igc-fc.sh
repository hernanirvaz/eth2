#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# Cycles each port igc[0123] (or specified port index) to clear CTRL.RFCE and CTRL.TFCE
# Triggers:
#   - shellcmd: /root/rt-pfsense-igc-fc.sh -b
#      option -b spawns the detached 180 s boot watcher for slow-booting downstream peers (GR241AG / Archer C6)
#      options -w and -n are used internally by the boot watcher and should not be used in shellcmd
#      [port_index ...] default 0 1 2 3
#   - inside    /root/rt-pfsense-wan-check.sh
#   - inside    /root/rt-pfsense-linklayer-check.sh

DNL='/dev/null'
LCK="/var/run/igc-fc.lck"
BLC="/var/run/igc-fc-boot.lck"
BTF="/var/run/booting"
ACT='';PND='';PTS='';ALL='';CNT='';BOT='';NWT='';ERR='';IDX='';SRT=''

qet() { "$@" > $DNL 2>&1; }
tfc() { ifconfig "igc${1}" 2>$DNL | grep -q "status: active"; }
fck() { local c;c=$(sysctl -n "dev.igc.${1}.device_control" 2>$DNL);case "$c" in ''|*[!0-9]*) return 2;; *) [ $((c & 0x18000000)) -eq 0 ];;esac; }
rfc() { fck "$1" && return 0;qet sysctl "dev.igc.${1}.fc=3" "dev.igc.${1}.fc=0" || return 1;if tfc "$1";then fck "$1";[ $? -eq 1 ] && return 1;fi;return 0; }
cfc() { local n;ACT="";PND="";for n;do tfc "$n" && ACT="${ACT:+$ACT }$n" || PND="${PND:+$PND }$n";done; }
apl() { [ -n "$1" ] || return 0;qet env IFL="" "$0" -n $1; }
spt() { [ "$#" -gt 0 ] && PTS="$*" || PTS="0 1 2 3"; }
stp() { local r=0;cfc $1;apl "$ACT" || r=$?;case $r in 0) PTS="$PND";; 1) PTS="${PND:+$PND }$ACT";; *) ERR=1;PTS="$PND";; esac;return $r; }

if [ "$1" = "-w" ]; then
    shift;spt "$@";ALL="$PTS";CNT=0;while [ -f "$BTF" ] && [ "$CNT" -lt 180 ]; do sleep 1;CNT=$((CNT + 1)); done;
    while [ -n "$PTS" ]; do stp "$PTS";[ -n "$PTS" ] || break;[ "$CNT" -lt 180 ] || { apl "$PTS";break; };sleep 1;CNT=$((CNT + 1));done
    [ "$CNT" -lt 165 ] && sleep 15;stp "$ALL";exit 0
fi

BOT=0;NWT=0;while case "$1" in -b) BOT=1;; -n) NWT=1;; *) false;; esac;do shift;done;spt "$@"
if [ "$NWT" -eq 1 ];then if [ -z "$IFL" ];then export IFL=1;exec lockf -s -k -t 30 "$LCK" "$0" -n "$@";fi;ERR=0;for IDX in $PTS;do rfc "$IDX" || ERR=1;done;exit "$ERR";fi

ERR=0;stp "$PTS";SRT=$?
if [ "$BOT" -eq 1 ] || { [ "$#" -eq 0 ] && [ -f "$BTF" ]; };then
    [ "$SRT" -ne 0 ] && ERR=1;qet daemon -f lockf -s -k -t 0 "$BLC" "$0" -w "$@" || ERR=1;exit "$ERR"
fi
if [ "$#" -eq 0 ] && ! lockf -s -k -t 0 "$BLC" true 2>$DNL; then [ "$SRT" -ne 0 ] && ERR=1;exit "$ERR";fi
CNT=0;while [ -n "$PTS" ] && [ "$CNT" -lt 15 ];do sleep 1;CNT=$((CNT + 1));stp "$PTS";done;apl "$PTS" || ERR=1;exit "$ERR"
