#!/bin/bash
# Metadata of the built tlania-asterisk RPM: provides/conflicts, the user created in %pre
# (before the files are unpacked, so their asterisk ownership applies), file owners and the
# paths other packages rely on.
# Usage: rpm_metadata_test.sh [path/to/tlania-asterisk-24*.x86_64.rpm]
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
rpm=${1:-$(ls "$here"/../ci-out/tlania-asterisk-24*.x86_64.rpm 2>/dev/null | head -1)}
[ -n "$rpm" ] && [ -f "$rpm" ] || { echo "FAIL: no RPM given and none in ci-out/"; exit 1; }
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
q() { rpm -qp "$@" "$rpm" 2>/dev/null; }

q --provides | grep -qx 'asterisk = 24.0.0-.*' && ok "Provides asterisk = 24.0.0" || bad "Provides asterisk"
q --conflicts | grep -qx 'asterisk' && ok "Conflicts asterisk" || bad "Conflicts asterisk"
pre=$(q --qf '%{PREIN}')
grep -q "useradd -r -u '990'" <<<"$pre" && ok "%pre creates asterisk with uid 990" \
    || bad "%pre does not create the asterisk user"
post=$(q --qf '%{POSTIN}')
grep -q 'restorecon -R /etc/asterisk' <<<"$post" && ok "%post restorecon" || bad "%post restorecon"
for s in pre post preun postun; do
    body=$(q --qf "%{$(echo "${s}in" | sed 's/preunin/PREUN/;s/postunin/POSTUN/;s/prein/PREIN/;s/postin/POSTIN/')}")
    sh -n 2>/dev/null <<<"$body" && ok "%$s parses" || bad "%$s has a shell syntax error"
done
trig=$(q --triggers | sed -n '2,$p')
sh -n 2>/dev/null <<<"$trig" && ok "trigger parses" || bad "trigger has a shell syntax error"
files=$(q --qf '[%{FILEUSERNAME}:%{FILEGROUPNAME} %{FILEMODES:perms} %{FILENAMES}\n]')
for p in /etc/asterisk /var/lib/asterisk /var/spool/asterisk /var/log/asterisk /usr/lib64/asterisk \
         /usr/lib64/asterisk/modules/chan_pjsip.so /etc/asterisk/asterisk.conf; do
    grep -q "^asterisk:asterisk [^ ]* $p\$" <<<"$files" && ok "$p owned by asterisk" \
        || bad "$p not owned by asterisk"
done
grep -q '^root:root -rw-r--r-- /etc/logrotate.d/asterisk$' <<<"$files" \
    && ok "logrotate file root 0644" || bad "logrotate file owner/mode"
# %config without noreplace: over an old unowned copy (source install) rpm keeps it as
# .rpmorig and installs the fixed file; with noreplace the old, failing one stayed in place
flags=$(rpm -qp --qf '[%{FILEFLAGS:fflags} %{FILENAMES}\n]' "$rpm" 2>/dev/null | awk '$2=="/etc/logrotate.d/asterisk"{print $1}')
[ "$flags" = c ] && ok "logrotate file is %config (replaced over an old copy)" || bad "logrotate file flags '$flags' (want c, not cn)"
for p in /usr/sbin/asterisk /usr/lib/systemd/system/asterisk.service /usr/lib/sysusers.d/asterisk.conf \
         /usr/lib/tmpfiles.d/asterisk.conf; do
    grep -q " $p\$" <<<"$files" && ok "ships $p" || bad "missing $p"
done
etc=$(printf '%s\n' "$files" | awk '$3 ~ "^/etc/asterisk/" {print $3}' | sort | xargs)
[ "$etc" = "/etc/asterisk/asterisk.conf /etc/asterisk/logger.conf /etc/asterisk/modules.conf" ] \
    && ok "/etc/asterisk holds only the startup configs" || bad "/etc/asterisk content: $etc"
grep -q ' /var/run/' <<<"$files" && bad "ships /var/run (a symlink to /run)" || ok "no /var/run paths"
# sounds/moh files are owned by asterisk: the main package (its %pre creates the user)
# must be installed before them, i.e. Requires(pre), not a plain Requires
for sub in sounds-core-en sounds-core-es moh; do
    srpm=$(ls "$(dirname "$rpm")"/tlania-asterisk-$sub-*.noarch.rpm 2>/dev/null | head -1)
    [ -n "$srpm" ] || { bad "no $sub RPM next to $rpm"; continue; }
    rpm -qp --qf '[%{REQUIREFLAGS:deptype} %{REQUIRENAME}\n]' "$srpm" 2>/dev/null | grep -qx 'pre tlania-asterisk' \
        && ok "$sub: Requires(pre) tlania-asterisk" || bad "$sub: tlania-asterisk is not Requires(pre)"
    rpm -qp --qf '[%{REQUIREFLAGS:deptype} %{REQUIRENAME}\n]' "$srpm" 2>/dev/null | grep -qx 'manual tlania-asterisk' \
        && ok "$sub: runtime Requires tlania-asterisk" || bad "$sub: runtime Requires tlania-asterisk missing"
done
echo "rpm_metadata_test: pass=$pass fail=$fail"
[ $fail = 0 ]
