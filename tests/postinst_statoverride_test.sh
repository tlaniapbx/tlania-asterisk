#!/bin/bash
# /etc/asterisk holds the AMI secret (manager.conf), the database credentials
# (res_odbc_additional.conf, res_mysql.conf, cbmysql.conf) and the PJSIP passwords: no other
# local user (www-data, nobody) may read it. postinst configure gives it 0770 asterisk:asterisk
# and the three shipped startup configs 0660 through dpkg-statoverride. On an upgrade from a
# build that set the earlier defaults (0775 and 0664) those overrides are replaced; an override
# the administrator set is kept. Runs debian/tlania-asterisk.postinst against stub
# dpkg-statoverride and systemd-sysusers (nothing on the host changes). Any user.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
pi=$here/../debian/tlania-asterisk.postinst
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
# stub dpkg-statoverride: the database is $SO ("<user> <group> <mode> <path>", mode printed
# without the leading 0 as dpkg does); --update is recorded in $SO.updates
cat > "$tmp/bin/dpkg-statoverride" <<'EOF'
#!/bin/bash
case $1 in
    --list) grep -E "^[^ ]+ [^ ]+ [0-7]+ $2\$" "$SO" 2>/dev/null ;;
    --remove) grep -vE "^[^ ]+ [^ ]+ [0-7]+ $2\$" "$SO" > "$SO.tmp"; mv "$SO.tmp" "$SO" ;;
    --update) shift; [ "$1" = --add ] || exit 2
        grep -qE "^[^ ]+ [^ ]+ [0-7]+ $5\$" "$SO" 2>/dev/null && { echo "already exists" >&2; exit 2; }
        echo "$2 $3 $((8#$4)) $5" | awk '{ printf "%s %s %o %s\n", $1, $2, $3, $4 }' >> "$SO"
        echo "$5" >> "$SO.updates" ;;
    *) exit 2 ;;
esac
EOF
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/systemd-sysusers"
chmod +x "$tmp/bin/dpkg-statoverride" "$tmp/bin/systemd-sysusers"
run() { # <$2 of postinst configure>
    rm -f "$SO.updates"
    PATH="$tmp/bin:$PATH" sh "$pi" configure "$1" > "$tmp/out" 2>&1
}
mode_of() { awk -v p="$1" '$4 == p { print $1, $2, $3 }' "$SO"; }
export SO=$tmp/so

# fresh install
: > "$SO"
run "" && ok "postinst configure (install) exits 0" || bad "postinst configure: $(cat "$tmp/out")"
[ "$(mode_of /etc/asterisk)" = "asterisk asterisk 770" ] && ok "install: /etc/asterisk asterisk:asterisk 0770 (no access for other users)" \
    || bad "install: /etc/asterisk override '$(mode_of /etc/asterisk)'"
for f in asterisk.conf logger.conf modules.conf; do
    [ "$(mode_of /etc/asterisk/$f)" = "asterisk asterisk 660" ] && ok "install: /etc/asterisk/$f 0660" \
        || bad "install: /etc/asterisk/$f override '$(mode_of /etc/asterisk/$f)'"
done
[ "$(mode_of /var/spool/asterisk)" = "asterisk asterisk 775" ] && ok "install: the other directories keep their modes (/var/spool/asterisk 0775)" \
    || bad "/var/spool/asterisk '$(mode_of /var/spool/asterisk)'"
o=$(awk '$4 ~ "^/etc/asterisk" && $3 % 10 != 0' "$SO")
[ -z "$o" ] && ok "install: nothing under /etc/asterisk has bits for other users" || bad "other bits: $o"

# upgrade from a build with the earlier defaults (0775 / 0664): replaced
printf '%s\n' 'asterisk asterisk 775 /etc/asterisk' 'asterisk asterisk 664 /etc/asterisk/asterisk.conf' \
    'asterisk asterisk 664 /etc/asterisk/logger.conf' 'asterisk asterisk 664 /etc/asterisk/modules.conf' \
    'asterisk asterisk 775 /var/spool/asterisk' > "$SO"
run 24.0.0-4 && ok "postinst configure (upgrade from 24.0.0-4) exits 0" || bad "upgrade: $(cat "$tmp/out")"
[ "$(mode_of /etc/asterisk)" = "asterisk asterisk 770" ] && ok "upgrade: the earlier 0775 default of /etc/asterisk becomes 0770" \
    || bad "upgrade: /etc/asterisk '$(mode_of /etc/asterisk)'"
[ "$(mode_of /etc/asterisk/modules.conf)" = "asterisk asterisk 660" ] && ok "upgrade: the earlier 0664 default of the startup configs becomes 0660" \
    || bad "upgrade: modules.conf '$(mode_of /etc/asterisk/modules.conf)'"
[ "$(grep -c ' /etc/asterisk$' "$SO")" = 1 ] && ok "upgrade: one override per path" || bad "duplicates: $(grep ' /etc/asterisk$' "$SO")"
grep -qx /var/spool/asterisk "$SO.updates" 2>/dev/null && bad "upgrade: an existing override outside /etc/asterisk was rewritten" \
    || ok "upgrade: existing overrides of other paths untouched"

# an override the administrator chose is kept
printf '%s\n' 'root asterisk 750 /etc/asterisk' 'asterisk asterisk 640 /etc/asterisk/modules.conf' > "$SO"
run 24.0.0-4
[ "$(mode_of /etc/asterisk)" = "root asterisk 750" ] && [ "$(mode_of /etc/asterisk/modules.conf)" = "asterisk asterisk 640" ] \
    && ok "upgrade: overrides set by the administrator are kept" \
    || bad "administrator overrides changed: '$(mode_of /etc/asterisk)' '$(mode_of /etc/asterisk/modules.conf)'"

# the purge list of postrm still names every path (tests/deb_metadata_test.sh compares the lists)
in_post=$(sed -n 's|^0[0-7][0-7][0-7] \(/.*\)$|\1|p' "$pi" | sort)
in_rm=$(sed -n '/<<.LIST./,/^LIST$/{/^\//p}' "$here/../debian/tlania-asterisk.postrm" | sort)
[ "$in_post" = "$in_rm" ] && ok "postinst and postrm statoverride lists match" || bad "lists differ"

echo "postinst_statoverride_test: pass=$pass fail=$fail"
[ "$fail" = 0 ]
