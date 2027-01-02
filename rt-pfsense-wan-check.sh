#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# WAN interface health & recovery (igc0) - Disaster Recovery Watchdog
# Trigger: Services Cron: */5 * * * * root /root/rt-pfsense-wan-check.sh

DNL='/dev/null'
LCK="/var/run/wan-check.lck"
LOG="/root/wan-check.log"
BTF="/var/run/booting"
WAN="igc0"
IPF="/tmp/rt-pfsense-ip4.$WAN"
PDF="/tmp/rt-pfsense-pd-alert.$WAN"
C6S='/root/rt-pfsense-dhcp6c.conf'
C6D='/var/etc/dhcp6c.conf'
DN4="8.8.8.8 1.1.1.1 9.9.9.9 208.67.222.222 8.8.4.4 1.0.0.1 149.112.112.112 208.67.220.220"
DN6="2001:4860:4860::8888 2606:4700:4700::1111 2620:fe::fe 2a13:1001::86:54:11:1 2001:4860:4860::8844 2606:4700:4700::1001 2620:fe::9 2a13:1001::86:54:11:201"
MEF='login (incorrect|failed|timed out)|authentication failed|permission denied|(invalid|unknown) command|ERR::[^[:space:]]*'
IP4='';G6D='';G6L='';G6O='';G6U='';G61='';G63='';RDL='';RET='';PDM='';ERR='';C6M='';C6W=0;I4E=0

if [ -z "$WCL" ]; then export WCL=1;exec lockf -s -k -t 10 "$LCK" "$0" "$@";fi
qet() { "$@" > $DNL 2>&1; }
stf() { stat -f "$1" "$2" 2>$DNL || echo 0; }
[ -f "$BTF" ] && [ $(($(date +%s) - $(stf %m "$BTF"))) -lt 300 ] && exit 0
rdl() { RDL='';[ -f "$1" ] && [ -s "$1" ] && [ -r "$1" ] && IFS= read -r RDL 2>$DNL < "$1"; }
wtl() { local s="$1" m="$2" w=0;shift 2;while "$@" && [ "$w" -lt "$m" ];do sleep "$s";w=$((w + 1));done; }
lgm() { [ -f "$LOG" ] && [ "$(stf %z "$LOG")" -ge 1048576 ] && qet mv -f "$LOG" "${LOG}.0";printf '%s %s\n' "$(date +'%Y-%m-%d %H:%M:%S')" "$1" 2>$DNL >> "$LOG"; }
atw() { local d="$1" t="${1}.$$";shift;if [ "$1" = "-f" ];then qet cp -pf "$2" "$t";else printf '%s\n' "$1" 2>$DNL > "$t";fi;if [ $? -eq 0 ] && qet mv -f "$t" "$d";then return 0;fi;qet rm -f "$t";return 1; }
swp() { atw "$1" "$2" || { lgm "[ERROR] Failed to write $1.";return 1; }; }
hfi() { /root/rt-pfsense-ip.sh "$@"; }
hff() { /root/rt-pfsense-igc-fc.sh "$@"; }
pig() { qet ping -n -c "$2" -o -W 1000 "$1"; }
pie() {
    local i='' c t;t=$1;shift
    for c; do
        set -- $t
        [ -n "$i" ] || i=$(jot -r 1 1 $#)
        eval "pig \"\${$i}\" \"$c\"" && return 0
        i=$((i % $# + 1))
    done
    return 1
}
pi4() { pie "$DN4" 5 6 7 8 9 10; }
pi6() { pie "$DN6" 3 5 7; }
chk() { pi4 || return 2; pi6 && return 0; return 1; }
rcm() { local m="$1" i;shift;qet "$@";i=$?;[ $i -ne 0 ] && lgm "$m";return $i; }
sfc() { rcm "[ERROR] Failed to reset flow control." hff 0; }
sfn() { rcm "[ERROR] Failed to reset flow control (${*:-0 1 2 3})." hff -n "$@"; }
ifs() { rcm "[ERROR] Failed to bring $WAN $1." ifconfig "$WAN" "$1"; }
kpf() {
    local n="$1" f="$2" x="$3" e="$4" a s=' ' t r=0;shift 4
    for a; do
        [ -n "$a" ] && [ "$a" != "0.0.0.0" ] && [ "$a" != "$e" ] || continue
        case "$s" in *" $a "*) continue ;; esac
        s="$s$a ";t="${a}${x}"
        qet pfctl -q $f         -k "$t" || r=1
        qet pfctl -q $f -k "$n" -k "$t" || r=1
    done
    return "$r"
}
k4i() { kpf 0.0.0.0/0 "" "" "$@"; }
i4e() { [ "$I4E" -eq 1 ] && printf 'IPv4 state purge failed; retry pending' || printf 'failed to update %s; retry pending' "$IPF"; }
i4u() {
    local c o="$1" f="$2" m="$3" e=0 r='';shift 3;c=$(hfi ipw);[ -n "$c" ] || return 0
    if [ -n "$o" ] && [ "$c" != "$o" ]; then
        k4i "$c" "$@" || e=1;hfi ipk 4 || e=1
    fi
    if [ "$e" -eq 0 ];then [ "$c" = "$f" ] || swp "$IPF" "$c" || e=2;elif [ -z "$f" ] && [ "$o" != "0.0.0.0" ];then swp "$IPF" "$o" && r=$o;fi
    if [ -n "$o" ] && [ "$c" != "$o" ]; then
        case "$e" in
            0) lgm "[WARN] WAN IPv4 changed ($o -> $c)${m}; purged orphaned IPv4 WAN states." ;;
            1) r=${f:-${r:-unset}};lgm "[ERROR] WAN IPv4 changed ($o -> $c)${m}; failed to purge some orphaned IPv4 WAN states; keeping $IPF at $r for retry." ;;
            2) lgm "[ERROR] WAN IPv4 changed ($o -> $c)${m}; purged states, but failed to update $IPF; retry pending." ;;
        esac
    fi
    I4E=$e;return "$e"
}
i4s() { local f o;rdl "$IPF";f=$RDL;o=${f:-$1};i4u "$o" "$f" "$2" "$o"; }
i4r() { i4s "$IP4" " during recovery"; }
c6e() { [ -f "$C6S" ] && [ -s "$C6S" ]; }
c6r() { [ -f "$C6D" ] && [ -s "$C6D" ] && [ -r "$C6D" ]; }
c6f() { c6e || return 1;qet cmp -s "$C6S" "$C6D" && return 0;atw "$C6D" -f "$C6S"; }
c6o() { c6e && ! qet cmp -s "$C6S" "$C6D"; }
c6m() { [ -n "$C6M" ] && return "$C6M";qet php -r 'require_once("/etc/inc/config.inc"); exit(!empty(config_get_path("interfaces/wan/adv_dhcp6_config_file_override", "")) ? 0 : 10);';C6M=$?;return "$C6M"; }
c6s() { if ! c6e;then c6m;[ $? -eq 10 ] || [ "$C6W" -eq 1 ] || { C6W=1;lgm "[WARN] Missing $C6S."; };return 1;fi;c6f && return 0;lgm "[WARN] Failed to copy $C6S to $C6D.";return 1; }
r6o() { if c6e;then c6s || return 2;elif ! c6r;then c6s;c6r || lgm "[ERROR] Missing or empty $C6D.";return 1;else c6s;fi;g6p;k6d;ks6;sd6 1; }
sd6() {
    if [ "${1:-0}" -eq 0 ] && ! c6s && c6e;then return 2;fi
    if c6r; then
        qet dhcp6c -D -n -c "$C6D" -p /var/run/dhcp6c.pid "$WAN" || return 1
    else
        lgm "[ERROR] Missing or empty $C6D.";return 1
    fi
}
s6x() {
    local r d="${4:-}";sd6;r=$?
    [ "$r" -eq 0 ] && { lgm "$1";exit "${3:-0}"; }
    [ "$r" -eq 2 ] && d="${d:+$d; }failed to update $C6D"
    lgm "${2%.}${d:+ ($d)}.";exit 1
}
qd4() { pgrep -qx dhclient; }
qd6() { pgrep -qx dhcp6c  ; }
qp6() { pgrep -qxF "$1" dhclient; }
qn6() { qd4 && ! qd6; }
t46() { qd4 &&   qd6; }
n4p() { ! qd4 && [ ! -s "$1" ]; }
y4p() {   qd4 && [ ! -s "$1" ]; }
d6c() { if ! qd6;then return 1;fi;if c6o;then c6s && return 2;return 3;fi;c6e || { [ "${1:-0}" -eq 1 ] && c6s; };return 0; }
f6x() { local s="$3";[ "$I4E" -ne 0 ] && s="$s ($(i4e))";pdc;lgm "[ERROR] WAN $1 after $2, but $s.";exit 1; }
kdq() { qet killall "-$1" "$2"; }
kdf() { local d="$1";shift;wtl 0.2 20 pgrep -qx "$d";pgrep -qx "$d" && qet killall -9 "$d";qet rm -f "$@"; }
k6d() { kdq USR1 dhcp6c;kdf dhcp6c /var/run/dhcp6c*.pid; }
r6c() { d6c;[ $? -eq 2 ] || return 1;k6d;sd6; }
cpd() { [ -f "$PDF" ] && rm -f "$PDF" 2>$DNL; }
rok() { pdc && { lgm "[WARN] WAN IPv4 ${3:-recovered} after ${2:-$1} (IPv6 PD mismatch).";exit 1; };[ "$I4E" -eq 0 ] || { lgm "[WARN] ${1%.} ($(i4e)).";exit 1; };lgm "$1";exit 0; }
p1e() { lgm "[WARN] WAN IPv4 recovered after $1 (IPv6 PD mismatch).";exit 1; }
r0x() { local e="$1" m="$2" p="$3" s="dhcp6c failed to restart";[ "$e" -eq 0 ] && rok "$p after $m." "$m" "$5";[ "$e" -eq 2 ] && s="failed to update $C6D";f6x "${4:-reachable}" "$m" "$s"; }
g6p() { G6D=$(hfi ipd);G6L=$(hfi ip5 igc1);G6O=$(hfi ip5 igc3);G6U=$(hfi ip5 "$WAN");G61=$(hfi ipp igc1);G63=$(hfi ipp igc3); }
ks6() { local a="${G6D:+$G6D::/56}";kpf ::/0 "-i $WAN" "::/56" "" "$G6D" "$G6L" "$G6O" "$G6U";hfi ipk 6 "${G61:-$a}" "${G63:-$a}"; }
r6w() { local e;r6o;e=$?;[ "$e" -eq 0 ] && sleep 30;return "$e"; }
r6f() { local d;r6w;d=$?;fin "$1" "$d"; }
dtn() {
    local p i f;p="/var/run/dhclient.${WAN}.pid"
    i=$(hfi ip4);rdl "$IPF";f=$RDL;g6p;kdq 15 dhclient;k6d;kdf dhclient "$p";qet arp -d -i "$WAN" -a;k4i "" "$i" "$IP4" "$f";ks6;hfi ipk 4;c6e && c6s;rcm "[ERROR] pfSctl interface reload wan failed." pfSctl -c "interface reload wan"
    wtl 1 30 n4p "$p";wtl 1 65 y4p "$p";i4u "${f:-${IP4:-$i}}" "$f" " during daemon reset" "$i" "$IP4" "$f"
    if [ -s "$p" ] && qp6 "$p";then
        qd6 || wtl 1 15 qn6;if qn6;then sd6;else r6c;fi
    fi
    t46 || lgm "[ERROR] Failed to start WAN daemons (dhclient/dhcp6c) on $WAN within timeout.";qd4 && sfc
}
mer() {
    local p o s e f='/root/.meo' k z
    rdl "$f";p=${RDL%"$(printf '\r')"};RDL='';[ -n "$p" ] || { lgm "[ERROR] Missing $f.";return 1; }
    o=$(
        (
            sleep 2
            printf '%s\n' "meo"              ;sleep 2
            printf '%s\n' "$p"               ;sleep 3
            printf '%s\n' "management/reboot";sleep 3
            printf '%s\n' "Y"                ;sleep 2
        ) | nc -t -n -N -w 6 192.168.1.254 23 2>&1
    )
    k=$?;s=$(printf '%s\n' "$o" | LC_ALL=C tr -cd '\011\012\040-\176');e=$(printf '%s\n' "$s" | grep -a -iEo "$MEF" | head -n 1)
    [ -z "$e" ] && [ "$k" -ne 0 ] && e=$(printf '%s\n' "$s" | grep -a '^nc:' | head -n 1);z=0;printf '%s\n' "$s" | grep -aq '[^[:space:]]' || z=1
    if [ "$k" -ne 0 ] || [ "$z" -eq 1 ] || [ -n "$e" ];then [ "$k" -eq 0 ] && [ "$z" -eq 1 ] && [ -z "$e" ] && e="empty telnet response";lgm "[ERROR] Failed to reboot GR241AG (rc=$k)${e:+ ($e)}.";[ "$k" -eq 0 ] && k=1;return "$k";fi
    lgm "[WARN] Issued GR241AG reboot";return 0
}
pdc() {
    local d l o k='' m='' f n
    d=$(hfi ipd);l=$(hfi ip5 igc1);o=$(hfi ip5 igc3)
    if [ -n "$d" ] && [ -n "$l" ] && [ "$d" != "$l" ];then
        k="lan:${d}:${l}";m="[CRITICAL] MEO IPv6 PD changed (delegated ${d}::/56 != LAN ${l}::/56); IPv4 unaffected, manual update required."
    elif [ -n "$d" ] && [ -n "$o" ] && [ "$d" != "$o" ];then
        k="iot:${d}:${o}";m="[CRITICAL] MEO IPv6 PD mismatch on IOT (delegated ${d}::/56 != IOT ${o}::/56); manual update required."
    elif [ -n "$d" ] && [ -n "$l" ] && [ "$d" = "$l" ] && { [ -z "$o" ] || [ "$d" = "$o" ]; };then
        cpd;return 1
    else
        return 1
    fi
    rdl "$PDF";f=$RDL;n=$(date +%s);if [ "$k" != "$f" ] || [ $((n - $(stf %m "$PDF"))) -ge 86400 ]; then swp "$PDF" "$k";lgm "$m";fi;return 0
}
v6w() {
    local d g s
    d=$(hfi ipd);g=$(netstat -rn -f inet6 2>$DNL | awk -v w="$WAN" '$1~/^(default|::\/0)$/&&$3~/G/&&$2~/:/&&$(NF-($NF~/^[0-9]+$/))==w{print$2;exit}');s="dhcp6c=$(qd6 && echo up || echo down),PD=${d:-none},gw6=${g:-none}";lgm "[WARN] $1 ($s)."
}
fin() {
    local r p=0 d="${2:-0}" f=0
    chk;r=$?
    if [ $r -eq 1 ];then
        if pdc;then p=1
        elif [ "$d" -eq 0 ];then
            d6c 1
            case $? in
                1|2) f=1 ;;
                3) p=2;d=2 ;;
                *) p=2 ;;
            esac
        else p=2
        fi
    elif [ $r -eq 0 ];then
        d6c 1
        case $? in
            0) d=0 ;;
            1) sd6;d=$? ;;
            2) f=1 ;;
            3) d=2 ;;
        esac
    fi
    [ $f -eq 1 ] && { i4r;r6w;d=$?;chk;r=$?; }
    [ $r -lt 2 ] && i4r
    [ $r -eq 0 ] && r0x "$d" "$1" "WAN recovered"
    if [ $r -eq 1 ];then
        [ $p -eq 0 ] && pdc && p=1
        [ "$d" -eq 2 ] && lgm "[ERROR] WAN IPv4 recovered after $1, but failed to update $C6D."
        [ $p -eq 1 ] && p1e "$1"
        v6w "WAN IPv4 recovered after $1 (IPv6 unreachable)";exit 1
    fi
}
ckr() {
    local m="$1" r p=0 d;shift;sfn "$@";chk;r=$?;[ $r -lt 2 ] || return 2;i4r
    if [ $r -eq 0 ];then
        d6c 1
        case $? in
            1) pdc && p=1
               if [ "$p" -eq 1 ];then s6x "[WARN] WAN IPv4 recovered after $m (IPv6 PD mismatch)." "[ERROR] Failed to restart dhcp6c after $m." 1 "IPv6 PD mismatch"
               elif [ "$I4E" -ne 0 ];then d=$(i4e);s6x "[WARN] WAN recovered after $m ($d)." "[ERROR] Failed to restart dhcp6c after $m." 1 "$d"
               else s6x "WAN recovered after $m." "[ERROR] Failed to restart dhcp6c after $m.";fi ;;
            2) r6f "$m";return 2;;
            3) f6x "reachable" "$m" "failed to update $C6D" ;;
            *) rok "WAN recovered after $m." "$m" ;;
        esac
    fi
    pdc && p1e "$m";r6f "$m";return 2
}
dts() { local m="$1";shift;dtn;sleep 35;sfn "$@";fin "$m"; }

chk;RET=$?
if [ $RET -eq 0 ];then
    PDM=0;sfn;i4s || PDM=1;pdc && PDM=1;d6c 1
    case $? in
        1) s6x "[WARN] dhcp6c was down while WAN was reachable; restarted." "[ERROR] dhcp6c was down and failed to restart." "$PDM" ;;
        2) k6d;s6x "[WARN] $C6D drifted; restarted dhcp6c." "[ERROR] Failed to restart dhcp6c after config drift." "$PDM" ;;
        3) PDM=1 ;;
    esac
    exit "$PDM"
elif [ $RET -eq 1 ];then
    sfn;i4s;pdc && exit 1;r6w;ERR=$?;chk;RET=$?
    [ $RET -eq 0 ] && r0x "$ERR" "dhcp6c reset" "WAN IPv6 recovered" "IPv6 reachable" "reachable"
    [ $RET -eq 1 ] && { [ "$ERR" -eq 2 ] && lgm "[ERROR] WAN IPv6 unreachable after dhcp6c reset; failed to update $C6D.";pdc || v6w "WAN IPv6 unreachable (IPv4 OK)";exit 1; }
fi
IP4=$(hfi ip4)
ifs down;sleep 5;ifs up;sfc;sleep 45;ckr "physical bounce" 0;dts "daemon reset" 0
if mer;then
    sleep 180;ckr "GR241AG reboot" 0 2;dts "GR241AG reboot" 0 2
    lgm "[CRITICAL] Upstream MEO FTTH outage confirmed."
else
    sleep 30;dts "outage retry" 0
    lgm "[CRITICAL] WAN outage unresolved (GR241AG reboot failed)."
fi
exit 1
