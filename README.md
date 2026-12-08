# Xe

Xe is a statically checked language that compiles straight to native executables. It targets Linux x86-64 and
cross-builds for Windows and macOS. The compiler is written in Xe and **builds itself**: a checked-in assembly seed plus
GNU `as`, `ld` and `gzip` are all it needs, with no C or C++ compiler involved.

The syntax is Pascal-like: `begin … end` for big blocks (functions, modules, records), `{ … }` for small ones (`if`,
`while`, `for`), `:=` to assign and `=` to compare.

```xe
uses strings

fn main(): int
begin
    for i := 1 to 3 {
        writeln(i, " ", strings.to_upper("hello from xe"))
    }
    return 0
end
```

Current version: **2.5.0**.

## Install

**From a release package** (no compiler needed):

- **Linux:** unpack the tarball and run its installer:

  ```sh
  tar xzf xe-2.5.0-linux-x86_64.tar.gz
  cd xe-2.5.0-linux-x86_64
  ./install.sh                 # installs into ~/.local   (sudo ./install.sh → /usr/local)
  xe --version
  ```

  `PREFIX=/opt/xe ./install.sh` installs elsewhere, and `./uninstall.sh` removes it.
- **Windows:** run `xe-2.5.0-windows-setup.exe`. A setup window asks for the folder (default
  `%LOCALAPPDATA%\Programs\Xe`, no administrator rights needed), adds Xe to your PATH, and registers it in
  Settings → Apps for removal. `/S` installs silently and `/D=C:\path` picks the folder. The same installer works
  on Windows 11 on ARM through its x64 emulation.
- **macOS:** open `xe-2.5.0-macos-arm64.dmg` and double-click **Install Xe**. It asks where to install (default
  `~/.local`, no administrator password needed), adds Xe to your PATH, and on Apple Silicon offers to install
  Rosetta 2. The apps aren't signed, so the first time right-click **Install Xe** and choose Open. **Uninstall Xe**
  on the same disk image removes it.

**From this repository:**

```sh
./install/install.sh
```

This bootstraps the compiler from the seed, checks that it reproduces itself exactly, installs `xe` with its libraries,
and runs the test suite. Run it again after pulling changes so the installed libraries stay in step with the compiler.

## Build and run

```sh
xe hello.xe              # builds ./hello
xe --build app.xe -o app # same, with an explicit output name
xe --run app.xe          # build into a temporary file and run
xe --check app.xe        # type-check only (list every file of a multi-file program)
xe --build app.xe -g     # debug info for gdb: lines, arguments, locals, record fields
xe --build app.xe -t 18  # check and generate code on 18 parallel workers (same output, faster on big programs)
xe fmt src/*.xe          # re-indent source files (--check only lists them)
xe pkg add name URL      # add a git dependency (listed in xe.pkg, installed in .xe/packages)
xe lsp                   # language server for editors
xe --emit-asm app.xe     # show the generated assembly
xe --help                # everything else, including freestanding PE and bare-metal output
```

A program starts at `fn main(): int`; its result is the exit status. `uses name` imports `name.xel`, looked up next to
the importing file, then in `--library-path` folders, `.xe/packages`, and the installed libraries.

Errors point at the exact spot and say what was expected:

```
app.xe:4:13: error: undefined name 'totl'
 4 |     writeln(totl + 1)
   |             ^
```

## The language in one screen

```xe
uses intlist

type Point: record
begin
    x: int
    y: int
end

global const LIMIT: int := 5

enum Color
begin
    red
    green := 5
end

fn length2(p: *Point): int
begin
    return p.x * p.x + p.y * p.y        // fields auto-dereference through pointers
end

fn largest<T>(a: T, b: T): T            // generics take explicit type arguments
begin
    if a > b { return a }
    return b
end

fn main(): int
begin
    var p: *Point := alloc(sizeof(Point))
    defer free(p)                       // runs when the function returns
    p.x := 3
    p.y := 4
    var scores: *intlist.List := intlist.new()
    for i := 0 to LIMIT - 1 {
        if i = 2 { continue }
        intlist.push(scores, i * length2(p))
    }
    if intlist.len(scores) = 4 {
        writeln("ok ", largest<int>(3, 9), " ", Color.green)
    } else if p = null {
        writeln("no point")
    } else {
        writeln("bad")
    }
    return 0
end
```

- **Types:** `int` (64-bit), `flt` (64-bit float), `string`, pointers `*T`, fixed arrays `[N]T`, records and aliases.
- **Literals:** `0xFF`, `0b1010`, `1_000_000`, `2.5e-3`, `'a'` (an int), `null`, `sizeof(T)`.
- **Control flow:** `if`/`else if`/`else`, `while`, `for i := a to b` (also `downto` and `step`; bounds are inclusive),
  `break`, `continue`, `switch … case … default … end`, `goto label`.
- **Memory:** `alloc`/`free`, `defer`, a conservative garbage collector, and `gc.begin { } gc.end` regions that free
  everything allocated inside them at once.
- **Program structure:** `module name begin … end`, `global` variables and `global const` constants, `enum`, generics
  (`type Pair<A, B>`, `fn largest<T>`).
- **Escape hatches:** casts are functions (`cast.flt`, `cast.int`, `cast.ptr`, `cast.addr`); `&name` is a function
  pointer (`func`, `closure`); `ffi` calls C libraries and accepts callbacks; `asm { }` embeds assembly.
- **Threads:** `thread.start(&worker, arg)` and `thread.join(id)`; worker threads allocate small blocks from their own
  cache, so many threads can allocate at once.
- `==` is an error, and `"text" + 5` is too (write `"text" + str.number(5)`, or pass both to `writeln`).

The full reference is [docs/documentation.txt](docs/documentation.txt).

## Libraries

181 libraries ship in `libraries/`:
- **Containers:** `intlist`, `strmap`, `heap`, `lru`, `trie`, …
- **Numerics:** `bigint`, `rational`, `matrix`, `fft`, `stats`
- **Text:** `regex`, `fmt`, `csv`, `json`, `markdown`, `template`
- **Encodings and crypto:** `base64`, `sha256`, `hmac`, `uuid`; `crypt` (AES-256-GCM, ChaCha20-Poly1305, SHA-2/3, HKDF)
  and `pqc` (post-quantum ML-KEM, ML-DSA, SLH-DSA) from the system OpenSSL
- **Compression:** `inflate`, `lzss`, `huffman`
- **OS:** `path`, `dir`, `subprocess`, `epoll`, `inotify`, `mmapfile`
- **Concurrency:** `mutex`, `channel`, `waitgroup`, `parallel`
- **Networking:** `tcp`, `udp`, `dns`, `http`, `httpserver`; `tls` and `https` (TLS 1.3 with the post-quantum
  X25519MLKEM768 key exchange, certificate and host-name checks on by default)

```xe
uses https

fn main(): int
begin
    var r: *http.Response := https.get("https://example.com/")
    if http.ok(r) = 1 { writeln(r.body) } else { writeln(r.status, " ", r.error) }
    return 0
end
```

The full list with descriptions is [docs/libraries.md](docs/libraries.md).

## Graphics, GUI, audio

```xe
uses gui

fn main(): int
begin
    var win: *window.Window := window.open("hello", 320, 200)
    var ui: *gui.Gui := gui.new(win)
    var clicks: int := 0
    while window.is_open(win) {
        window.poll(win)                       // mouse and keyboard events
        gui.start(ui)
        if gui.button(ui, 20, 20, 140, 30, "clicked " + str.number(clicks)) { clicks := clicks + 1 }
        gui.finish(ui)                         // draw and present
        window.limit_fps(win, 60)
    }
    return 0
end
```

- **Windows:** `window` opens a window with keyboard and mouse input. It uses X11 on Linux by default (through XWayland
  on Wayland sessions); `XE_BACKEND=wayland` or `window.open_wayland` uses native Wayland, which follows the
  compositor's keyboard layout. On Windows it uses Win32. No libX11 or libwayland is needed.
- **2D:** `canvas` (pixels, lines, shapes, sprites, alpha blending, a small bitmap font), `truetype` (anti-aliased
  `.ttf` text of any size), `image` (PNG, baseline JPEG, BMP, PPM), `game` (collisions, tile maps, animation, particles).
- **GUI:** `gui` is immediate-mode: every widget is a function call (`button`, `checkbox`, `radio`, `slider`, `textbox`,
  `list`, `progress`, `panel`).
- **3D in software:** `gfx3d` (matrices, perspective camera, z-buffer, shading, mesh generators, `.obj` loader).
- **Vulkan:** `vulkan` loads the Vulkan driver at run time, so no SDK is needed to build, and `vulkan.open` returns null
  where Vulkan is missing. It picks the device, memory types and formats from what the driver reports. It covers
  compute, graphics pipelines, textures, uniforms, offscreen rendering and window swapchains (`vkwindow`); `vkscene`
  draws lit 3D meshes. Upload static vertex data with `vulkan.buffer_device` + `buffer_upload`; `buffer_new` is host
  memory, which the GPU reads slowly. Compile shaders with `glslc`. `XE_VK_VALIDATION=1` turns on validation layers.
- **Audio:** `audio` plays 16-bit sound through ALSA (Linux) or winmm (Windows), with tone/noise generators, a mixer, and
  WAV files.

## Platforms

The same source builds for every platform; only `-p` changes:

```sh
xe --build app.xe -o app                    # Linux x86-64 (default on x86-64)
xe --build app.xe -o app -p linux-arm64     # Linux AArch64: Raspberry Pi, ARM servers (default on ARM64)
xe --build app.xe -o app.exe -p win         # Windows x86-64
xe --build app.xe -o app -p macos           # macOS x86-64
xe --build app.xe -o app -p macos-arm64     # macOS on Apple Silicon
```

ARM64 code comes from the same code generator: `compiler/arm64.xe` translates the finished x86-64 assembly to
AArch64 (registers, flags, the x86 stack layout and memory ordering included), and `platform/linux-arm64/shim.s`
maps the system calls. On an ARM64 Linux machine Xe bootstraps from `bootstrap/xe-seed-arm64.s.gz` with only `as`,
`ld` and `gzip`, and builds ARM64 programs by default. Linux executables, x86-64 and ARM64, are written by Xe's own
assembler and linker (`compiler/x86asm.xe`, `compiler/arm64asm.xe`), and so are Windows executables (PE), so
building for Linux and Windows needs no other tools. Cross-building for macOS needs `llvm-mc` and `ld64.lld`.
Platform differences live in `libraries/<platform>/` and `platform/<platform>/`, so programs don't need `if windows`
code.

| | Linux x86-64 | Linux ARM64 | Windows | macOS (x86-64 and Apple Silicon) |
|---|---|---|---|---|
| Console programs, files, memory, GC | yes | yes | yes | builds, untested |
| Threads | yes | yes | yes | no |
| Sockets, HTTP, directories | yes | yes | yes | no |
| Processes | `process`, `subprocess` | yes | `process.run/spawn/wait` (no pipes) | no |
| epoll, inotify, signals | yes | yes | no | no |
| ffi (C libraries), TLS | yes | yes | ffi yes | no |
| Windows and GUI | X11 or Wayland | X11 or Wayland, untested | Win32 | no window backend yet |
| Audio playback | ALSA | ALSA, untested | winmm | no (WAV files only) |
| Vulkan | yes (tested on Intel Arc) | builds, untested | builds, untested | builds, untested |

Linux x86-64 is the main tested platform. Linux ARM64 runs the whole test suite (under qemu-aarch64:
`tests/run_arm64_tests.sh`) with the same output as x86-64, and the ARM64 compiler rebuilds itself bit for bit; it
has not been run on ARM hardware yet. The Windows build has run console programs, threads, sockets, files and a Win32
window under Wine, not on real Windows hardware. The macOS builds (x86-64 and Apple Silicon) produce signed binaries
that have never been run. There is no native Windows ARM64 build: Windows on ARM runs the x86-64 programs through its
x64 emulation.

## Editors

`xe lsp` gives any editor diagnostics, formatting, go to definition and completion. Setup for Zed, VS Code and others is
in [docs/editors.md](docs/editors.md). `Extensions/zed-xe/` and `Extensions/vscode-xe/` add syntax highlighting.

## Working on Xe

```sh
scripts/bootstrap.sh                               # build build/xe from the seed and check the fixpoint
XE=$PWD/build/xe XE_HOME=$PWD tests/run_tests.sh   # 30 programs must build and exit 0; tests/errors must not compile
scripts/update-seed.sh                             # after changing compiler/*.xe: refresh the seed
xe --run tools/release.xe                          # build every release package into dist/ (tarball, setup.exe, .dmg)
```

The release tool reads the version from `compiler/main.xe`. If that version is already out (in `dist/` or a `vX.Y.Z`
git tag), it offers the next patch version and writes it into the sources, so you don't edit version numbers by hand.

The compiler sources must only use syntax the seed already understands. Commit the compiler change and refresh the seed
before using new syntax in `compiler/*.xe`.

| Folder | Contents |
|---|---|
| `compiler/` | the self-hosted compiler (`SOURCES` lists the files in build order) |
| `bootstrap/` | `xe-seed.s.gz`, the assembly the first build starts from |
| `std/`, `libraries/` | the automatic `io`/`mem` modules and the `.xel` libraries (per-platform pieces in `libraries/linux`, `win`, `macos`) |
| `platform/` | entry point and system-call layer for Windows and macOS |
| `tests/` | test programs and the runner |
| `docs/` | language reference, library index, editor setup |
| `install/`, `scripts/`, `tools/` | installer, bootstrap and seed scripts, release tool |
| `Extensions/` | Zed and VS Code extensions |
| `logo/` | logo image and the ASCII art shown by `xe --version` |

## Limits

- **Targets:** Linux x86-64 is fully tested, Linux ARM64 under emulation (see [Platforms](#platforms)). ARM64 code is
  translated x86-64 code, so it is correct but not tuned for ARM; there is no native Windows ARM64 build.
- **Language:** generics need explicit type arguments and are top-level only. `goto` is not allowed in functions that
  use `defer` or `gc.begin`. Function pointers and FFI callbacks pass int, pointer and string arguments only. Globals
  are slightly slower than locals.
- **Runtime:** `tls`, `https`, `pqc` and `crypt` need the system OpenSSL (3.5+ for post-quantum algorithms) and run on
  Linux only; do not use them from two Xe threads at the same time (fork worker processes instead). The garbage
  collector is conservative. On Linux it briefly pauses other
  threads while collecting (so `poll`/`epoll_wait` may return early with EINTR); on Windows it waits until worker
  threads finish.
- **Graphics:** no macOS window backend; native Wayland windows show Vulkan output through an offscreen copy; TrueType
  text has no kerning, hinting or `.otf` (CFF) support.

## Changes

**2.5**
- HTTPS and post-quantum cryptography: `tls`, `https`, `pqc`, `crypt` (system OpenSSL, loaded at run time). TLS 1.3
  connections use the hybrid X25519MLKEM768 key exchange by default.
- Faster programs: the optimizing back end covers more code (division by constants, string built-ins, arrays of
  records, `main`, float conversions); string building no longer loses cached lengths (up to 33× faster).
- Faster threads: per-thread allocation caches (12× with 18 threads allocating), futex mutexes in `threading`.
- Faster compiling: the compiler builds itself in 1.7 s, or 0.59 s with `-t 18` (2.4: 3.0 s and 1.0 s).
- Fixed: unset strings (fresh `[N]string` elements) crashed comparisons and joins; extra tokens after
  `var x := …` and `return …` were ignored; an unterminated string was reported in another file; a global named like a
  library's parameter or module function broke that library.
- ARM64: `-p linux-arm64` (and `macos-arm64`, untested) by translating the generated code; an ARM64 seed, so Xe
  bootstraps on ARM64 Linux; ffi and TLS work there.
- Tests: about 420 new checks (arithmetic, strings, floats, records, control flow, threads, HTTP against a local
  server, TLS/PQC) and compile-error tests in `tests/errors`.

**2.4**
- Parallel builds: `-t N` (`--threads N`) checks and generates code on N worker processes; same output, about 3× faster
  on the compiler itself with 18. `scripts/bootstrap.sh` uses every core.
- Fixed: inside a module, a call to the module's own function was type-checked against a same-named top-level one.
- Fixed: `bytes.read_file` returned zeros for files near its buffer size; `xe fmt` mis-indented after `'"'`.
- Releases: one Windows `-setup.exe` (GUI installer) and one macOS `.dmg` (Install/Uninstall apps); the release tool
  picks the next version automatically. `--windows-gui` builds Windows programs without a console.

**2.3**
- Fixed: rbx register corruption around global variables.
- New syntax:
  - `for` loops;
  - hex, binary and character literals, `_` separators and exponents;
  - `null`, `sizeof`, `goto`;
  - calls spanning several lines.
- `break`/`continue` work with `defer` and `gc.begin`; `var f: flt := 3` converts the int.
- Module functions may be named `read`, `write`, `free`, `new` or `delete`.
- The garbage collector runs while threads are alive, and `gc.begin` regions are per thread.
- `-g` shows arguments, locals and record fields in gdb.
- Errors name the construct they reject.
- New libraries: `ffi.callback`, `truetype`, `xkbmap` (Wayland keyboard layouts).
- New calls: `bytes.read_file`/`write_file`, `vulkan.buffer_device`/`buffer_upload`.
- The language server checks multi-file programs listed in a `SOURCES` file.
- New release tool: `tools/release.xe` builds the Linux tarball, a Windows setup program and a macOS disk image.

**2.2**
- `else if`, `break`/`continue`, globals and constants, `enum`, generics, casts, function pointers, closures, `result`.
- Tools: `xe fmt`, `xe lsp`, `xe pkg`, `-g`, and cross builds with `-p`.

**2.0–2.1**
- The compiler became self-hosted, bootstrapping from an assembly seed instead of the old C++ compiler.
- Precise error messages.
- New allocator and garbage collector.
- Auto-dereferencing pointers.
- Graphics, GUI, audio and Vulkan libraries.
