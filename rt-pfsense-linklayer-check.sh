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
IPF="/tmp/rt-pfsense-ip4.$WAN"
AW1='BEGIN{m=tolower(m)}$3=="igc1"&&$1!~/^fe80:/{if($4=="permanent"&&$1==i&&tolower($2)==m)f=1;else if(($4=="permanent"&&tolower($2)==m)||$1==i)print$1}END{if(f)print"OK"}'
AW2='BEGIN{m=tolower(m)}$6=="igc1"{if($7=="permanent"&&$2=="("i")"&&tolower($4)==m)f=1;else if(($7=="permanent"&&tolower($4)==m)||$2=="("i")"){gsub(/[()]/,"",$2);print$2}}END{if(f)print"OK"}'
AW3='/status: active/{a=1}/(1000baseT|2500Base-T) <full-duplex/{g=1}END{exit(a&&!g)}'
OLD='';CUR='';MPD='';ARP='';NDP=''

if [ -z "$LLL" ]; then export LLL=1;exec lockf -s -k -t 35 "$LCK" "$0" "$@";fi

lck() { [ ! -f "$LCW" ] || lockf -s -k -t 0 "$LCW" true 2>$DNL; }
stf() { stat -f "$1" "$2" 2>$DNL || echo 0; }
lgm() { [ -f "$LOG" ] && [ "$(stf %z "$LOG")" -ge 1048576 ] && mv -f "$LOG" "${LOG}.0";printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG" 2>&1; }
atw() { local d="$1" t="${1}.$$";printf '%s\n' "$2" > "$t" 2>$DNL && mv -f "$t" "$d" > $DNL 2>&1 || { rm -f "$t" > $DNL 2>&1;return 1; }; }
hfi() { /root/rt-pfsense-ip.sh "$@"; }
hff() { /root/rt-pfsense-igc-fc.sh "$@" > $DNL 2>&1; }

if [ "$1" = "-W" ]; then
    if [ -z "$LLW" ]; then export LLW=1;exec lockf -s -k -t 0 "$LCW" "$0" -W 2>$DNL;fi
    CUR=$(hfi ipw);[ -n "$CUR" ] || exit 0
    [ -s "$IPF" ] && IFS= read -r OLD < "$IPF" 2>$DNL
    [ -z "$OLD" ] && { atw "$IPF" "$CUR";OLD=$CUR; }
    if [ "$CUR" != "$OLD" ]; then
        if [ "$OLD" != "0.0.0.0" ]; then
            pfctl -q              -k "$OLD" > $DNL 2>&1
            pfctl -q -k 0.0.0.0/0 -k "$OLD" > $DNL 2>&1
        fi
        hfi ipk 4;atw "$IPF" "$CUR"
        lgm "[WARN] WAN IPv4 changed ($OLD -> $CUR); purged orphaned IPv4 WAN states."
    fi
    exit 0
fi

MPD=$(hfi ipp)
case "$MPD" in [23]*) while case "$MPD" in *:0) MPD=${MPD%:0};; *) false;; esac; do :; done;; *) MPD='';; esac
ARP="$(arp -an 2>$DNL)"
[ -n "$MPD" ] && NDP="$(ndp -an 2>$DNL)" || NDP=''

far() {
    local o k=0
    for o in $(printf '%s\n' "$ARP" | awk -v i="$1" -v m="$2" "$AW2"); do
        [ "$o" = OK ] && k=1 || arp -d "$o" > $DNL 2>&1
    done
    [ "$k" -eq 1 ] || arp -S "$1" "$2" > $DNL 2>&1 || lgm "[ERROR] Failed to set IPv4 ARP for $3: $1 -> $2"
}
fnd() {
    local o k=0
    [ -n "$MPD" ] || return 0
    for o in $(printf '%s\n' "$NDP" | awk -v i="$1" -v m="$2" "$AW1"); do
        [ "$o" = OK ] && k=1 || ndp -d "$o" > $DNL 2>&1
    done
    [ "$k" -eq 1 ] || ndp -s "$1" "$2" > $DNL 2>&1 || { ndp -d "$1" > $DNL 2>&1;ndp -s "$1" "$2" > $DNL 2>&1; } || lgm "[ERROR] Failed to set IPv6 NDP for $3: $1 -> $2"
}
bnd() { far "$1" "$3" "$4";fnd "$MPD::$2" "$3" "$4"; }
fmd() {
    local i o
    for i; do
        if ! o=$(ifconfig "$i" 2>$DNL); then
            lgm "[ERROR] Failed to query interface $i media state."
            continue
        fi
        printf '%s\n' "$o" | awk "$AW3" || lgm "[ERROR] Interface $i is not at 1000baseT/2500Base-T <full-duplex>"
    done
}
w4k() { LLW=1 lockf -s -k -t 0 "$LCW" "$0" -W 2>$DNL || return 0; }

[ -s "$IPF" ] && [ -z "$MPD" ] && [ ! -f "$BTF" ] && lck && lgm "[ERROR] No global IPv6 prefix configured on igc1; skipped NDP bindings."

bnd "192.168.8.37" "1005" "48:21:0b:55:40:76" "hrv-intel5"
bnd "192.168.8.40" "1006" "48:21:0b:52:6c:5e" "hrv-intel6"
bnd "192.168.8.34" "1004" "00:01:2e:a4:f0:4c" "hrv-zotac4"
bnd "192.168.8.31" "1003" "00:01:2e:a0:88:ea" "hrv-zotac3"
fmd igc0 igc1 igc2 igc3
hff -n || lgm "[ERROR] Failed to enforce igc flow control off.";w4k;exit 0
