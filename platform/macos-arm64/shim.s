// Xe platform layer for macOS on Apple Silicon (AArch64 Mach-O), appended to programs built with -p macos-arm64.
// The program is the translated x86-64 code (compiler/arm64.xe); register use as in platform/linux-arm64/shim.s:
// rax x6, rdi x0, rsi x1, rdx x2, r10 x7, r8 x4, r9 x5, x28 the x86 stack pointer, x27 the direction flag.
//
// NOT TESTED ON REAL HARDWARE: written against the documented BSD system-call interface (svc #0x80, number in x16,
// carry set on error) and checked to assemble and link; there is no Mac in the project's test setup. It covers the
// same calls as the x86-64 macOS layer (platform/macos/shim.s): read, write, open, close, lseek, mmap, munmap,
// madvise, exit, getpid, unlink, mkdir, rmdir, rename, chdir. Threads, sockets, clocks, processes and ffi are not
// provided yet; those calls fail with ENOSYS.
.text
.balign 4

// x6: x86-64 Linux system-call number; x0, x1, x2, x7, x4, x5: arguments. Result in x6 (negative errno on failure).
.globl xe.arm.syscall
xe.arm.syscall:
 mov x17, x30
 mov x15, x0
 mov x3, x7
 cmp x6, #0
 b.eq .LmaRead
 cmp x6, #1
 b.eq .LmaWrite
 cmp x6, #257
 b.eq .LmaOpenAt
 cmp x6, #2
 b.eq .LmaOpen
 cmp x6, #3
 b.eq .LmaClose
 cmp x6, #8
 b.eq .LmaSeek
 cmp x6, #9
 b.eq .LmaMmap
 cmp x6, #11
 b.eq .LmaMunmap
 cmp x6, #28
 b.eq .LmaMadvise
 cmp x6, #39
 b.eq .LmaGetpid
 cmp x6, #60
 b.eq .LmaExit
 cmp x6, #231
 b.eq .LmaExit
 cmp x6, #87
 b.eq .LmaUnlink
 cmp x6, #83
 b.eq .LmaMkdir
 cmp x6, #84
 b.eq .LmaRmdir
 cmp x6, #82
 b.eq .LmaRename
 cmp x6, #80
 b.eq .LmaChdir
 mov x0, #-38
 b .LmaDone
.LmaRead:
 mov x16, #3
 b .LmaCall
.LmaWrite:
 mov x16, #4
 b .LmaCall
.LmaClose:
 mov x16, #6
 b .LmaCall
.LmaSeek:
 mov x16, #199
 b .LmaCall
.LmaMunmap:
 mov x16, #73
 b .LmaCall
.LmaGetpid:
 mov x16, #20
 b .LmaCall
.LmaExit:
 mov x16, #1
 b .LmaCall
.LmaUnlink:
 mov x16, #10
 b .LmaCall
.LmaMkdir:
 mov x16, #136
 b .LmaCall
.LmaRmdir:
 mov x16, #137
 b .LmaCall
.LmaRename:
 mov x16, #128
 b .LmaCall
.LmaChdir:
 mov x16, #12
 b .LmaCall

// open(path, flags, mode) / openat(AT_FDCWD, path, flags, mode): the Linux flag bits in BSD values
.LmaOpenAt:
 mov x0, x1
 mov x1, x2
 mov x2, x3
.LmaOpen:
 and x9, x1, #3
 tbz x1, #6, 1f
 orr x9, x9, #512
1:
 tbz x1, #9, 2f
 orr x9, x9, #1024
2:
 tbz x1, #10, 3f
 orr x9, x9, #8
3:
 tbz x1, #7, 4f
 orr x9, x9, #2048
4:
 mov x1, x9
 mov x16, #5
 b .LmaCall

// mmap(addr, length, prot, flags, fd, offset): MAP_ANONYMOUS and MAP_NORESERVE have other values on macOS
.LmaMmap:
 mov x10, #19
 and x9, x3, x10
 tbz x3, #5, 1f
 orr x9, x9, #4096
1:
 tbz x3, #14, 2f
 orr x9, x9, #64
2:
 mov x3, x9
 mov x16, #197
 b .LmaCall

// madvise(addr, length, MADV_DONTNEED): macOS does not zero the pages, so map fresh ones over them
.LmaMadvise:
 mov x2, #3
 mov x3, #4114
 mov x4, #-1
 mov x5, #0
 mov x16, #197
 svc #0x80
 b.cs 1f
 mov x0, #0
 b .LmaDone
1:
 neg x0, x0
 b .LmaDone

.LmaCall:
 svc #0x80
 b.cc .LmaDone
 neg x0, x0
.LmaDone:
 mov x6, x0
 mov x0, x15
 ret x17

// ---- process entry: dyld calls the entry like main(argc, argv, envp, apple) ----
// The x86 stack (x28) takes over dyld's stack; the real sp moves to its own area (C code and signals use it).
.globl xe.mac.entry
xe.mac.entry:
 mov x28, sp
 adrp x9, .LmaStack@PAGE
 add x9, x9, .LmaStack@PAGEOFF
 add x9, x9, #2048, lsl #12
 mov sp, x9
 mov x27, #0
 mov x29, #0
 adrp x9, .LxeArgc@PAGE
 add x9, x9, .LxeArgc@PAGEOFF
 str x0, [x9]
 adrp x9, .LxeArgv@PAGE
 add x9, x9, .LxeArgv@PAGEOFF
 str x1, [x9]
 adrp x9, .LxeEnv@PAGE
 add x9, x9, .LxeEnv@PAGEOFF
 str x2, [x9]
 adrp x9, .LxeStackBase@PAGE
 add x9, x9, .LxeStackBase@PAGEOFF
 str x28, [x9]
 adr x9, 1f
 str x9, [x28, #-8]!
 b main
1:
 mov x0, x6
 mov x6, #231
 bl xe.arm.syscall
 brk #1

.zerofill __DATA,__bss,.LmaStack,8388608,4
