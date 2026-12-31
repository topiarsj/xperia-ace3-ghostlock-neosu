# [AI-GENERATED] 本文件由 AI（WorkBuddy）生成，仅作个人研究记录。
import struct, sys

src = sys.argv[1] if len(sys.argv) > 1 else 'build/kernelsu.ko'
dst = sys.argv[2] if len(sys.argv) > 2 else 'build/kernelsu_fixed.ko'

data = bytearray(open(src, 'rb').read())
shoff = struct.unpack_from('<Q', data, 0x28)[0]
shnum = struct.unpack_from('<H', data, 0x3C)[0]
shstrndx = struct.unpack_from('<H', data, 0x3E)[0]
secs = [struct.unpack_from('<IIQQQQIIQQ', data, shoff + i * 64) for i in range(shnum)]

def sname(off):
    so = secs[shstrndx][4]
    e = data.find(b'\0', so + off)
    return data[so + off:e].decode()

idx = {sname(s[0]): i for i, s in enumerate(secs)}
symtab = secs[idx['.symtab']]
strtab = secs[symtab[6]]
st_off = strtab[4]

syms = []
for i in range(symtab[5] // 24):
    o = symtab[4] + i * 24
    st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', data, o)
    syms.append((st_name, st_shndx, st_value))

mapping = {
    b'strncpy_from_user_nofault': b'strncpy_from_unsafe_user',
    b'copy_from_user_nofault': b'probe_user_read',
    b'copy_to_user_nofault': b'probe_user_write',
}

def getname(off):
    e = data.find(b'\0', st_off + off)
    return bytes(data[st_off + off:e])

all_offsets = set(s[0] for s in syms if s[0])
patched = 0
for off, shndx, val in syms:
    if shndx != 0 or off == 0:
        continue
    nm = getname(off)
    if nm in mapping:
        new = mapping[nm]
        oldlen = len(nm)
        for o2 in all_offsets:
            if o2 != off and off < o2 < off + oldlen + 1:
                raise SystemExit('overlap at sym offset %d' % o2)
        assert len(new) <= oldlen
        data[st_off + off:st_off + off + oldlen] = new + b'\0' * (oldlen - len(new))
        print('patched', nm.decode(), '->', new.decode())
        patched += 1
assert patched == 3, patched

und = set()
for i in range(symtab[5] // 24):
    o = symtab[4] + i * 24
    st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', data, o)
    if st_shndx == 0 and st_name:
        und.add(getname(st_name).decode())

dev = set()
try:
    for line in open('device_kallsyms.txt', errors='replace'):
        p = line.split()
        if len(p) >= 3:
            dev.add(p[2])
except FileNotFoundError:
    dev = None

open(dst, 'wb').write(data)
print('wrote %s (%d bytes), undefined=%d' % (dst, len(data), len(und)))
if dev is not None:
    missing = [u for u in sorted(und) if u not in dev]
    print('missing:', missing)
