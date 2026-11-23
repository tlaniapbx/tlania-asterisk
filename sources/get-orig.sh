#!/bin/sh
# Prepares the Debian source tree of tlania-asterisk (format 3.0 (quilt), decision D41):
# the upstream tarballs named in sources/tlania-asterisk.sha256 become the orig tarballs,
# byte for byte, after their SHA-256 is checked.
#
#   sources/get-orig.sh OUTDIR [CACHEDIR]
#
# For every line of sources/tlania-asterisk.sha256 the tarball is taken from CACHEDIR
# (default OUTDIR/upstream) or downloaded there, then `sha256sum --check --strict` runs on
# all of them; any mismatch stops the script before anything else is written. Then:
#   OUTDIR/tlania-asterisk_<V>.orig.tar.gz             asterisk-<V>.tar.gz
#   OUTDIR/tlania-asterisk_<V>.orig-pjproject.tar.bz2  pjproject (bundled, D27)
#   OUTDIR/tlania-asterisk_<V>.orig-sounds-en.tar.gz   core sounds, English, GSM
#   OUTDIR/tlania-asterisk_<V>.orig-moh.tar.gz         music on hold, WAV
#   OUTDIR/tlania-asterisk-<V>/                        the unpacked tree plus debian/
# <V> is the upstream part of the version in debian/changelog. The unpacked tree is
# laid out as dpkg-source -x lays it out (a component tarball with a single top
# directory is unpacked without it). After this step the build needs no network:
#   cd OUTDIR/tlania-asterisk-<V> && dpkg-buildpackage -us -uc
#
# The Spanish sounds (the voice of Tania) are the source package tlania-sounds-es-mx since
# 24.0.0-7 (FX-29); its own sources/get-orig.sh fetches them.
set -eu

top=$(cd "$(dirname "$0")/.." && pwd)
sums=$top/sources/tlania-asterisk.sha256
[ $# -ge 1 ] || { sed -n '2,/^set /p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 2; }
out=$1
mkdir -p "$out"
out=$(cd "$out" && pwd)
cache=${2:-$out/upstream}
mkdir -p "$cache"

version=$(sed -n '1s/^tlania-asterisk (\([^)]*\)).*/\1/p' "$top/debian/changelog")
[ -n "$version" ] || { echo "get-orig: cannot read the version from debian/changelog" >&2; exit 1; }
upstream=${version%-*}
upstream=${upstream#*:}

url_of() {
    case $1 in
        asterisk-[0-9]*) echo "https://downloads.asterisk.org/pub/telephony/asterisk/releases/$1" ;;
        pjproject-*)
            v=${1#pjproject-}; v=${v%.tar.bz2}
            echo "https://raw.githubusercontent.com/asterisk/third-party/master/pjproject/$v/$1" ;;
        asterisk-core-sounds-*|asterisk-moh-*)
            echo "https://downloads.asterisk.org/pub/telephony/sounds/releases/$1" ;;
        *) return 1 ;;
    esac
}

# download $1 (a file name) from $2 (its URL) to $3
fetch() {
    curl -fsSL --retry 5 --retry-delay 5 -o "$3" "$2"
}

# Debian name of each upstream tarball (main tarball or component)
orig_of() {
    case $1 in
        "asterisk-$upstream.tar.gz") echo "tlania-asterisk_$upstream.orig.tar.gz" ;;
        pjproject-*.tar.bz2) echo "tlania-asterisk_$upstream.orig-pjproject.tar.bz2" ;;
        asterisk-core-sounds-en-gsm-*.tar.gz) echo "tlania-asterisk_$upstream.orig-sounds-en.tar.gz" ;;
        asterisk-moh-opsound-wav-*.tar.gz) echo "tlania-asterisk_$upstream.orig-moh.tar.gz" ;;
        *) return 1 ;;
    esac
}

files=$(awk 'NF == 2 && $1 !~ /^#/ {print $2}' "$sums")
for f in $files; do
    orig_of "$f" >/dev/null || { echo "get-orig: no orig name for $f (wrong version in the checksum file?)" >&2; exit 1; }
    [ -f "$cache/$f" ] && continue
    url=$(url_of "$f") || { echo "get-orig: no download URL for $f" >&2; exit 1; }
    echo "get-orig: downloading $url"
    fetch "$f" "$url" "$cache/$f.part"
    mv "$cache/$f.part" "$cache/$f"
done
echo "get-orig: checking $sums"
(cd "$cache" && sha256sum --check --strict "$sums")

for f in $files; do
    cp -p "$cache/$f" "$out/$(orig_of "$f")"
done

tree=$out/tlania-asterisk-$upstream
rm -rf "$tree"
mkdir -p "$tree"
# Unpack like dpkg-source: a single top directory is stripped, anything else is kept.
unpack() {
    tarball=$1 dest=$2
    mkdir -p "$dest"
    tops=$(tar -tf "$tarball" | sed -e 's|^\./||' -e 's|/.*||' | grep -v '^$' | sort -u)
    if [ "$(printf '%s\n' "$tops" | wc -l)" -eq 1 ] && tar -tf "$tarball" | grep -q "^\(\./\)\{0,1\}$tops/"; then
        tar -xf "$tarball" -C "$dest" --strip-components=1
    else
        tar -xf "$tarball" -C "$dest"
    fi
}
unpack "$out/tlania-asterisk_$upstream.orig.tar.gz" "$tree"
for f in "$out"/tlania-asterisk_"$upstream".orig-*.tar.*; do
    comp=${f##*.orig-}
    comp=${comp%%.tar.*}
    unpack "$f" "$tree/$comp"
done
cp -a "$top/debian" "$tree/"
echo "get-orig: source tree ready in $tree"
