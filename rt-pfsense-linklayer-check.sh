#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# Link-Layer Static Binding Enforcer
# Triggers:
#   - afterfilterchangeshellcmd: /root/rt-pfsense-linklayer-check.sh
#   - Services Cron: */30 * * * * root /root/rt-pfsense-linklayer-check.sh

DNL='/dev/null'
LCK="/var/run/linklayer-check.lck"
LOG="/root/lkl-check.log"

if [ -z "$LLL" ]; then export LLL=1;exec lockf -s -k -t 0 "$LCK" "$0" "$@";fi
ARP="$(arp -an 2>$DNL)"
NDP="$(ndp -an 2>$DNL)"
MPD=$(/root/rt-pfsense-ip.sh ipp) # 2001:8a0:fcef:ac00
DPD=$(/root/rt-pfsense-ip.sh ipd) # 2001:8a0:fcef:ac00 (from dhcp6c logs)

tlg() { [ -f "$LOG" ] && [ "$(stat -f %z "$LOG" 2>$DNL || echo 0)" -ge 1048576 ]; }
lgm() { tlg && mv -f "$LOG" "${LOG}.0";echo "$(date +'%Y-%m-%d %H:%M:%S') $1" >> "$LOG" 2>&1; }
far() { echo "$ARP" | grep -q "^?  *($1)  *at  *$2  *on  *igc1  *permanent" || { arp -S "$1" "$2" > $DNL 2>&1 || lgm "[ERROR] Failed to set IPv4 ARP for $3: $1 -> $2"; }; }
fnd() { [ -n "$MPD" ] || return 0; echo "$NDP" | grep -q "^$1  *$2  *igc1  *permanent" || { ndp -s "$1" "$2" > $DNL 2>&1 || lgm "[ERROR] Failed to set IPv6 NDP for $3: $1 -> $2"; }; }
fmd() {
  local i r
  for i; do
    r=$(ifconfig "$i" 2>"$DNL" | tr -s '\n\t' ' ')
    echo "$r" | grep -q "status: active" && { echo "$r" | grep -q "1000baseT <full-duplex" || lgm "[ERROR] Interface $i is not at 1000baseT <full-duplex>"; }
  done
}

[ -n "$MPD" ] || lgm "[ERROR] No global IPv6 prefix configured on igc1; skipped NDP bindings."
[ -n "$MPD" ] && [ -n "$DPD" ] && [ "$DPD" != "$MPD" ] && lgm "[ERROR] MEO IPv6 PD changed: delegated $DPD != LAN $MPD"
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
exit 0
