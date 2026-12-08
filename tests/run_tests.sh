#!/usr/bin/env bash
set -Eeuo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "$script_dir/.." && pwd)"
# tests find their fixtures relative to the repository (tests/fixtures/...), wherever this is started from
cd -- "$project_dir"
xe_command="${XE:-xe}"
temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/xe-tests.XXXXXX")"

cleanup() {
    rm -rf -- "$temp_dir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

format_duration() {
    local elapsed_ns="$1"
    if ((elapsed_ns >= 1000000000)); then
        awk -v ns="$elapsed_ns" 'BEGIN { printf "%.2f s", ns / 1000000000 }'
    elif ((elapsed_ns >= 1000000)); then
        awk -v ns="$elapsed_ns" 'BEGIN { printf "%.2f ms", ns / 1000000 }'
    elif ((elapsed_ns >= 1000)); then
        awk -v ns="$elapsed_ns" 'BEGIN { printf "%.2f μs", ns / 1000 }'
    else
        printf '%s ns' "$elapsed_ns"
    fi
}

if ! command -v "$xe_command" >/dev/null 2>&1; then
    printf '[FAILED] Xe compiler not found: %s\n' "$xe_command" >&2
    printf 'Set XE to the compiler path or add xe to PATH.\n' >&2
    exit 127
fi

mapfile -d '' test_files < <(find "$script_dir" -type f -name '*.xe' -not -path "$script_dir/errors/*" -not -path "$script_dir/crashes/*" -print0 | sort -z)
# tests/crashes/*.xe must build, then stop with a nonzero status and the message on their first line
mapfile -d '' crash_files < <(find "$script_dir/crashes" -type f -name '*.xe' -print0 2>/dev/null | sort -z)
# tests/errors/*.xe must fail to compile with the message on their first line ("// expect: <part of the message>")
mapfile -d '' error_files < <(find "$script_dir/errors" -type f -name '*.xe' -print0 2>/dev/null | sort -z)
if ((${#test_files[@]} == 0)); then
    printf '[FAILED] No .xe tests found in %s\n' "$script_dir" >&2
    exit 1
fi

passed=0
failed=0
skipped=0
for source_file in "${test_files[@]}"; do
    test_name="$(basename -- "$source_file")"
    executable="$temp_dir/${test_name%.xe}.xee"
    build_log="$temp_dir/${test_name}.build.log"
    run_log="$temp_dir/${test_name}.run.log"
    expected_output="$temp_dir/${test_name}.expected"
    started_ns="$(date +%s%N)"

    if ! "$xe_command" --build "$source_file" --library-path "$project_dir/libraries" -o "$executable" >"$build_log" 2>&1; then
        finished_ns="$(date +%s%N)"
        elapsed="$(format_duration "$((finished_ns - started_ns))")"
        printf '[FAILED] %s — compile failed, time %s\n' "$test_name" "$elapsed"
        cat "$build_log" >&2
        failed=$((failed + 1))
        continue
    fi

    if ! "$executable" >"$run_log" 2>&1; then
        finished_ns="$(date +%s%N)"
        elapsed="$(format_duration "$((finished_ns - started_ns))")"
        printf '[FAILED] %s — execution failed, time %s\n' "$test_name" "$elapsed"
        cat "$run_log" >&2
        failed=$((failed + 1))
        continue
    fi

    case "$test_name" in
        test_io.xe)
            printf 'Xe IO integration test\nsecond output line\n' >"$expected_output"
            if ! cmp -s -- "$expected_output" "$run_log"; then
                finished_ns="$(date +%s%N)"
                elapsed="$(format_duration "$((finished_ns - started_ns))")"
                printf '[FAILED] %s — output mismatch, time %s\n' "$test_name" "$elapsed"
                printf '%s\n' 'Expected:' >&2
                cat "$expected_output" >&2
                printf '%s\n' 'Received:' >&2
                cat "$run_log" >&2
                failed=$((failed + 1))
                continue
            fi
            ;;
    esac

    finished_ns="$(date +%s%N)"
    elapsed="$(format_duration "$((finished_ns - started_ns))")"
    printf '[PASSED] %s — time %s\n' "$test_name" "$elapsed"
    passed=$((passed + 1))
done

diagnostics_passed=0
for source_file in "${error_files[@]}"; do
    test_name="errors/$(basename -- "$source_file")"
    expected="$(head -n 1 -- "$source_file" | sed 's|^// expect: ||')"
    build_log="$temp_dir/error.build.log"
    if "$xe_command" --check "$source_file" --library-path "$project_dir/libraries" >"$build_log" 2>&1; then
        printf '[FAILED] %s — compiled, but should fail with: %s\n' "$test_name" "$expected"
        failed=$((failed + 1))
    elif ! grep -qF -- "$expected" "$build_log"; then
        printf '[FAILED] %s — expected the message: %s\n' "$test_name" "$expected"
        cat "$build_log" >&2
        failed=$((failed + 1))
    else
        diagnostics_passed=$((diagnostics_passed + 1))
        passed=$((passed + 1))
    fi
done
crashes_passed=0
for source_file in "${crash_files[@]}"; do
    test_name="crashes/$(basename -- "$source_file")"
    expected="$(head -n 1 -- "$source_file" | sed 's|^// expect: ||')"
    executable="$temp_dir/crash.xee"
    if ! "$xe_command" --build "$source_file" --library-path "$project_dir/libraries" -o "$executable" >"$temp_dir/crash.build.log" 2>&1; then
        printf '[FAILED] %s — compile failed\n' "$test_name"
        cat "$temp_dir/crash.build.log" >&2
        failed=$((failed + 1))
    elif "$executable" >"$temp_dir/crash.run.log" 2>&1; then
        printf '[FAILED] %s — exited 0, but should stop with: %s\n' "$test_name" "$expected"
        failed=$((failed + 1))
    elif ! grep -qF -- "$expected" "$temp_dir/crash.run.log"; then
        printf '[FAILED] %s — expected the message: %s\n' "$test_name" "$expected"
        cat "$temp_dir/crash.run.log" >&2
        failed=$((failed + 1))
    else
        crashes_passed=$((crashes_passed + 1))
        passed=$((passed + 1))
    fi
done
if ((${#crash_files[@]} > 0)); then
    printf '[PASSED] %d of %d run-time error tests (tests/crashes)\n' "$crashes_passed" "${#crash_files[@]}"
fi
if ((${#error_files[@]} > 0)); then
    printf '[PASSED] %d of %d compile-error tests (tests/errors)\n' "$diagnostics_passed" "${#error_files[@]}"
fi

printf '\nTests: %d passed, %d failed, %d skipped\n' "$passed" "$failed" "$skipped"
((failed == 0))
