#!/bin/bash
# Metadata of the built tlania-asterisk .deb packages (port of the EL10 rpm_metadata_test.sh):
# relations, file lists, owners set by the maintainer scripts, the paths other packages rely
# on and the maintainer-script behaviour fixed by D45/D46 (no stop or restart on upgrade).
# Reads only the built packages (dpkg-deb -f, -c, -e, -x); no spec or debian/ parsing.
#
# Usage: TLANIA_DEB_DIR=<dir with the .deb files> tests/deb_metadata_test.sh
#        (or the directory as first argument). Fails, never skips, without packages.
set -uo pipefail
dir=${1:-${TLANIA_DEB_DIR:-}}
[ -n "$dir" ] && [ -d "$dir" ] || { echo "FAIL: TLANIA_DEB_DIR is not set or not a directory"; exit 1; }
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
moddir=/usr/lib/asterisk/modules

deb_of() { ls "$dir"/"$1"_*_"$2".deb 2>/dev/null | head -1; }
main=$(deb_of tlania-asterisk amd64)
[ -n "$main" ] || { echo "FAIL: no tlania-asterisk_*_amd64.deb in $dir"; exit 1; }
version=$(dpkg-deb -f "$main" Version)
echo "tlania-asterisk $version"

declare -A arch=( [tlania-asterisk]=amd64 [tlania-asterisk-dev]=amd64 [tlania-asterisk-odbc]=amd64
    [tlania-asterisk-dahdi]=amd64 [tlania-asterisk-sounds-core-en]=all
    [tlania-asterisk-sounds-core-es]=all [tlania-asterisk-sounds-extra-es]=all [tlania-asterisk-moh]=all )
for p in "${!arch[@]}"; do
    d=$(deb_of "$p" "${arch[$p]}")
    if [ -n "$d" ]; then
        ok "$p built (${arch[$p]})"
        [ "$(dpkg-deb -f "$d" Version)" = "$version" ] && ok "$p version $version" || bad "$p version differs"
        dpkg-deb -c "$d" | awk '{print $2"\t"$6}' | sed 's|\t\./|\t/|; s|/$||' > "$tmp/$p.list"
        cut -f2 "$tmp/$p.list" > "$tmp/$p.paths"
        mkdir -p "$tmp/$p.ctl"; dpkg-deb -e "$d" "$tmp/$p.ctl"
    else
        bad "$p not built"
        : > "$tmp/$p.list"; : > "$tmp/$p.paths"; mkdir -p "$tmp/$p.ctl"
    fi
done
# path list of a package (a file, not a pipe: grep -q would SIGPIPE the writer under pipefail)
paths() { printf '%s' "$tmp/$1.paths"; }
field() { dpkg-deb -f "$(deb_of "$1" "${arch[$1]}")" "$2" 2>/dev/null; }

# relations (D27): replaces any "asterisk" package, never next to one
prov=$(field tlania-asterisk Provides)
grep -qE "(^|, )asterisk \(= $(sed 's/[.+~]/\\&/g' <<<"$version")\)" <<<"$prov" \
    && ok "Provides asterisk (= $version)" || bad "Provides: $prov"
grep -qE '(^|, )asterisk(,|$)' <<<"$(field tlania-asterisk Conflicts)" && ok "Conflicts asterisk" || bad "Conflicts asterisk"
grep -qE '(^|, )asterisk(,|$)' <<<"$(field tlania-asterisk Replaces)" && ok "Replaces asterisk" || bad "Replaces asterisk"
dep=$(field tlania-asterisk Depends)
grep -q 'systemd-sysusers' <<<"$dep" && ok "Depends on a sysusers implementation" || bad "Depends lacks sysusers: $dep"
for p in tlania-asterisk-dev tlania-asterisk-odbc tlania-asterisk-dahdi; do
    grep -qF "tlania-asterisk (= $version)" <<<"$(field "$p" Depends)" \
        && ok "$p Depends tlania-asterisk (= $version)" || bad "$p Depends: $(field "$p" Depends)"
done
for p in tlania-asterisk-sounds-core-en tlania-asterisk-sounds-core-es tlania-asterisk-sounds-extra-es tlania-asterisk-moh; do
    grep -qE '(^|, )tlania-asterisk( |,|$)' <<<"$(field "$p" Depends)" \
        && ok "$p Depends tlania-asterisk" || bad "$p Depends: $(field "$p" Depends)"
done
for r in tlania-asterisk-sounds-core-en tlania-asterisk-sounds-core-es; do
    grep -qE "(^|, )$r(,|$)" <<<"$(field tlania-asterisk Recommends)" \
        && ok "Recommends $r" || bad "Recommends lacks $r"
done
grep -qiE '(^|, )(issabel|elastix)' <<<"$(for p in "${!arch[@]}"; do for f in Provides Replaces Breaks Conflicts; do field "$p" "$f"; done; done)" \
    && bad "a relation names issabel-*/elastix-* (R3)" || ok "no issabel/elastix relations (R3)"

# paths (D27, S-AST): one module directory, no EL or multiarch library path
for p in /usr/sbin/asterisk /usr/sbin/rasterisk $moddir/chan_pjsip.so $moddir/res_pjsip.so \
         $moddir/app_confbridge.so $moddir/app_mixmonitor.so $moddir/res_fax_spandsp.so \
         /usr/lib/libasteriskpj.so.2 /usr/lib/libasteriskssl.so.1 \
         /usr/lib/systemd/system/asterisk.service /usr/lib/sysusers.d/tlania-asterisk.conf \
         /usr/lib/tmpfiles.d/tlania-asterisk.conf /etc/logrotate.d/asterisk \
         /etc/asterisk/asterisk.conf /etc/asterisk/modules.conf /etc/asterisk/logger.conf \
         /var/lib/asterisk /var/spool/asterisk /var/log/asterisk /var/cache/asterisk \
         /usr/share/doc/tlania-asterisk/samples/pjsip.conf; do
    grep -qxF "$p" "$(paths tlania-asterisk)" && ok "ships $p" || bad "missing $p"
done
all=$(cat "$tmp"/*.paths)
grep -q 'lib64' <<<"$all" && bad "a path contains lib64" || ok "no lib64 path"
grep -q '^/usr/lib/x86_64-linux-gnu/asterisk' <<<"$all" && bad "multiarch module path" || ok "no multiarch module path"
grep -qE '^/(var/)?run(/|$)' <<<"$all" && bad "ships /run or /var/run (tmpfiles.d creates it)" || ok "no /run paths"
grep -qE '^/(usr/local|tftpboot|etc/init\.d)(/|$)' <<<"$all" && bad "path under /usr/local, /tftpboot or /etc/init.d (R9)" \
    || ok "nothing under /usr/local, /tftpboot, /etc/init.d (R9)"
grep -qE '\.(a|la)$' <<<"$all" && bad "static archive or libtool file shipped" || ok "no .a/.la files"
etc=$(grep '^/etc/asterisk/' "$(paths tlania-asterisk)" | sort | xargs)
[ "$etc" = "/etc/asterisk/asterisk.conf /etc/asterisk/logger.conf /etc/asterisk/modules.conf" ] \
    && ok "/etc/asterisk holds only the startup configs" || bad "/etc/asterisk content: $etc"
[ "$(sort "$tmp/tlania-asterisk.ctl/conffiles" 2>/dev/null | xargs)" = \
  "/etc/asterisk/asterisk.conf /etc/asterisk/logger.conf /etc/asterisk/modules.conf /etc/logrotate.d/asterisk" ] \
    && ok "conffiles = the three startup configs + logrotate" || bad "conffiles: $(xargs < "$tmp/tlania-asterisk.ctl/conffiles")"
grep -qxF /var/spool/asterisk/voicemail/default && bad "ships the demo mailbox" "$(paths tlania-asterisk)" || ok "no demo mailbox"
# owners in the archive are root (Rules-Requires-Root: no, R7); asterisk ownership comes from postinst
grep -qv '^root/root' "$tmp/tlania-asterisk.list" && bad "non-root owner recorded in the archive" || ok "archive owners all root/root (R7)"

# module split: core = main package; ODBC and DAHDI modules in their own packages, nowhere else
odbc="cdr_adaptive_odbc.so cdr_odbc.so cel_odbc.so func_odbc.so res_config_odbc.so res_odbc.so res_odbc_transaction.so"
dahdi="app_flash.so chan_dahdi.so codec_dahdi.so res_timing_dahdi.so"
mods() { sed -n "s|^$moddir/\([^/]*\.so\)$|\1|p" "$(paths "$1")" | sort; }
[ "$(mods tlania-asterisk-odbc | xargs)" = "$odbc" ] && ok "-odbc ships exactly the ODBC modules" || bad "-odbc modules: $(mods tlania-asterisk-odbc | xargs)"
[ "$(mods tlania-asterisk-dahdi | xargs)" = "$dahdi" ] && ok "-dahdi ships exactly the DAHDI modules" || bad "-dahdi modules: $(mods tlania-asterisk-dahdi | xargs)"
dup=0
core=$(mods tlania-asterisk)
for m in $odbc $dahdi; do grep -qxF "$m" <<<"$core" && { bad "main package ships $m"; dup=1; }; done
[ $dup = 0 ] && ok "main package ships no ODBC/DAHDI module"
n=$(mods tlania-asterisk | wc -l)
[ "$n" -gt 250 ] && ok "main package ships $n modules" || bad "main package ships only $n modules"

# -dev: headers, link names, and the build options prove BUILD_NATIVE was off (S-AST)
for p in /usr/include/asterisk.h /usr/include/asterisk/buildopts.h /usr/lib/libasteriskpj.so /usr/lib/libasteriskssl.so; do
    grep -qxF "$p" "$(paths tlania-asterisk-dev)" && ok "-dev ships $p" || bad "-dev lacks $p"
done
dev=$(deb_of tlania-asterisk-dev amd64)
if [ -n "$dev" ]; then
    dpkg-deb -x "$dev" "$tmp/dev"
    opts=$(grep '^#define AST_BUILDOPTS ' "$tmp/dev/usr/include/asterisk/buildopts.h" 2>/dev/null)
    [ -n "$opts" ] && ! grep -q BUILD_NATIVE <<<"$opts" && ok "built without BUILD_NATIVE ($opts)" \
        || bad "buildopts: ${opts:-missing}"
fi

# sounds and music on hold
grep -qxF /var/lib/asterisk/sounds/en/hello-world.gsm "$(paths tlania-asterisk-sounds-core-en)" && ok "sounds-core-en ships en/hello-world.gsm" || bad "sounds-core-en content"
# Spanish: the voice of Tania (APBX 1.0.0, T15.7), core and extra, four formats each
for x in gsm ulaw alaw g722; do
    for f in vm-intro hello-world digits/1 vm-login; do
        grep -qxF "/var/lib/asterisk/sounds/es/$f.$x" "$(paths tlania-asterisk-sounds-core-es)" \
            && ok "sounds-core-es ships es/$f.$x" || bad "sounds-core-es lacks es/$f.$x"
    done
    for f in 1-yes-2-no ha/alarm; do
        grep -qxF "/var/lib/asterisk/sounds/es/$f.$x" "$(paths tlania-asterisk-sounds-extra-es)" \
            && ok "sounds-extra-es ships es/$f.$x" || bad "sounds-extra-es lacks es/$f.$x"
    done
done
# whole sets: 598 core and 1344 extra prompts in GSM (tones and silences have no other format)
n=$(grep -c '^/var/lib/asterisk/sounds/es/.*\.gsm$' "$(paths tlania-asterisk-sounds-core-es)")
[ "$n" = 598 ] && ok "sounds-core-es: 598 GSM prompts" || bad "sounds-core-es: $n GSM prompts"
n=$(grep -c '^/var/lib/asterisk/sounds/es/.*\.gsm$' "$(paths tlania-asterisk-sounds-extra-es)")
[ "$n" = 1344 ] && ok "sounds-extra-es: 1344 GSM prompts" || bad "sounds-extra-es: $n GSM prompts"
grep -qE '\.(wav|sln16)$' <<<"$(cat "$(paths tlania-asterisk-sounds-core-es)" "$(paths tlania-asterisk-sounds-extra-es)")" \
    && bad "Spanish sets ship wav or sln16 (left out)" || ok "Spanish sets ship no wav/sln16"
grep -q 'asterisk-core-es-1\.6' "$(paths tlania-asterisk-sounds-core-es)" \
    && bad "sounds-core-es still ships the upstream 1.6.1 set" || ok "no upstream 1.6.1 Spanish files left"
comm -12 <(grep -v '/$' "$(paths tlania-asterisk-sounds-core-es)" | grep sounds/es/ | sort) \
    <(grep sounds/es/ "$(paths tlania-asterisk-sounds-extra-es)" | sort) | grep -q . \
    && bad "core-es and extra-es share files" || ok "core-es and extra-es share no file"
desc=$(field tlania-asterisk-sounds-core-es Description; field tlania-asterisk-sounds-extra-es Description)
[ "$(grep -c 'voice of Tania' <<<"$desc")" -ge 2 ] && ok "descriptions name the voice of Tania" || bad "descriptions: $desc"
provides() { field "$1" Provides | tr -d ' ' | tr ',' '\n'; }
for v in asterisk-core-sounds-es asterisk-core-sounds-es-gsm asterisk-core-sounds-es-g722 asterisk-sounds-core-es-gsm; do
    provides tlania-asterisk-sounds-core-es | grep -qx "$v" && ok "sounds-core-es Provides $v" || bad "sounds-core-es lacks Provides $v"
done
for v in asterisk-extra-sounds-es asterisk-extra-sounds-es-gsm asterisk-extra-sounds-es-g722; do
    provides tlania-asterisk-sounds-extra-es | grep -qx "$v" && ok "sounds-extra-es Provides $v" || bad "sounds-extra-es lacks Provides $v"
done
grep -qE '(^|, )tlania-asterisk-sounds-extra-es(,|$)' <<<"$(field tlania-asterisk-sounds-core-es Recommends)" \
    && ok "sounds-core-es Recommends sounds-extra-es" || bad "sounds-core-es Recommends: $(field tlania-asterisk-sounds-core-es Recommends)"
for f in Breaks Replaces; do
    grep -qF 'tlania-asterisk-sounds-core-es (<< 24.0.0-6~)' <<<"$(field tlania-asterisk-sounds-extra-es $f)" \
        && ok "sounds-extra-es $f the pre-Tania sounds-core-es" || bad "sounds-extra-es $f: $(field tlania-asterisk-sounds-extra-es $f)"
done
# default language: asterisk.conf (conffile) sets Spanish
if [ -n "$main" ]; then
    dpkg-deb --fsys-tarfile "$main" | tar -xO ./etc/asterisk/asterisk.conf > "$tmp/asterisk.conf"
    grep -qE '^defaultlanguage = es( |$)' "$tmp/asterisk.conf" && ok "asterisk.conf: defaultlanguage = es" \
        || bad "asterisk.conf default language: $(grep -i defaultlanguage "$tmp/asterisk.conf")"
fi
grep -qE '^/var/lib/asterisk/moh/[^/]+\.wav$' "$(paths tlania-asterisk-moh)" && ok "moh ships WAV files" || bad "moh content"

# maintainer scripts: POSIX sh, set -e, every case handled (R4); D46: no stop/restart on upgrade
ctl=$tmp/tlania-asterisk.ctl
for s in preinst postinst prerm postrm; do
    [ -f "$ctl/$s" ] || continue
    sh -n "$ctl/$s" && ok "$s parses" || bad "$s has a syntax error"
    head -1 "$ctl/$s" | grep -qx '#!/bin/sh' && ok "$s is #!/bin/sh" || bad "$s interpreter"
    grep -qx 'set -e' "$ctl/$s" && ok "$s set -e" || bad "$s lacks set -e"
done
grep -q 'systemd-sysusers' "$ctl/postinst" && ok "postinst creates the asterisk user" || bad "postinst lacks systemd-sysusers"
# the user must exist before the first chown/statoverride
u=$(grep -n '^[[:space:]]*systemd-sysusers ' "$ctl/postinst" | head -1 | cut -d: -f1)
s=$(grep -n 'dpkg-statoverride --update' "$ctl/postinst" | head -1 | cut -d: -f1)
[ -n "$u" ] && [ -n "$s" ] && [ "$u" -lt "$s" ] && ok "user created before ownership is set" || bad "user/ownership order (sysusers line ${u:-none}, statoverride line ${s:-none})"
grep -qE '(restart|try-restart|reload-or-restart)( |.*)asterisk\.service' "$ctl/postinst" \
    && bad "postinst restarts asterisk (D46)" || ok "postinst never restarts asterisk (D46)"
if grep -q 'deb-systemd-invoke stop' "$ctl/prerm"; then
    grep -q '"$1" = remove' <<<"$(grep -B3 'deb-systemd-invoke stop' "$ctl/prerm")" \
        && ok "prerm stops asterisk only on remove (D46)" || bad "prerm stops asterisk on upgrade (D46)"
else
    bad "prerm never stops asterisk"
fi
grep -q 'restart-pending' "$ctl/postinst" && ok "postinst leaves the restart-pending flag (D46)" || bad "no restart-pending flag"
grep -q 'deb-systemd-invoke start' "$ctl/postinst" && ok "postinst starts asterisk on install" || bad "postinst never starts asterisk"
# statoverride list: postinst adds, postrm (purge) removes the same paths; all shipped
in_post=$(sed -n 's|^0[0-7][0-7][0-7] \(/.*\)$|\1|p' "$ctl/postinst" | sort)
in_rm=$(sed -n '/<<.LIST./,/^LIST$/{/^\//p}' "$ctl/postrm" | sort)
[ -n "$in_post" ] && [ "$in_post" = "$in_rm" ] && ok "postinst and postrm statoverride lists match ($(wc -l <<<"$in_post") paths)" \
    || bad "statoverride lists differ: $(diff <(echo "$in_post") <(echo "$in_rm") | xargs)"
notshipped=$(comm -23 <(echo "$in_post") <(sort "$(paths tlania-asterisk)") | xargs)
[ -z "$notshipped" ] && ok "every statoverride path is shipped by tlania-asterisk" || bad "statoverride paths not shipped: $notshipped"
grep -qE 'rm -rf? .*/var/(spool|lib|log)/asterisk' "$ctl/postrm" \
    && bad "postrm deletes spool/lib/log data" || ok "postrm never deletes /var/{spool,lib,log}/asterisk"

echo "deb_metadata_test: pass=$pass fail=$fail"
[ $fail = 0 ]
