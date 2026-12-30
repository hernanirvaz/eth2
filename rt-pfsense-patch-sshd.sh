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
ALG='sntrup761x25519-sha512'
DOM='@openssh.com'
ODE="${DOM%.*}\\.${DOM##*.}"
NET="${ALG}${DOM}"
ESC="${ALG}${ODE}"
PAT='^[[:blank:]]*\$sshconf[^;/#]*KexAlgorithms'
LCK='/var/run/patch-sshd.lck'
TMP="${SRC}.$$"
BKT="${BKP}.$$"
RST=0;EXR=0
[ -f "$SRC" ] || exit 0
if [ -z "$PSL" ]; then export PSL=1;exec lockf -s -k -t 30 "$LCK" "$0" "$@";fi

qet() { "$@" > $DNL 2>&1; }
atw() { local d="$1" t="${1}.$$";qet cp -pf "$2" "$t" && qet mv -f "$t" "$d" || { qet rm -f "$t";return 1; }; }
phl() { qet php -l "$1"; }
sss() { qet pfSsh.php playback svc restart sshd; }
cln() {
    EXR=$?;trap '' INT TERM HUP;qet rm -f "$TMP" "$BKT"
    if [ "$EXR" -ne 0 ] && [ "$RST" -eq 1 ]; then
        { atw "$SRC" "$BKP" || qet cp -pf "$BKP" "$SRC"; } && sss
    fi
    exit "$EXR"
}
trap cln EXIT
trap 'exit 1' INT TERM HUP

qet grep -qE "${PAT}[^\"'\\;]*[[:blank:],](${ALG}(${ODE})?|mlkem768x25519-sha256)([^[:alnum:]@.-]|$)" "$SRC" && exit 0
qet grep -qE "${PAT}[[:blank:]]+" "$SRC" || exit 0
ssh -Q kex 2>$DNL | grep -qx  "$NET" || exit 1
phl "$SRC"                           || exit 1
atw "$BKP" "$SRC"                    || exit 1

if qet cp -pf "$SRC" "$TMP" \
  && qet sed -i '' -E "\%${PAT}%s/(KexAlgorithms[[:blank:]]+)/\1${NET},/" "$TMP" \
  && qet grep -qE "${PAT}[[:blank:]]+${ESC}," "$TMP" \
  && phl "$TMP" \
  && { trap '' INT TERM HUP;qet mv -f "$TMP" "$SRC" && RST=1;trap 'exit 1' INT TERM HUP;[ "$RST" -eq 1 ]; }
then
    if sss \
      && qet grep -Fq "$NET" "$CFG" \
      && qet sshd -t \
      && sshd -T -C user=root,host=localhost,addr=127.0.0.1 2>$DNL \
        | grep -qiE "^kexalgorithms[[:blank:]]+${ESC}(,|$)"
    then
        RST=0;exit 0
    fi
fi
exit 1
