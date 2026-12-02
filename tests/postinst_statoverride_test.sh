#!/bin/bash
# /etc/asterisk contiene el secreto de AMI (manager.conf), las credenciales de la base de datos
# (res_odbc_additional.conf, res_mysql.conf, cbmysql.conf) y las contraseñas de PJSIP: ningún otro
# usuario local (www-data, nobody) puede leerlo. postinst configure le asigna 0770 asterisk:asterisk
# y a las dos configuraciones de arranque incluidas 0660 mediante dpkg-statoverride. En una actualización desde una
# construcción que estableció los valores predeterminados anteriores (0775 y 0664) esas excepciones se reemplazan; una excepción
# establecida por el administrador se conserva. logger.conf no es un conffile; postinst copia el valor predeterminado
# incluido cuando falta (nunca sobre el enlace simbólico de tlaniaPBX ni sobre un archivo editado), devuelve
# el que preinst apartó para la actualización desde 24.0.0-9 y elimina la excepción que esas
# versiones establecieron para él. Una ruta de la lista que el usuario asterisk reemplazó por un enlace simbólico, un enlace
# duro u otro tipo de archivo no recibe excepción ni chown/chmod (una advertencia la nombra). Ejecuta
# debian/tlania-asterisk.{preinst,postinst,postrm} contra simulaciones de
# dpkg-statoverride, systemd-sysusers y chown, con DPKG_ROOT en un directorio temporal
# (nada cambia en el anfitrión). Cualquier usuario.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
pi=$here/../debian/tlania-asterisk.postinst
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
# simulación de dpkg-statoverride: la base de datos es $SO ("<usuario> <grupo> <modo> <ruta>", modo impreso
# sin el 0 inicial como lo hace dpkg); cada --add se registra en $SO.adds. Como el real,
# --update aplica el modo a aquello a lo que apunte la ruta (chown necesita root: solo chmod).
cat > "$tmp/bin/dpkg-statoverride" <<'EOF'
#!/bin/bash
upd=
case $1 in
    --list) grep -E "^[^ ]+ [^ ]+ [0-7]+ $2\$" "$SO" 2>/dev/null ;;
    --remove) grep -vE "^[^ ]+ [^ ]+ [0-7]+ $2\$" "$SO" > "$SO.tmp"; mv "$SO.tmp" "$SO" ;;
    --update|--add) [ "$1" = --update ] && { upd=1; shift; }
        [ "$1" = --add ] || exit 2
        grep -qE "^[^ ]+ [^ ]+ [0-7]+ $5\$" "$SO" 2>/dev/null && { echo "already exists" >&2; exit 2; }
        echo "$2 $3 $((8#$4)) $5" | awk '{ printf "%s %s %o %s\n", $1, $2, $3, $4 }' >> "$SO"
        echo "$5" >> "$SO.adds"
        if [ -n "$upd" ] && [ -e "$DPKG_ROOT$5" ]; then chmod "$4" "$DPKG_ROOT$5"; fi ;;
    *) exit 2 ;;
esac
EOF
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/systemd-sysusers"
printf '#!/bin/sh\necho "$@" >> "$CHOWNS"\n' > "$tmp/bin/chown"
chmod +x "$tmp/bin/dpkg-statoverride" "$tmp/bin/systemd-sysusers" "$tmp/bin/chown"
root=$tmp/root
mkdir -p "$root/etc/asterisk" "$root/usr/share/tlania-asterisk" "$root/var/spool/asterisk/tmp" \
    "$root/var/lib/asterisk"
# postinst establece la propiedad por sí mismo; "asterisk" es el usuario que ejecuta la prueba aquí
printf 'asterisk:x:%s:%s::/var/lib/asterisk:/bin/sh\n' "$(id -u)" "$(id -g)" > "$root/etc/passwd"
printf 'asterisk:x:%s:\n' "$(id -g)" > "$root/etc/group"
for f in asterisk.conf modules.conf; do echo "; $f" > "$root/etc/asterisk/$f"; chmod 0644 "$root/etc/asterisk/$f"; done
chmod 0755 "$root/etc/asterisk" "$root/var/spool/asterisk"; chmod 0700 "$root/var/spool/asterisk/tmp"
echo '[logfiles] ; shipped default' > "$root/usr/share/tlania-asterisk/logger.conf"
export DPKG_ROOT=$root CHOWNS=$tmp/chowns
run() { # <$2 de postinst configure>
    rm -f "$SO.adds"
    PATH="$tmp/bin:$PATH" sh "$pi" configure "$1" > "$tmp/out" 2>&1
}
script() { # preinst|postrm <argumentos>: los demás scripts de mantenedor, mismas simulaciones
    local s=$1; shift
    PATH="$tmp/bin:$PATH" sh "$here/../debian/tlania-asterisk.$s" "$@" > "$tmp/out" 2>&1
}
L=$root/etc/asterisk/logger.conf
K=$root/var/lib/tlania-asterisk/logger.conf.keep
mode_of() { awk -v p="$1" '$4 == p { print $1, $2, $3 }' "$SO"; }
export SO=$tmp/so

# instalación nueva
: > "$SO"
run "" && ok "postinst configure (install) exits 0" || bad "postinst configure: $(cat "$tmp/out")"
[ "$(mode_of /etc/asterisk)" = "asterisk asterisk 770" ] && ok "install: /etc/asterisk asterisk:asterisk 0770 (no access for other users)" \
    || bad "install: /etc/asterisk override '$(mode_of /etc/asterisk)'"
for f in asterisk.conf modules.conf; do
    [ "$(mode_of /etc/asterisk/$f)" = "asterisk asterisk 660" ] && ok "install: /etc/asterisk/$f 0660" \
        || bad "install: /etc/asterisk/$f override '$(mode_of /etc/asterisk/$f)'"
done
[ "$(mode_of /var/spool/asterisk)" = "asterisk asterisk 775" ] && ok "install: the other directories keep their modes (/var/spool/asterisk 0775)" \
    || bad "/var/spool/asterisk '$(mode_of /var/spool/asterisk)'"
disk=$(stat -c %a "$root/etc/asterisk" "$root/etc/asterisk/asterisk.conf" "$root/etc/asterisk/modules.conf" \
    "$root/var/spool/asterisk" "$root/var/spool/asterisk/tmp" | xargs)
[ "$disk" = "770 660 660 775 755" ] && ok "install: the modes are applied on disk (770 660 660 775 755)" \
    || bad "install: modes on disk '$disk', want '770 660 660 775 755'"
o=$(awk '$4 ~ "^/etc/asterisk" && $3 % 10 != 0' "$SO")
[ -z "$o" ] && ok "install: nothing under /etc/asterisk has bits for other users" || bad "other bits: $o"

# actualización desde una construcción con los valores predeterminados anteriores (0775 / 0664): se reemplazan
printf '%s\n' 'asterisk asterisk 775 /etc/asterisk' 'asterisk asterisk 664 /etc/asterisk/asterisk.conf' \
    'asterisk asterisk 664 /etc/asterisk/logger.conf' 'asterisk asterisk 664 /etc/asterisk/modules.conf' \
    'asterisk asterisk 775 /var/spool/asterisk' > "$SO"
run 24.0.0-4 && ok "postinst configure (upgrade from 24.0.0-4) exits 0" || bad "upgrade: $(cat "$tmp/out")"
[ "$(mode_of /etc/asterisk)" = "asterisk asterisk 770" ] && ok "upgrade: the earlier 0775 default of /etc/asterisk becomes 0770" \
    || bad "upgrade: /etc/asterisk '$(mode_of /etc/asterisk)'"
[ "$(mode_of /etc/asterisk/modules.conf)" = "asterisk asterisk 660" ] && ok "upgrade: the earlier 0664 default of the startup configs becomes 0660" \
    || bad "upgrade: modules.conf '$(mode_of /etc/asterisk/modules.conf)'"
[ "$(grep -c ' /etc/asterisk$' "$SO")" = 1 ] && ok "upgrade: one override per path" || bad "duplicates: $(grep ' /etc/asterisk$' "$SO")"
grep -qx /var/spool/asterisk "$SO.adds" 2>/dev/null && bad "upgrade: an existing override outside /etc/asterisk was rewritten" \
    || ok "upgrade: existing overrides of other paths untouched"

# una excepción elegida por el administrador se conserva
printf '%s\n' 'root asterisk 750 /etc/asterisk' 'asterisk asterisk 640 /etc/asterisk/modules.conf' > "$SO"
run 24.0.0-4
[ "$(mode_of /etc/asterisk)" = "root asterisk 750" ] && [ "$(mode_of /etc/asterisk/modules.conf)" = "asterisk asterisk 640" ] \
    && ok "upgrade: overrides set by the administrator are kept" \
    || bad "administrator overrides changed: '$(mode_of /etc/asterisk)' '$(mode_of /etc/asterisk/modules.conf)'"

# --- enlaces simbólicos (y enlaces duros, otros tipos) que el usuario asterisk coloca en una ruta de la lista -----
# El usuario asterisk escribe en /etc/asterisk y en los directorios padre de los subdirectorios (/var/lib/asterisk,
# /var/log/asterisk, /var/spool/asterisk): `dpkg-statoverride --update` ejecutaba chown y chmod sobre
# el archivo de root al que apunta un enlace así.
target_ok() { # <archivo> <modo>: intacto
    [ "$(stat -c %a "$1")" = "$2" ]
}
# F: la excepción que dejó 24.0.0-4 (664), asterisk.conf reemplazado por un enlace simbólico a un archivo de root
canF=$root/canaryF; echo 'root only' > "$canF"; chmod 0600 "$canF"
mv "$root/etc/asterisk/asterisk.conf" "$root/etc/asterisk/asterisk.conf.orig"
ln -s "$canF" "$root/etc/asterisk/asterisk.conf"
printf '%s\n' 'asterisk asterisk 664 /etc/asterisk/asterisk.conf' > "$SO"
run 24.0.0-4 && ok "F: postinst configure with a symlinked asterisk.conf exits 0" || bad "F: $(cat "$tmp/out")"
target_ok "$canF" 600 && ok "F: the file asterisk.conf points to keeps its mode (600)" \
    || bad "F: the symlink target became $(stat -c %a "$canF")"
[ -L "$root/etc/asterisk/asterisk.conf" ] && grep -q 'warning: /etc/asterisk/asterisk.conf is a symlink' "$tmp/out" \
    && ok "F: a warning names the symlinked /etc/asterisk/asterisk.conf" || bad "F: no warning: $(cat "$tmp/out")"
[ "$(mode_of /etc/asterisk/asterisk.conf)" = "asterisk asterisk 664" ] && ! grep -qx /etc/asterisk/asterisk.conf "$SO.adds" 2>/dev/null \
    && ok "F: no override is added or replaced for the symlinked path" || bad "F: override '$(mode_of /etc/asterisk/asterisk.conf)'"
rm "$root/etc/asterisk/asterisk.conf"; mv "$root/etc/asterisk/asterisk.conf.orig" "$root/etc/asterisk/asterisk.conf"
# H: después de una purga (sin excepción), /var/lib/asterisk/keys reemplazado por un enlace simbólico a un directorio de root
canH=$root/cdir; mkdir -p "$canH"; chmod 0700 "$canH"
ln -s "$canH" "$root/var/lib/asterisk/keys"
: > "$SO"
run "" && ok "H: postinst configure with a symlinked /var/lib/asterisk/keys exits 0" || bad "H: $(cat "$tmp/out")"
target_ok "$canH" 700 && ok "H: the directory keys points to keeps its mode (700)" \
    || bad "H: the symlink target became $(stat -c %a "$canH")"
grep -q 'warning: /var/lib/asterisk/keys is a symlink' "$tmp/out" && [ -z "$(mode_of /var/lib/asterisk/keys)" ] \
    && ok "H: a warning names /var/lib/asterisk/keys and no override is added for it" \
    || bad "H: override '$(mode_of /var/lib/asterisk/keys)', output: $(cat "$tmp/out")"
[ "$(mode_of /var/lib/asterisk/moh)" = "asterisk asterisk 775" ] && ok "H: the other paths still get their overrides" \
    || bad "H: /var/lib/asterisk/moh '$(mode_of /var/lib/asterisk/moh)'"
rm "$root/var/lib/asterisk/keys"
# un enlace duro a un archivo de root en una ruta de archivo, un archivo regular en una ruta de directorio
canL=$root/canaryL; echo 'root only' > "$canL"; chmod 0600 "$canL"
mv "$root/etc/asterisk/modules.conf" "$root/etc/asterisk/modules.conf.orig"
ln "$canL" "$root/etc/asterisk/modules.conf"
mkdir -p "$root/var/log/asterisk"; echo x > "$root/var/log/asterisk/cdr-csv"; chmod 0600 "$root/var/log/asterisk/cdr-csv"
: > "$SO"
run "" && ok "postinst configure with a hard link and a wrong type exits 0" || bad "hard link: $(cat "$tmp/out")"
target_ok "$canL" 600 && grep -q 'modules.conf left alone: a hard link' "$tmp/out" \
    && ok "a hard-linked modules.conf: the linked file keeps its mode, a warning names it" \
    || bad "hard link: $(stat -c %a "$canL"), output: $(cat "$tmp/out")"
target_ok "$root/var/log/asterisk/cdr-csv" 600 && grep -q 'warning: /var/log/asterisk/cdr-csv is a symlink or not a directory' "$tmp/out" \
    && ok "a regular file at a directory path is left alone, with a warning" \
    || bad "wrong type: $(stat -c %a "$root/var/log/asterisk/cdr-csv"), output: $(cat "$tmp/out")"
rm "$root/etc/asterisk/modules.conf" "$root/var/log/asterisk/cdr-csv"
mv "$root/etc/asterisk/modules.conf.orig" "$root/etc/asterisk/modules.conf"

# --- logger.conf ------------------------------------------------------------------------
# instalación nueva (primera ejecución arriba): el valor predeterminado incluido, 0660, con propietario asterisk
[ -f "$L" ] && cmp -s "$L" "$root/usr/share/tlania-asterisk/logger.conf" && [ "$(stat -c %a "$L")" = 660 ] \
    && grep -qx "asterisk:asterisk $root/etc/.tlania-asterisk-logger.[A-Za-z0-9]*" "$CHOWNS" \
    && ok "install: /etc/asterisk/logger.conf is the shipped default, 0660 asterisk:asterisk" || bad "install: logger.conf $(ls -l "$L" 2>&1)"
# actualización desde 24.0.0-4 (excepción 664 de la época del conffile): esa excepción se elimina, el archivo permanece
[ -z "$(mode_of /etc/asterisk/logger.conf)" ] || bad "upgrade: override of logger.conf left: $(mode_of /etc/asterisk/logger.conf)"
printf '%s\n' 'asterisk asterisk 660 /etc/asterisk/logger.conf' > "$SO"
run 24.0.0-9
[ -z "$(mode_of /etc/asterisk/logger.conf)" ] && ok "upgrade: the override 24.0.0-9 set for logger.conf (then a conffile) is removed" \
    || bad "upgrade: logger.conf override '$(mode_of /etc/asterisk/logger.conf)'"
printf '%s\n' 'root root 600 /etc/asterisk/logger.conf' > "$SO"
run 24.0.0-9
[ "$(mode_of /etc/asterisk/logger.conf)" = "root root 600" ] && ok "upgrade: an administrator override of logger.conf is kept" \
    || bad "admin logger.conf override '$(mode_of /etc/asterisk/logger.conf)'"
: > "$SO"
# el enlace simbólico de tlaniaPBX: postinst nunca lo reemplaza
mkdir -p "$root/mod"; echo pbx > "$root/mod/logger.conf"
rm -f "$L"; ln -s "$root/mod/logger.conf" "$L"
run 24.0.0-10
[ -L "$L" ] && [ "$(readlink "$L")" = "$root/mod/logger.conf" ] && ok "configure keeps the tlaniaPBX symlink" || bad "symlink replaced: $(ls -l "$L")"
# actualización desde 24.0.0-9 (conffile): preinst aparta el enlace simbólico y el .dpkg-new obsoleto desaparece,
# postinst devuelve el mismo enlace simbólico
echo default > "$L.dpkg-new"
script preinst upgrade 24.0.0-9
[ ! -e "$L" ] && [ ! -L "$L" ] && [ -L "$K" ] && [ ! -e "$L.dpkg-new" ] \
    && [ "$(stat -c %a "$root/var/lib/tlania-asterisk")" = 700 ] \
    && ok "preinst upgrade 24.0.0-9: logger.conf set aside in root-only /var/lib/tlania-asterisk (dpkg forgets the conffile), stale .dpkg-new removed" \
    || bad "preinst: $(ls -la "$root/etc/asterisk" "$root/var/lib/tlania-asterisk" 2>&1)"
run 24.0.0-9
[ -L "$L" ] && [ "$(readlink "$L")" = "$root/mod/logger.conf" ] && [ ! -e "$root/var/lib/tlania-asterisk" ] \
    && ok "postinst configure 24.0.0-9: the same symlink is back" || bad "postinst: $(ls -la "$root/etc/asterisk")"
# un archivo regular editado, el desempaquetado falló: postrm abort-upgrade lo devuelve
rm -f "$L"; echo edited > "$L"
script preinst upgrade 24.0.0-8
script postrm abort-upgrade 24.0.0-8
[ "$(cat "$L" 2>/dev/null)" = edited ] && [ ! -e "$K" ] && ok "postrm abort-upgrade restores the edited logger.conf" \
    || bad "abort-upgrade: $(ls -la "$root/etc/asterisk")"
# una actualización desde 24.0.0-10 en adelante no lo mueve
script preinst upgrade 24.0.0-10
[ "$(cat "$L" 2>/dev/null)" = edited ] && ok "preinst upgrade from 24.0.0-10 leaves logger.conf alone" || bad "moved from -10"
# el usuario asterisk escribe en /etc/asterisk: los enlaces simbólicos plantados allí con nombres fijos nunca llevan a
# una escritura de root en otro lugar (caso límite: cp/chown/chmod seguían logger.conf.tlania-new)
canary=$root/canary; echo 'root only' > "$canary"; chmod 0600 "$canary"
canary_ok() { [ "$(cat "$canary")" = 'root only' ] && [ "$(stat -c %a "$canary")" = 600 ] \
    && ! grep -q "$canary\|tlania-new\|tlania-keep" "$CHOWNS"; }
rm -f "$L"; ln -s "$canary" "$L.tlania-new"; ln -s "$canary" "$L.tlania-keep"; : > "$CHOWNS"
run 24.0.0-10
canary_ok && [ -f "$L" ] && [ ! -L "$L" ] && cmp -s "$L" "$root/usr/share/tlania-asterisk/logger.conf" \
    && ok "configure with planted .tlania-new/.tlania-keep symlinks: the target is untouched, logger.conf is the shipped default" \
    || bad "planted symlinks: canary '$(cat "$canary")' $(stat -c %a "$canary"), chowns $(xargs < "$CHOWNS"), $(ls -l "$L" 2>&1)"
[ -n "$(find "$root/etc" -maxdepth 1 -name '.tlania-asterisk-logger.*')" ] && bad "temporary logger file left in /etc" || ok "no temporary logger file left in /etc"
# actualización desde 24.0.0-9 con un .tlania-keep plantado: logger.conf se aparta de todos modos
echo edited > "$L"
script preinst upgrade 24.0.0-9
[ ! -e "$L" ] && [ "$(cat "$K" 2>/dev/null)" = edited ] && canary_ok \
    && ok "preinst upgrade 24.0.0-9 with a planted .tlania-keep still sets logger.conf aside" || bad "planted keep: $(ls -la "$root/etc/asterisk")"
run 24.0.0-9
[ "$(cat "$L" 2>/dev/null)" = edited ] && [ ! -L "$L" ] && canary_ok \
    && ok "postinst restores the file preinst set aside, not the planted symlink" || bad "restore: $(ls -l "$L" 2>&1)"
# una copia obsoleta en el directorio keep se reemplaza por lo que /etc/asterisk contiene ahora
script preinst upgrade 24.0.0-9; echo newer > "$L"; run 24.0.0-9
[ "$(cat "$L")" = newer ] && [ ! -e "$root/var/lib/tlania-asterisk" ] && ok "configure: logger.conf in place wins over a stale set-aside copy" \
    || bad "stale keep: $(cat "$L") $(ls -la "$root/var/lib/tlania-asterisk" 2>&1)"
rm -f "$L.tlania-new" "$L.tlania-keep"
# purge lo elimina (el enlace simbólico: solo el enlace)
rm -f "$L"; ln -s "$root/mod/logger.conf" "$L"
script postrm purge
[ ! -e "$L" ] && [ ! -L "$L" ] && [ -f "$root/mod/logger.conf" ] && ok "postrm purge removes logger.conf (a symlink: the link only)" \
    || bad "purge: $(ls -la "$root/etc/asterisk")"

# la lista de purga de postrm sigue nombrando cada ruta (tests/deb_metadata_test.sh compara las listas)
in_post=$(sed -n 's|^0[0-7][0-7][0-7] \(/.*\)$|\1|p' "$pi" | sort)
in_rm=$(sed -n '/<<.LIST./,/^LIST$/{/^\//p}' "$here/../debian/tlania-asterisk.postrm" | sort)
[ "$in_post" = "$in_rm" ] && ok "postinst and postrm statoverride lists match" || bad "lists differ"

echo "postinst_statoverride_test: pass=$pass fail=$fail"
[ "$fail" = 0 ]
