"""Public glass experiment: pure standard library; no device/SDK claim."""
from pathlib import Path
import base64
import hashlib
import re
import struct
import zlib

root = Path(__file__).resolve().parents[1]
foreground = (root / "Widget/GlassProbeForeground.swift").read_text()
provider = (root / "Widget/PublicGlassProbeWidget.swift").read_text()
bundle = (root / "Widget/HostWidget.swift").read_text()
project = (root / "WidgetHostMVP.xcodeproj/project.pbxproj").read_text()
for text in (foreground, provider):
    assert text.startswith("#if DEBUG\n") and text.rstrip().endswith("#endif")
assert re.search(r"#if DEBUG\s+ConfigFileProbeWidget\(\)\s+PublicGlassProbeWidget\(\)\s+#endif", bundle)
assert 'AppIntentConfiguration(kind:ProcessIdentity.widgetKind' in bundle
assert 'StaticConfiguration(kind: "SunWidget.lab.systemGlass.A"' in provider
assert '.containerBackground(for: .widget)' in provider and '.containerBackgroundRemovable(true)' in provider
assert 'Color(uiColor: .secondarySystemBackground)' in provider and '.glassEffect' not in provider
assert '.supportedFamilies([.systemSmall, .systemMedium])' in provider
assert 'GlassProbeForeground(anchor: entry.date,' in provider
assert '@Environment(\\.showsWidgetContainerBackground)' in foreground and '@Environment(\\.widgetRenderingMode)' in foreground
assert '.widgetAccentedRenderingMode(.fullColor)' in foreground and 'widgetAccentable()' in foreground
assert 'if !reduceMotion && !isDim && GlassProbeInk.hasPulseFont' in foreground and 'Text(timerInterval:' in foreground
assert not any(x in foreground + provider for x in ('URLSession', 'UserDefaults', 'WidgetRepository', 'performSelector'))
srcphase = next(s for s in project.splitlines() if '82CE34952E166218838BE670 = { isa = PBXSourcesBuildPhase;' in s)
for path in ('Widget/PublicGlassProbeWidget.swift', 'Widget/GlassProbeForeground.swift'):
    ref = re.search(r'([0-9A-F]{24}) = \{ isa = PBXFileReference;[^\n]*path = "' + re.escape(path) + '"', project)[1]
    build = re.search(r'([0-9A-F]{24}) = \{ isa = PBXBuildFile; fileRef = '+ref, project)[1]
    assert build in srcphase
    assert sum(build in line for line in project.splitlines() if 'isa = PBXSourcesBuildPhase' in line) == 1

im = base64.b64decode(re.search(r'Data\(base64Encoded: "([A-Za-z0-9+/=]+)"', foreground)[1], validate=True)
assert hashlib.sha256(im).hexdigest() == "c44977ac527e8eb3f6bf1d61e0b68e92acbd75eadf0e09e90ae5f2489b688c50"
assert im[:8] == b'\x89PNG\r\n\x1a\n'
p = 8
parts = []
while p < len(im):
    n = int.from_bytes(im[p:p+4], 'big')
    kind, chunk = im[p+4:p+8], im[p+8:p+8+n]
    assert zlib.crc32(kind + chunk) == int.from_bytes(im[p+n+8:p+n+12], 'big')
    if kind == b'IHDR':
        w,h,bits,channels,cm,ft,il = struct.unpack('>IIBBBBB', chunk)
        assert (w,h,bits,channels,cm,ft,il) == (128,96,8,6,0,0,0)
    if kind == b'IDAT': parts.append(chunk)
    p += n + 12
assert p == len(im) and kind == b'IEND'
pixels = zlib.decompress(b''.join(parts)); stride = 4*w
assert len(pixels) == (stride+1)*h
rows = []
for y in range(h):
    s = y*(stride+1); f = pixels[s]; row=bytearray(pixels[s+1:s+1+stride])
    prev = rows[-1] if y else bytes(stride)
    for i in range(stride):
        a,b,c = row[i-4] if i>=4 else 0, prev[i], prev[i-4] if i>=4 else 0
        target = a+b-c
        paeth = min((a,b,c), key=lambda x:abs(target-x))
        row[i] = (row[i] + (0,a,b,(a+b)//2,paeth)[f])%256
    rows.append(row)
allpix = [tuple(r[i:i+4]) for r in rows for i in range(0, stride, 4)]
assert all(rows[y][4*x+3]==0 for x,y in [(0,0),(w-1,0),(0,h-1),(w-1,h-1)])
assert sum(a == 0 for r,g,b,a in allpix) > 3000
assert sum(a>220 and r>200 and b>g+12 and g>75 for r,g,b,a in allpix)>100
assert sum(a>220 and r>185 and g>110 and g>b+25 for r,g,b,a in allpix)>30
print("PASS — debug gallery + target wiring + removable background + foreground/clock contract + decoded RGBA reference.")
