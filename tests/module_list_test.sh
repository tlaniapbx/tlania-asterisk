#!/bin/bash
# Lista de módulos de los paquetes .deb de tlania-asterisk frente al servidor de referencia.
#
# tests/expected-modules.txt        módulos que carga la máquina virtual de referencia (`module show`,
#                                   docs/baseline/vm-2026-11/asterisk.txt de tlania-distro)
# tests/expected-extra-modules.txt  módulos que la misma construcción instala pero que la máquina virtual no
#                                   carga, uno por línea con el motivo después de "#"; las líneas
#                                   cuyo motivo comienza con "dahdi:" son los módulos del
#                                   paquete opcional tlania-asterisk-dahdi
# Los archivos .so bajo /usr/lib/asterisk/modules en tlania-asterisk + tlania-asterisk-odbc
# (+ tlania-asterisk-dahdi cuando se construyó) deben ser exactamente la unión.
# Uso: TLANIA_DEB_DIR=<directorio con los archivos .deb> tests/module_list_test.sh
#        (o el directorio como primer argumento). Falla, nunca omite, si no hay paquetes.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=${1:-${TLANIA_DEB_DIR:-}}
[ -n "$dir" ] && [ -d "$dir" ] || { echo "FAIL: TLANIA_DEB_DIR is not set or not a directory"; exit 1; }
main=$(ls "$dir"/tlania-asterisk_*_amd64.deb 2>/dev/null | head -1)
odbc=$(ls "$dir"/tlania-asterisk-odbc_*_amd64.deb 2>/dev/null | head -1)
dahdi=$(ls "$dir"/tlania-asterisk-dahdi_*_amd64.deb 2>/dev/null | head -1)
[ -n "$main" ] && [ -n "$odbc" ] || { echo "FAIL: tlania-asterisk or tlania-asterisk-odbc .deb missing in $dir"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
strip() { sed -e 's/#.*//' -e 's/[[:space:]]//g' | grep -v '^$' | sort -u; }
strip < "$here/expected-modules.txt" > "$tmp/loaded"
if [ -n "$dahdi" ]; then
    strip < "$here/expected-extra-modules.txt" > "$tmp/extra"
else
    grep -v '#[[:space:]]*dahdi:' "$here/expected-extra-modules.txt" | strip > "$tmp/extra"
fi
sort -u "$tmp/loaded" "$tmp/extra" > "$tmp/expected"
for d in $main $odbc $dahdi; do dpkg-deb -c "$d"; done \
    | awk '{print $6}' | sed -n 's|^\./usr/lib/asterisk/modules/\([^/]*\.so\)$|\1|p' | sort -u > "$tmp/actual"
echo "VM loads: $(wc -l < "$tmp/loaded"); expected extra: $(wc -l < "$tmp/extra"); packages ship: $(wc -l < "$tmp/actual") (dahdi package: ${dahdi:+yes}${dahdi:-no})"
rc=0
missing=$(comm -23 "$tmp/loaded" "$tmp/actual")
if [ -n "$missing" ]; then
    rc=1; echo "FAIL: modules the VM loads but the packages lack:"; echo "$missing" | sed 's/^/  /'
fi
gone=$(comm -23 "$tmp/extra" "$tmp/actual")
if [ -n "$gone" ]; then
    rc=1; echo "FAIL: listed as extra but not in the packages (update expected-extra-modules.txt):"; echo "$gone" | sed 's/^/  /'
fi
unexpected=$(comm -13 "$tmp/expected" "$tmp/actual")
if [ -n "$unexpected" ]; then
    rc=1; echo "FAIL: modules in the packages that the VM does not load and are not listed as extra:"; echo "$unexpected" | sed 's/^/  /'
fi
[ $rc = 0 ] && echo "PASS: package module list = VM modules + listed extras"
exit $rc
