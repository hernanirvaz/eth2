#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# OpenSSH Post-Quantum KEX Enabler
# Trigger: shellcmd /root/rt-pfsense-patch-sshd.sh
# Note: The OpenSSH binary compiled within this version of pfSense base userland
#       does not support mlkem768x25519-sha256; validates via ssh -Q kex, sshd -t & sshd -T.

DNL='/dev/null'
SRC='/etc/sshd'
CFG='/etc/ssh/sshd_config'
BKP='/root/sshd.org'
NET='sntrup761x25519-sha512@openssh.com'
PAT='^[[:blank:]]*\$sshconf.*KexAlgorithms'

sss() { pfSsh.php playback svc restart sshd > $DNL 2>&1; }

grep -qE "${PAT}.*(${NET%.*}\.${NET##*.}|mlkem768x25519-sha256)" "$SRC" && exit 0
ssh -Q kex 2>$DNL | grep -qx "$NET" || exit 1;grep -qE "${PAT}[[:blank:]]+" "$SRC" || exit 0
cp -pf "$SRC" "$BKP" || exit 1
if sed -i '' -E "/${PAT}/s/(KexAlgorithms[[:blank:]]+)/\1${NET},/" "$SRC" && grep -qE "${PAT}[[:blank:]]+${NET%.*}\.${NET##*.}," "$SRC" && php -l "$SRC" > $DNL 2>&1 && sss && grep -Fq "$NET" "$CFG" && sshd -t > $DNL 2>&1 && sshd -T 2>$DNL | grep -qiE "^kexalgorithms[[:blank:]]+${NET%.*}\.${NET##*.}(,|$)";then exit 0;fi
cp -pf "$BKP" "$SRC" > $DNL 2>&1;sss;exit 1
