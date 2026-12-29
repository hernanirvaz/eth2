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
PAT='^[[:blank:]]*\$sshconf.*KexAlgorithms'
LCK='/var/run/patch-sshd.lck'
TMP="${SRC}.$$"
BKT="${BKP}.$$"
RST=0;EXR=0
[ -f "$SRC" ] || exit 0
if [ -z "$PSL" ]; then export PSL=1;exec lockf -s -k -t 30 "$LCK" "$0" "$@";fi

atw() { local d="$1" t="${1}.$$";cp -pf "$2" "$t" > $DNL 2>&1 && mv -f "$t" "$d" > $DNL 2>&1 || { rm -f "$t" > $DNL 2>&1;return 1; }; }
phl() { php -l "$1" > $DNL 2>&1; }
sss() { pfSsh.php playback svc restart sshd > $DNL 2>&1; }
cln() {
    EXR=$?;trap '' INT TERM HUP;rm -f "$TMP" "$BKT" > $DNL 2>&1
    if [ "$EXR" -ne 0 ] && [ "$RST" -eq 1 ]; then
        { atw "$SRC" "$BKP" || cp -pf "$BKP" "$SRC" > $DNL 2>&1; } && sss
    fi
    exit "$EXR"
}
trap cln EXIT
trap 'exit 1' INT TERM HUP

grep -qE "${PAT}[^\"'\\;]*[[:blank:],](${ALG}(${ODE})?|mlkem768x25519-sha256)([^[:alnum:]@.-]|$)" "$SRC" && exit 0
ssh -Q kex 2>$DNL | grep -qx  "$NET" || exit 1
grep -qE "${PAT}[[:blank:]]+" "$SRC" || exit 0
phl "$SRC"                           || exit 1
atw "$BKP" "$SRC"                    || exit 1

if cp -pf "$SRC" "$TMP" > $DNL 2>&1 \
  && sed -i '' -E "/${PAT}/s/(KexAlgorithms[[:blank:]]+)/\1${NET},/" "$TMP" \
  && grep -qE "${PAT}[[:blank:]]+${ESC}," "$TMP" \
  && phl "$TMP" \
  && { RST=1;mv -f "$TMP" "$SRC" > $DNL 2>&1 || { RST=0;false; }; }
then
    if sss \
      && grep -Fq "$NET" "$CFG" \
      && sshd -t > $DNL 2>&1 \
      && sshd -T -C user=root,host=localhost,addr=127.0.0.1 2>$DNL \
        | grep -qiE "^kexalgorithms[[:blank:]]+${ESC}(,|$)"
    then
        RST=0;exit 0
    fi
fi
exit 1
