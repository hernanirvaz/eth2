#!/bin/sh
# pfSense v2.8.1-RELEASE (amd64) FreeBSD 15.0-CURRENT@bf06074106cf
# OpenSSH Post-Quantum KEX Enabler
# Trigger: shellcmd /root/rt-pfsense-patch-sshd.sh
# Note: The OpenSSH binary compiled within this version of pfSense base userland
#       does not support mlkem768x25519-sha256; validates via ssh -Q kex & sshd -t.

DNL='/dev/null'
SRC='/etc/sshd'
BKP='/root/sshd.org'
OLD='diffie-hellman-group-exchange-sha256'
NET='sntrup761x25519-sha512@openssh.com'
NEW="$OLD,$NET"

sss() { pfSsh.php playback svc restart sshd > $DNL 2>&1; }

grep -qE "KexAlgorithms.*($NET|mlkem768x25519-sha256)" "$SRC" && exit 0
ssh -Q kex 2>$DNL | grep -qx "$NET" || exit 1;grep -qE "KexAlgorithms.*$OLD" "$SRC" || exit 0
cp -pf "$SRC" "$BKP" || exit 1;sed -i '' "/KexAlgorithms/s/${OLD}/${NEW}/" "$SRC"
if grep -Fq "$NET" "$SRC" && php -l "$SRC" > $DNL 2>&1 && sss && sshd -t > $DNL 2>&1;then exit 0;fi
cp -pf "$BKP" "$SRC" > $DNL 2>&1;sss;exit 1
