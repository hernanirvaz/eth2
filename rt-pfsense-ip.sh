#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# Auxiliary script to obtain pfSense network information
# netstat -rn formats default routes with numeric CIDR notation
# Note: Log inspection assumes pfSense Log Compression is set to None (uncompressed .0, .1, ...).

DNL='/dev/null'
WAN="igc0"
LAN="igc1"
WIP='82.155.244.204'
PD6="/var/run/rt-pfsense-pd.$WAN"
K4S=''  # (0.0.0.0/0) \ (127.0.0.0/8 U 192.168.0.0/16); 22 disjoint CIDRs for ipk 4
K4S="${K4S} 0.0.0.0/2 64.0.0.0/3 96.0.0.0/4 112.0.0.0/5 120.0.0.0/6 124.0.0.0/7 126.0.0.0/8"    # 0.0.0.0-126.255.255.255 (below 127/8 loopback; incl. 0/8, 10/8, 100.64/10 & WAN 82.155.244/24)
K4S="${K4S} 128.0.0.0/2"                                                                        # 128.0.0.0-191.255.255.255 (between 127/8 and 192/8; incl. 169.254/16 & 172.16/12)
K4S="${K4S} 192.0.0.0/9 192.128.0.0/11 192.160.0.0/13"                                          # 192.0.0.0-192.167.255.255 (just below excluded 192.168.0.0/16)
K4S="${K4S} 192.169.0.0/16 192.170.0.0/15 192.172.0.0/14 192.176.0.0/12 192.192.0.0/10"         # 192.169.0.0-192.255.255.255 (just above excluded 192.168.0.0/16)
K4S="${K4S} 193.0.0.0/8 194.0.0.0/7 196.0.0.0/6 200.0.0.0/5 208.0.0.0/4"                        # 193.0.0.0-223.255.255.255 (remaining public unicast)
K4S="${K4S} 224.0.0.0/3"                                                                        # 224.0.0.0-255.255.255.255 (multicast 224/4 & reserved 240/4)
LOG='';SYL='';RFL=''
F56='func n56(s,r,i,h,a,b,n,m){gsub(/^[ \t]+|[ \t]+$/,"",s);sub("[/%].*","",s);s=tolower(s);if(s!~/^[0-9a-f:]+$/||s~/:::|^:[^:]|[^:]:$|^:$/||split(s,h,"::")>2)return"";if(index(s,"::")){n=h[1]==""?0:split(h[1],a,":");m=h[2]==""?0:split(h[2],b,":");if(n+m>7)return"";for(i=1;i<=8;i++)h[i]=i<=n?a[i]:(i>8-m?b[i-(8-m)]:"0")}else if(split(s,h,":")!=8)return"";for(i=8;i;sub(/^$/,0,h[i--])){if(length(h[i])>4)return"";sub(/^0+/,"",h[i])}if(r=="56")h[4]=(i=length(h[4]))<3?0:substr(h[4],1,i>3?2:1)"00";if(r=="1..8")return h[1]":"h[2]":"h[3]":"h[4]":"h[5]":"h[6]":"h[7]":"h[8];i=r=="5..8"?5:1;return h[i]":"h[i+1]":"h[i+2]":"h[i+3]}'
PT1='(cre|upd)ate +a +prefix'
PT2='remove +a +(site +)?prefix'
PT3='prefix +timeout +for'
PTR="$PT2|$PT3"
PTA="$PT1|$PTR"
AWL='BEGIN{c=c!=""?n56(c"::",56):""}/dhcp6c.*('"$PTA"') +/{k=/'"$PTR"'|vltime=0+([^0-9]|$)/;sub(/.*('"$PTA"') +/,"");if(p=n56($1,56))c=k?(p==c?"":c):(p!="0:0:0:0"?p:c)}END{print c}'
AWI='(s=n56($0,r))!=""{print s}'
P56='BEGIN{p=tolower(p);for(i=1;c=substr(p,++j,1);d>1?v[i]=v[i]*16+d-2:i++)if(!(d=index(":0123456789abcdef",c)))exit;if(i!=4||int(v[1]/8192)!=1)exit;for(k=4;k<57;o[j]=v[j]){j=int((k+15)/16);m=2^(16*j-k);q=int(v[j]/m);o[j]=(q-q%2*2+1)*m;s=sprintf("%x:%x:%x:%x",o[1],o[2],o[3],o[4]);sub(/(:0)+$/,"",s);print s"::/"k++}}'
I4L='BEGIN{for(k=ARGC;--k>1;){f=ARGV[k];while((getline<f)>0)if($0~/dhclient/&&match($0,/bound +to +[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/))i=substr($0,RSTART,RLENGTH);close(f);if(i!=""){sub(/.* /,"",i);break}}if(i==""){while((getline<l)>0)if($1=="fixed-address")i=$2;close(l);sub(/;.*/,"",i)}if(i==""){if((getline i<p)>=0)close(p);else i=""}if(i=="")i=w;print i;exit}'
I6A='$1=="inet6"&&$2!~/^fe80:/&&!/duplicated/{g=($2~/^[23]/);if(g&&!/deprecated|tentative|detached/){f=1;print$2;exit}if(g&&!/deprecated/&&!a)a=$2;if(g&&!d)d=$2;if(c&&!b)b=$2}END{if(!f){if(a)print a;else if(d)print d;else if(b)print b}}'
I6E='$1=="inet6"&&$2~/^fe80:/&&!/duplicated/{print$2;exit}'
I1T='$3~/G/&&$(NF-($NF~/^[0-9]+$/))==w{if(!a&&$1~/^(default|0\.0\.0\.0(\/0)?)$/&&$2!~/:/)a=$2;if(!b&&$1~/^(default|::\/0)$/&&$2~/:/){sub(/%.*/,"",$2);b=$2}}END{printf "%s %s\n",a?a:"-",b?b:"-"}'
I2T='BEGIN{l=tolower(w);gsub(/\./,"[.]",l);for(k=ARGC;--k>1;){f=ARGV[k];while((getline<f)>0)if(match(tolower($0),"new +routers +\\("l"\\): +[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+")){v=substr($0,RSTART,RLENGTH);sub(/.*: +/,"",v);if(v!="255.255.255.255")r=v}close(f);if(r!=""){print r;exit}};exit}'
I3T='$1=="lease"{i=""}$1=="option"&&$2=="routers"{i=$3}END{sub(/[,;].*/,"",i);if(i&&i!="255.255.255.255")print i}'
I4T='BEGIN{q=w;gsub(/\./,"[.]",q);for(k=ARGC;--k>1;){f=ARGV[k];while((getline<f)>0)if($0~"Received RA specifying route [^[:space:]]+ for interface .*\\("q"\\)"){r=$0;sub(/.*Received RA specifying route /,"",r);sub(/[ \t].*/,"",r)}close(f);if(r!=""){sub(/^\[/,"",r);sub(/%.*/,"",r);sub(/\]$/,"",r);print r;exit}};exit}'

qet() { "$@" > $DNL 2>&1; }
atw() { local d="$1" t="${1}.$$";printf '%s\n' "$2" 2>$DNL > "$t" && qet mv -f "$t" "$d" || { qet rm -f "$t";return 1; }; }
rfl() { RFL='';[ -f "$1" ] && { IFS= read -r RFL 2>$DNL < "$1" || [ -n "$RFL" ]; }; }
lgl() { printf '%s\n' "$1".[0-9]* 2>$DNL | awk -F. '/\.[0-9]+$/{print $NF "\t" $0}' 2>$DNL | sort -rn | cut -f2-; [ -f "$1" ] && printf '%s\n' "$1"; }
glg() { [ -n "$LOG" ] || LOG="$DNL $(lgl /var/log/dhcpd.log)"; }
gsy() { [ -n "$SYL" ] || SYL="$DNL $(lgl /var/log/system.log)"; }
n6p() { awk -v r="${1:-1..4}" "$F56$AWI" 2>$DNL; }
x6p() { local a="${1%%\%*}";a="${a%%/*}";case "$a" in *::*|*:*:*:*:*) ;; *:*:*:*) a="${a}::" ;; esac;printf '%s\n' "$a"; }
ifo() { ifconfig "$1" 2>$DNL | sed -E 's/^[[:blank:]]+/  * /;s/^[^[:blank:]]/* &/' 2>$DNL; }
nst() { netstat -rn 2>$DNL | sed -E 's%^[[:blank:]]*([^ ]+) +([^ ]+) +([^ ]+) +([^ ]+).*$%| \1 | \2 | \3 | \4 |%' 2>$DNL; }
i4c() { ifconfig "$WAN" inet 2>$DNL | awk '$1=="inet"&&$2!="0.0.0.0"{print$2;exit}' 2>$DNL; }
i4l() { glg; awk -v l="/var/db/dhclient.leases.$WAN" -v p="/var/db/${WAN}_ip" -v w="$WIP" "$I4L" $LOG 2>$DNL; }
if6() { ifconfig "${1:-$LAN}" inet6 2>$DNL | awk -v c="${3:-0}" "$2" 2>$DNL; }
i6g() { if6 "$1" "$I6A"; }
i6c() { if6 "$1" "$I6A" 1; }
i6e() { if6 "$1" "$I6E" | n6p 5..8; }
i6l() {
    local c='' p='';glg
    rfl "$PD6" && c=$RFL
    if ! p=$(awk -v c="$c" "$F56$AWL" $LOG 2>$DNL); then
        [ -n "$c" ] && printf '%s\n' "$c"
        return 1
    fi
    if [ "$p" != "$c" ]; then
        if [ -n "$p" ]; then atw "$PD6" "$p"
        else rm -f "$PD6" 2>$DNL
        fi
    fi
    [ -n "$p" ] && printf '%s\n' "$p"
    return 0
}
ip4() { local i;i=$(i4c);[ -n "$i" ] && printf '%s\n' "$i" || i4l; }
ip6() { local a p e;a=$(i6g);[ -n "$a" ] && { printf '%s\n' "$a";return 0; };p=$(i6l);e=$(i6e);[ -n "$p" ] && [ -n "$e" ] && printf '%s\n' "${p}:${e}" || i6c; }
i6p() { i6g "$1" | n6p; }
ip5() { case "$1" in *:*) x6p "$1" | n6p 56 ;; *) i6g "${1:-$LAN}" | n6p 56 ;; esac; }
okm() { [ -n "$1" ] && [ "$1" = "$2" ] && [ -n "$3" ] && [ "$3" = "$4" ] && printf '\033[1;32mOK\033[0m\n' || printf '\033[1;5;31mMismatch\033[0m\n'; }
kp2() { local r=0;qet pfctl -q -i "$1" -k "$2" -k "$3" || r=1;qet pfctl -q -i "$1" -k "$3" -k "$2" || r=1;return "$r"; }
ipg() {
    local a b c d x y;glg;gsy
    set -- $(netstat -rn 2>$DNL | awk -v w="$WAN" "$I1T" 2>$DNL)
    a=$1; b=$2; [ "$a" = - ] && a=''; [ "$b" = - ] && b=''
    c=$(awk -v w="$WAN" "$I2T" $LOG 2>$DNL)
    [ -z "$c" ] && [ -f "/var/db/dhclient.leases.$WAN" ] && c=$(awk "$I3T" "/var/db/dhclient.leases.$WAN" 2>$DNL)
    [ -z "$c" ] && rfl "/tmp/${WAN}_router" && c=$RFL
    d=$(awk -v w="$WAN" "$I4T" $SYL 2>$DNL)
    [ -z "$d" ] && d=$(ndp -r 2>$DNL | awk -v w="$WAN" '$2=="if="w","{sub(/%.*/,"",$1);print$1;exit}' 2>$DNL)
    [ -z "$d" ] && rfl "/tmp/${WAN}_routerv6" && d=${RFL%%\%*}
    x=$(printf '%s\n' "$b" | n6p 1..8); y=$(printf '%s\n' "$d" | n6p 1..8)
    printf 'Gateways netstat\tIPv4:\t%s\tIPv6:\t%s\nGateways logs/ndp\tLGv4:\t%s\tLGv6:\t%s ' "$a" "$b" "$c" "$d"
    okm "$a" "$c" "$x" "$y"
    a=$(i4c); b=$(i6g); c=$(i4l); d=$(i6l)
    x=$(printf '%s\n' "$b" | n6p 56)
    printf 'IPs ifconfig\t\tIPv4:\t%s\tIPv6:\t%s\nIPs logs\t\tLGv4:\t%s\tPDv6:\t%s ' "$a" "$b" "$c" "${d:+$d::/56}"
    okm "$a" "$c" "$x" "$d"
}
ksw() {
    local m c n i a b p l d k x y r e=0
    m="${1:-4}"; x="$2"; y="$3"; d='-'
    case "$m" in *4*)
        for c in $K4S; do
            for n in "igc1 192.168.8.0/24" "igc3 192.168.7.0/24"; do
                set -- $n; kp2 "$1" "$2" "$c" || e=1
            done
        done
    ;; esac
    case "$m" in *6*)
        p=''; l=''
        for n in "igc1 $x" "igc3 $y"; do
            set -- $n; i=$1; a=${2:-$(i6p "$i")}; k=64; r='1..4'
            if [ -n "$a" ]; then
                case "$a" in */56) k=56; r='56' ;; esac
                a=$(x6p "$a" | n6p "$r")
            fi
            [ -n "$a" ] || { [ "$d" = - ] && d=$(i6l); a=$d; k=56; }
            [ -n "$a" ] || continue
            b=$(ip5 "$a"); [ -n "$b" ] || { e=1; continue; }
            [ "$b" != "$p" ] && { l=$(awk -v p="$b" "$P56" 2>$DNL); p="$b"; }
            [ -n "$l" ] || { e=1; continue; }
            for c in $l; do kp2 "$i" "${a}::/$k" "$c" || e=1; done
        done
    ;; esac
    return "$e"
}
ipi() { local i;for i in igc0 igc1 igc2 igc3;do ifo "$i";done; }
ifs() { local i;for i;do ifconfig "$i" 2>$DNL | awk -v i="$i" '/^[ \t]*media:/{if(match($0,/\([^)]+\)/))v=substr($0,RSTART+1,RLENGTH-2);else{sub(/^[ \t]*media:[ \t]*/,"");v=$0}}/^[ \t]*status:/{sub(/^[ \t]*status:[ \t]*/,"");s=$0}END{if(s||v)printf"PFS %s %s\t\t%s\n",i,s,v}';done; }
ipz() { printf '%b\n' "ip{465pdcrngsawkz}
\t\t\tshow WAN IP(4) and LAN IP(6)
\t\t\tcanonical (5)6 prefix from [igc{1,3}|<IPv6 address|4-hextet prefix>]
\t\t\t(p)refix Delegation from ifconfig [igc{1,3}]
\t\t\tPrefix (d)elegation from logs
\t\t\tigc{0,1,2,3} (c)onfiguration
\t\t\t(r)outing tables
\t\t\tIPv6 (n)eighbor discovery
\t\t\t(g)ateways & IPs Validation
\t\t\tInterface igc{0,1} current media (s)peed
\t\t\t(a)ll igc{0,1,2,3} configuration & routing tables
\t\t\t(w)orking IPv4 currently on igc0
\t\t\t(k)ill WAN-transit IPv4/IPv6 states on igc[13] [4|6|46] [igc1_PD [igc3_PD]] (bare 4-hextet /64 or /56|/64 CIDR; FOR INTERNAL USE ONLY)
\t\t\tshow this (z) help message"
}

case "${1:-nada}" in
    ip4) ip4 ;;
    ip6) ip6 ;;
    ip5) ip5 "$2" ;;
    ipp) i6p "$2" ;;
    ipd) i6l ;;
    ipc) ipi ;;
    ipr) nst ;;
    ipn) ndp -an ;;
    ipg) ipg ;;
    ips) ifs igc0 igc1 ;;
    ipa) ipi; nst ;;
    ipw) i4c ;;
    ipk) ksw "$2" "$3" "$4" ;;
    ipz) ipz ;;
    *) printf 'Usage: rt-pfsense-ip.sh '; ipz ;;
esac
