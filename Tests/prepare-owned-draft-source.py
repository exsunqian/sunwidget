#!/usr/bin/env python3
"""Extract exact Foundation-only production draft code to test on macOS.

The App's Workbench file also contains UIKit views. This helper avoids a second
handwritten implementation of draft persistence. The generated source is test
input only, not a product target or a modification of the Workbench.
"""
from pathlib import Path
import sys

if len(sys.argv) != 2:
    raise SystemExit("usage: python3 Tests/prepare-owned-draft-source.py output.swift")
repo = Path(__file__).resolve().parents[1]
source = (repo / "App/Workbench.swift").read_text(encoding="utf-8")
start = source.index("struct WorkshopDraft: Codable, Sendable")
end = source.index("@MainActor private enum WorkshopThumbnails", start)
snapshots = [line for line in source.splitlines()
             if "struct Snapshot: Codable, Equatable, Sendable" in line]
if len(snapshots) != 1:
    raise SystemExit("exact production snapshot declaration not found")
output = Path(sys.argv[1])
output.write_text("import Foundation\n\n// Exact source excerpts from App/Workbench.swift without UIKit-only editor parts.\nenum WorkshopCodec {\n"
                  + snapshots[0] + "\n}\n" + source[start:end], encoding="utf-8")
