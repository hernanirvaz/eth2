#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# Auxiliary script to obtain pfSense network information
# netstat -rn formats default routes with numeric CIDR notation

DNL='/dev/null'
WAN="igc0"
LAN="igc1"
WIP='82.155.244.204'
PD6="/root/rt-pfsense-pd.$WAN"
lgl() { printf '%s\n' "$1".[0-9]* 2>$DNL | awk -F. '/\.[0-9]+$/{print $NF "\t" $0}' 2>$DNL | sort -rn | cut -f2-; [ -f "$1" ] && printf '%s\n' "$1"; }
LOG="$DNL $(lgl /var/log/dhcpd.log)"
SYL="$DNL $(lgl /var/log/system.log)"
F56='func n56(s,r,i,h){if(s!~/:/)return"";gsub(/^[ \t]+|[ \t]+$/,"",s);sub("[/%].*","",s);s=tolower(s);for(i=gsub(/:/,":",s);i++<8;)sub(/::/,":0::",s);sub(/::/,":",s);split(s,h,":");for(i=8;i;sub(/^$/,0,h[i--]))sub(/^0+/,"",h[i]);if(r=="56")h[4]=(i=length(h[4]))<3?0:substr(h[4],1,i>3?2:1)"00";i=r=="5..8"?5:1;return h[i]":"h[i+1]":"h[i+2]":"h[i+3]}'
AWL='/dhcp6c.*(cre|upd)ate +a +prefix +/{sub(/.*(cre|upd)ate +a +prefix +/,"");if(p=n56($1,56))c=/vltime=0+([^0-9]|$)/?p==c?"":c:p!="0:0:0:0"?p:c}END{print c}'
AWI='s=n56($0,r){print s}'
P56='BEGIN{p=tolower(p);for(i=1;c=substr(p,++j,1);d>1?v[i]=v[i]*16+d-2:i++)if(!(d=index(":0123456789abcdef",c)))exit;if(i!=4||int(v[1]/8192)!=1)exit;for(k=4;k<57;o[j]=v[j]){j=int((k+15)/16);m=2^(16*j-k);q=int(v[j]/m);o[j]=(q-q%2*2+1)*m;s=sprintf("%x:%x:%x:%x",o[1],o[2],o[3],o[4]);sub(/(:0)+$/,"",s);print s"::/"k++}}'
I4L='BEGIN{for(k=ARGC;--k>1;){f=ARGV[k];while((getline<f)>0)if(match($0,/bound +to +[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/))i=substr($0,RSTART,RLENGTH);close(f);if(i!=""){sub(/.* /,"",i);break}}if(i==""){while((getline<l)>0)if($1=="fixed-address")i=$2;close(l);sub(/;.*/,"",i)}if(i=="")i=w;print i;exit}'

n6p() { awk -v r="${1:-1..4}" "$F56$AWI" 2>$DNL; }
ifo() { ifconfig $1 2>$DNL | sed -E 's/^[[:blank:]]+/  * /;s/^i/* i/' 2>$DNL; }
nst() { netstat -rn 2>$DNL | sed -E 's%^[[:blank:]]*([^ ]+) +([^ ]+) +([^ ]+) +([^ ]+).*$%| \1 | \2 | \3 | \4 |%' 2>$DNL; }
i4c() { ifconfig $WAN inet 2>$DNL | awk '$1=="inet"&&$2!="0.0.0.0"{print$2;exit}' 2>$DNL; }
i4l() { awk -v l="/var/db/dhclient.leases.$WAN" -v w="$WIP" "$I4L" $LOG 2>$DNL; }
i6c() { ifconfig "${1:-$LAN}" inet6 2>$DNL | awk '$1=="inet6"&&$2!~/^fe80:/{print$2;exit}' 2>$DNL; }
i6e() { ifconfig "${1:-$LAN}" inet6 2>$DNL | awk '$1=="inet6"&&$2~/^fe80:/{print$2;exit}'  2>$DNL | n6p 5..8; }
i6l() {
    local c p t
    [ -f "$PD6" ] && read -r c < "$PD6" 2>$DNL
    p=$(awk -v c="$c" "$F56$AWL" $LOG 2>$DNL)
    if [ "$p" != "$c" ]; then
        if [ -n "$p" ]; then t="${PD6}.$$"; printf '%s\n' "$p" > "$t" 2>$DNL && mv -f "$t" "$PD6" 2>$DNL
        else rm -f "$PD6" 2>$DNL
        fi
    fi
    [ -n "$p" ] && echo "$p"
    return 0
}
ip4() { local i;i=$(i4c);if [ -n "$i" ];then echo $i;else i4l;fi; }
ip6() { local p e;p=$(i6l);e=$(i6e);[ -n "$p" ] && [ -n "$e" ] && echo "${p}:${e}" || i6c; }
i6p() { i6c "$1" | n6p; }
ip5() { case "$1" in *:*) echo "$1" | n6p 56 ;; *) i6c "${1:-$LAN}" | n6p 56 ;; esac; }
ipg() {
    local n a b c d e f g
    e='\033[0;32m'
    f='\033[1;5;31m'
    g='\033[0m'
    n=$(netstat -rn 2>$DNL)
    a=$(echo "$n" | awk -v w="$WAN" '$1~/^(default|0\.0\.0\.0(\/0)?)$/&&$3~/G/&&$2!~/:/&&$(NF-($NF~/^[0-9]+$/))==w{print$2;exit}'      2>$DNL)
    b=$(echo "$n" | awk -v w="$WAN" '$1~/^(default|::\/0)$/&&$3~/G/&&$2~/:/&&$(NF-($NF~/^[0-9]+$/))==w{sub(/%.*/,"",$2);print$2;exit}' 2>$DNL) 
    c=$(grep -hiE "New +Routers +\($WAN\):" $LOG 2>$DNL | tail -1 | awk '{print $NF}' 2>$DNL)
    [ -z "$c" ] && [ -f "/var/db/dhclient.leases.$WAN" ] && c=$(awk '$1=="lease"{i=""}$1=="option"&&$2=="routers"{i=$3}END{sub(/[,;].*/,"",i);if(i)print i}' "/var/db/dhclient.leases.$WAN" 2>$DNL)
    d=$(sed -En "s%.*Received RA specifying route ([^[:space:]]+) for interface .*\($WAN\).*%\1%p" $SYL 2>$DNL | tail -1);d=${d%%\%*}
    [ -z "$d" ] && d=$(ndp -r 2>$DNL | awk -v w="$WAN" '$2=="if="w","{sub(/%.*/,"",$1);print$1;exit}' 2>$DNL)
    [ -z "$d" ] && [ -f "/tmp/${WAN}_routerv6" ] && read -r d < "/tmp/${WAN}_routerv6" 2>$DNL && d=${d%%\%*}
    printf 'Gateways netstat\tIPv4:\t%s\tIPv6:\t%s\nGateways logs/ndp\tLGv4:\t%s\tLGv6:\t%s ' "$a" "$b" "$c" "$d"
    if [ -n "$a" ] && [ "$a" = "$c" ] && [ -n "$b" ] && [ "$b" = "$d" ]; then printf "%bOK%b\n" "$e" "$g"; else printf "%bMismatch found%b\n" "$f" "$g"; fi
    a=$(i4c)
    b=$(i6c)
    c=$(i4l)
    d=$(i6l);d=${d:+$d:$(i6e)}
    printf 'IPs ifconfig\t\tIPv4:\t%s\tIPv6:\t%s\nIPs logs\t\tLGv4:\t%s\tLGv6:\t%s ' "$a" "$b" "$c" "$d"
    if [ -n "$a" ] && [ "$a" = "$c" ] && [ -n "$b" ] && [ "$b" = "$d" ]; then printf "%bOK%b\n" "$e" "$g"; else printf "%bMismatch found%b\n" "$f" "$g"; fi
}
ksw() {
    local m c n i a b p l
    m="${1:-4}"
    case "$m" in *4*)
        for c in 0.0.0.0/2 64.0.0.0/3 96.0.0.0/4 112.0.0.0/5 120.0.0.0/6 \
                 124.0.0.0/7 126.0.0.0/8 128.0.0.0/2 192.0.0.0/9 192.128.0.0/11 \
                 192.160.0.0/13 192.169.0.0/16 192.170.0.0/15 192.172.0.0/14 \
                 192.176.0.0/12 192.192.0.0/10 193.0.0.0/8 194.0.0.0/7 \
                 196.0.0.0/6 200.0.0.0/5 208.0.0.0/4 224.0.0.0/3; do
            for n in "igc1 192.168.8.0/24" "igc3 192.168.7.0/24"; do
                set -- $n
                pfctl -i "$1" -k "$2" -k "$c" > $DNL 2>&1
                pfctl -i "$1" -k "$c" -k "$2" > $DNL 2>&1
            done
        done
    ;; esac
    case "$m" in *6*)
        p=''; l=''
        for i in igc1 igc3; do
            a=$(i6p "$i"); [ -n "$a" ] || continue
            b=$(ip5 "$a"); [ -n "$b" ] || continue
            [ "$b" != "$p" ] && { l=$(awk -v p="$b" "$P56" 2>$DNL); p="$b"; }
            for c in $l; do
                pfctl -i "$i" -k "${a}::/64" -k "$c" > $DNL 2>&1
                pfctl -i "$i" -k "$c" -k "${a}::/64" > $DNL 2>&1
            done
        done
    ;; esac
}
ipi() { ifo igc0;ifo igc1;ifo igc2;ifo igc3; }
ifs() { local i r e v s;e='s%^.+ media: Ethernet autoselect';for i;do r=$(ifconfig "$i" 2>$DNL | tr -s '\n\t' ' ');v=$(echo "$r" | sed -En "$e \(([^)]+)\) status: .+nd6 o.+$%\1%p");s=$(echo "$r" | sed -En "$e.* status: (.+) nd6 o.+$%\1%p");echo -e "PFS $i $s\t\t$v";done; }
ipz() { echo -e "ip{465pdcrngsawk}
\t\t\tshow WAN IP(4) and LAN IP(6)
\t\t\tcanonical (5)6 prefix from [igc{1,3}|<IPv6 address>]
\t\t\t(p)refix Delegation from ifconfig [igc{1,3}]
\t\t\tPrefix (d)elegation from logs
\t\t\tigc{0,1,2,3} (c)onfiguration
\t\t\t(r)outing tables
\t\t\tIPv6 (n)eighbor discovery
\t\t\t(g)ateways & IPs Validation
\t\t\tInterface igc{0,1} current media (s)peed
\t\t\t(a)ll igc{0,1,2,3} configuration & routing tables
\t\t\t(w)orking IPv4 currently on igc0
\t\t\t(k)ill WAN-transit IPv4/IPv6 states on igc[13] [4|6|46] (FOR INTERNAL USE ONLY)"
}

p=${1:-nada}
if   [ "$p" = ip4 ];then ip4
elif [ "$p" = ip6 ];then ip6
elif [ "$p" = ip5 ];then ip5 "$2"
elif [ "$p" = ipp ];then i6p "$2"
elif [ "$p" = ipd ];then i6l
elif [ "$p" = ipc ];then ipi
elif [ "$p" = ipr ];then nst
elif [ "$p" = ipn ];then ndp -an
elif [ "$p" = ipg ];then ipg
elif [ "$p" = ips ];then ifs igc0 igc1
elif [ "$p" = ipa ];then ipi;nst
elif [ "$p" = ipw ];then i4c
elif [ "$p" = ipk ];then ksw "$2"
elif [ "$p" = ipz ];then ipz
else echo -e "Usage: rt-pfsense-ip.sh $(ipz)"
fi
