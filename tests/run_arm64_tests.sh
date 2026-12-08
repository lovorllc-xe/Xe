#!/usr/bin/env bash
# Builds every test for -p linux-arm64 and runs it, comparing its output with the x86-64 build's. On an x86-64
# machine it runs the ARM64 programs with qemu-aarch64 (set QEMU to its path; QEMU_LD_PREFIX or SYSROOT to an AArch64
# glibc for tests that load shared libraries). On an AArch64 machine the programs run directly and the comparison is
# skipped (the default target there is linux-arm64 already, so run_tests.sh covers it).
set -u
script_dir="$(cd "$(dirname "$0")" && pwd)"
project_dir="$(dirname "$script_dir")"
xe_command="${XE:-$project_dir/build/xe}"
export XE_HOME="${XE_HOME:-$project_dir}"
qemu="${QEMU:-$(command -v qemu-aarch64 || command -v qemu-aarch64-static || true)}"
if [ -z "$qemu" ]; then echo "qemu-aarch64 not found (install qemu-user or set QEMU)" >&2; exit 2; fi
runner=("$qemu")
if [ -n "${SYSROOT:-}" ]; then runner+=(-L "$SYSROOT"); fi
temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/xe-arm64tests.XXXXXX")"
trap 'rm -rf "$temp_dir"' EXIT
ulimit -c 0
passed=0; failed=0
for source_file in "$script_dir"/*.xe; do
    name="$(basename "$source_file" .xe)"
    "$xe_command" --build "$source_file" -o "$temp_dir/$name" -q >/dev/null 2>&1
    (cd "$script_dir" && timeout 300 "$temp_dir/$name" </dev/null >"$temp_dir/$name.x86" 2>&1)
    if ! "$xe_command" --build "$source_file" -p linux-arm64 -o "$temp_dir/$name.arm" -q >"$temp_dir/$name.log" 2>&1; then
        printf '[FAILED] %s: arm64 build failed\n' "$name"; cat "$temp_dir/$name.log" >&2; failed=$((failed+1)); continue
    fi
    (cd "$script_dir" && timeout 900 "${runner[@]}" "$temp_dir/$name.arm" </dev/null >"$temp_dir/$name.a64" 2>&1)
    if cmp -s "$temp_dir/$name.x86" "$temp_dir/$name.a64"; then
        printf '[PASSED] %s\n' "$name"; passed=$((passed+1))
    else
        printf '[FAILED] %s: output differs from x86-64\n' "$name"; diff "$temp_dir/$name.x86" "$temp_dir/$name.a64" | head -6 >&2; failed=$((failed+1))
    fi
done
printf '\nARM64 tests: %d passed, %d failed\n' "$passed" "$failed"
((failed == 0))
