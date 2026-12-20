#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# WAN interface health & recovery (igc0) - Disaster Recovery Watchdog
# Trigger: Services Cron: */5 * * * * root /root/rt-pfsense-wan-check.sh

DNL='/dev/null'
LCK="/var/run/wan-check.lck"
LOG="/root/wan-check.log"
WAN="igc0"
IPF="/tmp/rt-pfsense-ip4.$WAN"
DN4="8.8.8.8 1.1.1.1 9.9.9.9 208.67.222.222 8.8.4.4 1.0.0.1 149.112.112.112 208.67.220.220"
DN6="2001:4860:4860::8888 2606:4700:4700::1111 2620:fe::fe 2a13:1001::86:54:11:1 2001:4860:4860::8844 2606:4700:4700::1001 2620:fe::9 2a13:1001::86:54:11:201"
MEF='login (incorrect|failed|timed out)|authentication failed|permission denied|(invalid|unknown) command|ERR::[^[:space:]]*'

if [ -z "$WCL" ]; then export WCL=1;exec lockf -s -k -t 10 "$LCK" "$0" "$@";fi
[ -f /var/run/booting ] && [ $(($(date +%s) - $(stat -f %m /var/run/booting 2>$DNL || echo 0))) -lt 300 ] && exit 0
tlg() { [ -f "$LOG" ] && [ "$(stat -f %z "$LOG" 2>$DNL || echo 0)" -ge 1048576 ]; }
lgm() { tlg && mv -f "$LOG" "${LOG}.0";printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG" 2>&1; }
pig() { ping -n -c "$2" -o -W 1000 "$1" > $DNL 2>&1; }
pn() {
    local i='' c t
    t=$1; shift
    for c; do
        set -- $t
        [ -n "$i" ] || i=$(jot -r 1 1 $#)
        eval "pig \"\${$i}\" \"$c\"" && return 0
        i=$((i % $# + 1))
    done
    return 1
}
pi4() { pn "$DN4" 5 6 7 8 9 10; }
pi6() { pn "$DN6" 3 5 7; }
chk() { pi4 || return 2; pi6 && { sp6; return 0; }; return 1; }
sfc() { local i;/root/rt-pfsense-igc-fc.sh 0 > $DNL 2>&1;i=$?;[ $i -ne 0 ] && lgm "Failed to reset flow control."             ;return $i; }
ifu() { local i;ifconfig "$WAN" up           > $DNL 2>&1;i=$?;[ $i -ne 0 ] && lgm "Failed to bring $WAN up.";sfc;i=$((i + $?));return $i; }
ifd() { local i;ifconfig "$WAN" down         > $DNL 2>&1;i=$?;[ $i -ne 0 ] && lgm "Failed to bring $WAN down."                ;return $i; }
i4f() { local t;t="${IPF}.$$";printf '%s\n' "$1" > "$t" 2>$DNL && mv -f "$t" "$IPF" 2>$DNL || rm -f "$t" 2>$DNL; }
i4s() {
    local c o='' f=''
    c=$(/root/rt-pfsense-ip.sh ipw)
    [ -n "$c" ] || return 0
    [ -s "$IPF" ] && read -r f < "$IPF" 2>$DNL
    o=${f:-$1}
    if [ -n "$o" ] && [ "$c" != "$o" ]; then
        if [ "${3:-1}" -eq 1 ]; then
            if [ "$o" != "0.0.0.0" ]; then
                pfctl -q              -k "$o" > $DNL 2>&1
                pfctl -q -k 0.0.0.0/0 -k "$o" > $DNL 2>&1
            fi
            /root/rt-pfsense-ip.sh ipk 4
            lgm "[WARN] WAN IPv4 changed ($o -> $c)${2}; purged orphaned IPv4 WAN states."
        else
            lgm "[WARN] WAN IPv4 changed ($o -> $c)${2}; state purge already completed."
        fi
    fi
    [ "$c" = "$f" ] || i4f "$c"
}
c6f() { local f='/root/rt-pfsense-dhcp6c.conf' d='/var/etc/dhcp6c.conf';[ -s "$f" ] || return 1;cmp -s "$f" "$d" 2>$DNL || cp -f "$f" "$d" > $DNL 2>&1; }
c6o() { local f='/root/rt-pfsense-dhcp6c.conf' d='/var/etc/dhcp6c.conf';[ -s "$f" ] && ! cmp -s "$f" "$d" 2>$DNL; }
sd6() {
    if [ ! -s /root/rt-pfsense-dhcp6c.conf ]; then
        lgm "[WARN] Missing /root/rt-pfsense-dhcp6c.conf."
    elif ! c6f; then
        lgm "[WARN] Failed to copy /root/rt-pfsense-dhcp6c.conf to /var/etc/dhcp6c.conf."
    fi
    if [ -r /var/etc/dhcp6c.conf ]; then
        dhcp6c -D -n -c /var/etc/dhcp6c.conf -p /var/run/dhcp6c.pid "$WAN" > $DNL 2>&1
    else
        lgm "[ERROR] Missing /var/etc/dhcp6c.conf."
        return 1
    fi
}
qd4() { pgrep -qx dhclient; }
qd6() { pgrep -qx dhcp6c  ; }
qp6() { pgrep -qF "$1"    ; }
qn6() { qd4 && ! qd6; }
t46() { qd4 &&   qd6; }
kd6() { local w=0;while qd6 && [ "$w" -lt $1 ];do sleep 0.2;w=$((w + 1));done; }
kd4() { local w=0;while qd4 && [ "$w" -lt $1 ];do sleep 0.2;w=$((w + 1));done; }
wd6() { local w=0;while qn6 && [ "$w" -lt $1 ];do sleep 1  ;w=$((w + 1));done; }
sp6() { /root/rt-pfsense-ip.sh ipd > $DNL 2>&1; }
ks6() {
    local d l o w p s a b
    if [ $# -eq 0 ]; then
        d=$(/root/rt-pfsense-ip.sh ipd);l=$(/root/rt-pfsense-ip.sh ip5 igc1)
        o=$(/root/rt-pfsense-ip.sh ip5 igc3);w=$(/root/rt-pfsense-ip.sh ip5 "$WAN")
        a='';b=''
    else d=$1;l=$2;o=$3;w=$4;a=$5;b=$6
    fi
    s=' '
    for p in "$d" "$l" "$o" "$w"; do
        [ -n "$p" ] || continue
        case "$s" in *" $p "*) continue ;; esac
        s="$s$p "
        pfctl -q -i "$WAN"         -k "$p::/56" > $DNL 2>&1
        pfctl -q -i "$WAN" -k ::/0 -k "$p::/56" > $DNL 2>&1
    done
    /root/rt-pfsense-ip.sh ipk 6 "$a" "$b"
}
k6d() { killall -USR1 dhcp6c > $DNL 2>&1;kd6 20;qd6 && killall -9 dhcp6c > $DNL 2>&1;rm -f /var/run/dhcp6c*.pid > $DNL 2>&1; }
r6o() {
    local d l o w a b
    d=$(/root/rt-pfsense-ip.sh ipd);l=$(/root/rt-pfsense-ip.sh ip5 igc1)
    o=$(/root/rt-pfsense-ip.sh ip5 igc3);w=$(/root/rt-pfsense-ip.sh ip5 "$WAN")
    a=$(/root/rt-pfsense-ip.sh ipp igc1);b=$(/root/rt-pfsense-ip.sh ipp igc3)
    k6d;ks6 "$d" "$l" "$o" "$w" "$a" "$b";sd6
}
dtn() {
    local j w p i f d l o u a b
    p="/var/run/dhclient.${WAN}.pid"
    i=$(/root/rt-pfsense-ip.sh ip4)
    f='';[ -s "$IPF" ] && read -r f < "$IPF" 2>$DNL
    d=$(/root/rt-pfsense-ip.sh ipd);l=$(/root/rt-pfsense-ip.sh ip5 igc1)
    o=$(/root/rt-pfsense-ip.sh ip5 igc3);u=$(/root/rt-pfsense-ip.sh ip5 "$WAN")
    a=$(/root/rt-pfsense-ip.sh ipp igc1);b=$(/root/rt-pfsense-ip.sh ipp igc3)
    killall -15 dhclient > $DNL 2>&1;k6d;kd4 20;qd4 && killall -9 dhclient > $DNL 2>&1;rm -f "$p" > $DNL 2>&1
    arp -d -i "$WAN" -a > $DNL 2>&1
    if [ -n "$i" ] && [ "$i" != "0.0.0.0" ]; then
        pfctl -q              -k "$i" > $DNL 2>&1
        pfctl -q -k 0.0.0.0/0 -k "$i" > $DNL 2>&1
    fi
    if [ -n "$IP4" ] && [ "$IP4" != "0.0.0.0" ] && [ "$IP4" != "$i" ]; then
        pfctl -q              -k "$IP4" > $DNL 2>&1
        pfctl -q -k 0.0.0.0/0 -k "$IP4" > $DNL 2>&1
    fi
    if [ -n "$f" ] && [ "$f" != "0.0.0.0" ] && [ "$f" != "$i" ] && [ "$f" != "$IP4" ]; then
        pfctl -q              -k "$f" > $DNL 2>&1
        pfctl -q -k 0.0.0.0/0 -k "$f" > $DNL 2>&1
    fi
    ks6 "$d" "$l" "$o" "$u" "$a" "$b";/root/rt-pfsense-ip.sh ipk 4
    c6f
    pfSctl -c "interface reload wan" > $DNL 2>&1 || lgm "[ERROR] pfSctl interface reload wan failed."
    w=0;while ! qd4 && [ ! -s "$p" ] && [ "$w" -lt 10 ];do sleep 1;w=$((w + 1));done
    w=0;while   qd4 && [ ! -s "$p" ] && [ "$w" -lt 65 ];do sleep 1;w=$((w + 1));done
    if [ -s "$p" ] && qp6 "$p";then
        if qd6 && c6o;then k6d;sd6
        else
            c6f;wd6 15
            if qn6;then sd6
            elif qd6 && c6o;then k6d;sd6
            fi
        fi
    fi
    if t46;then sfc;j=$?;else j=1;lgm "[ERROR] Failed to start WAN daemons (dhclient/dhcp6c) on $WAN within timeout.";fi
    return "$j"
}
mer() {
    local p='' o='' s='' e='' k
    IFS= read -r p < /root/.meo 2>$DNL
    p=${p%"$(printf '\r')"}
    [ -n "$p" ] || { lgm "[ERROR] Missing /root/.meo.";return 1; }
    o=$(
        (
            sleep 2
            printf '%s\n' "meo"              ;sleep 2
            printf '%s\n' "$p"               ;sleep 3
            printf '%s\n' "management/reboot";sleep 3
            printf '%s\n' "Y"                ;sleep 2
        ) | nc -t -n -N -w 6 192.168.1.254 23 2>&1
    )
    k=$?
    s=$(printf '%s\n' "$o" | LC_ALL=C tr -cd '\011\012\040-\176')
    e=$(printf '%s\n' "$s" | grep -a -iEo "$MEF" | head -n 1)
    [ -z "$e" ] && [ "$k" -ne 0 ] && e=$(printf '%s\n' "$s" | grep -a '^nc:' | head -n 1)
    if [ "$k" -ne 0 ] || [ -z "$s" ] || [ -n "$e" ]; then
        [ "$k" -eq 0 ] && [ -z "$s" ] && [ -z "$e" ] && e="empty telnet response"
        lgm "[ERROR] Failed to reboot GR241AG (rc=$k)${e:+ ($e)}."
        [ "$k" -eq 0 ] && k=1
        return "$k"
    fi
    lgm "[WARN] Issued GR241AG reboot"
    return 0
}
pdc() {
    local d l o
    d=$(/root/rt-pfsense-ip.sh ipd)
    l=$(/root/rt-pfsense-ip.sh ip5 igc1)
    o=$(/root/rt-pfsense-ip.sh ip5 igc3)
    if [ -n "$d" ] && [ -n "$l" ] && [ "$d" != "$l" ]; then
        lgm "[CRITICAL] MEO IPv6 PD changed (delegated ${d}::/56 != LAN ${l}::/56); IPv4 unaffected, manual update required."
        return 0
    fi
    if [ -n "$d" ] && [ -n "$o" ] && [ "$d" != "$o" ]; then
        lgm "[CRITICAL] MEO IPv6 PD mismatch on IOT (delegated ${d}::/56 != IOT ${o}::/56); manual update required."
        return 0
    fi
    return 1
}
v6w() {
    local d g s
    d=$(/root/rt-pfsense-ip.sh ipd)
    g=$(netstat -rn -f inet6 2>$DNL | awk -v w="$WAN" '$1~/^(default|::\/0)$/&&$3~/G/&&$2~/:/&&$(NF-($NF~/^[0-9]+$/))==w{print$2;exit}')
    s="dhcp6c=$(qd6 && echo up || echo down),PD=${d:-none},gw6=${g:-none}"
    lgm "[WARN] $1 ($s)."
}
fin() {
    local r p=0 q=${2:-1}
    chk;r=$?
    if [ $r -eq 1 ];then
        if pdc;then p=1
        elif ! qd6 || c6o;then i4s "$IP4" " during recovery" "$q";q=1;r6o;sleep 30;chk;r=$?
        else p=2
        fi
    elif [ $r -eq 0 ];then
        if ! qd6;then sd6 || lgm "[WARN] Failed to restart dhcp6c during recovery."
        elif c6o;then i4s "$IP4" " during recovery" "$q";q=1;r6o;sleep 30;chk;r=$?
        else c6f
        fi
    fi
    [ $r -lt 2 ] && i4s "$IP4" " during recovery" "$q"
    [ $r -eq 0 ] && { lgm "WAN recovered after $1.";exit 0; }
    [ $r -eq 1 ] && { if [ $p -eq 1 ] || { [ $p -eq 0 ] && pdc; };then lgm "[WARN] WAN IPv4 recovered after $1 (IPv6 PD changed).";else v6w "WAN IPv4 recovered after $1 (IPv6 unreachable)";fi;exit 1; }
}
dts() { local m='';m="$1";shift;dtn;sleep 35;/root/rt-pfsense-igc-fc.sh -n $* > $DNL 2>&1;fin "$m" 0; }

chk;r=$?
if [ $r -eq 0 ];then
    /root/rt-pfsense-igc-fc.sh -n > $DNL 2>&1
    i4s
    if ! qd6;then if sd6;then lgm "[WARN] dhcp6c was down while WAN was reachable; restarted.";else lgm "[ERROR] dhcp6c was down and failed to restart.";fi
    elif c6o;then k6d;if sd6;then lgm "[WARN] /var/etc/dhcp6c.conf drifted; restarted dhcp6c.";else lgm "[ERROR] Failed to restart dhcp6c after config drift.";fi
    fi
    exit 0
elif [ $r -eq 1 ];then
    /root/rt-pfsense-igc-fc.sh -n > $DNL 2>&1
    i4s
    pdc && exit 1
    r6o;sleep 30
    chk;r=$?
    [ $r -eq 0 ] && { lgm "WAN IPv6 recovered after dhcp6c reset.";exit 0; }
    [ $r -eq 1 ] && { pdc || v6w "WAN IPv6 unreachable (IPv4 OK)";exit 1; }
fi
IP4=$(/root/rt-pfsense-ip.sh ip4)
ifd;sleep 5;ifu;sleep 45
/root/rt-pfsense-igc-fc.sh -n 0 > $DNL 2>&1
chk;r=$?
if [ $r -eq 0 ];then
    i4s "$IP4" " during recovery"
    if ! qd6;then sd6 || lgm "[WARN] Failed to restart dhcp6c after physical bounce.";lgm "WAN recovered after physical bounce.";exit 0
    elif c6o;then r6o;sleep 30;fin "physical bounce"
    else c6f;lgm "WAN recovered after physical bounce.";exit 0
    fi
elif [ $r -eq 1 ];then
    i4s "$IP4" " during recovery"
    pdc && { lgm "[WARN] WAN IPv4 recovered after physical bounce (IPv6 PD changed).";exit 1; }
    r6o;sleep 30
    fin "physical bounce"
fi
dts "daemon reset" 0
if mer;then
    sleep 180
    /root/rt-pfsense-igc-fc.sh -n 0 2 > $DNL 2>&1
    chk;r=$?
    if [ $r -lt 2 ];then
        i4s "$IP4" " during recovery"
        if [ $r -eq 0 ];then
            if ! qd6 || c6o;then fin "GR241AG reboot";else lgm "WAN recovered after GR241AG reboot.";exit 0;fi
        elif pdc;then
            lgm "[WARN] WAN IPv4 recovered after GR241AG reboot (IPv6 PD changed).";exit 1
        else
            r6o;sleep 30;fin "GR241AG reboot"
        fi
    fi
    dts "GR241AG reboot" 0 2
else
    sleep 30;dts "outage retry" 0
fi
lgm "[CRITICAL] Upstream MEO FTTH outage confirmed.";exit 1
