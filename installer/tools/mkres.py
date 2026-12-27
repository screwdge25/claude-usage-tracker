#!/usr/bin/env python3
"""Developer tool: builds rsrc_windows_amd64.syso (app icon + 'run as invoker' manifest) for the installer.
Needs Pillow. Output is committed, so normal builds only need Go.   Usage: python3 tools/mkres.py ../icon.png"""
import struct, sys, io
from PIL import Image

src = Image.open(sys.argv[1]).convert('RGBA')
SIZES = [16, 24, 32, 48, 64, 128, 256]

def dib(img):
    w, h = img.size; px = img.load()
    out = struct.pack('<IiiHHIIiiII', 40, w, h * 2, 1, 32, 0, 0, 0, 0, 0, 0)
    rows = bytearray()
    for y in range(h - 1, -1, -1):
        for x in range(w):
            r, g, b, a = px[x, y]; rows += bytes((b, g, r, a))
    return out + bytes(rows) + bytes(((w + 31) // 32) * 4 * h)

icons = []
for s in SIZES:
    im = src.resize((s, s), Image.LANCZOS)
    if s >= 64:
        buf = io.BytesIO(); im.save(buf, 'PNG'); data = buf.getvalue()
    else:
        data = dib(im)
    icons.append((s, data))
group = struct.pack('<HHH', 0, 1, len(icons)) + b''.join(
    struct.pack('<BBBBHHIH', s if s < 256 else 0, s if s < 256 else 0, 0, 0, 1, 32, len(d), i + 1) for i, (s, d) in enumerate(icons))
manifest = b'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v3"><security><requestedPrivileges>
    <requestedExecutionLevel level="asInvoker" uiAccess="false"/>
  </requestedPrivileges></security></trustInfo>
  <compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1"><application>
    <supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/>
  </application></compatibility>
</assembly>
'''
# type -> [(name id, data)]
tree = {3: [(i + 1, d) for i, (s, d) in enumerate(icons)], 14: [(1, group)], 24: [(1, manifest)]}
LANG = 0x0409

# layout: root dir, level-2 dirs, level-3 dirs, data entries, blobs
types = sorted(tree)
off = 16 + 8 * len(types)
l2 = {}
for t in types:
    l2[t] = off; off += 16 + 8 * len(tree[t])
l3 = {}
for t in types:
    for n, _ in sorted(tree[t]):
        l3[(t, n)] = off; off += 16 + 8
ent = {}
for t in types:
    for n, _ in sorted(tree[t]):
        ent[(t, n)] = off; off += 16
blob = {}
for t in types:
    for n, d in sorted(tree[t]):
        off = (off + 3) & ~3; blob[(t, n)] = off; off += len(d)
sec = bytearray(off)
def dirhdr(pos, nid):
    struct.pack_into('<IIHHHH', sec, pos, 0, 0, 0, 0, 0, nid)
dirhdr(0, len(types))
for i, t in enumerate(types):
    struct.pack_into('<II', sec, 16 + 8 * i, t, 0x80000000 | l2[t])
relocs = []
for t in types:
    names = sorted(tree[t]); dirhdr(l2[t], len(names))
    for i, (n, _) in enumerate(names):
        struct.pack_into('<II', sec, l2[t] + 16 + 8 * i, n, 0x80000000 | l3[(t, n)])
    for n, d in names:
        dirhdr(l3[(t, n)], 1)
        struct.pack_into('<II', sec, l3[(t, n)] + 16, LANG, ent[(t, n)])
        struct.pack_into('<IIII', sec, ent[(t, n)], blob[(t, n)], len(d), 0, 0)
        relocs.append(ent[(t, n)])
        sec[blob[(t, n)]:blob[(t, n)] + len(d)] = d
sec = bytes(sec)
ptr_raw = 20 + 40
ptr_rel = ptr_raw + len(sec)
ptr_sym = ptr_rel + 10 * len(relocs)
out = struct.pack('<HHIIIHH', 0x8664, 1, 0, ptr_sym, 1, 0, 0)
out += struct.pack('<8sIIIIIIHHI', b'.rsrc', 0, 0, len(sec), ptr_raw, ptr_rel, 0, len(relocs), 0, 0x40000040)
out += sec
for r in relocs:
    out += struct.pack('<IIH', r, 0, 3)          # IMAGE_REL_AMD64_ADDR32NB against symbol 0 (.rsrc)
out += struct.pack('<8sIhHBB', b'.rsrc', 0, 1, 0, 3, 0)
out += struct.pack('<I', 4)
open('rsrc_windows_amd64.syso', 'wb').write(out)
print('wrote rsrc_windows_amd64.syso', len(out), 'bytes,', len(relocs), 'resources')
