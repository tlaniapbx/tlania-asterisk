#!/bin/bash
# Static checks of the systemd unit, sysusers.d, tmpfiles.d and logrotate files shipped
# by tlania-asterisk (debian/). Runs as any user; uses systemd-analyze, systemd-sysusers,
# systemd-tmpfiles and logrotate when they are installed and reports SKIP otherwise.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=$here/../debian
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0; skip=0
ok()   { pass=$((pass+1)); echo "PASS $*"; }
bad()  { fail=$((fail+1)); echo "FAIL $*"; }
skp()  { skip=$((skip+1)); echo "SKIP $*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# 1. asterisk.service: same behaviour as the unit of the reference server
unit=$src/tlania-asterisk.asterisk.service
for line in 'User=asterisk' 'Group=asterisk' 'RuntimeDirectory=asterisk' \
    'ExecStart=/usr/sbin/asterisk -f -C /etc/asterisk/asterisk.conf' \
    "ExecReload=/usr/sbin/asterisk -rx 'core reload'" 'Restart=on-failure' 'RestartSec=2' \
    'LimitNOFILE=65536' 'Type=simple' 'WantedBy=multi-user.target' \
    'After=network-online.target mariadb.service' 'Wants=network-online.target' \
    'Documentation=man:asterisk(8) https://docs.asterisk.org/'; do
    grep -qxF "$line" "$unit" && ok "unit has $line" || bad "unit lacks $line"
done
if have systemd-analyze; then
    # verify checks that ExecStart exists: point it at a stand-in when Asterisk is not installed
    cp "$unit" "$tmp/asterisk.service"
    if [ ! -x /usr/sbin/asterisk ]; then
        printf '#!/bin/sh\n' > "$tmp/asterisk"; chmod +x "$tmp/asterisk"
        sed -i "s|/usr/sbin/asterisk|$tmp/asterisk|g" "$tmp/asterisk.service"
    fi
    out=$(systemd-analyze verify --man=no "$tmp/asterisk.service" 2>&1)
    # outside a booted systemd (containers) verify also complains about the host; only
    # messages about this unit count
    rel=$(printf '%s\n' "$out" | grep 'asterisk.service' || true)
    [ -z "$rel" ] && ok "systemd-analyze verify asterisk.service" || bad "systemd-analyze verify: $rel"
else
    skp "systemd-analyze not installed"
fi

# 2. sysusers.d: user and group asterisk with a dynamic id (Debian policy 9.2.2), member
#    of www-data (D28: the PHP pool runs as asterisk, Apache as www-data)
sys=$src/tlania-asterisk.sysusers
grep -qxE 'u asterisk - "Asterisk PBX" /var/lib/asterisk /bin/bash' "$sys" \
    && ok "sysusers line u asterisk - (dynamic id)" || bad "sysusers u line"
grep -qxE 'm asterisk www-data' "$sys" && ok "sysusers adds asterisk to www-data" || bad "sysusers m line"
if have systemd-sysusers; then
    mkdir -p "$tmp/root/etc"
    # www-data comes from base-passwd on every Debian system
    echo 'www-data:x:33:33:www-data:/var/www:/usr/sbin/nologin' > "$tmp/root/etc/passwd"
    echo 'www-data:x:33:' > "$tmp/root/etc/group"
    if out=$(systemd-sysusers --root="$tmp/root" "$sys" 2>&1); then
        grep -qE '^asterisk:x:[0-9]+:[0-9]+:Asterisk PBX:/var/lib/asterisk:/bin/bash$' "$tmp/root/etc/passwd" \
            && ok "systemd-sysusers creates asterisk" \
            || bad "systemd-sysusers result: $(cat "$tmp/root/etc/passwd")"
        uid=$(awk -F: '$1=="asterisk"{print $3}' "$tmp/root/etc/passwd")
        [ -n "$uid" ] && [ "$uid" -lt 1000 ] && ok "asterisk uid $uid is a system id" || bad "asterisk uid '$uid'"
        grep -qE '^www-data:x:33:(.*,)?asterisk(,|$)' "$tmp/root/etc/group" && ok "asterisk in group www-data (gid unchanged)" \
            || bad "group www-data: $(grep '^www-data' "$tmp/root/etc/group")"
    else
        bad "systemd-sysusers: $out"
    fi
else
    skp "systemd-sysusers not installed"
fi

# 3. tmpfiles.d
grep -qxE 'd /run/asterisk 0755 asterisk asterisk -' "$src/tlania-asterisk.tmpfiles" \
    && ok "tmpfiles line /run/asterisk" || bad "tmpfiles line"
if have systemd-tmpfiles; then
    # --cat-config style parse without touching the system: unknown user names are reported
    # as errors only when resolving, so check the syntax with a root that knows asterisk
    mkdir -p "$tmp/troot/etc" "$tmp/troot/run"
    echo 'asterisk:x:990:990::/:/sbin/nologin' > "$tmp/troot/etc/passwd"
    echo 'asterisk:x:990:' > "$tmp/troot/etc/group"
    if out=$(systemd-tmpfiles --root="$tmp/troot" --create "$src/tlania-asterisk.tmpfiles" 2>&1) \
        && [ -d "$tmp/troot/run/asterisk" ]; then
        ok "systemd-tmpfiles creates /run/asterisk"
    elif printf '%s' "$out" | grep -qi 'operation not permitted'; then
        [ -d "$tmp/troot/run/asterisk" ] && ok "systemd-tmpfiles creates /run/asterisk (chown needs root)" \
            || bad "systemd-tmpfiles: $out"
    else
        bad "systemd-tmpfiles: $out"
    fi
else
    skp "systemd-tmpfiles not installed"
fi

# 4. logrotate: explicit names, su, no tlaniapbx.log; logrotate -d on a fake tree that
#    reproduces the reference server (/var/log/asterisk 0775, group writable)
lr=$src/tlania-asterisk.asterisk.logrotate
grep -qE '^[[:space:]]*su asterisk asterisk$' "$lr" && ok "logrotate su asterisk asterisk" || bad "logrotate su"
grep -v '^#' "$lr" | grep -q 'tlaniapbx\|\*' && bad "logrotate must not glob or list tlaniapbx.log" \
    || ok "logrotate uses explicit names only"
for f in full messages security queue_log; do
    grep -qx "/var/log/asterisk/$f" "$lr" && ok "logrotate rotates $f" || bad "logrotate misses $f"
done
if have logrotate; then
    d=$tmp/lr/var/log/asterisk; mkdir -p "$d"; chmod 0775 "$d"
    # as root logrotate su-s to asterisk: it must be able to traverse the private mktemp tree
    if [ "$(id -u)" = 0 ]; then chmod 0755 "$tmp" "$tmp/lr" "$tmp/lr/var" "$tmp/lr/var/log"; fi
    # the VM directory is group writable by a group other than root (asterisk); as root,
    # give the fake one such a group so that logrotate applies the same check
    if [ "$(id -u)" = 0 ]; then chgrp "$(getent group asterisk >/dev/null && echo asterisk || echo daemon)" "$d"; fi
    for f in full messages security queue_log tlaniapbx.log; do echo x > "$d/$f"; done
    user=asterisk; group=asterisk
    # su to asterisk needs root (logrotate switches euid); as a plain user (CI) test with our own ids
    if [ "$(id -u)" != 0 ] || ! getent passwd asterisk >/dev/null; then user=$(id -un); group=$(id -gn); fi
    sed -e "s|/var/log/asterisk|$d|g" -e "s|su asterisk asterisk|su $user $group|" \
        -e "s|create 0640 asterisk asterisk|create 0640 $user $group|" "$lr" > "$tmp/asterisk"
    cp "$tmp/asterisk" "$tmp/nosu"; sed -i '/^[[:space:]]*su /d' "$tmp/nosu"
    out=$(logrotate -d -s "$tmp/state" "$tmp/asterisk" 2>&1)
    if printf '%s\n' "$out" | grep -q 'error:'; then
        bad "logrotate -d: $(printf '%s\n' "$out" | grep 'error:' | head -3)"
    else
        ok "logrotate -d without errors (user $user)"
    fi
    printf '%s\n' "$out" | grep -q "considering log $d/full" && ok "logrotate considers full" \
        || bad "logrotate does not consider full"
    printf '%s\n' "$out" | grep -q 'tlaniapbx' && bad "logrotate touches tlaniapbx.log" \
        || ok "logrotate leaves tlaniapbx.log alone"
    # control: without su the fake tree must reproduce the VM error (insecure permissions)
    if [ "$(id -u)" = 0 ]; then
        # output captured first: grep -q closing the pipe early would fail it under pipefail
        ctl=$(logrotate -d -s "$tmp/state2" "$tmp/nosu" 2>&1)
        printf '%s\n' "$ctl" | grep -q 'insecure permissions' \
            && ok "control: without su logrotate refuses the 0775 directory" \
            || bad "control: fake tree does not reproduce the insecure-permissions error"
    else
        skp "control without su (needs root: logrotate only checks the parent directory as root)"
    fi
else
    skp "logrotate not installed"
fi

echo "unit_test: pass=$pass fail=$fail skip=$skip"
[ $fail = 0 ]
