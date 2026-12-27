#!/usr/bin/env python3
"""Deterministic non-artwork RGBA entropy fixture; never reads user files."""
from pathlib import Path
import random, struct, zlib
rng = random.Random(20261227)
def chunk(typ, data):
    return struct.pack(">I",len(data))+typ+data+struct.pack(">I",zlib.crc32(typ+data)&0xffffffff)
w=h=510
raw=b"".join(b"\x00"+rng.randbytes(w*4) for _ in range(h))
png=(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,6,0,0,0))
     +chunk(b"IDAT",zlib.compress(raw,1))+chunk(b"IEND",b""))
assert len(png)<1048576
destination=Path(__file__).resolve().parent/"synthetic-entropy.png"
destination.write_bytes(png)
print("Synthetic PNG bytes",len(png),"pixels",w*h)
