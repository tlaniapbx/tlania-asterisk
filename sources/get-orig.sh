#!/bin/sh
# Prepara el árbol de fuentes de Debian de tlania-asterisk (formato 3.0 (quilt)):
# los tarballs originales nombrados en sources/tlania-asterisk.sha256 se convierten en los tarballs orig,
# byte por byte, una vez verificado su SHA-256.
#
#   sources/get-orig.sh OUTDIR [CACHEDIR]
#
# Para cada línea de sources/tlania-asterisk.sha256 el tarball se toma de CACHEDIR
# (por omisión OUTDIR/upstream) o se descarga allí; luego `sha256sum --check --strict` se ejecuta sobre
# todos; cualquier diferencia detiene el script antes de escribir cualquier otra cosa. Después:
#   OUTDIR/tlania-asterisk_<V>.orig.tar.gz             asterisk-<V>.tar.gz
#   OUTDIR/tlania-asterisk_<V>.orig-pjproject.tar.bz2  pjproject (incluido)
#   OUTDIR/tlania-asterisk_<V>.orig-sounds-en.tar.gz   sonidos base, inglés, GSM
#   OUTDIR/tlania-asterisk_<V>.orig-moh.tar.gz         música en espera, WAV
#   OUTDIR/tlania-asterisk-<V>/                        el árbol desempaquetado más debian/
# <V> es la parte upstream de la versión en debian/changelog. El árbol desempaquetado se
# organiza como lo hace dpkg-source -x (un tarball de componente con un solo directorio
# superior se desempaqueta sin él). Después de este paso la compilación no necesita red:
#   cd OUTDIR/tlania-asterisk-<V> && dpkg-buildpackage -us -uc
#
# Los sonidos en español (la voz de Tania) son el paquete fuente tlania-sounds-es-mx desde
# 24.0.0-7; su propio sources/get-orig.sh los descarga.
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

# descarga $1 (un nombre de archivo) desde $2 (su URL) hacia $3
fetch() {
    curl -fsSL --retry 5 --retry-delay 5 -o "$3" "$2"
}

# Nombre en Debian de cada tarball upstream (tarball principal o componente)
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
# Desempaqueta como dpkg-source: se quita un único directorio superior; cualquier otro caso se conserva.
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
