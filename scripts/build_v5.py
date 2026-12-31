# [AI-GENERATED] 本文件由 AI（WorkBuddy）生成，仅作个人研究记录。
import struct, sys

src = "v3.ko"
dst = "v5.ko"
data = open(src, "rb").read()

# ELF64 header
assert data[:4] == b"\x7fELF"
e_type, e_machine, e_version = struct.unpack_from("<HHI", data, 16)
e_entry, e_phoff, e_shoff = struct.unpack_from("<QQQ", data, 24)
e_flags, e_ehsize, e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx = struct.unpack_from("<IHHHHHH", data, 48)
print("shnum", e_shnum, "shoff", e_shoff, "shstrndx", e_shstrndx)

secs = []
for i in range(e_shnum):
    o = e_shoff + i * e_shentsize
    name, typ, flags, addr, offset, size, link, info, align, entsize = struct.unpack_from("<IIQQQQIIQQ", data, o)
    s = dict(idx=i, name_off=name, typ=typ, flags=flags, addr=addr, offset=offset, size=size,
             link=link, info=info, align=align, entsize=entsize, data=None)
    if typ not in (0, 8):
        s["data"] = data[offset:offset+size]
    secs.append(s)

def sname(s):
    sh = secs[e_shstrndx]["data"]
    e = sh.find(b"\0", s["name_off"])
    return sh[s["name_off"]:e].decode()
for s in secs: s["name"] = sname(s)

symtab = secs[40]
strtab = secs[42]
shstrtab = secs[e_shstrndx]
assert symtab["name"] == ".symtab" and strtab["name"] == ".strtab" and shstrtab["name"] == ".shstrtab"
print("symtab size", symtab["size"], "entries", symtab["size"]//24, "info", symtab["info"], "entsize", symtab["entsize"])
print("strtab size", strtab["size"], "shstrtab size", shstrtab["size"])

# append names
new_sec_name = ".text.cfistub"
new_sym_name = "__cfi_check"
shstr_new_off = len(shstrtab["data"])
shstrtab["data"] = shstrtab["data"] + new_sec_name.encode() + b"\0"
shstrtab["size"] = len(shstrtab["data"])
str_new_off = len(strtab["data"])
strtab["data"] = strtab["data"] + new_sym_name.encode() + b"\0"
strtab["size"] = len(strtab["data"])

NEW_SEC_IDX = len(secs)  # 43
# append symbol entry: STB_GLOBAL(1)<<4 | STT_FUNC(2) = 0x12
sym_entry = struct.pack("<IBBHQQ", str_new_off, 0x12, 0, NEW_SEC_IDX, 0, 4)
symtab["data"] = symtab["data"] + sym_entry
symtab["size"] = len(symtab["data"])
print("new symtab entries", symtab["size"]//24)

# new section: ret instruction, page aligned
new_sec = dict(idx=NEW_SEC_IDX, name_off=shstr_new_off, typ=1, flags=0x6, addr=0, offset=0,
               size=4, link=0, info=0, align=0x1000, entsize=0, data=b"\xc0\x03\x5f\xd6", name=new_sec_name)
secs.append(new_sec)

# repack file
out = bytearray(b"\0" * 64)
for s in secs:
    if s["typ"] == 0:
        s["offset"] = 0
        continue
    align = s["align"] or 1
    pad = (-len(out)) % align
    out += b"\0" * pad
    s["offset"] = len(out)
    if s["typ"] != 8 and s["data"] is not None:
        out += s["data"]
    # NOBITS: no file bytes

# section header table
while len(out) % 8: out += b"\0"
shoff_new = len(out)
for s in secs:
    out += struct.pack("<IIQQQQIIQQ", s["name_off"], s["typ"], s["flags"], s["addr"], s["offset"],
                       s["size"], s["link"], s["info"], s["align"], s["entsize"])

# ELF header
ehdr = bytearray(data[:64])
struct.pack_into("<QQQ", ehdr, 24, e_entry, e_phoff, shoff_new)
struct.pack_into("<IHHHHHH", ehdr, 48, e_flags, e_ehsize, e_phentsize, e_phnum, e_shentsize, len(secs), e_shstrndx)
out[:64] = ehdr
open(dst, "wb").write(out)
print("wrote", dst, len(out), "bytes; shoff", shoff_new)

# verify re-parse
d = open(dst, "rb").read()
shoff2 = struct.unpack_from("<Q", d, 0x28)[0]
shnum2 = struct.unpack_from("<H", d, 0x3C)[0]
shstrndx2 = struct.unpack_from("<H", d, 0x3E)[0]
assert shnum2 == len(secs), (shnum2, len(secs))
shs = []
for i in range(shnum2):
    o = shoff2 + i*64
    shs.append(struct.unpack_from("<IIQQQQIIQQ", d, o))
shd = shs[shstrndx2]
def name_of(off):
    e = d.find(b"\0", shd[4]+off); return d[shd[4]+off:e].decode()
for i, s in enumerate(shs):
    nm = name_of(s[0])
    if nm in (".symtab", ".strtab", ".shstrtab", ".text.cfistub", ".gnu.linkonce.this_module", ".text", ".modinfo"):
        print(f"sec[{i}] {nm:30s} off={s[4]:7d} size={s[5]:6d} flags=0x{s[2]:x} align=0x{s[8]:x}")
# check new symbol
st = shs[40]; sd = d[st[4]:st[4]+st[5]]; std = shs[st[6]]; strd = d[std[4]:std[4]+std[5]]
print("last symbols:")
for k in range(len(sd)//24 - 3, len(sd)//24):
    e = strd.find(b"\0", sd[k*24+0:k*24+4] and struct.unpack_from("<I", sd, k*24)[0])
    nm_off = struct.unpack_from("<I", sd, k*24)[0]
    e = strd.find(b"\0", nm_off)
    print("  ", k, strd[nm_off:e].decode(), struct.unpack_from("<BBHQQ", sd, k*24+4))
# check reloc section still sane
for i, s in enumerate(shs):
    if name_of(s[0]) == ".rela.gnu.linkonce.this_module":
        for k in range(s[5]//24):
            print("  rela this_module:", struct.unpack_from("<QQq", d, s[4]+k*24))
