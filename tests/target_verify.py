#!/usr/bin/env python3
"""Stronger non-native target verification (no qemu/wine available).

Honest scope: this does NOT run anything on Windows, macOS or ARM
hardware, and does not emulate those OSes.

  pe     Parse the PE32+ image (headers, sections, imports), map it
         at its ImageBase in this Linux process, point the
         ExitProcess IAT slot at a recording stub, stub every
         other import with an arity-shaped Win64 sum stub (checks
         rsp%16==8 at entry, sums rcx,rdx,r8,r9,stack args), and
         execute the generated entry code. Verifies the x86-64
         code bytes and multi-DLL import wiring; the Windows
         loader/kernel are absent.
  macho  Parse the Mach-O 64 image (load commands, LC_MAIN entry).
         Without imports: copy the code to executable memory with
         only the macOS exit-syscall sequence replaced by
         `mov rax,rdi; ret`, and execute it. With imports: decode
         the LC_DYLD_INFO_ONLY bind opcodes, map the image at its
         vmaddr, write SysV sum stubs into the __got slots the
         bind stream names (simulating dyld), patch the exit
         syscall in memory, and execute the entry. dyld and the
         macOS kernel are absent either way.
  arm64  Parse the linked ELF (e_machine, entry, program headers)
         produced by clang+ld.lld from the generated assembly.
         Disassembly checks live in run.sh (llvm-objdump). The code
         is assembled/linked/disassembled, never executed.

Usage: target_verify.py pe|macho <file> <expected-exit>
       target_verify.py arm64 <elf-file>
"""
import ctypes
import struct
import sys

libc = ctypes.CDLL("libc.so.6", use_errno=True)
libc.mmap.restype = ctypes.c_void_p
libc.mmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int,
                      ctypes.c_int, ctypes.c_int, ctypes.c_long]
PROT_RWX = 0x1 | 0x2 | 0x4
MAP_PRIVATE_ANON = 0x02 | 0x20


def mmap_at(addr, size):
    p = libc.mmap(addr, size, PROT_RWX,
                  MAP_PRIVATE_ANON, -1, 0)
    if p is None or p == (1 << 64) - 1:
        raise SystemExit("mmap failed errno=%d" % ctypes.get_errno())
    return p


def check(cond, msg):
    if not cond:
        raise SystemExit("FAIL: " + msg)


def verify_pe(path, expected):
    d = open(path, "rb").read()
    check(d[:2] == b"MZ", "MZ magic")
    peoff = struct.unpack_from("<I", d, 0x3C)[0]
    check(d[peoff:peoff + 4] == b"PE\0\0", "PE signature")
    machine, nsects = struct.unpack_from("<HH", d, peoff + 4)
    check(machine == 0x8664, "machine x86-64")
    opt = peoff + 24
    check(struct.unpack_from("<H", d, opt)[0] == 0x20B, "PE32+")
    entry_rva = struct.unpack_from("<I", d, opt + 16)[0]
    image_base = struct.unpack_from("<Q", d, opt + 24)[0]
    size_image = struct.unpack_from("<I", d, opt + 56)[0]
    # data directories: import table is index 1
    imp_rva, imp_size = struct.unpack_from("<II", d, opt + 112 + 8)
    check(imp_rva != 0 and imp_size != 0, "import directory present")
    sects = []
    soff = opt + struct.unpack_from("<H", d, peoff + 20)[0]
    for i in range(nsects):
        name = d[soff + i * 40:soff + i * 40 + 8].rstrip(b"\0")
        vsize, vaddr, rawsize, rawptr = struct.unpack_from(
            "<IIII", d, soff + i * 40 + 8)
        sects.append((name, vaddr, vsize, rawptr, rawsize))

    def rva2off(rva):
        for _name, vaddr, vsize, rawptr, rawsize in sects:
            if vaddr <= rva < vaddr + max(vsize, rawsize):
                return rawptr + (rva - vaddr)
        raise SystemExit("FAIL: rva %#x not in any section" % rva)

    def cstr(off):
        end = d.index(b"\0", off)
        return d[off:end].decode()

    # walk import descriptors, find ExitProcess IAT slot and
    # collect every other import for stubbing
    iat_slot_rva = None
    other_imports = []  # (dll, name, iat_rva)
    desc = rva2off(imp_rva)
    while True:
        oft, _ts, _fwd, name_rva, ft = struct.unpack_from("<IIIII", d, desc)
        if oft == 0 and name_rva == 0 and ft == 0:
            break
        dll = cstr(rva2off(name_rva))
        thunk_rva = oft or ft
        i = 0
        while True:
            val = struct.unpack_from("<Q", d, rva2off(thunk_rva) + i * 8)[0]
            if val == 0:
                break
            if not val & (1 << 63):
                fname = cstr(rva2off(val & 0x7FFFFFFF) + 2)
                if dll.lower() == "kernel32.dll" and fname == "ExitProcess":
                    iat_slot_rva = ft + i * 8
                else:
                    other_imports.append((dll, fname, ft + i * 8))
            i += 1
        desc += 20
    check(iat_slot_rva is not None, "kernel32!ExitProcess import found")

    # map image at ImageBase, copy headers + sections
    base = mmap_at(image_base, (size_image + 0xFFF) & ~0xFFF)
    check(base == image_base, "mapped at ImageBase")
    hdr_size = struct.unpack_from("<I", d, opt + 60)[0]
    ctypes.memmove(base, d[:hdr_size], hdr_size)
    for _name, vaddr, _vsize, rawptr, rawsize in sects:
        if rawsize:
            ctypes.memmove(base + vaddr, d[rawptr:rawptr + rawsize], rawsize)

    # recording ExitProcess stub: store ecx, unwind entry frame, ret
    # (stub page sized for every import stub: 200+ externs overflow
    # a single page)
    stub_page = mmap_at(None, 0x1000 + len(other_imports) * 0x40)
    result_off = 0x800
    # mov [rip+disp],ecx ; add rsp,0x30 ; ret
    stub = b"\x89\x0d" + struct.pack("<i", result_off - 6) + \
        b"\x48\x83\xc4\x30\xc3"
    ctypes.memmove(stub_page, stub, len(stub))
    ctypes.memmove(stub_page + result_off, struct.pack("<i", -1), 4)
    ctypes.memmove(base + iat_slot_rva, struct.pack("<Q", stub_page), 8)

    # Win64 sum stubs for extern imports, arity from the test
    # symbol name suffix (FakeZero/FakeTwo/FakeSeven/...). Each
    # verifies rsp%16==8 at entry (return -999 if misaligned).
    def win64_sum_stub(nargs):
        body = b"\x48\x89\xe0\x48\x83\xe0\x0f\x48\x83\xf8\x08"  # rsp&15==8?
        regs = [b"\x48\x89\xc8", b"\x48\x01\xd0",
                b"\x4c\x01\xc0", b"\x4c\x01\xc8"]
        if nargs == 0:
            summ = b"\x31\xc0"
        else:
            summ = regs[0]
            for r in regs[1:min(nargs, 4)]:
                summ += r
            for k in range(4, nargs):
                summ += b"\x48\x03\x44\x24" + bytes([40 + (k - 4) * 8])
        summ += b"\xc3"
        bad = b"\x48\xc7\xc0\x19\xfc\xff\xff\xc3"  # mov rax,-999; ret
        return body + b"\x75" + bytes([len(summ)]) + summ + bad

    arity_words = {"Zero": 0, "One": 1, "Two": 2, "Three": 3,
                   "Four": 4, "Five": 5, "Six": 6, "Seven": 7,
                   "Eight": 8, "Twelve": 12}
    # Window-proof stubs: plausible success values, so the
    # subset window program runs its full sequence on host.
    const_stubs = {
        "GetModuleHandleW": 0x400000, "RegisterClassExW": 1,
        "CreateWindowExW": 0x1234, "ShowWindow": 1,
        "UpdateWindow": 1, "GetMessageW": 0,
        "TranslateMessage": 1, "DispatchMessageW": 0,
        "DefWindowProcW": 0, "PostQuitMessage": 0,
        "LoadCursorW": 0x5678,
    }
    stub_off = 0x100
    for dll, fname, slot_rva in other_imports:
        if fname in const_stubs:
            code = b"\x48\xb8" + struct.pack("<Q", const_stubs[fname]) + b"\xc3"
            ctypes.memmove(stub_page + stub_off, code, len(code))
            ctypes.memmove(base + slot_rva,
                           struct.pack("<Q", stub_page + stub_off), 8)
            stub_off += 0x40
            continue
        nargs = None
        for word, n in arity_words.items():
            if fname.endswith(word):
                nargs = n
        check(nargs is not None,
              "no stub arity for import %s!%s" % (dll, fname))
        code = win64_sum_stub(nargs)
        ctypes.memmove(stub_page + stub_off, code, len(code))
        ctypes.memmove(base + slot_rva,
                       struct.pack("<Q", stub_page + stub_off), 8)
        stub_off += 0x40
    if other_imports:
        print("ok pe imports stubbed: " +
              ", ".join("%s!%s" % (d_, f_) for d_, f_, _ in other_imports))

    entry = ctypes.CFUNCTYPE(None)(base + entry_rva)
    entry()
    got = struct.unpack_from(
        "<i", ctypes.string_at(stub_page + result_off, 4))[0]
    check(got == expected,
          "ExitProcess(%d) expected %d" % (got, expected))
    print("ok pe structural + entry executed on host, "
          "ExitProcess(%d) via stubbed IAT (not a Windows run)" % got)


def verify_macho_extern(d, segments, dylibs, bind, entryoff, expected):
    """Decode classic bind opcodes, simulate dyld GOT binding with
    SysV sum stubs, map image at vmaddr, execute entry."""
    bind_off, bind_size = bind
    stream = d[bind_off:bind_off + bind_size]
    binds = []  # (ordinal, symbol, segidx, offset)
    ordinal = None
    symbol = None
    segidx = None
    offset = None

    def uleb(i):
        result = 0
        shift = 0
        while True:
            byte = stream[i]
            i += 1
            result |= (byte & 0x7F) << shift
            shift += 7
            if not byte & 0x80:
                return result, i

    i = 0
    while i < len(stream):
        op = stream[i] & 0xF0
        imm = stream[i] & 0x0F
        i += 1
        if op == 0x00:  # DONE
            break
        elif op == 0x10:  # SET_DYLIB_ORDINAL_IMM
            ordinal = imm
        elif op == 0x20:  # SET_DYLIB_ORDINAL_ULEB
            ordinal, i = uleb(i)
        elif op == 0x40:  # SET_SYMBOL_TRAILING_FLAGS_IMM
            end = stream.index(b"\0", i)
            symbol = stream[i:end].decode()
            i = end + 1
        elif op == 0x50:  # SET_TYPE_IMM
            check(imm == 1, "bind type pointer")
        elif op == 0x70:  # SET_SEGMENT_AND_OFFSET_ULEB
            segidx = imm
            offset, i = uleb(i)
        elif op == 0x90:  # DO_BIND
            binds.append((ordinal, symbol, segidx, offset))
            offset += 8
        else:
            raise SystemExit("FAIL: unknown bind opcode %#x" % op)
    check(binds, "bind stream non-empty")
    for ordinal, symbol, segidx, offset in binds:
        check(1 <= ordinal <= len(dylibs),
              "bind ordinal %d within dylibs" % ordinal)
        check(symbol.startswith("_"), "bind symbol %s" % symbol)
        check(segments[segidx][0] == b"__DATA",
              "bind segment is __DATA")
    print("ok macho bind opcodes: " + ", ".join(
        "%s#%d %s @%s+%d" % (dylibs[o - 1], o, s,
                             segments[g][0].decode(), off_)
        for o, s, g, off_ in binds))

    # map whole image at __TEXT vmaddr, copy segment file ranges
    base_vm = segments[0][1]
    total = max(vm + vs for _n, vm, vs, _fo, _fs in segments) - base_vm
    base = mmap_at(base_vm, (total + 0xFFF) & ~0xFFF)
    check(base == base_vm, "mapped at vmaddr")
    for _name, vmaddr, _vmsize, foff, fsize in segments:
        if fsize:
            ctypes.memmove(vmaddr, d[foff:foff + fsize], fsize)

    # SysV sum stubs, arity from symbol suffix; rsp%16==8 check
    def sysv_sum_stub(nargs):
        body = b"\x48\x89\xe0\x48\x83\xe0\x0f\x48\x83\xf8\x08"
        regs = [b"\x48\x89\xf8", b"\x48\x01\xf0", b"\x48\x01\xd0",
                b"\x48\x01\xc8", b"\x4c\x01\xc0", b"\x4c\x01\xc8"]
        if nargs == 0:
            summ = b"\x31\xc0"
        else:
            summ = regs[0]
            for r in regs[1:min(nargs, 6)]:
                summ += r
            for k in range(6, nargs):
                summ += b"\x48\x03\x44\x24" + bytes([8 + (k - 6) * 8])
        summ += b"\xc3"
        bad = b"\x48\xc7\xc0\x19\xfc\xff\xff\xc3"
        return body + b"\x75" + bytes([len(summ)]) + summ + bad

    arity_words = {"Zero": 0, "One": 1, "Two": 2, "Three": 3,
                   "Four": 4, "Five": 5, "Six": 6, "Seven": 7,
                   "Eight": 8, "Twelve": 12}
    const_stubs = {
        "_objc_getClass": 0x1000, "_sel_registerName": 0x2000,
        "_objc_msgSend": 0x3000, "_NSApplicationMain": 0,
    }
    stub_page = mmap_at(None, 0x1000 + len(binds) * 0x40)
    stub_off = 0
    for ordinal, symbol, segidx, offset in binds:
        if symbol in const_stubs:
            code = b"\x48\xb8" + struct.pack("<Q", const_stubs[symbol]) + b"\xc3"
            ctypes.memmove(stub_page + stub_off, code, len(code))
            slot = segments[segidx][1] + offset
            ctypes.memmove(slot, struct.pack("<Q", stub_page + stub_off), 8)
            stub_off += 0x40
            continue
        nargs = None
        for word, n in arity_words.items():
            if symbol.endswith(word):
                nargs = n
        check(nargs is not None, "no stub arity for %s" % symbol)
        code = sysv_sum_stub(nargs)
        ctypes.memmove(stub_page + stub_off, code, len(code))
        slot = segments[segidx][1] + offset
        ctypes.memmove(slot, struct.pack("<Q", stub_page + stub_off), 8)
        stub_off += 0x40

    # patch exit syscall at entry in mapped memory, call entry
    entry = base_vm + entryoff
    code = ctypes.string_at(entry, 64)
    check(code[0] == 0xE8, "entry starts with call main")
    exit_seq = b"\x48\xc7\xc0\x01\x00\x00\x02\x0f\x05"
    idx = code.find(exit_seq)
    check(0 < idx < 32, "macOS exit syscall sequence at entry")
    patch = b"\x48\x89\xf8\xc3" + b"\x90" * (len(exit_seq) - 4)
    ctypes.memmove(entry + idx, patch, len(patch))
    fn = ctypes.CFUNCTYPE(ctypes.c_longlong)(entry)
    got = fn()
    check(got == expected, "main returned %d expected %d" % (got, expected))
    print("ok macho structural + bind-simulated GOT + entry executed, "
          "main=%d (dyld simulated; not a macOS run)" % got)

def verify_macho(path, expected):
    d = open(path, "rb").read()
    magic, cputype, _sub, filetype, ncmds, _sizeofcmds = \
        struct.unpack_from("<IIIIII", d, 0)
    check(magic == 0xFEEDFACF, "MH_MAGIC_64")
    check(cputype == 0x01000007, "CPU_TYPE_X86_64")
    check(filetype == 2, "MH_EXECUTE")
    entryoff = None
    text = None
    segments = []  # (name, vmaddr, vmsize, fileoff, filesize)
    dylibs = []
    bind = None  # (off, size)
    off = 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", d, off)
        if cmd == 0x19:  # LC_SEGMENT_64
            segname = d[off + 8:off + 24].rstrip(b"\0")
            vmaddr, vmsize, fileoff, filesize = struct.unpack_from(
                "<QQQQ", d, off + 24)
            segments.append((segname, vmaddr, vmsize, fileoff, filesize))
            if segname == b"__TEXT":
                text = (vmaddr, vmsize, fileoff, filesize)
        elif cmd == 0x0C:  # LC_LOAD_DYLIB
            nameoff = struct.unpack_from("<I", d, off + 8)[0]
            end = d.index(b"\0", off + nameoff)
            dylibs.append(d[off + nameoff:end].decode())
        elif cmd == 0x80000022:  # LC_DYLD_INFO_ONLY
            bind = struct.unpack_from("<II", d, off + 16)
        elif cmd == 0x80000028:  # LC_MAIN
            entryoff = struct.unpack_from("<Q", d, off + 8)[0]
        off += size
    check(text is not None, "__TEXT segment present")
    check(entryoff is not None, "LC_MAIN present")
    check("/usr/lib/libSystem.B.dylib" in dylibs, "libSystem load command")
    _vmaddr, _vmsize, fileoff, filesize = text
    check(fileoff <= entryoff < fileoff + filesize, "entry inside __TEXT")
    if bind is not None and bind[1] > 0:
        verify_macho_extern(d, segments, dylibs, bind, entryoff, expected)
        return
    code = bytearray(d[entryoff:fileoff + filesize])
    # entry: call main; mov rdi,rax; mov rax,0x2000001; syscall
    check(code[0] == 0xE8, "entry starts with call main")
    exit_seq = b"\x48\xc7\xc0\x01\x00\x00\x02\x0f\x05"
    idx = bytes(code).find(exit_seq)
    check(0 < idx < 32, "macOS exit syscall sequence at entry")
    # replace ONLY that sequence: mov rax,rdi; ret; nop padding
    code[idx:idx + len(exit_seq)] = b"\x48\x89\xf8\xc3" + \
        b"\x90" * (len(exit_seq) - 4)
    page = mmap_at(None, (len(code) + 0xFFF) & ~0xFFF)
    ctypes.memmove(page, bytes(code), len(code))
    fn = ctypes.CFUNCTYPE(ctypes.c_longlong)(page)
    got = fn()
    check(got == expected, "main returned %d expected %d" % (got, expected))
    print("ok macho structural + code executed on host, main=%d "
          "(exit syscall patched in copy; not a macOS run)" % got)


def verify_arm64(path):
    d = open(path, "rb").read()
    check(d[:4] == b"\x7fELF", "ELF magic")
    check(d[4] == 2 and d[5] == 1, "ELF64 little-endian")
    e_type, e_machine = struct.unpack_from("<HH", d, 16)
    check(e_machine == 183, "e_machine AArch64 (183)")
    check(e_type in (2, 3), "executable/shared object")
    entry = struct.unpack_from("<Q", d, 24)[0]
    phoff = struct.unpack_from("<Q", d, 32)[0]
    phentsize, phnum = struct.unpack_from("<HH", d, 54)
    loads = []
    for i in range(phnum):
        p_type, p_flags = struct.unpack_from("<II", d, phoff + i * phentsize)
        p_offset, p_vaddr, _p_paddr, p_filesz, p_memsz = \
            struct.unpack_from("<QQQQQ", d, phoff + i * phentsize + 8)
        if p_type == 1:  # PT_LOAD
            loads.append((p_vaddr, p_memsz, p_flags, p_offset, p_filesz))
    check(loads, "PT_LOAD segments present")
    exec_loads = [x for x in loads if x[2] & 1]
    check(exec_loads, "executable PT_LOAD present")
    check(any(v <= entry < v + m for v, m, _f, _o, _s in exec_loads),
          "entry point inside executable segment")
    # svc #0 (exit syscall) instruction word present in exec segment
    svc = struct.pack("<I", 0xD4000001)
    found = False
    for _v, _m, _f, off, filesz in exec_loads:
        if svc in d[off:off + filesz]:
            found = True
    check(found, "svc #0 instruction present")
    print("ok arm64 ELF linked (e_machine=183, entry in exec segment, "
          "svc present; assembled/linked only, NOT executed)")


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "pe":
        verify_pe(sys.argv[2], int(sys.argv[3]))
    elif mode == "macho":
        verify_macho(sys.argv[2], int(sys.argv[3]))
    elif mode == "arm64":
        verify_arm64(sys.argv[2])
    else:
        raise SystemExit("unknown mode " + mode)
