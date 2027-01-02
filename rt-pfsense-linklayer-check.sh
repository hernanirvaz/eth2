#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# Link-Layer Static Binding Enforcer
# Triggers:
#   - afterfilterchangeshellcmd: /root/rt-pfsense-linklayer-check.sh
#   - Services Cron: */30 * * * * root /root/rt-pfsense-linklayer-check.sh

DNL='/dev/null'
LCK="/var/run/linklayer-check.lck"
LCW="/var/run/wan-check.lck"
BTF="/var/run/booting"
LOG="/root/lkl-check.log"
WAN="igc0"
LAN="igc1"
IPF="/tmp/rt-pfsense-ip4.$WAN"
AW1='BEGIN{m=tolower(m)}$3==n&&$1~/^[23]/{if($4=="permanent"&&$1==i&&tolower($2)==m)f=1;else if(($4=="permanent"&&tolower($2)==m)||$1==i)print$1}END{if(f)print"OK"}'
AW2='BEGIN{m=tolower(m)}$6==n{if($7=="permanent"&&$2=="("i")"&&tolower($4)==m)f=1;else if(($7=="permanent"&&tolower($4)==m)||$2=="("i")"){gsub(/[()]/,"",$2);print$2}}END{if(f)print"OK"}'
AW3='/status: active/{a=1}/(1000baseT|2500Base-T) <full-duplex/{g=1}END{exit(a&&!g)}'
OLD='';CUR='';MPD='';ARP='';NDP='';PFE=0

if [ -z "$LLL" ]; then export LLL=1;exec lockf -s -k -t 35 "$LCK" "$0" "$@";fi

qet() { "$@" > $DNL 2>&1; }
lck() { [ ! -f "$LCW" ] || lockf -s -k -t 0 "$LCW" true 2>$DNL; }
stf() { stat -f "$1" "$2" 2>$DNL || echo 0; }
lgm() { [ -f "$LOG" ] && [ "$(stf %z "$LOG")" -ge 1048576 ] && qet mv -f "$LOG" "${LOG}.0";printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$1" 2>$DNL >> "$LOG"; }
atw() { local d="$1" t="${1}.$$";printf '%s\n' "$2" 2>$DNL > "$t" && qet mv -f "$t" "$d" || { qet rm -f "$t";return 1; }; }
sip() { atw "$IPF" "$CUR" || { lgm "[ERROR] Failed to write $IPF.";return 1; }; }
hfi() { /root/rt-pfsense-ip.sh "$@"; }
hff() { qet /root/rt-pfsense-igc-fc.sh "$@"; }

if [ "$1" = "-W" ]; then
    if [ -z "$LLW" ]; then export LLW=1;exec lockf -s -k -t 0 "$LCW" "$0" -W 2>$DNL;fi
    CUR=$(hfi ipw);[ -n "$CUR" ] || exit 0
    [ -s "$IPF" ] && IFS= read -r OLD 2>$DNL < "$IPF"
    [ -z "$OLD" ] && { sip;OLD=$CUR; }
    if [ "$CUR" != "$OLD" ]; then
        PFE=0
        if [ "$OLD" != "0.0.0.0" ]; then
            qet pfctl -q              -k "$OLD" || PFE=1
            qet pfctl -q -k 0.0.0.0/0 -k "$OLD" || PFE=1
        fi
        hfi ipk 4 || PFE=1
        if [ "$PFE" -eq 0 ];then
            if sip;then lgm "[WARN] WAN IPv4 changed ($OLD -> $CUR); purged orphaned IPv4 WAN states.";else lgm "[ERROR] WAN IPv4 changed ($OLD -> $CUR); purged states, but failed to update $IPF; retry pending.";fi
        else
            lgm "[ERROR] WAN IPv4 changed ($OLD -> $CUR); failed to purge some orphaned IPv4 WAN states; keeping $IPF at $OLD for retry."
        fi
    fi
    exit 0
fi

MPD=$(hfi ipp)
case "$MPD" in [23]*) while case "$MPD" in *:0) MPD=${MPD%:0};; *) false;; esac; do :; done;; *) MPD='';; esac
ARP="$(arp -an 2>$DNL)"
[ -n "$MPD" ] && NDP="$(ndp -an 2>$DNL)" || NDP=''

snb() {
    local c="$1" f="$2" t="$3" w="$4" l="$5" i="$6" m="$7" h="$8" o k=0
    for o in $(printf '%s\n' "$t" | awk -v n="$LAN" -v i="$i" -v m="$m" "$w"); do
        [ "$o" = OK ] && k=1 || [ "$o" = "$i" ] || qet "$c" -d "$o" || lgm "[ERROR] Failed to delete stale $l for $h: $o"
    done
    [ "$k" -eq 1 ] || qet "$c" "$f" "$i" "$m" || { [ "$c" = ndp ] && { qet ndp -d "$i";qet ndp -s "$i" "$m"; }; } || lgm "[ERROR] Failed to set $l for $h: $i -> $m"
}
bnd() { snb arp -S "$ARP" "$AW2" "IPv4 ARP" "$1" "$3" "$4";[ -z "$MPD" ] || snb ndp -s "$NDP" "$AW1" "IPv6 NDP" "$MPD::$2" "$3" "$4"; }
fmd() {
    local i o
    for i; do
        if ! o=$(ifconfig "$i" 2>$DNL);then lgm "[ERROR] Failed to query interface $i media state.";continue;fi
        printf '%s\n' "$o" | awk "$AW3" || lgm "[ERROR] Interface $i is not at 1000baseT/2500Base-T <full-duplex>"
    done
}
w4k() { LLW=1 lockf -s -k -t 0 "$LCW" "$0" -W 2>$DNL || return 0; }

[ -s "$IPF" ] && [ -z "$MPD" ] && [ ! -f "$BTF" ] && lck && lgm "[ERROR] No global IPv6 prefix configured on $LAN; skipped NDP bindings."

bnd "192.168.8.37" "1005" "48:21:0b:55:40:76" "hrv-intel5"
bnd "192.168.8.40" "1006" "48:21:0b:52:6c:5e" "hrv-intel6"
bnd "192.168.8.34" "1004" "00:01:2e:a4:f0:4c" "hrv-zotac4"
bnd "192.168.8.31" "1003" "00:01:2e:a0:88:ea" "hrv-zotac3"
fmd igc0 igc1 igc2 igc3
hff -n || lgm "[ERROR] Failed to enforce igc flow control off.";w4k;exit 0
