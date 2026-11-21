#!/bin/bash
# Module list of the tlania-asterisk RPM against the reference server.
#
# tests/expected-modules.txt        modules the reference VM loads (`module show`,
#                                   docs/baseline/vm-2026-11/asterisk.txt of tlania-distro)
# tests/expected-extra-modules.txt  modules the same build installs but the VM does not
#                                   load, one per line with the reason after "#"
# The .so files under /usr/lib64/asterisk/modules in the RPM must be exactly the union.
# Usage: module_list_test.sh [path/to/tlania-asterisk-24*.x86_64.rpm]
#        (default: the main package in ci-out/)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
rpm=${1:-$(ls "$here"/../ci-out/tlania-asterisk-24*.x86_64.rpm 2>/dev/null | head -1)}
if [ -z "$rpm" ] || [ ! -f "$rpm" ]; then
    echo "FAIL: no RPM given and none in ci-out/ (build it first)"; exit 1
fi
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
strip() { sed -e 's/#.*//' -e 's/[[:space:]]//g' "$1" | grep -v '^$' | sort -u; }
strip "$here/expected-modules.txt" > "$tmp/loaded"
strip "$here/expected-extra-modules.txt" > "$tmp/extra"
sort -u "$tmp/loaded" "$tmp/extra" > "$tmp/expected"
rpm -qlp "$rpm" 2>/dev/null | sed -n 's|^/usr/lib64/asterisk/modules/\([^/]*\.so\)$|\1|p' | sort -u > "$tmp/actual"
echo "VM loads: $(wc -l < "$tmp/loaded"); expected extra: $(wc -l < "$tmp/extra"); RPM ships: $(wc -l < "$tmp/actual")"
rc=0
missing=$(comm -23 "$tmp/loaded" "$tmp/actual")
if [ -n "$missing" ]; then
    rc=1; echo "FAIL: modules the VM loads but the RPM lacks:"; echo "$missing" | sed 's/^/  /'
fi
gone=$(comm -23 "$tmp/extra" "$tmp/actual")
if [ -n "$gone" ]; then
    rc=1; echo "FAIL: listed as extra but not in the RPM (update expected-extra-modules.txt):"; echo "$gone" | sed 's/^/  /'
fi
unexpected=$(comm -13 "$tmp/expected" "$tmp/actual")
if [ -n "$unexpected" ]; then
    rc=1; echo "FAIL: modules in the RPM that the VM does not load and are not listed as extra:"; echo "$unexpected" | sed 's/^/  /'
fi
[ $rc = 0 ] && echo "PASS: RPM module list = VM modules + listed extras"
exit $rc
