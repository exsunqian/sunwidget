#!/usr/bin/env python3
"""Offline sanity check for distributed examples. Not an iOS runtime test."""
import json
from math import isfinite
from pathlib import Path
from uuid import UUID

ROOT = Path(__file__).resolve().parents[1]
expected = {
    "PocketMonth": "monthGrid", "WeekMemo": "weekStrip", "MonthTrail": "monthDots",
    "ReadingLog": "sparkline", "CashFlow": "barChart",
}
identities = set()

def verify(ok, label):
    if not ok:
        raise ValueError(label)

def unique(obj):
    identifier = UUID(obj["id"])
    verify(identifier not in identities, "duplicate example or module UUID")
    identities.add(identifier)

def exact(pairs):
    result = dict(pairs)
    verify(len(result) == len(pairs), "duplicate JSON key")
    return result

for name, kind in expected.items():
    raw = (ROOT / "Examples" / "Daybook" / (name + ".wpack")).read_bytes()
    verify(len(raw) <= 1_048_576, "oversize fixture")
    p = json.loads(raw, object_pairs_hook=exact)
    verify(p["schemaVersion"] == p["version"] == 1, "schema or version")
    unique(p)
    t = p["template"]
    verify(t["kind"] == "composition" and t["animated"]["fallback"]["bool"] is False, "scene")
    verify(t["composition"]["layout"] == "vertical" and 2 <= t["composition"]["spacing"] <= 16, "layout")
    modules = t["composition"]["modules"]
    verify(any(m["kind"] == kind for m in modules) and 1 <= len(modules) <= 12, "missing requested module")
    for m in modules:
        unique(m)
        verify(m["scale"] in {"small", "medium", "large"}, "scale")
        if m["kind"] in {"barChart", "sparkline"}:
            a = m["samples"]
            verify(1 <= len(a) <= 31 and all(type(v) in (float, int) and isfinite(v) and abs(v) <= 1e12 for v in a), "invalid points")
            verify("手填示例" in m["caption"]["fallback"]["text"], "missing data provenance")
        else:
            verify("samples" not in m, "unexpected samples")
    print("PASS", name, kind)
print("OK: 5 distributable packages;", len(identities), "distinct IDs. Not a device/rendering test.")
