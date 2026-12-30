#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf

flg() {
    local m d t r i
    while read -r m d t r; do
        # Use FreeBSD date -j (don't set) -f (input format) to parse and reformat
        # If the input year is missing, BSD date assumes the current year.
        i=$(date -j -f "%b %d %T" "$m $d $t" "+%Y-%m-%d %T" 2>/dev/null)
        if [ $? -eq 0 ];then echo "$i $r";else echo "$m $d $t $r";fi
    done
}
grp() { local d="$1" v="$2" e="$3";shift 3;grep "$d" -h $@ | if [ -n "$v" ];then grep -Ev "$v";else cat;fi | if [ -n "$e" ];then grep -Ei "$e";else cat;fi; }
lsw() { 
    local n=$1 i=$1 f="$2" v="$3" e="$4" o='' d='' t='' b='' c='' m='';shift 4
    while [ "$n" -ge 0 ] && [ -s "$1" ];do d=$(date -v -${n}H "+$f %H");t=$(grp "$d" "$v" "$e" $@);[ -n "$t" ] && o="${o}\n${t}";n=$((n - 1));done
    m="$(printf '%-13.13s' $(basename $1))";b="$(date -v -${i}H "+$f %H"):00:00 $m";c="from $(printf '%2i' $i) hours ago"
    if [ -n "$o" ]; then
        printf '%s %s %4i \033[1;5;31m%s\033[0m\n' "$b" "$c" $(($(echo -e "$o"|wc -l) - 1)) "FOUND";echo -e "$o";echo
    else
        printf '%s %s %4i \033[1;32m%s\033[0m\n'   "$b" "$c" 0 "OK"
    fi
}

i=${2:-0}
g='logged|login|sshd'

lsw $((i * 1)) '%Y-%m-%d' '' '' /root/wan-check.log
lsw $((i * 1)) '%Y-%m-%d' '' '' /root/lkl-check.log
if [ "$1" = "logs" ] || [ "$1" = "lst" ]; then [ $i -ge 12 ] && i=$((i - 12))
    {
      if [ "$1" = "logs" ];then
        lsw $i '%b %e' "$g|kea|tun_wg0" '2001:8a0'   /var/log/dhcpd.log*;lsw $i '%b %e' "$g|kea|tun_wg0" 'hrv-protectli' /var/log/system.log*
      else
        lsw $i '%b %e' "$g|kea|tun_wg0" 'link state' /var/log/dhcpd.log*;lsw $i '%b %e' "$g|kea|tun_wg0" 'link state'    /var/log/system.log*
      fi
    } | flg | sort
elif [ "$1" = "gateways"   ]; then
    lsw $((i + 0)) '%b %e' 'exiting|send_interval' '' /var/log/gateways.log* | flg
elif [ "$1" = "frl"   ]; then
    lsw $((i + 0)) '%b %e' '' 'Reloading +filter'     /var/log/system.log*   | flg
elif [ "$1" = "log"   ]; then
    lsw $((i + 0)) '%b %e' "$g"                    '' /var/log/system.log*   | flg
elif [ "$1" = "dhcp" ]; then
    lsw $((i + 0)) '%b %e' ''                   'kea' /var/log/dhcpd.log*    | flg
elif [ "$1" = "dhcpc" ]; then
    lsw $((i + 0)) '%b %e' ''                'dhcp6c' /var/log/dhcpd.log*    | flg
fi

plg() { [ "$1" -gt 1 ] && printf 's' ; }
vrg() { [ "$1" -eq 0 ] && printf ', '; }
b=$(sysctl -n kern.boottime | cut -d" " -f4 | cut -d"," -f1)
t=$(($(date +%s) - b))
w=$(( t/604800))
d=$(((t%604800)/86400))
h=$(((t%86400)/3600))
m=$(((t%3600)/60))
f=1
printf '%s up ' "$(date +'%Y-%m-%d %H:%M:%S')"
[ $w -gt 0 ] && { printf "%d week%s" "$w" "$(plg $w)"; f=0; }
[ $d -gt 0 ] && { printf "%s%d day%s" "$(vrg $f)" "$d" "$(plg $d)"; f=0; }
[ $h -gt 0 ] && { printf "%s%d hour%s" "$(vrg $f)" "$h" "$(plg $h)"; f=0; }
[ $m -gt 0 ] || [ $f -eq 1 ] && { printf "%s%d minute%s" "$(vrg $f)" "$m" "$(plg $m)"; }
echo