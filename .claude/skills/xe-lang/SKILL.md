---
name: xe-lang
description: Write, debug, and review code in the Xe programming language (.xe sources, .xel libraries) and work on the self-hosted Xe compiler. Use whenever a task involves Xe code, `xe --build`, the Xe standard libraries, GUI/graphics/Vulkan/audio programs in Xe, or files under compiler/, std/, libraries/, platform/, tests/ of the Xe repo.
---

# Xe language

Xe 2.5.0 is a statically checked language that compiles to native executables for Linux x86-64 (default on x86-64), Linux AArch64 (`-p linux-arm64`, the default on ARM64 machines), Windows x86-64 (`-p win`), macOS x86-64 (`-p macos`) and macOS Apple Silicon (`-p macos-arm64`; macOS builds are untested). The compiler is self-hosted (`compiler/*.xe`) and bootstraps from `bootstrap/xe-seed.s.gz` with only `as`, `ld` and `gzip` (`scripts/bootstrap.sh`). The installed `xe` finds `std/`, `libraries/` and `platform/` in `<prefix>/lib/xelang` (or `$XE_HOME`). 181 libraries are in `libraries/` (index: `docs/libraries.md`), including `tls`/`https`/`pqc`/`crypt` (TLS 1.3 with post-quantum key exchange, ML-KEM/ML-DSA, AES-GCM; system OpenSSL, Linux).

**Trust the compiler.** When unsure, write a 10-line probe program and build it (about 20 ms). Diagnostics are precise: `file:line:col: error: message`, the source line and a caret.

- Syntax and semantics: [references/syntax.md](references/syntax.md)
- Libraries and built-ins: [references/api.md](references/api.md)

## Command line

```
xe --build prog.xe -o prog [-p linux|linux-arm64|win|macos|macos-arm64] [-g] [-q] [-t N] [--keep-asm] [--library-path DIR]
xe --run prog.xe [-- args...]        # build to a temp file and run (Linux)
xe --check prog.xe [more.xe...]      # type-check only (pass every file of a multi-file program)
xe fmt [--check] [--stdout] files... # format (re-indent) sources
xe pkg init|add|install|update|list  # git dependencies listed in xe.pkg, installed in .xe/packages
xe lsp                               # language server on stdin/stdout (diagnostics, formatting, definition, completion);
                                     # a file listed in a SOURCES file beside it is checked together with the whole list
xe -v                                # logo and version
```

- `main` is `fn main(): int` (its result is the exit status). Extra files on the command line are combined into the build; `uses name` loads `name.xel` from beside the importing file, then from `--library-path`, `.xe/packages/*`, and the installed `libraries/` (a per-platform subfolder such as `libraries/win/` is searched first).
- `-p win --windows-gui` builds a Windows GUI program (no console window; standard output goes nowhere).
- `-t N` / `--threads N` (1–64, default 1, Linux; works with --build/--run/--check/--emit-*): the driver binds `main`, then N forked workers (`fork`, not threads; the compiler is not thread-safe) claim functions as they go from an owner table in shared memory (`checker.claim`; a first pass takes only bodies of 2500+ characters so no big function is left for the end), bind and check them and generate their code; the parent builds the constants meanwhile (`codegen.constants`) and joins the parts (separated by byte 1) in function order. Output is byte-identical to `-t 1`; on any failure it re-parses and checks serially, so diagnostics are identical. Pieces: `checker.validatePart`, `codegen.helpersPart/constants/generateWith`, `driver.parallelWork`, `memo.reset`. `scripts/bootstrap.sh` uses `-t $(nproc)` for stage1/stage2. When changing the checker or codegen, verify `--emit-asm` with and without `-t` stays identical.
- `-g` adds DWARF debug info for gdb: line numbers, function parameters and local variables with their types, records with fields (`gdb prog`, `break file.xe:LINE`, `bt`, `info args`, `info locals`, `p *node`). Debug builds are not optimized.
- Linux and Windows builds need no other tools; macOS cross builds need `llvm-mc` and `ld64.lld`. Run `--run` only for the platform you are on. Do not run Windows programs through Wine unless the user asks.
- Editor extensions are in `Extensions/zed-xe` and `Extensions/vscode-xe`.
- Repo tests: `XE=$PWD/build/xe XE_HOME=$PWD tests/run_tests.sh`: every `tests/*.xe` must build and exit 0 (most print `N/N ... checks passed`), and every `tests/errors/*.xe` must fail to compile with the text of its first line (`// expect: <part of the message>`), and every `tests/crashes/*.xe` must stop at run time with its first-line message. Add a compile-error test there for a new diagnostic. `tests/run_arm64_tests.sh` (QEMU=qemu-aarch64, SYSROOT=AArch64 glibc for ffi tests) runs the suite as ARM64 programs and compares with x86-64. `tests/run_windows_tests.sh` compares Windows builds under Wine with Linux output (only when the user asks for Windows testing). Never claim a build or test passed unless you ran it.

## Canonical shape

```xe
uses math

type Point: record
begin
    x: int
    y: int
end

global const LIMIT: int := 3
global tally: int := 0

enum Color
begin
    red
    green := 5
end

module geo
begin
    fn sq(v: int): int          // inside the module: sq(...); outside: geo.sq(...)
    begin
        return v * v
    end
end

fn largest<T>(a: T, b: T): T    // generic: largest<int>(3, 9)
begin
    if a > b { return a }
    return b
end

fn main(): int
begin
    var p: Point
    p.x := 3
    for i := 1 to 10 {
        if i % 2 = 0 { continue }
        if i > LIMIT * 2 { break }
        tally := tally + geo.sq(i)
    }
    if tally > 20 {
        writeln("big ", tally, " ", largest<int>(2, 7), " ", Color.green)
    } else if tally > 5 {
        writeln("medium")
    } else {
        writeln("small")
    }
    return 0
end
```

## Gotchas

- `:=` assigns, `=` compares. `==` is a lexer error. `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`, `&`, `|`, `^`, `~`, `<<`, `>>` exist.
- Big blocks use `begin ... end` (functions, records, modules, `switch`, enums), small ones use `{ }` (`if`, `else`, `while`). `begin` and `end` are keywords (not usable as function names, and so are `fn`, `var`, `const`, `global`, `enum`, `type`, `module`, `uses`).
- Loops: `while cond { }` and `for i := a to b { }` / `for i := b downto a step 2 { }` (inclusive bounds; `i` is a new int scoped to the loop). `break`/`continue` leave/restart the innermost loop (`continue` in a `for` runs the step) (pending `defer`s of the body run, its `gc.begin` regions close). `goto label` jumps to `label:` (alone on a line) in the same function; not in functions with `defer`/`gc.begin`.
- A newline ends a statement, except inside `( )` / `[ ]` (long calls may span lines). Elsewhere, end a line with `;` to continue it.
- Literals: `0xFF`, `0b1010`, `1_000_000`, `1e9` (flt), `'a'` (int 97), `null`, `sizeof(T)`. Ints convert to `flt` in assignments and mixed arithmetic; `cast.int(f)` truncates.
- `"text" + 5` is a compile error; use `"text" + str.number(5)` or `writeln("text", 5)`. Strings compare by content with `=` and `!=` only (`<`, `>` on strings is an error; use `strings.compare`). A string that was never set (an element of a new `[N]string`, a field of zeroed memory) is a null pointer that behaves as `""`. `file.read(path)` reads a whole file; `strconv.parse_int` parses (`uses strconv`).
- Precedence is C-like: `=`/`!=` bind tighter than `&`, `|`, `^`, so `6 & 3 = 2` is `6 & (3 = 2)` = 0. Write `(x & mask) != 0`.
- Extra tokens after a statement are errors (`var x: int := 3 4`, `return a b`). A `switch` with two equal `case` values takes the first.
- Pointers: `p.field` auto-dereferences; `*p`, `&x`, `@p` (address as int); null test `p = null` or `@p = 0`; arrays through pointers: `(*arrPtr)[i]`.
- Casts are functions: `cast.flt(int)`, `cast.int(flt)`, `cast.ptr(int)`, `cast.addr(ptr)`; chain `cast.ptr(cast.addr(p))` to reinterpret a pointer.
- Function pointers: `&name` is the address; call with `func.call0..5(ptr, int/pointer args)` (`uses func`). Closures: `uses closure`, the function's first parameter receives the data pointer.
- Globals: `global name: Type := init` (also inside a `module`), `global const NAME: T := expr` (macro-like: replaced by its value), `enum Name begin a b := 5 c end` -> `Name.a`... A top-level global name must not be reused for a top-level function, type or module; a parameter or local with the same name hides the global in that function (header included), and inside a module that module's own functions and types hide a top-level global of the same name (so a user global `lock` does not break `mutex.lock`).
- Generics: `type Pair<A, B>: record ... end`, `fn largest<T>(...)`; type arguments are written explicitly (`Pair<int, string>`, `largest<int>(1, 2)`); top-level only.
- `uses` resolves relative to the importing file first; import order does not matter. A module may name functions `read`, `write`, `free`, `new`, `delete`: inside the module the unqualified call is the module's function; top-level functions cannot use those names.
- Out-of-range array access prints `array index out of bounds` and exits with 1. `result.panic(msg)` prints `panic: msg` and exits with 2.
- A global or heap pointer keeps memory alive; the GC is conservative mark-and-sweep. On Linux it also runs while threads are alive (it pauses them with SIGPWR; sleeps resume, `poll` may return early with EINTR) and `gc.begin` regions are per thread. On Windows it waits until worker threads finish.
- Threads: `thread.start(&worker, arg)` / `thread.join(id)`; locks are `mutex` (futex; `threading.mutex_*` is the same), plus `condvar`, `semaphore`, `waitgroup`, `channel`, `atomic`. Worker threads allocate small blocks from a per-thread cache (no heap lock). Libraries that call C through `ffi` allocate with the C library, which Xe threads do not set up: never use `tls`/`https`/`pqc`/`crypt` from two Xe threads at once; fork processes for concurrent TLS servers.
- FFI callbacks: `ffi.callback(&fn)` gives C a function pointer (qsort comparators, GTK signals). Text: `truetype` draws real fonts; the `canvas` 8x14 font is only for quick debugging. Vulkan: put static vertex data in `vulkan.buffer_device` + `buffer_upload` (`buffer_new` is host memory, slow for the GPU to read every frame).

## Platform-specific code

Write the same code for every platform. The compiler picks `libraries/<platform>/<name>.xel` before `libraries/<name>.xel`, so a library like `window` (neutral) uses `native`, `ffi` uses `ccall`, `audio` uses `audiodev`, `vulkan` uses `vkloader`/`vkplatform`, each implemented per platform under `libraries/linux|win|macos/`. Add a new platform piece the same way. Linux windows use X11 by default (`XE_BACKEND=wayland` or `window.open_wayland` for native Wayland, which follows the compositor's keyboard layout); Windows uses Win32; macOS has no window backend yet. `platform/<name>/shim.s` supplies the entry point and Linux-syscall emulation for Windows/macOS.

## Compiler work (compiler/)

- Source order is `compiler/SOURCES`. A compiler file does not check alone (`xe --check compiler/main.xe` reports undefined functions from the other files); check the whole program with `cd compiler && xe --check $(cat SOURCES)`. After changing the compiler: `scripts/bootstrap.sh` (checks the self-hosting fixpoint), then `scripts/update-seed.sh` so a fresh checkout can still bootstrap. Do not use new syntax in `compiler/*.xe` until the seed contains it.
- The parser and code generators work on source text spans. New language features are mostly lowered before parsing: `desugar.xe` (globals, consts, enums), `generics.xe` (instantiation); `for` headers are rewritten by `desugar.forLoops` to `for var i: int := A to B step S` and then parsed natively (`parser.forLoop`: loop node field 4 = declaration, 3 = condition, 7 = step); `break`/`continue`/`else if`/`goto` are native too (parser, checker, `codegen.xe`, `fast.xe`). Statement nodes use 0, not -1, for unused fields 7/8, so gate optional children on another field. `format.xe`, `lsp.xe` and the `pkg` command live in `main.xe`'s driver.
- Keep the compiler self-hosted and native (no C or C++ in the toolchain).
- Linux executables are written by the built-in assembler/linker: `x86asm.xe` (GNU-syntax x86-64 -> machine code, jump relaxation, ELF static/dynamic with GOT, symbol table; `buildPE` writes Windows PE32+ images, `[rip+__imp_X]` = KERNEL32 IAT slots) and `arm64asm.xe` (the AArch64 instruction encoder `x86asm` calls in ARM mode; segments laid out for 64 KB pages). Check changes byte for byte: x86 against `as`+`ld`, AArch64 against `llvm-mc`+`ld.lld --no-relax` with the same section addresses. An instruction whose encoding depends on a symbol or the GOT must set `a.usedSymbol` (else its first-pass bytes are cached).
- ARM64: there is one code generator (x86-64). `compiler/arm64.xe` translates its output to AArch64 (rdi..r9 -> x0..x5, rax x6, r10 x7, r11 x8, rbx/r12-r15 x19-x23, rbp x29, xmm v0-v15; the x86 stack lives in x28 with the exact x86 layout, calls push their return address there; x9-x15/v16-v17 are scratch; x27 is the direction flag; a look-ahead (`flagUse`) emits flag-setting code only when a later instruction reads the flags, with x86 CF = ARM C clear). An x86 instruction the translator does not know is a build error naming the line: extend `arm64.instruction`. `platform/linux-arm64/shim.s` (generated by a table of x86-64 -> AArch64 syscall numbers) converts system calls (open flags, stat and epoll_event layouts, clone argument order, the *at calls) and bridges signals. x86 code that relies on x86 memory ordering for synchronization needs a `# release` (before the releasing store) or `# acquire` (after the observing load) comment line: on x86 it is a comment, the translation makes it a barrier. Native AArch64 inside an `asm` block goes between `#arm64` and `#end` lines (see `libraries/linux-arm64/ccall.xel`). `scripts/update-seed.sh` writes both seeds; `scripts/bootstrap.sh` picks `xe-seed-arm64.s.gz` on aarch64. After changing the code generator or runtime, also run the ARM64 tests.
- Bootstrap stage1 is built by the seed, so it runs on the seed's runtime: compiler code must not rely on runtime behaviour newer than the seed (for example initialize strings explicitly instead of relying on null strings acting as `""`).
- Back ends: `fast.xe` (the optimizing back end: register allocation, constant division as multiply/shift, inline `str.char`, ...) compiles every function it fully understands, including `main`; anything else goes through `codegen.xe`. A change that affects code generation must keep both paths right: `tests/test_arith.xe` checks constant division against run-time `idiv`, and `-g` builds use only `codegen.xe`. Runtime routines (strings, allocator, GC, threads) are assembly text in `runtime.xe` and `memory.xe`; the Windows/macOS entry and syscall layer is `platform/<name>/shim.s`.
- Releases: `xe --run tools/release.xe` writes `dist/` (Linux tarball; one Windows `-setup.exe` = `tools/setup.xe` (a GUI installer, built with `-p win --windows-gui`) with the package appended; macOS `.dmg` = ISO 9660 + Rock Ridge image from `tools/isoimage.xel` holding "Install Xe.app" (package inside, AppleScript dialogs from `tools/macos/install.sh`), "Uninstall Xe.app" and Read Me.txt). No NSIS, hdiutil or Wine; the setup program's unpacking can be tested on Linux by appending the payload to a Linux build of `tools/setup.xe` and running it with `/S /D=folder`.
- The installed compiler uses its own copy of the libraries (`<prefix>/lib/xelang`). After changing `std/`, `libraries/` (including `libraries/linux|win|macos/`) or `platform/`, rerun `install/install.sh` before testing other projects with `xe`, or set `XE_HOME` to the repo. A mismatch shows up as "call to undefined function" inside an installed library.
