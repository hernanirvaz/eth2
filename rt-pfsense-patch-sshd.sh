#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# OpenSSH Post-Quantum KEX Enabler
# Triggers:
#   - shellcmd /root/rt-pfsense-patch-sshd.sh
#   - Services Cron: 17 * * * * root /root/rt-pfsense-patch-sshd.sh
# Note: The OpenSSH binary compiled within this version of pfSense base userland
#       does not support mlkem768x25519-sha256; validates via ssh -Q kex, sshd -t & sshd -T.

DNL='/dev/null'
SRC='/etc/sshd'
CFG='/etc/ssh/sshd_config'
BKP='/root/sshd.org'
NET='sntrup761x25519-sha512@openssh.com'
PAT='^[[:blank:]]*\$sshconf.*KexAlgorithms'
LCK='/var/run/patch-sshd.lck'
RST=''
[ -f "$SRC" ] || exit 0
if [ -z "$PSL" ]; then export PSL=1;exec lockf -s -k -t 30 "$LCK" "$0" "$@";fi

atw() { local d="$1" t="${1}.$$";cp -pf "$2" "$t" > $DNL 2>&1 && mv -f "$t" "$d" > $DNL 2>&1 || { rm -f "$t" > $DNL 2>&1;return 1; }; }
sss() { pfSsh.php playback svc restart sshd > $DNL 2>&1; }

grep -qE "${PAT}.*[[:blank:],](sntrup761x25519-sha512(@openssh\.com)?|mlkem768x25519-sha256)([^[:alnum:]@.-]|$)" "$SRC" && exit 0
ssh -Q kex 2>$DNL | grep -qx "$NET" || exit 1
grep -qE "${PAT}[[:blank:]]+" "$SRC" || exit 0
php -l "$SRC" > $DNL 2>&1 || exit 1
atw "$BKP" "$SRC" || exit 1

RST=0
if sed -i '' -E "/${PAT}/s/(KexAlgorithms[[:blank:]]+)/\1${NET},/" "$SRC" \
  && grep -qE "${PAT}[[:blank:]]+${NET%.*}\.${NET##*.}," "$SRC" \
  && php -l "$SRC" > $DNL 2>&1 \
  && { RST=1;sss; } \
  && grep -Fq "$NET" "$CFG" \
  && sshd -t > $DNL 2>&1 \
  && sshd -T -C user=root,host=localhost,addr=127.0.0.1 2>$DNL \
    | grep -qiE "^kexalgorithms[[:blank:]]+${NET%.*}\.${NET##*.}(,|$)"
then
    exit 0
fi
atw "$SRC" "$BKP" || cp -pf "$BKP" "$SRC" > $DNL 2>&1
[ "$RST" -eq 1 ] && sss;exit 1
