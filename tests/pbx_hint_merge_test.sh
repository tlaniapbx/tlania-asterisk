#!/bin/bash
# Prueba de comportamiento de debian/patches/pbx-bypass-no-includes.patch sobre el Asterisk instalado.
#
# Al recargar el plan de marcado, si una sugerencia (hint) del plan anterior ya no existe en el nuevo,
# Asterisk la busca en el contexto nuevo (pbx_find_extension con "bypass"). Con bypass la búsqueda
# siempre mira el mismo contexto, pero seguía sus include => sin detectar que ya estuvo ahí, hasta
# llenar la pila de 512: en un contexto con dos include cada recarga registraba 513 veces
#   WARNING pbx.c: Maximum PBX stack (512) exceeded. Too many includes?
# (visto en el laboratorio). La prueba arranca un Asterisk propio (sin red: solo pbx_config, directorios en un
# temporal, otro socket de control), quita una sugerencia de un contexto con dos include y recarga.
#
# Uso: bash tests/pbx_hint_merge_test.sh   (ASTERISK=/ruta/al/binario; SKIP si no está instalado)
set -uo pipefail
ast=${ASTERISK:-/usr/sbin/asterisk}
moddir=${ASTERISK_MODDIR:-/usr/lib/asterisk/modules}
# la documentación XML (astdatadir/documentation) hace falta para que arranque stasis; solo se lee
datadir=${ASTERISK_DATADIR:-/var/lib/asterisk}
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $*"; }
bad() { fail=$((fail+1)); echo "FAIL $*"; }
if [ ! -x "$ast" ] || [ ! -e "$moddir/pbx_config.so" ]; then
    echo "SKIP $ast or $moddir/pbx_config.so is not installed"; exit 0
fi

tmp=$(mktemp -d)
conf=$tmp/etc/asterisk.conf
cli() { "$ast" -C "$conf" -rx "$1" 2>/dev/null; }
# la consola remota a veces responde vacío mientras la recarga termina: se reintenta hasta 5 s
eventually() { local _; for _ in $(seq 1 25); do "$@" && return 0; sleep 0.2; done; return 1; }
shows() { cli "$1" | grep -qE "$2"; }
cleanup() { cli 'core stop now' >/dev/null; sleep 1; rm -rf "$tmp"; }
trap cleanup EXIT
mkdir -p "$tmp"/{etc,run,log,spool,lib,db}
cat > "$conf" <<EOF
[directories]
astetcdir => $tmp/etc
astmoddir => $moddir
astvarlibdir => $tmp/lib
astdbdir => $tmp/db
astkeydir => $tmp/lib
astdatadir => $datadir
astagidir => $tmp/lib
astspooldir => $tmp/spool
astrundir => $tmp/run
astlogdir => $tmp/log
astsbindir => $(dirname "$ast")
[options]
cache_record_files = no
EOF
printf '[modules]\nautoload = no\nload => pbx_config.so\n' > "$tmp/etc/modules.conf"
printf '[logfiles]\nmessages => notice,warning,error\n' > "$tmp/etc/logger.conf"
dialplan() { # $1: hint line or empty
    cat > "$tmp/etc/extensions.conf" <<EOF
[inc-a]
exten => 100,1,NoOp(a)
[inc-b]
exten => 200,1,NoOp(b)
[two-includes]
include => inc-a
include => inc-b
$1
exten => 9999,1,NoOp(test)
exten => 9999,n(lbl),NoOp(label)
exten => 9999,lbl+2,NoOp(after-label)
EOF
}

dialplan 'exten => 9999,hint,Custom:pbxtest'
"$ast" -C "$conf" -F >/dev/null 2>&1
for _ in $(seq 1 50); do cli 'core waitfullybooted' >/dev/null && break; sleep 0.2; done
eventually shows 'core show hints' '9999@two-includes' && ok "the hint is loaded" || bad "the hint is not loaded: $(cli 'core show hints')"

dialplan ''
cli 'dialplan reload' >/dev/null
eventually shows 'core show hints' 'There are no registered dialplan hint' && ok "the hint is gone after the reload" || bad "the hint is still there after the reload: $(cli 'core show hints')"
eventually shows 'dialplan show 9999@two-includes' 'NoOp\(test\)' && ok "the context still has its extension" || bad "the reloaded dialplan is wrong"
eventually shows 'dialplan show 100@two-includes' 'NoOp\(a\)' && ok "includes still resolve" || bad "includes do not resolve"
# una prioridad relativa a una etiqueta (pbx_config la resuelve con la misma búsqueda restringida)
eventually shows 'dialplan show 9999@two-includes' '^ +4\. NoOp\(after-label\)' && ok "a priority relative to a label still resolves" \
    || bad "label priority: $(cli 'dialplan show 9999@two-includes')"
n=$(grep -c 'Maximum PBX stack' "$tmp/log/messages" 2>/dev/null)
[ "${n:-0}" = 0 ] && ok "no 'Maximum PBX stack' warning when a hint is removed" || bad "'Maximum PBX stack' logged $n times"

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
