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

rfc() { local r=0;sysctl "dev.igc.${1}.fc=3" > $DNL 2>&1 || r=1;sysctl "dev.igc.${1}.fc=0" > $DNL 2>&1 || r=1;return "$r"; }
tfc() { ifconfig "igc${1}" 2>$DNL | grep -q "status: active"; }
cfc() { local n e;e=0;for n;do if tfc "$n";then rfc "$n" || e=1;else PND="${PND:+$PND }$n";fi;done;return "$e"; }

if [ "$1" = "-w" ]; then
    shift
    [ "$#" -gt 0 ] && PTS="$*" || PTS="0 1 2 3"
    w=0
    while [ -f "$BTF" ] && [ "$w" -lt 180 ]; do sleep 1;w=$((w + 1)); done
    while [ -n "$PTS" ]; do
        ACT="";PND=""
        for n in $PTS; do
            if tfc "$n"; then ACT="${ACT:+$ACT }$n"
            else PND="${PND:+$PND }$n"
            fi
        done
        [ -n "$ACT" ] && IFL="" "$0" -n $ACT > $DNL 2>&1
        PTS="$PND"
        [ -n "$PTS" ] || break
        [ "$w" -lt 180 ] || { IFL="" "$0" -n $PTS > $DNL 2>&1;break; }
        sleep 1;w=$((w + 1))
    done
    exit 0
fi

if [ -z "$IFL" ]; then export IFL=1;exec lockf -s -k -t 30 "$LCK" "$0" "$@";fi
BOOT=0;NOWAIT=0
while case "$1" in -b) BOOT=1;; -n) NOWAIT=1;; *) false;; esac; do shift; done
[ "$#" -gt 0 ] && PTS="$*" || PTS="0 1 2 3"

e=0
PND="";cfc $PTS || e=1;PTS="$PND"
if [ "$NOWAIT" -eq 1 ]; then for n in $PND;do rfc "$n" || e=1;done;exit "$e"; fi
if [ "$BOOT" -eq 1 ] || { [ "$#" -eq 0 ] && [ -f "$BTF" ]; }; then
    daemon -f lockf -s -k -t 0 "$BLC" "$0" -w "$@" > $DNL 2>&1 || e=1
    exit "$e"
fi
if [ "$#" -eq 0 ] && ! lockf -s -k -t 0 "$BLC" true 2>$DNL; then exit "$e"; fi
w=0;while [ -n "$PTS" ] && [ "$w" -lt 15 ];do sleep 1;w=$((w + 1));PND="";cfc $PTS || e=1;PTS="$PND";done
for n in $PND;do rfc "$n" || e=1;done
exit "$e"
