#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# WAN interface health & recovery (igc0) - Disaster Recovery Watchdog
# Trigger: Services Cron: */5 * * * * root /root/rt-pfsense-wan-check.sh

DNL='/dev/null'
LCK="/var/run/wan-check.lck"
LOG="/root/wan-check.log"
WAN="igc0"
IPF="/tmp/rt-pfsense-ip4.$WAN"
PDF="/tmp/rt-pfsense-pd-alert.$WAN"
C6S='/root/rt-pfsense-dhcp6c.conf'
C6D='/var/etc/dhcp6c.conf'
DN4="8.8.8.8 1.1.1.1 9.9.9.9 208.67.222.222 8.8.4.4 1.0.0.1 149.112.112.112 208.67.220.220"
DN6="2001:4860:4860::8888 2606:4700:4700::1111 2620:fe::fe 2a13:1001::86:54:11:1 2001:4860:4860::8844 2606:4700:4700::1001 2620:fe::9 2a13:1001::86:54:11:201"
MEF='login (incorrect|failed|timed out)|authentication failed|permission denied|(invalid|unknown) command|ERR::[^[:space:]]*'
IP4='';G6D='';G6L='';G6O='';G6U='';G61='';G63=''

if [ -z "$WCL" ]; then export WCL=1;exec lockf -s -k -t 10 "$LCK" "$0" "$@";fi
stf() { stat -f "$1" "$2" 2>$DNL || echo 0; }
[ -f /var/run/booting ] && [ $(($(date +%s) - $(stf %m /var/run/booting))) -lt 300 ] && exit 0
rdl() { [ -f "$1" ] && [ -s "$1" ] && [ -r "$1" ] && IFS= read -r "$2" < "$1" 2>$DNL; }
wtl() { local s="$1" m="$2" w=0;shift 2;while "$@" && [ "$w" -lt "$m" ];do sleep "$s";w=$((w + 1));done; }
tlg() { [ -f "$LOG" ] && [ "$(stf %z "$LOG")" -ge 1048576 ]; }
lgm() { tlg && mv -f "$LOG" "${LOG}.0";printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG" 2>&1; }
atw() {
    local d="$1" t="${1}.$$"
    shift
    if [ "$1" = "-f" ]; then cp -f "$2" "$t" > $DNL 2>&1; else printf '%s\n' "$1" > "$t" 2>$DNL; fi
    if [ $? -eq 0 ] && mv -f "$t" "$d" > $DNL 2>&1; then return 0; fi
    rm -f "$t" > $DNL 2>&1;return 1
}
hfi() { /root/rt-pfsense-ip.sh "$@"; }
hff() { /root/rt-pfsense-igc-fc.sh "$@" > $DNL 2>&1; }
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
sp6() { hfi ipd > $DNL 2>&1; }
chk() { pi4 || return 2; pi6 && { sp6; return 0; }; return 1; }
sfc() { local i;hff 0;i=$?;[ $i -ne 0 ] && lgm "[ERROR] Failed to reset flow control.";return $i; }
ifs() { local i;ifconfig "$WAN" "$1" > $DNL 2>&1;i=$?;[ $i -ne 0 ] && lgm "[ERROR] Failed to bring $WAN $1.";return $i; }
kpf() {
    local n="$1" f="$2" x="$3" a s=' ' t
    shift 3
    for a; do
        [ -n "$a" ] && [ "$a" != "0.0.0.0" ] || continue
        case "$s" in *" $a "*) continue ;; esac
        s="$s$a ";t="${a}${x}"
        pfctl -q $f         -k "$t" > $DNL 2>&1
        pfctl -q $f -k "$n" -k "$t" > $DNL 2>&1
    done
}
k4i() { kpf 0.0.0.0/0 "" "" "$@"; }
i4s() {
    local c o='' f=''
    c=$(hfi ipw)
    [ -n "$c" ] || return 0
    rdl "$IPF" f
    o=${f:-$1}
    if [ -n "$o" ] && [ "$c" != "$o" ]; then
        k4i "$o"
        hfi ipk 4
        lgm "[WARN] WAN IPv4 changed ($o -> $c)${2}; purged orphaned IPv4 WAN states."
    fi
    [ "$c" = "$f" ] || atw "$IPF" "$c"
}
i4r() { i4s "$IP4" " during recovery"; }
c6f() { [ -s "$C6S" ] || return 1;cmp -s "$C6S" "$C6D" 2>$DNL && return 0;atw "$C6D" -f "$C6S"; }
c6o() { [ -s "$C6S" ] && ! cmp -s "$C6S" "$C6D" 2>$DNL; }
c6s() {
    if [ ! -s "$C6S" ]; then lgm "[WARN] Missing $C6S.";return 1; fi
    c6f && return 0
    lgm "[WARN] Failed to copy $C6S to $C6D."
    return 1
}
sd6() {
    if ! c6s && [ -s "$C6S" ]; then return 1; fi
    if [ -r "$C6D" ]; then
        dhcp6c -D -n -c "$C6D" -p /var/run/dhcp6c.pid "$WAN" > $DNL 2>&1
    else
        lgm "[ERROR] Missing $C6D."
        return 1
    fi
}
s6x() { sd6 && { lgm "$1";exit "${3:-0}"; };lgm "$2";exit 1; }
qd4() { pgrep -qx dhclient; }
qd6() { pgrep -qx dhcp6c  ; }
qp6() { pgrep -qF "$1"    ; }
qn6() { qd4 && ! qd6; }
t46() { qd4 &&   qd6; }
n4p() { ! qd4 && [ ! -s "$1" ]; }
y4p() {   qd4 && [ ! -s "$1" ]; }
kdq() { killall "-$1" "$2" > $DNL 2>&1; }
kdf() { local d="$1";shift;wtl 0.2 20 pgrep -qx "$d";pgrep -qx "$d" && killall -9 "$d" > $DNL 2>&1;rm -f "$@" > $DNL 2>&1; }
k6d() { kdq USR1 dhcp6c;kdf dhcp6c /var/run/dhcp6c*.pid; }
r6c() { qd6 && c6o || return 1;c6s || return 1;k6d;sd6;return 0; }
cpd() { [ -f "$PDF" ] && rm -f "$PDF" 2>$DNL; }
rok() { pdc && { lgm "[WARN] WAN IPv4 recovered after ${2:-$1} (IPv6 PD mismatch).";exit 1; };lgm "$1";exit 0; }
p1e() { lgm "[WARN] WAN IPv4 recovered after $1 (IPv6 PD changed).";exit 1; }
g6p() { G6D=$(hfi ipd);G6L=$(hfi ip5 igc1);G6O=$(hfi ip5 igc3);G6U=$(hfi ip5 "$WAN");G61=$(hfi ipp igc1);G63=$(hfi ipp igc3); }
ks6() { kpf ::/0 "-i $WAN" "::/56" "$G6D" "$G6L" "$G6O" "$G6U";hfi ipk 6 "$G61" "$G63"; }
r6o() { g6p;k6d;ks6;sd6; }
r6w() { local e;r6o;e=$?;[ "$e" -eq 0 ] && sleep 30;return "$e"; }
r6f() { local d=0;r6w || d=1;fin "$1" "$d"; }
dtn() {
    local j p i f='' c='' o=''
    p="/var/run/dhclient.${WAN}.pid"
    i=$(hfi ip4)
    rdl "$IPF" f
    g6p
    kdq 15 dhclient;k6d;kdf dhclient "$p"
    arp -d -i "$WAN" -a > $DNL 2>&1
    k4i "$i" "$IP4" "$f"
    ks6;hfi ipk 4
    c6f
    pfSctl -c "interface reload wan" > $DNL 2>&1 || lgm "[ERROR] pfSctl interface reload wan failed."
    wtl 1 30 n4p "$p"
    wtl 1 65 y4p "$p"
    c=$(hfi ipw)
    o=${f:-${IP4:-$i}}
    if [ -n "$c" ]; then
        if [ -n "$o" ] && [ "$c" != "$o" ]; then
            k4i "$i" "$IP4" "$f"
            hfi ipk 4
            lgm "[WARN] WAN IPv4 changed ($o -> $c) during daemon reset; purged orphaned IPv4 WAN states."
        fi
        [ "$c" = "$f" ] || atw "$IPF" "$c"
    fi
    if [ -s "$p" ] && qp6 "$p";then
        if qd6;then r6c
        else c6f;wtl 1 15 qn6;if qn6;then sd6;else r6c;fi
        fi
    fi
    if t46;then sfc;j=$?;else j=1;lgm "[ERROR] Failed to start WAN daemons (dhclient/dhcp6c) on $WAN within timeout.";fi
    return "$j"
}
mer() {
    local p='' o='' s='' e='' f='/root/.meo' k z
    rdl "$f" p
    p=${p%"$(printf '\r')"}
    [ -n "$p" ] || { lgm "[ERROR] Missing $f.";return 1; }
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
    z=0;printf '%s\n' "$s" | grep -aq '[^[:space:]]' || z=1
    if [ "$k" -ne 0 ] || [ "$z" -eq 1 ] || [ -n "$e" ]; then
        [ "$k" -eq 0 ] && [ "$z" -eq 1 ] && [ -z "$e" ] && e="empty telnet response"
        lgm "[ERROR] Failed to reboot GR241AG (rc=$k)${e:+ ($e)}."
        [ "$k" -eq 0 ] && k=1
        return "$k"
    fi
    lgm "[WARN] Issued GR241AG reboot"
    return 0
}
pdc() {
    local d l o k='' m='' f='' n
    d=$(hfi ipd)
    l=$(hfi ip5 igc1)
    o=$(hfi ip5 igc3)
    if [ -n "$d" ] && [ -n "$l" ] && [ "$d" != "$l" ]; then
        k="lan:${d}:${l}"
        m="[CRITICAL] MEO IPv6 PD changed (delegated ${d}::/56 != LAN ${l}::/56); IPv4 unaffected, manual update required."
    elif [ -n "$d" ] && [ -n "$o" ] && [ "$d" != "$o" ]; then
        k="iot:${d}:${o}"
        m="[CRITICAL] MEO IPv6 PD mismatch on IOT (delegated ${d}::/56 != IOT ${o}::/56); manual update required."
    elif [ -n "$d" ] && [ -n "$l" ] && [ "$d" = "$l" ] && { [ -z "$o" ] || [ "$d" = "$o" ]; }; then
        cpd
        return 1
    else
        return 1
    fi
    rdl "$PDF" f
    n=$(date +%s)
    if [ "$k" != "$f" ] || [ $((n - $(stf %m "$PDF"))) -ge 86400 ]; then
        atw "$PDF" "$k"
        lgm "$m"
    fi
    return 0
}
v6w() {
    local d g s
    d=$(hfi ipd)
    g=$(netstat -rn -f inet6 2>$DNL | awk -v w="$WAN" '$1~/^(default|::\/0)$/&&$3~/G/&&$2~/:/&&$(NF-($NF~/^[0-9]+$/))==w{print$2;exit}')
    s="dhcp6c=$(qd6 && echo up || echo down),PD=${d:-none},gw6=${g:-none}"
    lgm "[WARN] $1 ($s)."
}
fin() {
    local r p=0 d="${2:-0}" f=0
    chk;r=$?
    if [ $r -eq 1 ];then
        if pdc;then p=1
        elif [ "$d" -eq 0 ];then
            if ! qd6;then f=1
            elif c6o;then
                if c6s;then f=1
                else p=2;lgm "[ERROR] WAN IPv4 recovered after $1, but failed to update $C6D."
                fi
            else p=2
            fi
        else p=2
        fi
    elif [ $r -eq 0 ];then
        if ! qd6;then sd6 && d=0 || d=1
        elif c6o;then c6s && f=1 || d=2
        else c6s
        fi
    fi
    [ $f -eq 1 ] && { i4r;r6w && d=0 || d=1;chk;r=$?; }
    [ $r -lt 2 ] && i4r
    if [ $r -eq 0 ];then
        [ $d -eq 0 ] && rok "WAN recovered after $1." "$1"
        pdc
        if [ $d -eq 2 ];then lgm "[ERROR] WAN reachable after $1, but failed to update $C6D."
        else lgm "[ERROR] WAN reachable after $1, but dhcp6c failed to restart."
        fi
        exit 1
    fi
    if [ $r -eq 1 ];then
        if [ $p -eq 1 ] || { [ $p -eq 0 ] && pdc; };then p1e "$1";fi
        v6w "WAN IPv4 recovered after $1 (IPv6 unreachable)";exit 1
    fi
}
ckr() {
    local m="$1" r p=0;shift
    hff -n "$@"
    chk;r=$?
    [ $r -lt 2 ] || return 2
    i4r
    if [ $r -eq 0 ];then
        if ! qd6;then
            pdc && p=1
            [ $p -eq 0 ] && s6x "WAN recovered after $m." "[ERROR] Failed to restart dhcp6c after $m."
            s6x "WAN IPv4 recovered after $m (IPv6 PD mismatch)." "[ERROR] Failed to restart dhcp6c after $m (IPv6 PD mismatch)." 1
        elif c6o;then
            if c6s;then r6f "$m";return 2;fi
            pdc;lgm "[ERROR] WAN reachable after $m, but failed to update $C6D.";exit 1
        else c6s;rok "WAN recovered after $m." "$m"
        fi
    fi
    pdc && p1e "$m"
    r6f "$m"
}
dts() { local m="$1";shift;dtn;sleep 35;hff -n "$@";fin "$m"; }

chk;r=$?
if [ $r -eq 0 ];then
    p=0;hff -n;i4s;pdc && p=1
    if ! qd6;then s6x "[WARN] dhcp6c was down while WAN was reachable; restarted." "[ERROR] dhcp6c was down and failed to restart." "$p"
    elif c6o;then
        if c6s;then k6d;s6x "[WARN] $C6D drifted; restarted dhcp6c." "[ERROR] Failed to restart dhcp6c after config drift." "$p"
        else p=1
        fi
    else c6s
    fi
    exit "$p"
elif [ $r -eq 1 ];then
    hff -n;i4s
    pdc && exit 1
    e=0;r6w || e=1;chk;r=$?
    if [ $r -eq 0 ];then
        [ $e -eq 0 ] && rok "WAN IPv6 recovered after dhcp6c reset." "dhcp6c reset"
        pdc;lgm "[ERROR] WAN IPv6 reachable after dhcp6c reset, but dhcp6c failed to restart.";exit 1
    fi
    [ $r -eq 1 ] && { pdc || v6w "WAN IPv6 unreachable (IPv4 OK)";exit 1; }
fi
IP4=$(hfi ip4)
ifs down;sleep 5;ifs up;sfc;sleep 45
ckr "physical bounce" 0
dts "daemon reset" 0
if mer;then
    sleep 180
    ckr "GR241AG reboot" 0 2
    dts "GR241AG reboot" 0 2
else
    sleep 30;dts "outage retry" 0
fi
lgm "[CRITICAL] Upstream MEO FTTH outage confirmed.";exit 1
