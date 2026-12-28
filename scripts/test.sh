#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."
sdk=${NIL_SDK:-"$PWD/.execute/djinn-runtime/nil-sdk/bin"}
mkdir -p build
work=$(mktemp -d "$PWD/build/rite.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
scripts/build.sh "$work/plan.nil"
vm=("$sdk/nilinterpreter" --no-ai --strict-bounds "$work/plan.nil" --)
tested=0
run() {
    local status=$1 rc=0
    shift
    "${vm[@]}" "$@" >"$work/out" 2>"$work/error" || rc=$?
    if (( rc != status )) || { (( status != 0 )) && [[ -s $work/out || ! -s $work/error ]]; }; then
        printf 'Expected %d, got %d for %s\n' "$status" "$rc" "$*" >&2
        cat "$work/out" "$work/error" >&2
        exit 1
    fi
    tested=$((tested+1))
}
first=tests/initial.covenant
latest=tests/update.covenant
run 0 verify "$first"
grep -Fxq 'verified tools stable linux-x86-64 sequence 1 packages 2' "$work/out"
run 0 plan - "$first"
grep -Fxq 'plan 0 -> 1 | add 2 change 0 keep 0 remove 0' "$work/out"
run 0 plan "$first" "$latest"
diff -u - "$work/out" <<'EXPECTED'
change nilf-compiler v1-rc.1 -> v1
keep nilf-interpreter v1
plan 1 -> 2 | add 0 change 1 keep 1 remove 0
EXPECTED
run 0 rollback "$latest" "$first"
grep -Fxq 'rollback 2 -> 1 | add 0 change 1 keep 1 remove 0' "$work/out"
run 1 plan "$latest" "$first"
run 1 plan "$latest" "$latest"
run 1 rollback - "$first"
run 2 verify
run 2 verify "$first" extra
run 2 install "$first" "$latest"
run 2
run 1 verify "$work/absent"
run 1 verify "$work"
ln -s "$PWD/$first" "$work/indirect"
run 1 verify "$work/indirect"
p="$work/candidate"
d=$(printf '%064d' 0)
header='covenant-1 tools stable linux-x86-64 3'
row="a v1 vm 1 $d -"
sample() {
    printf '%s\n' "$header" "$@" >"$p"
}
bad() { sample "$@"; run 1 verify "$p"; }
bad
bad ""
bad "$row" "$row"
bad "b v1 vm 1 $d -" "$row"
bad "$row "
bad " $row"
bad "$row x"
bad "a  v1 vm 1 $d -"
bad "a v1 vm 1 $d a@vm"
bad "a v1 vm 1 $d b@vm" "b v1 vm 1 $d a@vm"
bad "$row" "b v1 vm 1 $d c@vm" "c v1 vm 1 $d b@vm"
bad "$row" "b v1 vm 1 $d a@vm,a@vm"
bad "a v1 vm 1 $d b@vm"
bad "$row" "b v1 vm 1 $d a@api"
for requires in ',' '@vm' 'a@' 'a' 'a@vm,' ',a@vm' 'a@vm@vm' 'a@vm,-'; do
    bad "$row" "b v1 vm 1 $d $requires"
done
for value in A 1x -a a.b a_b '/tmp' "$(printf 'a%064d' 0)"; do
    bad "$value v1 vm 1 $d -"
    bad "a v1 $value 1 $d -"
done
for value in 0 01 +1 -1 536870913 18446744073709551617; do bad "a v1 vm $value $d -"; done
for value in 1 v v0 v01 V1 v+1 v1.0 v1-rc v1-rc. v1-rc.0 v1-rc.01 v1-rc.1-rc.2; do bad "a $value vm 1 $d -"; done
for value in "${d:1}" "0$d" "A${d:1}" "g${d:1}"; do bad "a v1 vm 1 $value -"; done
for value in 0 01 -1 2147483648 9999999999999999999999; do
    printf 'covenant-1 tools stable linux %s\n%s\n' "$value" "$row" >"$p"
    run 1 verify "$p"
done
for change in 's/covenant-1/covenant-2/' 's/ tools/ Tools/' 's/ stable/  stable/' 's/ linux/ 9linux/' 's/ 2$/ 2 /'; do
    sed "$change" "$latest" >"$p"
    run 1 verify "$p"
done
for change in 's/tools/device/' 's/stable/canary/' 's/linux/bsd/'; do
    sed "$change" "$latest" >"$p"
    run 1 plan "$first" "$p"
    run 1 rollback "$first" "$p"
done
for change in 's/ 5 / 7 /' 's/ 222/ 322/' 's/ vm / api /;s/@vm/@api/' 's/ nilf-interpreter@vm/ -/;s/ v1 cli/ v1-rc.1 cli/'; do
    sed "$change" "$latest" >"$p"
    run 1 plan "$first" "$p"
done
for byte in 000 015 011 177 200 377; do
    printf '%s\n%s%b\n' "$header" "$row" "\\$byte" >"$p"
    run 1 verify "$p"
done
printf '%s\n%s' "$header" "$row" >"$p"
run 1 verify "$p"
: >"$p"
run 1 verify "$p"
sample "$row"
run 0 plan "$latest" "$p"
grep -Fxq 'plan 2 -> 3 | add 1 change 0 keep 0 remove 2' "$work/out"
sample "a v2-rc.1 vm 1 $d -"
run 0 plan - "$p"
for release in 'v2 v10' 'v1-rc.9 v1-rc.10' 'v1-rc.1 v1' 'v1 v2-rc.1' 'v99999999999999999999 v100000000000000000000'; do
    printf 'covenant-1 tools stable linux-x86-64 1\na %s vm 1 %s -\n' "${release% *}" "$d" >"$work/from"
    sample "a ${release#* } vm 1 $d -"
    run 0 plan "$work/from" "$p"
    sed '1s/ 1$/ 4/' "$work/from" >"$work/later"
    run 1 plan "$p" "$work/later"
done
# A demand for a newer ABI and its provider can move together.
sed 's/ vm / api /;s/@vm/@api/;s/ v1 vm / v2 vm /;s/ v1 api / v2 api /' "$latest" >"$p"
run 0 plan "$first" "$p"
grep -Fxq 'plan 1 -> 2 | add 0 change 2 keep 0 remove 0' "$work/out"
printf 'covenant-1 t c p 2147483647\n' >"$p"
for ((i=0;i<128;i++)); do
    if (( i == 127 )); then need=-; else printf -v need 'pkg%03d@vm' "$((i+1))"; fi
    printf 'pkg%03d v1 vm 536870912 %s %s\n' "$i" "$d" "$need" >>"$p"
done
run 0 verify "$p"
sed 's/ -$/ pkg000@vm/' "$p" >"$work/cycle"
run 1 verify "$work/cycle"
printf 'pkg128 v1 vm 1 %s -\n' "$d" >>"$p"
run 1 verify "$p"
head -c 65537 /dev/zero >"$p"
run 1 verify "$p"
grep -q '65536 bytes' "$work/error"
echo "Covenant plan passed $tested CLI cases"
