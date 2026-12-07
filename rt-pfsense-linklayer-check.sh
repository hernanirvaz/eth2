#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# Link-Layer Static Binding Enforcer
# Triggers:
#   - afterfilterchangeshellcmd: /root/rt-pfsense-linklayer-check.sh
#   - Services Cron: */30 * * * * root /root/rt-pfsense-linklayer-check.sh

DNL='/dev/null'
LCK="/var/run/linklayer-check.lck"
LOG="/root/lkl-check.log"
WAN="igc0"
IPF="/tmp/rt-pfsense-ip4.$WAN"

if [ -z "$LLL" ]; then export LLL=1;exec lockf -s -k -t 35 "$LCK" "$0" "$@";fi
ARP="$(arp -an 2>$DNL)"
NDP="$(ndp -an 2>$DNL)"
MPD=$(/root/rt-pfsense-ip.sh ipp)      # 2001:8a0:fcef:ac00 (LAN /64)
# MEO has 2001:8a0::/32 that allows a /56 where both the 3rd and 4th hextets could be zero
# RFC 5952 canonical before ::100x
while case "$MPD" in *:0) MPD=${MPD%:0};; *) false;; esac; do :; done

tlg() { [ -f "$LOG" ] && [ "$(stat -f %z "$LOG" 2>$DNL || echo 0)" -ge 1048576 ]; }
lgm() { tlg && mv -f "$LOG" "${LOG}.0";echo "$(date +'%Y-%m-%d %H:%M:%S') $1" >> "$LOG" 2>&1; }
far() { echo "$ARP" | grep -q "^?  *($1)  *at  *$2  *on  *igc1  *permanent" || { arp -S "$1" "$2" > $DNL 2>&1 || lgm "[ERROR] Failed to set IPv4 ARP for $3: $1 -> $2"; }; }
fnd() {
    local o
    [ -n "$MPD" ] || return 0
    for o in $(echo "$NDP" | awk -v ip="$1" -v mac="$2" '$3=="igc1" && $4=="permanent" && $1 !~ /^fe80:/ && $2==mac && $1!=ip {print $1}'); do
        ndp -d "$o" > $DNL 2>&1
    done
    echo "$NDP" | grep -q "^$1  *$2  *igc1  *permanent" || { ndp -s "$1" "$2" > $DNL 2>&1 || lgm "[ERROR] Failed to set IPv6 NDP for $3: $1 -> $2"; }
}
fmd() {
  local i r
  for i; do
    r=$(ifconfig "$i" 2>"$DNL" | tr -s '\n\t' ' ')
    echo "$r" | grep -q "status: active" && { echo "$r" | grep -q "1000baseT <full-duplex" || lgm "[ERROR] Interface $i is not at 1000baseT <full-duplex>"; }
  done
}
w4k() {
    local c4 o4="" t
    c4=$(/root/rt-pfsense-ip.sh ipw)
    [ -n "$c4" ] || return 0
    [ -f "$IPF" ] && read -r o4 < "$IPF" 2>$DNL
    if [ -z "$o4" ]; then
        t="${IPF}.$$"; printf '%s\n' "$c4" > "$t" 2>$DNL && mv -f "$t" "$IPF" 2>$DNL
        return 0
    fi
    if [ "$c4" != "$o4" ]; then
        pfctl -i "$WAN"              -k "$o4" > $DNL 2>&1
        pfctl -i "$WAN" -k 0.0.0.0/0 -k "$o4" > $DNL 2>&1
        /root/rt-pfsense-ip.sh ipk
        t="${IPF}.$$"; printf '%s\n' "$c4" > "$t" 2>$DNL && mv -f "$t" "$IPF" 2>$DNL
        lgm "[WARN] WAN IPv4 changed ($o4 -> $c4); purged orphaned IPv4 WAN states."
    fi
}

[ -n "$MPD" ] || lgm "[ERROR] No global IPv6 prefix configured on igc1; skipped NDP bindings."

far "192.168.8.37" "48:21:0b:55:40:76" "hrv-intel5"
fnd "$MPD::1005"   "48:21:0b:55:40:76" "hrv-intel5"
far "192.168.8.40" "48:21:0b:52:6c:5e" "hrv-intel6"
fnd "$MPD::1006"   "48:21:0b:52:6c:5e" "hrv-intel6"
far "192.168.8.34" "00:01:2e:a4:f0:4c" "hrv-zotac4"
fnd "$MPD::1004"   "00:01:2e:a4:f0:4c" "hrv-zotac4"
far "192.168.8.31" "00:01:2e:a0:88:ea" "hrv-zotac3"
fnd "$MPD::1003"   "00:01:2e:a0:88:ea" "hrv-zotac3"
fmd igc0 igc1
/root/rt-pfsense-igc-fc.sh > $DNL 2>&1 || lgm "[ERROR] Failed to enforce igc flow control off."
w4k
exit 0
