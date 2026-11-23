#!/bin/bash
# Install, upgrade, remove and purge of the tlania-asterisk .deb packages on a booted
# Debian 13 system (systemd as PID 1, root, apt able to reach a Debian mirror): T15.1.
#
#   TLANIA_DEB_DIR=<dir with the .deb files> tests/deb_lifecycle_test.sh
#
# Destructive for the system it runs on (installs, then purges Asterisk): run it only in
# a throwaway container or VM, e.g. one started from tlania/base:deb13. Asserts:
# - apt-get install of the local .deb files resolves every dependency from Debian;
# - the asterisk user (dynamic system id, member of www-data) and the ownership of the
#   Asterisk directories exist before the unit starts; the unit is enabled and active;
#   "core show version" is 24.x; the modules load; no library is missing;
# - an upgrade (same version reinstalled with dpkg -i, the upgrade code path) neither
#   stops nor restarts Asterisk and leaves /run/asterisk/restart-pending (D46), which
#   the next restart removes;
# - FX-74: after tlaniaPBX replaces /etc/asterisk/logger.conf with a symlink into its
#   logfiles module (install_amp), an upgrade leaves no logger.conf.dpkg-new and keeps the
#   symlink; logger.conf is no conffile. With TLANIA_OLD_DEB=<a tlania-asterisk .deb of
#   24.0.0-9 or earlier> the upgrade also runs from that version, where it was a conffile:
#   the stale .dpkg-new goes, the symlink stays and dpkg forgets the conffile; from that
#   version, a shipped, an edited and a missing logger.conf, a failed unpack (a file
#   conflict) that restores it exactly, and the downgrade back;
# - the asterisk user writes /etc/asterisk and /run/asterisk: symlinks it plants at the names
#   the maintainer scripts use (logger.conf.tlania-new, logger.conf.tlania-keep,
#   restart-pending) never make root write, chown or chmod the file they point to;
# - FX-85: a listed statoverride path the asterisk user replaced with a symlink (asterisk.conf
#   with the override 24.0.0-4 left; /var/lib/asterisk/keys after a purge) is skipped with a
#   warning: the root file or directory it points to keeps its owner and mode;
# - remove stops the unit and keeps configuration and data; purge removes the two
#   conffiles and logger.conf, the logrotate file, /var/cache/asterisk, /run/asterisk and
#   the statoverrides, and keeps voicemail, recordings, astdb, logs and user configuration.
set -uo pipefail
dir=${1:-${TLANIA_DEB_DIR:-}}
[ -n "$dir" ] && [ -d "$dir" ] || { echo "FAIL: TLANIA_DEB_DIR is not set or not a directory"; exit 1; }
[ "$(id -u)" = 0 ] || { echo "FAIL: must run as root"; exit 1; }
[ -d /run/systemd/system ] || { echo "FAIL: systemd is not PID 1 here"; exit 1; }
dir=$(cd "$dir" && pwd)
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
export DEBIAN_FRONTEND=noninteractive
deb() { ls "$dir"/"$1"_*_"$2".deb 2>/dev/null | head -1; }
main=$(deb tlania-asterisk amd64)
set_debs="$main $(deb tlania-asterisk-odbc amd64) $(deb tlania-asterisk-sounds-core-en all) $(deb tlania-asterisk-moh all)"
[ -n "$main" ] || { echo "FAIL: no tlania-asterisk .deb in $dir"; exit 1; }
owner() { stat -c '%U:%G %a' "$1" 2>/dev/null; }
wait_booted() {
    for _ in $(seq 1 60); do
        asterisk -rx 'core waitfullybooted' >/dev/null 2>&1 && return 0
        sleep 1
    done
    return 1
}
pid() { systemctl show -p MainPID --value asterisk.service; }

# --- install -------------------------------------------------------------------------
apt-get update -qq >/dev/null 2>&1
# shellcheck disable=SC2086 # word splitting of the file list is intended
if apt-get install -y -q $set_debs > /tmp/t151-install.log 2>&1; then
    ok "apt-get install of the local packages resolves its dependencies"
else
    bad "apt-get install failed: $(tail -5 /tmp/t151-install.log)"; exit 1
fi
getent passwd asterisk >/dev/null && ok "user asterisk exists" || bad "no asterisk user"
uid=$(id -u asterisk 2>/dev/null)
[ -n "$uid" ] && [ "$uid" -lt 1000 ] && ok "asterisk uid $uid is a system id" || bad "asterisk uid '$uid'"
id -nG asterisk | tr ' ' '\n' | grep -qx www-data && ok "asterisk is in www-data" || bad "asterisk not in www-data"
for spec in '/etc/asterisk asterisk:asterisk 770' '/etc/asterisk/asterisk.conf asterisk:asterisk 660' \
    '/etc/asterisk/modules.conf asterisk:asterisk 660' '/etc/asterisk/logger.conf asterisk:asterisk 660' \
    '/var/lib/asterisk asterisk:asterisk 775' '/var/spool/asterisk asterisk:asterisk 775' \
    '/var/spool/asterisk/voicemail asterisk:asterisk 755' '/var/log/asterisk asterisk:asterisk 775' \
    '/var/cache/asterisk asterisk:asterisk 775' '/var/lib/asterisk/moh asterisk:asterisk 775' \
    '/run/asterisk asterisk:asterisk 755' '/usr/lib/asterisk/modules/chan_pjsip.so root:root 644' \
    '/etc/logrotate.d/asterisk root:root 644'; do
    set -- $spec
    [ "$(owner "$1")" = "$2 $3" ] && ok "$1 is $2 $3" || bad "$1 is '$(owner "$1")', want $2 $3"
done
missing=$( (ldd /usr/sbin/asterisk; for f in /usr/lib/asterisk/modules/*.so; do ldd "$f"; done) 2>&1 | grep 'not found' | sort -u)
[ -z "$missing" ] && ok "no missing shared library (asterisk + modules)" || bad "missing libraries: $missing"
systemctl is-enabled --quiet asterisk.service && ok "asterisk.service enabled" || bad "asterisk.service not enabled"
if systemctl is-active --quiet asterisk.service && wait_booted; then
    ok "asterisk.service active and fully booted"
else
    bad "asterisk.service not running: $(journalctl -u asterisk --no-pager | tail -5)"
fi
ver=$(asterisk -rx 'core show version' 2>/dev/null)
grep -qE '^Asterisk 24\.' <<<"$ver" && ok "core show version: $ver" || bad "core show version: '$ver'"
loaded=$(asterisk -rx 'module show' 2>/dev/null | sed -n 's/^\([0-9]\+\) modules loaded$/\1/p')
[ -n "$loaded" ] && [ "$loaded" -ge 300 ] && ok "module show: $loaded modules loaded" || bad "module show: '${loaded:-none}'"
for m in chan_pjsip.so res_pjsip.so app_confbridge.so res_fax_spandsp.so res_odbc.so cdr_adaptive_odbc.so; do
    asterisk -rx "module show like $m" 2>/dev/null | grep -q "^$m " && ok "module $m loaded" || bad "module $m not loaded"
done
# Spanish is the default language (T15.7); the Spanish prompts and their formats are checked by
# tlania-sounds-es-mx tests/deb_upgrade_test.sh (FX-29)
asterisk -rx 'core show settings' 2>/dev/null | grep -qE 'Default language:[[:space:]]+es$' \
    && ok "core show settings: default language es" || bad "default language: $(asterisk -rx 'core show settings' 2>/dev/null | grep -i 'default language')"
[ "$(ps -o user= -p "$(pid)")" = asterisk ] && ok "asterisk runs as user asterisk" || bad "asterisk runs as $(ps -o user= -p "$(pid)")"
# /etc/asterisk holds secrets: another local user can neither list it nor read a file in it
for u in nobody www-data; do
    if runuser -u "$u" -- ls /etc/asterisk >/dev/null 2>&1 || runuser -u "$u" -- cat /etc/asterisk/asterisk.conf >/dev/null 2>&1; then
        bad "user $u reads /etc/asterisk"
    else
        ok "user $u can neither list /etc/asterisk nor read its files"
    fi
done

# --- data a real system has: must survive remove and purge ---------------------------
seed="/var/spool/asterisk/voicemail/default/1000/INBOX/msg0000.txt
/var/spool/asterisk/monitor/2026/11/21/rec-1000-2000.wav
/var/lib/asterisk/sounds/custom/welcome.wav
/var/lib/asterisk/moh/custom/track.wav
/etc/asterisk/extensions_custom.conf
/etc/asterisk/pjsip_custom.conf"
for f in $seed; do install -D -o asterisk -g asterisk -m 0664 /dev/null "$f"; echo seed > "$f"; done
asterisk -rx 'database put tlania t151 1' >/dev/null 2>&1
[ -s /var/lib/asterisk/astdb.sqlite3 ] && ok "astdb.sqlite3 written by Asterisk" || bad "no astdb.sqlite3"
asterisk -rx 'logger rotate' >/dev/null 2>&1

# --- FX-74: logger.conf replaced by the tlaniaPBX symlink, then upgrades ----------------
pbxlog=/var/www/html/admin/modules/logfiles/etc/logger.conf
install -D -m 0644 /etc/asterisk/logger.conf "$pbxlog"
echo '; tlaniaPBX logfiles module' >> "$pbxlog"
pbx_symlink() { # what retrieve_conf does: the regular file to backup/, a symlink in its place
    if [ ! -L /etc/asterisk/logger.conf ]; then
        install -d -o asterisk -g asterisk /etc/asterisk/backup
        mv /etc/asterisk/logger.conf "/etc/asterisk/backup/logger.conf.bk.$(date +%s)"
        ln -s "$pbxlog" /etc/asterisk/logger.conf
        chown -h asterisk:asterisk /etc/asterisk/logger.conf
    fi
}
logger_checks() { # label
    [ ! -e /etc/asterisk/logger.conf.dpkg-new ] && ok "$1: no /etc/asterisk/logger.conf.dpkg-new" \
        || bad "$1: /etc/asterisk/logger.conf.dpkg-new left"
    [ -L /etc/asterisk/logger.conf ] && [ "$(readlink /etc/asterisk/logger.conf)" = "$pbxlog" ] \
        && ok "$1: logger.conf is still the tlaniaPBX symlink" || bad "$1: logger.conf $(ls -l /etc/asterisk/logger.conf 2>&1)"
    dpkg-query -W -f='${Conffiles}\n' tlania-asterisk | grep -q ' /etc/asterisk/logger.conf ' \
        && bad "$1: logger.conf still a conffile of tlania-asterisk" || ok "$1: logger.conf is no conffile"
    ls /etc/asterisk/logger.conf.* 2>/dev/null | grep -q . && bad "$1: leftovers $(ls /etc/asterisk/logger.conf.* | xargs)" \
        || ok "$1: no logger.conf.* leftover in /etc/asterisk"
}
canary=/etc/tlania-canary
canary_set() { printf 'root only\n' > "$canary"; chown root:root "$canary"; chmod 0600 "$canary"; }
canary_check() { # label: the root-only file a planted symlink points to is untouched
    [ "$(owner "$canary")" = "root:root 600" ] && [ "$(cat "$canary")" = "root only" ] \
        && ok "$1: $canary untouched" || bad "$1: $canary is now $(owner "$canary") '$(head -c 40 "$canary")'"
}
as_ast() { runuser -u asterisk -- "$@"; }
noconf() {
    dpkg-query -W -f='${Conffiles}\n' tlania-asterisk | grep -q ' /etc/asterisk/logger.conf ' \
        && bad "$1: logger.conf still a conffile of tlania-asterisk" || ok "$1: logger.conf is no conffile"
}
digest() { if [ -L "$1" ]; then echo "link $(readlink "$1")"; else echo "$(owner "$1") $(sha256sum < "$1")"; fi; }
to_old() { # the downgrade: with --force-confold, dpkg keeps a logger.conf that differs from
    # the conffile of that version and writes the latter as .dpkg-dist (the administrator's)
    dpkg -i --force-confdef --force-confold "$TLANIA_OLD_DEB" > /tmp/t151-old.log 2>&1 \
        && ok "$1: downgrade to $(basename "$TLANIA_OLD_DEB")" || bad "$1: dpkg -i $TLANIA_OLD_DEB: $(tail -3 /tmp/t151-old.log)"
    rm -f /etc/asterisk/logger.conf.dpkg-dist
}
to_new() {
    dpkg -i "$main" > /tmp/t151-new.log 2>&1 && ok "$1: dpkg -i $(basename "$main")" \
        || bad "$1: dpkg -i $(basename "$main"): $(tail -3 /tmp/t151-new.log)"
}
if [ -n "${TLANIA_OLD_DEB:-}" ]; then
    # (a) the shipped file, (b) an edited one: the upgrade keeps it byte for byte
    rm -f /etc/asterisk/logger.conf; to_old "shipped"
    d=$(digest /etc/asterisk/logger.conf); to_new "upgrade from the earlier version, shipped logger.conf"
    [ "$(digest /etc/asterisk/logger.conf)" = "$d" ] && ok "shipped logger.conf kept as it was" \
        || bad "shipped logger.conf changed: $d -> $(digest /etc/asterisk/logger.conf)"
    noconf "shipped"
    to_old "edited"; echo '; edited by the administrator' >> /etc/asterisk/logger.conf
    d=$(digest /etc/asterisk/logger.conf); to_new "upgrade from the earlier version, edited logger.conf"
    [ "$(digest /etc/asterisk/logger.conf)" = "$d" ] && ok "edited logger.conf kept as it was" \
        || bad "edited logger.conf changed: $d -> $(digest /etc/asterisk/logger.conf)"
    noconf "edited"
    # (d) missing: the shipped default, 0660 asterisk:asterisk
    to_old "missing"; rm -f /etc/asterisk/logger.conf; to_new "upgrade from the earlier version, no logger.conf"
    [ -f /etc/asterisk/logger.conf ] && [ ! -L /etc/asterisk/logger.conf ] \
        && cmp -s /etc/asterisk/logger.conf /usr/share/tlania-asterisk/logger.conf \
        && [ "$(owner /etc/asterisk/logger.conf)" = "asterisk:asterisk 660" ] \
        && ok "missing logger.conf: the shipped default, asterisk:asterisk 660" || bad "missing logger.conf: $(ls -l /etc/asterisk/logger.conf 2>&1)"
    noconf "missing"
    # failed unpack: a package owning /usr/share/tlania-asterisk/logger.conf makes dpkg refuse
    # the upgrade; postrm abort-upgrade puts the tlaniaPBX symlink back exactly
    to_old "failed unpack"; pbx_symlink
    c=$(mktemp -d); mkdir -p "$c/DEBIAN" "$c/usr/share/tlania-asterisk"
    printf 'Package: tlania-fx74-conflict\nVersion: 1\nArchitecture: all\nMaintainer: test <test@invalid>\nDescription: owns the logger.conf path of tlania-asterisk\n' > "$c/DEBIAN/control"
    echo conflict > "$c/usr/share/tlania-asterisk/logger.conf"
    dpkg-deb -b "$c" /tmp/t151-conflict.deb >/dev/null && dpkg -i /tmp/t151-conflict.deb >/dev/null 2>&1
    d=$(digest /etc/asterisk/logger.conf)
    dpkg -i "$main" > /tmp/t151-fail.log 2>&1 && bad "the upgrade over a file conflict succeeded" \
        || ok "the upgrade over a file conflict fails ($(grep -o 'trying to overwrite[^,]*' /tmp/t151-fail.log | head -1))"
    [ "$(digest /etc/asterisk/logger.conf)" = "$d" ] && [ ! -e /var/lib/tlania-asterisk ] \
        && ok "failed unpack: logger.conf restored exactly ($d), nothing left set aside" \
        || bad "failed unpack: $d -> $(digest /etc/asterisk/logger.conf); $(ls -la /var/lib/tlania-asterisk 2>&1)"
    dpkg-query -W -f='${Status} ${Version}\n' tlania-asterisk | grep -q '^install ok installed 24\.0\.0-[0-9]\b' \
        && ok "failed unpack: the earlier version is still installed" || bad "failed unpack: $(dpkg-query -W -f='${Status} ${Version}' tlania-asterisk)"
    dpkg -P tlania-fx74-conflict >/dev/null 2>&1; rm -rf "$c" /tmp/t151-conflict.deb
    to_new "upgrade once the conflict is gone"; logger_checks "after the failed unpack"
    # FX-74 verifier blocker: a .tlania-keep the asterisk user plants pointing at a root file
    # neither stops the move-aside (logger.conf would stay an obsolete conffile, whose symlink
    # dpkg follows at purge) nor gets restored as logger.conf
    to_old "planted .tlania-keep"; pbx_symlink; canary_set
    as_ast ln -s "$canary" /etc/asterisk/logger.conf.tlania-keep
    to_new "upgrade from the earlier version with a planted logger.conf.tlania-keep"
    canary_check "upgrade with a planted logger.conf.tlania-keep"
    as_ast rm -f /etc/asterisk/logger.conf.tlania-keep
    logger_checks "upgrade with a planted logger.conf.tlania-keep"
    to_old "upgrade from the conffile version"
    pbx_symlink
    # the upgrades before FX-74 left this next to the symlink (the B6 seam)
    cp "$pbxlog" /etc/asterisk/logger.conf.dpkg-new
    if dpkg -i "$main" > /tmp/t151-from-old.log 2>&1; then ok "upgrade from the earlier version"
    else bad "upgrade from $TLANIA_OLD_DEB: $(tail -5 /tmp/t151-from-old.log)"; fi
    logger_checks "upgrade from the conffile version"
    systemctl restart asterisk.service && wait_booted
fi
pbx_symlink

# --- upgrade (D46) --------------------------------------------------------------------
before=$(pid)
if dpkg -i "$main" > /tmp/t151-upgrade.log 2>&1; then ok "dpkg -i over the installed version (upgrade path)"; else bad "upgrade: $(tail -5 /tmp/t151-upgrade.log)"; fi
after=$(pid)
[ "$before" != 0 ] && [ "$before" = "$after" ] && ok "upgrade kept Asterisk running (MainPID $before)" \
    || bad "upgrade restarted or stopped Asterisk (MainPID $before -> $after)"
[ -f /run/asterisk/restart-pending ] && ok "restart-pending flag: $(cat /run/asterisk/restart-pending)" || bad "no /run/asterisk/restart-pending after upgrade"
[ "$(owner /var/spool/asterisk)" = "asterisk:asterisk 775" ] && ok "ownership kept across the upgrade" || bad "/var/spool/asterisk after upgrade: $(owner /var/spool/asterisk)"
[ "$(owner /etc/asterisk)" = "asterisk:asterisk 770" ] && ok "/etc/asterisk still 0770 after the upgrade" || bad "/etc/asterisk after upgrade: $(owner /etc/asterisk)"
logger_checks "upgrade over the tlaniaPBX symlink"
systemctl restart asterisk.service && wait_booted
[ ! -e /run/asterisk/restart-pending ] && ok "a restart clears the flag" || bad "flag survived the restart"

# --- FX-74 verifier blocker: symlinks the asterisk user plants -------------------------
# /etc/asterisk is 0770 asterisk and /run/asterisk 0755 asterisk: with logger.conf gone, a
# reinstall must not cp/chown/chmod through logger.conf.tlania-new, nor write the restart flag
# through restart-pending, into the root-only file they point to
canary_set
as_ast rm -f /etc/asterisk/logger.conf
as_ast ln -s "$canary" /etc/asterisk/logger.conf.tlania-new
as_ast ln -sfn "$canary" /run/asterisk/restart-pending
if dpkg -i "$main" > /tmp/t151-planted.log 2>&1; then ok "reinstall with planted symlinks"; else bad "reinstall with planted symlinks: $(tail -3 /tmp/t151-planted.log)"; fi
canary_check "reinstall with planted symlinks"
[ -f /etc/asterisk/logger.conf ] && [ ! -L /etc/asterisk/logger.conf ] \
    && cmp -s /etc/asterisk/logger.conf /usr/share/tlania-asterisk/logger.conf \
    && [ "$(owner /etc/asterisk/logger.conf)" = "asterisk:asterisk 660" ] \
    && ok "planted symlinks: logger.conf is the shipped default, asterisk:asterisk 660" || bad "planted symlinks: $(ls -l /etc/asterisk/logger.conf 2>&1)"
[ -f /run/asterisk/restart-pending ] && [ ! -L /run/asterisk/restart-pending ] \
    && ok "planted symlinks: restart-pending is a file of its own" || bad "restart-pending: $(ls -l /run/asterisk/restart-pending 2>&1)"
[ -n "$(find /etc /run -maxdepth 1 -name '.tlania-asterisk-*')" ] && bad "temporary files left in /etc or /run" || ok "no temporary file left in /etc or /run"
as_ast rm -f /etc/asterisk/logger.conf.tlania-new
pbx_symlink

# --- FX-85 F: the statoverride loop never chowns/chmods through a symlink ------------------
# the override 24.0.0-4 left for asterisk.conf (664, replaced on upgrade), asterisk.conf
# replaced by the asterisk user with a symlink to a root-only file
dpkg-statoverride --remove /etc/asterisk/asterisk.conf
dpkg-statoverride --add asterisk asterisk 664 /etc/asterisk/asterisk.conf
canary_set
as_ast mv /etc/asterisk/asterisk.conf /etc/asterisk/asterisk.conf.orig
as_ast ln -s "$canary" /etc/asterisk/asterisk.conf
if dpkg -i "$main" > /tmp/t151-fx85f.log 2>&1; then ok "F: reinstall over a symlinked asterisk.conf"; else bad "F: $(tail -3 /tmp/t151-fx85f.log)"; fi
canary_check "F: reinstall over a symlinked asterisk.conf (override of 24.0.0-4)"
grep -q 'warning: /etc/asterisk/asterisk.conf is a symlink' /tmp/t151-fx85f.log \
    && ok "F: postinst warns about the symlinked asterisk.conf" || bad "F: no warning in $(tail -3 /tmp/t151-fx85f.log)"
as_ast rm -f /etc/asterisk/asterisk.conf
as_ast mv /etc/asterisk/asterisk.conf.orig /etc/asterisk/asterisk.conf
if dpkg -i "$main" > /tmp/t151-fx85f2.log 2>&1; then ok "F: reinstall once asterisk.conf is a file again"; else bad "F: $(tail -3 /tmp/t151-fx85f2.log)"; fi
[ "$(owner /etc/asterisk/asterisk.conf)" = "asterisk:asterisk 660" ] \
    && dpkg-statoverride --list /etc/asterisk/asterisk.conf | grep -q '^asterisk asterisk 0*660 ' \
    && ok "F: then the earlier 664 override is replaced and asterisk.conf is asterisk:asterisk 660" \
    || bad "F: asterisk.conf $(owner /etc/asterisk/asterisk.conf), override $(dpkg-statoverride --list /etc/asterisk/asterisk.conf)"

# --- remove ---------------------------------------------------------------------------
if apt-get remove -y -q tlania-asterisk > /tmp/t151-remove.log 2>&1; then ok "apt-get remove"; else bad "remove: $(tail -5 /tmp/t151-remove.log)"; fi
systemctl is-active --quiet asterisk.service && bad "asterisk still running after remove" || ok "asterisk stopped by remove"
pgrep -x asterisk >/dev/null && bad "an asterisk process survived remove" || ok "no asterisk process left"
for f in $seed /etc/asterisk/asterisk.conf /var/lib/asterisk/astdb.sqlite3; do
    [ -f "$f" ] && ok "remove kept $f" || bad "remove deleted $f"
done
[ -x /usr/sbin/asterisk ] && bad "binary still there after remove" || ok "binary gone after remove"
if dpkg -i "$main" > /tmp/t151-reinstall.log 2>&1; then ok "install again after remove"; else bad "install after remove: $(tail -3 /tmp/t151-reinstall.log)"; fi
logger_checks "remove, then install"
dpkg -r tlania-asterisk > /tmp/t151-remove2.log 2>&1 && ok "remove again" || bad "remove again: $(tail -3 /tmp/t151-remove2.log)"

# --- purge ----------------------------------------------------------------------------
pkgs=$(dpkg -l 'tlania-asterisk*' 2>/dev/null | awk '/^(rc|ii)/{print $2}' | xargs)
# shellcheck disable=SC2086
if apt-get purge -y -q $pkgs > /tmp/t151-purge.log 2>&1; then ok "apt-get purge $pkgs"; else bad "purge: $(tail -5 /tmp/t151-purge.log)"; fi
for f in /etc/asterisk/asterisk.conf /etc/asterisk/modules.conf /etc/asterisk/logger.conf \
         /etc/logrotate.d/asterisk /var/cache/asterisk /run/asterisk; do
    { [ -e "$f" ] || [ -L "$f" ]; } && bad "purge left $f" || ok "purge removed $f"
done
[ -f "$pbxlog" ] && grep -q 'tlaniaPBX logfiles module' "$pbxlog" && ok "purge kept the tlaniaPBX module file logger.conf pointed to" \
    || bad "purge removed $pbxlog"
[ ! -e /var/lib/tlania-asterisk ] && ok "purge removed /var/lib/tlania-asterisk" || bad "purge left /var/lib/tlania-asterisk"
rm -rf /var/www/html/admin/modules/logfiles /etc/asterisk/backup "$canary"
for f in $seed /var/lib/asterisk/astdb.sqlite3; do
    [ -f "$f" ] && ok "purge kept $f" || bad "purge deleted $f"
done
left=$(dpkg-statoverride --list | grep -E ' (/etc|/var/(lib|spool|log|cache))/asterisk' || true)
[ -z "$left" ] && ok "no statoverride left" || bad "statoverrides left: $left"
dpkg -l 'tlania-asterisk*' 2>/dev/null | grep -qE '^(ii|rc)' && bad "package records left" || ok "no package record left"
echo "files left after purge (documented: user data, logs, astdb, the asterisk user):"
find /etc/asterisk /var/lib/asterisk /var/spool/asterisk /var/log/asterisk -mindepth 1 2>/dev/null | sed 's/^/  /'

# --- FX-85 H: install after the purge, a listed directory replaced by a symlink ------------
# the purge keeps /var/lib/asterisk (0775 asterisk): the asterisk user replaces keys with a
# symlink to a root-only directory before the next install
cdir=/etc/tlania-cdir
rm -rf "$cdir"; mkdir -m 0700 "$cdir"
as_ast rm -rf /var/lib/asterisk/keys
as_ast ln -s "$cdir" /var/lib/asterisk/keys
if dpkg -i "$main" > /tmp/t151-fx85h.log 2>&1; then ok "H: install after the purge over a symlinked /var/lib/asterisk/keys"
else bad "H: $(tail -3 /tmp/t151-fx85h.log)"; fi
[ "$(owner "$cdir")" = "root:root 700" ] && ok "H: $cdir untouched (root:root 700)" || bad "H: $cdir is now $(owner "$cdir")"
grep -q 'warning: /var/lib/asterisk/keys is a symlink' /tmp/t151-fx85h.log \
    && ok "H: postinst warns about the symlinked keys" || bad "H: no warning in $(tail -3 /tmp/t151-fx85h.log)"
[ -z "$(dpkg-statoverride --list /var/lib/asterisk/keys)" ] && ok "H: no override registered for the symlinked keys" \
    || bad "H: override $(dpkg-statoverride --list /var/lib/asterisk/keys)"
[ "$(owner /var/lib/asterisk/moh)" = "asterisk:asterisk 775" ] && ok "H: the other directories get their ownership" \
    || bad "H: /var/lib/asterisk/moh $(owner /var/lib/asterisk/moh)"
dpkg -P tlania-asterisk > /tmp/t151-fx85h-purge.log 2>&1 && ok "H: purge again" || bad "H: purge: $(tail -3 /tmp/t151-fx85h-purge.log)"
rm -f /var/lib/asterisk/keys; rm -rf "$cdir"
left=$(dpkg-statoverride --list | grep -E ' (/etc|/var/(lib|spool|log|cache))/asterisk' || true)
[ -z "$left" ] && ok "H: no statoverride left" || bad "H: statoverrides left: $left"
echo "deb_lifecycle_test: pass=$pass fail=$fail"
[ $fail = 0 ]
