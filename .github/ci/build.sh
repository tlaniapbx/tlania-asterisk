#!/bin/bash
# Builds tlania-asterisk in an AlmaLinux 10 container and runs the repository tests.
#
#   sudo docker run --rm --privileged -v "$PWD":/src -w /src almalinux:10 bash .github/ci/build.sh
#
# The tarballs (Source0-Source5 of the spec) are downloaded before the build, into
# $SOURCES_CACHE when it is set (reused between runs), and checked against
# sources/tlania-asterisk.sha256; rpmbuild itself runs without network when the container
# allows it (unshare -n), which proves that the build downloads nothing.
# Output: $OUT, default ci-out/ (RPMs, SRPM, build log, rpmlint report).
set -uo pipefail
top=$(pwd)
out=${OUT:-$top/ci-out}
mkdir -p "$out"
spec=tlania-asterisk.spec
group() { echo "::group::$*"; }
endgroup() { echo "::endgroup::"; }
die() { echo "::error::$*"; exit 1; }

group "Build dependencies"
dnf -y -q install epel-release dnf-plugins-core || die "epel-release"
dnf config-manager --set-enabled crb || die "crb"
dnf -y -q install rpm-build rpmdevtools rpmlint systemd logrotate util-linux findutils || die "tools"
dnf -y -q builddep "$spec" || die "builddep"
endgroup

group "Sources"
src=$(rpm --eval '%{_sourcedir}')
mkdir -p "$src"
cache=${SOURCES_CACHE:-$src}
mkdir -p "$cache"
for url in $(spectool -l -S "$spec" | awk '$2 ~ /^https?:/ {print $2}'); do
    f=$(basename "$url")
    [ -f "$cache/$f" ] || curl -fsSL --retry 5 --retry-delay 5 -o "$cache/$f" "$url" || die "download $url"
    [ "$cache" = "$src" ] || cp -p "$cache/$f" "$src/"
done
cp -p sources/* "$src/"
(cd "$src" && sha256sum --check --strict tlania-asterisk.sha256) || die "sha256 mismatch"
endgroup

group "rpmbuild"
nonet=""
if unshare -n true 2>/dev/null; then nonet="unshare -n"; echo "rpmbuild runs without network"; fi
if ! $nonet rpmbuild -ba "$spec" > "$out/build.log" 2>&1; then
    tail -60 "$out/build.log"; endgroup; die "rpmbuild failed (ci-out/build.log)"
fi
find "$(rpm --eval '%{_rpmdir}')" "$(rpm --eval '%{_srcrpmdir}')" -name '*.rpm' -exec cp {} "$out/" \;
ls -l "$out"/*.rpm
endgroup

group "Tests"
fail=0
for t in tests/*_test.sh; do
    if bash "$t" "$(ls "$out"/tlania-asterisk-24*.x86_64.rpm | head -1)"; then echo "PASS $t"; else echo "FAIL $t"; fail=1; fi
done
endgroup

group "rpmlint"
rpmlint "$out"/*.rpm > "$out/rpmlint.txt" 2>&1 || true
tail -3 "$out/rpmlint.txt"
if grep -E 'invalid-license' "$out/rpmlint.txt"; then die "invalid license tag"; fi
endgroup
[ $fail = 0 ] || die "tests failed"
