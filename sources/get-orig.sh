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
#   OUTDIR/tlania-asterisk_<V>.orig-sounds-es-mx-<F>.tar.gz        core sounds, Spanish
#                                                     (Mexico), voice of Tania, format <F>
#   OUTDIR/tlania-asterisk_<V>.orig-sounds-es-mx-extra-<F>.tar.gz  extra sounds, same voice
#   (<F> = gsm, ulaw, alaw, g722: one small tarball per format, none over 20 MB)
#   OUTDIR/tlania-asterisk_<V>.orig-moh.tar.gz         music on hold, WAV
#   OUTDIR/tlania-asterisk-<V>/                        the unpacked tree plus debian/
# <V> is the upstream part of the version in debian/changelog. The unpacked tree is
# laid out as dpkg-source -x lays it out (a component tarball with a single top
# directory is unpacked without it). After this step the build needs no network:
#   cd OUTDIR/tlania-asterisk-<V> && dpkg-buildpackage -us -uc
#
# The Spanish voices of Tania (apbx-{core,extra}-sounds-es-<F>-current.tar.gz) are the
# release assets of the APBX voice project (APBX_RELEASE below). While that repository is private a
# download needs a GitHub token with read access in TLANIA_SOUNDS_TOKEN (sent only to
# api.github.com); without one, put the two tarballs in CACHEDIR, or point
# TLANIA_SOUNDS_DIR at a directory that holds them (e.g. the dist/ directory of an
# APBX checkout), from where they are copied into CACHEDIR. The SHA-256 check applies
# to every tarball whatever its origin.
set -eu

APBX_REPO=tlaniapbx/asterisk-sounds-es-mx
APBX_RELEASE=v1.0.0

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
        apbx-*-sounds-es-*-current.tar.gz)
            echo "https://github.com/$APBX_REPO/releases/download/$APBX_RELEASE/$1" ;;
        *) return 1 ;;
    esac
}

# download $1 (a file name) from $2 (its URL) to $3; assets of a private GitHub release
# need the API and a token
fetch() {
    case $1 in
        apbx-*)
            if [ -n "${TLANIA_SOUNDS_TOKEN:-}" ]; then
                # the token goes in a header file, never on a command line (ps)
                hdr=$(mktemp)
                (umask 077; printf 'Authorization: Bearer %s\n' "$TLANIA_SOUNDS_TOKEN" > "$hdr")
                api=https://api.github.com/repos/$APBX_REPO/releases/tags/$APBX_RELEASE
                asset=$(curl -fsSL --retry 5 -H "@$hdr" "$api" |
                    python3 -c 'import json, sys
for a in json.load(sys.stdin)["assets"]:
    if a["name"] == sys.argv[1]: print(a["url"])' "$1") || asset=
                if [ -z "$asset" ]; then
                    rm -f "$hdr"; echo "get-orig: $1 is not an asset of $APBX_REPO $APBX_RELEASE" >&2; return 1
                fi
                rc=0
                curl -fsSL --retry 5 --retry-delay 5 -H "@$hdr" -H 'Accept: application/octet-stream' \
                    -o "$3" "$asset" || rc=$?
                rm -f "$hdr"
                return $rc
            fi ;;
    esac
    curl -fsSL --retry 5 --retry-delay 5 -o "$3" "$2"
}

# Debian name of each upstream tarball (main tarball or component)
orig_of() {
    case $1 in
        "asterisk-$upstream.tar.gz") echo "tlania-asterisk_$upstream.orig.tar.gz" ;;
        pjproject-*.tar.bz2) echo "tlania-asterisk_$upstream.orig-pjproject.tar.bz2" ;;
        asterisk-core-sounds-en-gsm-*.tar.gz) echo "tlania-asterisk_$upstream.orig-sounds-en.tar.gz" ;;
        apbx-core-sounds-es-*-current.tar.gz)
            fmt=${1#apbx-core-sounds-es-}; echo "tlania-asterisk_$upstream.orig-sounds-es-mx-${fmt%-current.tar.gz}.tar.gz" ;;
        apbx-extra-sounds-es-*-current.tar.gz)
            fmt=${1#apbx-extra-sounds-es-}; echo "tlania-asterisk_$upstream.orig-sounds-es-mx-extra-${fmt%-current.tar.gz}.tar.gz" ;;
        asterisk-moh-opsound-wav-*.tar.gz) echo "tlania-asterisk_$upstream.orig-moh.tar.gz" ;;
        *) return 1 ;;
    esac
}

files=$(awk 'NF == 2 && $1 !~ /^#/ {print $2}' "$sums")
for f in $files; do
    orig_of "$f" >/dev/null || { echo "get-orig: no orig name for $f (wrong version in the checksum file?)" >&2; exit 1; }
    [ -f "$cache/$f" ] && continue
    if [ -n "${TLANIA_SOUNDS_DIR:-}" ] && [ -f "$TLANIA_SOUNDS_DIR/$f" ]; then
        echo "get-orig: copying $f from $TLANIA_SOUNDS_DIR"
        cp "$TLANIA_SOUNDS_DIR/$f" "$cache/$f"
        continue
    fi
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
