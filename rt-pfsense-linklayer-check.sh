#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# Link-Layer Static Binding Enforcer
# Triggers:
#   - afterfilterchangeshellcmd: /root/rt-pfsense-linklayer-check.sh
#   - Services Cron: */30 * * * * root /root/rt-pfsense-linklayer-check.sh

DNL='/dev/null'
LCK="/var/run/linklayer-check.lck"
LCW="/var/run/wan-check.lck"
BUT="/var/run/booting"
LOG="/root/lkl-check.log"
WAN="igc0"
IPF="/tmp/rt-pfsense-ip4.$WAN"
AW1='BEGIN{m=tolower(m)}$3=="igc1"&&$1!~/^fe80:/{if($4=="permanent"&&$1==i&&tolower($2)==m)f=1;else if(($4=="permanent"&&tolower($2)==m)||$1==i)print$1}END{if(f)print"OK"}'
AW2='BEGIN{m=tolower(m)}$6=="igc1"{if($7=="permanent"&&$2=="("i")"&&tolower($4)==m)f=1;else if(($7=="permanent"&&tolower($4)==m)||$2=="("i")"){gsub(/[()]/,"",$2);print$2}}END{if(f)print"OK"}'
AW3='/status: active/{a=1}/(1000baseT|2500Base-T) <full-duplex/{g=1}END{exit(a&&!g)}'

if [ -z "$LLL" ]; then export LLL=1;exec lockf -s -k -t 35 "$LCK" "$0" "$@";fi

lck() { [ ! -f "$LCW" ] || lockf -s -k -t 0 "$LCW" true 2>$DNL; }
tlg() { [ -f "$LOG" ] && [ "$(stat -f %z "$LOG" 2>$DNL || echo 0)" -ge 1048576 ]; }
lgm() { tlg && mv -f "$LOG" "${LOG}.0";printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG" 2>&1; }
i4f() { local t;t="${IPF}.$$";printf '%s\n' "$1" > "$t" 2>$DNL && mv -f "$t" "$IPF" 2>$DNL || rm -f "$t" 2>$DNL; }

if [ "$1" = "-W" ]; then
    if [ -z "$LLW" ]; then export LLW=1;exec lockf -s -k -t 0 "$LCW" "$0" -W 2>$DNL;fi
    o='';c=$(/root/rt-pfsense-ip.sh ipw)
    [ -n "$c" ] || exit 0
    [ -s "$IPF" ] && read -r o < "$IPF" 2>$DNL
    [ -z "$o" ] && { i4f "$c";o=$c; }
    if [ "$c" != "$o" ]; then
        if [ "$o" != "0.0.0.0" ]; then
            pfctl -q              -k "$o" > $DNL 2>&1
            pfctl -q -k 0.0.0.0/0 -k "$o" > $DNL 2>&1
        fi
        /root/rt-pfsense-ip.sh ipk 4;i4f "$c"
        lgm "[WARN] WAN IPv4 changed ($o -> $c); purged orphaned IPv4 WAN states."
    fi
    exit 0
fi

ARP="$(arp -an 2>$DNL)"
NDP="$(ndp -an 2>$DNL)"
MPD=$(/root/rt-pfsense-ip.sh ipp)      # 2001:8a0:fcef:ac00 (LAN /64)
# MEO has 2001:8a0::/32 that allows a /56 where both the 3rd and 4th hextets could be zero
# RFC 5952 canonical before ::100x
case "$MPD" in [23]*) while case "$MPD" in *:0) MPD=${MPD%:0};; *) false;; esac; do :; done;; *) MPD='';; esac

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
fmd() {
    local i o
    for i; do
        if ! o=$(ifconfig "$i" 2>$DNL); then
            lgm "[ERROR] Failed to query interface $i media state."
            continue
        fi
        printf '%s\n' "$o" | awk "$AW3" || lgm "[ERROR] Interface $i is not at 1000/2500baseT <full-duplex>"
    done
}
w4k() { LLW=1 lockf -s -k -t 0 "$LCW" "$0" -W 2>$DNL || return 0; }

[ -s "$IPF" ] && [ -z "$MPD" ] && [ ! -f "$BUT" ] && lck && lgm "[ERROR] No global IPv6 prefix configured on igc1; skipped NDP bindings."

far "192.168.8.37" "48:21:0b:55:40:76" "hrv-intel5"
fnd "$MPD::1005"   "48:21:0b:55:40:76" "hrv-intel5"
far "192.168.8.40" "48:21:0b:52:6c:5e" "hrv-intel6"
fnd "$MPD::1006"   "48:21:0b:52:6c:5e" "hrv-intel6"
far "192.168.8.34" "00:01:2e:a4:f0:4c" "hrv-zotac4"
fnd "$MPD::1004"   "00:01:2e:a4:f0:4c" "hrv-zotac4"
far "192.168.8.31" "00:01:2e:a0:88:ea" "hrv-zotac3"
fnd "$MPD::1003"   "00:01:2e:a0:88:ea" "hrv-zotac3"
fmd igc0 igc1
/root/rt-pfsense-igc-fc.sh -n > $DNL 2>&1 || lgm "[ERROR] Failed to enforce igc flow control off."
w4k
exit 0
