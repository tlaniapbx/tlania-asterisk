#!/bin/bash
# Metadatos de los paquetes .deb construidos de tlania-asterisk (adaptación de rpm_metadata_test.sh de EL10):
# relaciones, listas de archivos, propietarios establecidos por los scripts de mantenedor, las rutas de las que dependen otros paquetes
# y el comportamiento de los scripts de mantenedor (sin detener ni reiniciar al actualizar).
# Solo lee los paquetes construidos (dpkg-deb -f, -c, -e, -x); sin analizar spec ni debian/.
#
# Uso: TLANIA_DEB_DIR=<directorio con los archivos .deb> tests/deb_metadata_test.sh
#        (o el directorio como primer argumento). Falla, nunca omite, si no hay paquetes.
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
    [tlania-asterisk-dahdi]=amd64 [tlania-asterisk-sounds-core-en]=all [tlania-asterisk-moh]=all )
# los juegos en español (la voz de Tania) provienen de su propio paquete fuente,
# tlania-sounds-es-mx, desde 24.0.0-7; este código fuente ya no los construye
for p in tlania-asterisk-sounds-core-es tlania-asterisk-sounds-extra-es; do
    [ -n "$(deb_of "$p" all)" ] && bad "$p still built here (it belongs to tlania-sounds-es-mx)" \
        || ok "$p not built here (tlania-sounds-es-mx)"
done
for p in "${!arch[@]}"; do
    d=$(deb_of "$p" "${arch[$p]}")
    if [ -n "$d" ]; then
        ok "$p built (${arch[$p]})"
        [ "$(dpkg-deb -f "$d" Version)" = "$version" ] && ok "$p version $version" || bad "$p version differs"
        dpkg-deb -c "$d" | awk '{print $2"\t"$6}' | sed 's|\t\./|\t/|; s|/$||' > "$tmp/$p.list"
        cut -f2 "$tmp/$p.list" > "$tmp/$p.paths"
        # symlinks: "<link>\t<target>"
        dpkg-deb -c "$d" | awk '$1 ~ /^l/ && $7 == "->" {print $6"\t"$8}' | sed 's|^\./|/|' > "$tmp/$p.links"
        mkdir -p "$tmp/$p.ctl"; dpkg-deb -e "$d" "$tmp/$p.ctl"
    else
        bad "$p not built"
        : > "$tmp/$p.list"; : > "$tmp/$p.paths"; : > "$tmp/$p.links"; mkdir -p "$tmp/$p.ctl"
    fi
done
# lista de rutas de un paquete (un archivo, no una tubería: grep -q enviaría SIGPIPE al escritor bajo pipefail)
paths() { printf '%s' "$tmp/$1.paths"; }
field() { dpkg-deb -f "$(deb_of "$1" "${arch[$1]}")" "$2" 2>/dev/null; }

# relaciones: reemplaza cualquier paquete "asterisk", nunca conviven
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
for p in tlania-asterisk-sounds-core-en tlania-asterisk-moh; do
    grep -qE '(^|, )tlania-asterisk( |,|$)' <<<"$(field "$p" Depends)" \
        && ok "$p Depends tlania-asterisk" || bad "$p Depends: $(field "$p" Depends)"
done
for r in tlania-asterisk-sounds-core-en tlania-asterisk-sounds-core-es; do
    grep -qE "(^|, )$r(,|$)" <<<"$(field tlania-asterisk Recommends)" \
        && ok "Recommends $r" || bad "Recommends lacks $r"
done
grep -qiE '(^|, )(issabel|elastix)' <<<"$(for p in "${!arch[@]}"; do for f in Provides Replaces Breaks Conflicts; do field "$p" "$f"; done; done)" \
    && bad "a relation names issabel-*/elastix-* (R3)" || ok "no issabel/elastix relations (R3)"

# rutas: un solo directorio de módulos, sin rutas de bibliotecas de EL ni multiarch
for p in /usr/sbin/asterisk /usr/sbin/rasterisk $moddir/chan_pjsip.so $moddir/res_pjsip.so \
         $moddir/app_confbridge.so $moddir/app_mixmonitor.so $moddir/res_fax_spandsp.so \
         /usr/lib/libasteriskpj.so.2 /usr/lib/libasteriskssl.so.1 \
         /usr/lib/systemd/system/asterisk.service /usr/lib/sysusers.d/tlania-asterisk.conf \
         /usr/lib/tmpfiles.d/tlania-asterisk.conf /etc/logrotate.d/asterisk \
         /etc/asterisk/asterisk.conf /etc/asterisk/modules.conf /usr/share/tlania-asterisk/logger.conf \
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
# ningún enlace simbólico apunta a una ruta que ninguno de estos paquetes incluya (CHANGES.md ->
# ChangeLogs/ChangeLog-24.0.0.md era uno: el changelog del origen es changelog.gz en su lugar)
dangling=$(cat "$tmp"/*.links | while IFS=$'\t' read -r l t; do
    case $t in /*) r=$t ;; *) r=$(dirname "$l")/$t ;; esac
    r=$(realpath -m -s "$r")
    grep -qxF "$r" <<<"$all" || echo "$l -> $t"
done | xargs)
[ -z "$dangling" ] && ok "no dangling symlink in the packages ($(cat "$tmp"/*.links | wc -l) links)" \
    || bad "dangling symlinks: $dangling"
for p in "${!arch[@]}"; do
    grep -qxF "/usr/share/doc/$p/changelog.gz" "$(paths "$p")" && ok "$p ships the upstream changelog as changelog.gz" \
        || bad "$p lacks /usr/share/doc/$p/changelog.gz"
done
etc=$(grep '^/etc/asterisk/' "$(paths tlania-asterisk)" | sort | xargs)
# logger.conf es de la PBX (tlaniaPBX lo enlaza a su módulo logfiles): no es un conffile, o
# dpkg deja logger.conf.dpkg-new junto a ese enlace simbólico en cada actualización; postinst copia el
# valor predeterminado desde /usr/share/tlania-asterisk cuando falta /etc/asterisk/logger.conf
[ "$etc" = "/etc/asterisk/asterisk.conf /etc/asterisk/modules.conf" ] \
    && ok "/etc/asterisk holds only the startup configs asterisk.conf and modules.conf" || bad "/etc/asterisk content: $etc"
[ "$(sort "$tmp/tlania-asterisk.ctl/conffiles" 2>/dev/null | xargs)" = \
  "/etc/asterisk/asterisk.conf /etc/asterisk/modules.conf /etc/logrotate.d/asterisk" ] \
    && ok "conffiles = asterisk.conf, modules.conf + logrotate (logger.conf is none, FX-74)" || bad "conffiles: $(xargs < "$tmp/tlania-asterisk.ctl/conffiles")"
grep -qxF /var/spool/asterisk/voicemail/default && bad "ships the demo mailbox" "$(paths tlania-asterisk)" || ok "no demo mailbox"
# los propietarios en el archivo son root (Rules-Requires-Root: no); la propiedad de asterisk proviene de postinst
grep -qv '^root/root' "$tmp/tlania-asterisk.list" && bad "non-root owner recorded in the archive" || ok "archive owners all root/root (R7)"

# división de módulos: core = paquete principal; los módulos ODBC y DAHDI en sus propios paquetes, en ningún otro lugar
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

# -dev: encabezados, nombres de enlace y las opciones de construcción demuestran que BUILD_NATIVE estaba desactivado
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

# sonidos y música en espera
grep -qxF /var/lib/asterisk/sounds/en/hello-world.gsm "$(paths tlania-asterisk-sounds-core-en)" && ok "sounds-core-en ships en/hello-world.gsm" || bad "sounds-core-en content"
# ningún paquete de este código fuente incluye avisos en español (tlania-sounds-es-mx sí)
grep -l '^/var/lib/asterisk/sounds/es/' "$tmp"/*.paths >/dev/null 2>&1 \
    && bad "Spanish prompts in: $(grep -l '^/var/lib/asterisk/sounds/es/' "$tmp"/*.paths | xargs -n1 basename | xargs)" \
    || ok "no Spanish prompts in this source's packages"
# idioma predeterminado: asterisk.conf (conffile) establece español
if [ -n "$main" ]; then
    dpkg-deb --fsys-tarfile "$main" | tar -xO ./etc/asterisk/asterisk.conf > "$tmp/asterisk.conf"
    grep -qE '^defaultlanguage = es( |$)' "$tmp/asterisk.conf" && ok "asterisk.conf: defaultlanguage = es" \
        || bad "asterisk.conf default language: $(grep -i defaultlanguage "$tmp/asterisk.conf")"
fi
grep -qE '^/var/lib/asterisk/moh/[^/]+\.wav$' "$(paths tlania-asterisk-moh)" && ok "moh ships WAV files" || bad "moh content"

# scripts de mantenedor: POSIX sh, set -e, todos los casos manejados; sin detener ni reiniciar al actualizar
ctl=$tmp/tlania-asterisk.ctl
for s in preinst postinst prerm postrm; do
    [ -f "$ctl/$s" ] || continue
    sh -n "$ctl/$s" && ok "$s parses" || bad "$s has a syntax error"
    head -1 "$ctl/$s" | grep -qx '#!/bin/sh' && ok "$s is #!/bin/sh" || bad "$s interpreter"
    grep -qx 'set -e' "$ctl/$s" && ok "$s set -e" || bad "$s lacks set -e"
done
grep -q 'systemd-sysusers' "$ctl/postinst" && ok "postinst creates the asterisk user" || bad "postinst lacks systemd-sysusers"
# el usuario debe existir antes del primer chown/statoverride
u=$(grep -n '^[[:space:]]*systemd-sysusers ' "$ctl/postinst" | head -1 | cut -d: -f1)
s=$(grep -n 'dpkg-statoverride --add' "$ctl/postinst" | head -1 | cut -d: -f1)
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
# lista de statoverride: postinst agrega y postrm (purge) elimina las mismas rutas; todas incluidas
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
