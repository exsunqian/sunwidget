#!/usr/bin/env python3
"""Portable source wiring checks only. These are not a compiler or a visual test."""
from pathlib import Path
import hashlib
import re

root = Path(__file__).resolve().parents[1]
read = lambda name: (root / name).read_text(encoding="utf-8")
probe = read("Widget/IndependentGlassProbe.swift")
bundle = read("Widget/HostWidget.swift")
pbx = read("WidgetHostMVP.xcodeproj/project.pbxproj")
cond = "DEBUG && SUNWIDGET_GLASS_B"

assert probe.startswith("#if " + cond + "\n") and probe.rstrip().endswith("#endif")
registered = re.search(r"#if " + cond + r"\n(.*?)#endif", bundle, re.S).group(1)
variants = ["GlassControlVariant", "GlassEffectVariant", "GlassMaterialVariant"]
assert re.findall(r"IndependentGlassProbeWidget<(\w+)>\(\)", registered) == variants
for variant, surface in zip(variants, ("control", "glass", "material")):
    assert f"enum {variant}: IndependentGlassVariant {{ static let surface = IndependentGlassSurface.{surface} }}" in probe
assert "struct IndependentGlassProbeWidget<Variant: IndependentGlassVariant>: Widget" in probe
assert "private var surface: IndependentGlassSurface { Variant.surface }" in probe
assert "init() {}" in probe
assert "case control = \"B0\", glass = \"B1\", material = \"B2\"" in probe
assert probe.count("GlassProbeForeground(anchor:") == 1 and probe.count("StaticConfiguration(") == 1
for token in ("case .control:\n            Color.clear", ".glassEffect(.regular,", ".fill(.ultraThinMaterial)", ".containerBackgroundRemovable(false)", ".contentMarginsDisabled()"):
    assert token in probe, token
for token in ("class_getInstanceMethod(", 'v.majorVersion == 27, v.minorVersion == 3', "NSClassFromString("):
    assert token in probe
for forbidden in ("method_exchangeImplementations", "method_setImplementation", "class_replaceMethod",
                  "objc_msgSend", ".perform(", "dlsym(", "dlopen(", "URLSession", "PHPhotoLibrary", "UserDefaults"):
    assert forbidden not in probe
assert pbx.count("$(SUNWIDGET_INDEPENDENT_GLASS_FLAG)") == 1
assert re.search(r'5D347E9C9E7CF37AD766A666 = \{ isa = XCBuildConfiguration;[^\n]*"DEBUG \$\(SUNWIDGET_INDEPENDENT_GLASS_FLAG\)"[^\n]*name = Debug;', pbx)
assert pbx.count("; name = Release;") >= 2
phase = re.search(r"82CE34952E166218838BE670 = \{ isa = PBXSourcesBuildPhase;[^\n]*", pbx).group()
for file,ref,bld in (("IndependentGlassProbe","BB99AABB0000000000000011","BB99AABB0000000000000012"),("GlassProbeForeground","BB99AABB0000000000000001","BB99AABB0000000000000002")):
    assert pbx.count(f'path = "Widget/{file}.swift"') == 1
    assert f"{bld} = {{ isa = PBXBuildFile; fileRef = {ref};" in pbx
    assert bld in phase
digest = hashlib.sha256((root/"Widget/GlassProbeForeground.swift").read_bytes()).hexdigest()
assert digest == "c71c1c66ebcf356420040524309dff1f26b762f4296d0b81e570f0e17f8a5e64", digest
print("B PASS: isolated opt-in registration, three native backgrounds, read-only diagnostics, widget target wiring, shared A/B artwork identity.")
