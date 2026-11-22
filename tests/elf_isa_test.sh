#!/bin/bash
# x86-64-v1 check of the built tlania-asterisk packages (D22, S-AST): disassembles every
# ELF file of every .deb with objdump and fails on any instruction above the x86-64
# baseline (SSE3/SSSE3/SSE4.x/POPCNT/CMPXCHG16B of v2, AVX/BMI/MOVBE/FMA of v3, AVX-512,
# and AES/PCLMUL/SHA/RDRAND, which qemu64 lacks too).
# Positive control first: an object assembled here with one instruction of each class
# must be flagged for every one of them, otherwise the scan itself is broken.
#
# Usage: TLANIA_DEB_DIR=<dir with the .deb files> tests/elf_isa_test.sh
#        (or the directory as first argument). Needs binutils (objdump, as).
# tzcnt is reported apart: GCC emits "rep bsf" for generic x86-64 (it runs as bsf on CPUs
# without BMI1) and objdump prints that encoding as tzcnt; it is legal on v1.
set -uo pipefail
dir=${1:-${TLANIA_DEB_DIR:-}}
[ -n "$dir" ] && [ -d "$dir" ] || { echo "FAIL: TLANIA_DEB_DIR is not set or not a directory"; exit 1; }
command -v objdump >/dev/null && command -v as >/dev/null || { echo "FAIL: objdump/as (binutils) not installed"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# instruction mnemonics (after prefixes) that need more than x86-64-v1
above_v1='^(v[a-z0-9]+|popcnt|crc32[bwlq]?|cmpxchg16b|lddqu|hadd[ps][sd]|hsub[ps][sd]|addsubp[sd]|movddup|movs[hl]dup|fisttp[sl]?|monitor|mwait'\
'|pshufb|palignr|phadd[swd]+|phsub[swd]+|pmaddubsw|pmulhrsw|psign[bwd]|pabs[bwd]'\
'|ptest|pblend[vwb]+|blendv?p[sd]|pmulld|pmuldq|pmin(sb|sd|uw|ud)|pmax(sb|sd|uw|ud)|pextr[bdq]|pinsr[bdq]|pmov[sz]x[bwdq]+'\
'|packusdw|pcmpeqq|round[ps][sd]|dpp[sd]|insertps|extractps|movntdqa|mpsadbw|phminposuw'\
'|pcmp[ei]str[im]|pcmpgtq|movbe|lzcnt|andn|bextr|blsi|blsmsk|blsr|bzhi|mulx|pdep|pext|rorx|sarx|shlx|shrx'\
'|aes[a-z0-9]*|pclmul[a-z]*|sha(1|256)[a-z0-9]*|rdrand|rdseed|adcx|adox|xgetbv|kmov[bwdq]|kand[a-z]*)$'

# prints "<mnemonic>" for each instruction of an ELF file (prefixes skipped)
mnemonics() {
    objdump -d --no-show-raw-insn "$1" 2>/dev/null | awk -F'\t' '
        NF >= 2 && $1 ~ /^ *[0-9a-f]+:$/ {
            n = split($2, w, /[ ,]+/); i = 1
            while (i < n && w[i] ~ /^(rep|repz|repe|repnz|repne|lock|data16|addr32|notrack|bnd|cs|ds|es|fs|gs|ss|xacquire|xrelease)$/) i++
            if (w[i] != "") print w[i]
        }'
}

# --- positive control ------------------------------------------------------------------
cat > "$tmp/probe.s" <<'EOF'
    .text
    popcnt %rdi, %rax
    crc32q %rdi, %rax
    pshufb %xmm1, %xmm0
    ptest %xmm1, %xmm0
    pcmpestri $0, %xmm1, %xmm0
    movbe (%rdi), %eax
    lzcnt %edi, %eax
    bextr %esi, %edi, %eax
    shlx %esi, %edi, %eax
    pdep %esi, %edi, %eax
    vpaddd %ymm1, %ymm2, %ymm0
    vfmadd231ps %xmm1, %xmm2, %xmm0
    cmpxchg16b (%rdi)
    paddd %xmm1, %xmm0
    pextrw $1, %xmm1, %eax
    ret
EOF
as --64 -o "$tmp/probe.o" "$tmp/probe.s" || { echo "FAIL: cannot assemble the control"; exit 1; }
hits=$(mnemonics "$tmp/probe.o" | grep -cE "$above_v1")
legal=$(mnemonics "$tmp/probe.o" | grep -vE "$above_v1" | sort | xargs)
if [ "$hits" = 13 ] && [ "$legal" = "paddd pextrw ret" ]; then
    echo "PASS control: 13/13 above-v1 instructions flagged, SSE2 paddd/pextrw and ret not flagged"
else
    echo "FAIL control: flagged $hits of 13, unflagged: $legal"; exit 1
fi

# --- scan of the packages ----------------------------------------------------------------
n_deb=0 n_elf=0 n_insn=0 bad_files=0 tz_files=0
for deb in "$dir"/*.deb; do
    [ -f "$deb" ] || continue
    n_deb=$((n_deb + 1))
    x=$tmp/x/$(basename "$deb" .deb); mkdir -p "$x"
    dpkg-deb -x "$deb" "$x"
    while IFS= read -r -d '' f; do
        [ "$(head -c 4 "$f" | od -An -tx1 | tr -d ' ')" = 7f454c46 ] || continue
        n_elf=$((n_elf + 1))
        mnemonics "$f" > "$tmp/m"
        n_insn=$((n_insn + $(wc -l < "$tmp/m")))
        found=$(grep -E "$above_v1" "$tmp/m" | sort | uniq -c | xargs)
        if [ -n "$found" ]; then
            bad_files=$((bad_files + 1)); echo "FAIL ${f#"$x"} ($(basename "$deb")): $found"
        fi
        grep -qx tzcnt "$tmp/m" && tz_files=$((tz_files + 1))
    done < <(find "$x" -type f -print0)
done
echo "scanned $n_deb packages, $n_elf ELF files, $n_insn instructions; files with above-v1 instructions: $bad_files; files with tzcnt (rep bsf, legal): $tz_files"
[ "$n_elf" -gt 0 ] || { echo "FAIL: no ELF file found"; exit 1; }
[ "$bad_files" = 0 ] && echo "PASS: no instruction above x86-64-v1 in any shipped ELF file"
[ "$bad_files" = 0 ]
