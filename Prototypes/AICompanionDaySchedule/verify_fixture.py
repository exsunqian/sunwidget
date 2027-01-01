"""Validate synthetic test packs: exact invented pixels, PNG CRCs, schema, and Widget bounds.

Use explicit --checkout-root, --app-pack and --widget-pack as for the generator.
Reads only these two private pack targets; does not regenerate or alter files.
"""
from __future__ import annotations

import json
import re
import struct
from pathlib import Path
import zlib
import sys

# Also support isolated/embedded Python interpreters that omit the script directory.
sys.path.insert(0, str(Path(__file__).resolve().parent))

from make_synthetic_scene_fixture import (
    APP_RELATIVE, WIDGET_RELATIVE, IDS, SIZE, LIMIT_FILE, LIMIT_CATALOG,
    ONCE_IDS, SYNTHETIC_NOTE, PNG_MAGIC, checked_checkout, checked_pack,
    cli, glyph_rgba, is_link, phase_counts, phase_variants, require, sha,
)


def read_plain(path: Path) -> bytes:
    require(path.is_file() and not is_link(path), "fixture file must be regular and not linked")
    require(0 < path.stat().st_size <= LIMIT_FILE, "fixture file byte limit")
    return path.read_bytes()


def parse_png(p: bytes) -> bytes:
    require(p.startswith(PNG_MAGIC), "bad PNG magic")
    pos, kinds, raw = len(PNG_MAGIC), [], bytearray()
    while pos < len(p):
        require(pos + 12 <= len(p), "truncated PNG chunk")
        n = struct.unpack_from(">I", p, pos)[0]
        kind = p[pos + 4:pos + 8]
        end = pos + 8 + n
        require(end + 4 <= len(p), "truncated PNG payload")
        body = p[pos + 8:end]
        crc = struct.unpack_from(">I", p, end)[0]
        require(zlib.crc32(kind + body) & 0xffffffff == crc, "bad PNG chunk CRC")
        kinds.append(kind)
        if kind == b"IHDR":
            require(body == struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0), "fixture must be 320-square non-interlaced RGBA8")
        elif kind == b"IDAT":
            raw.extend(body)
        elif kind == b"IEND":
            require(n == 0 and end + 4 == len(p), "invalid PNG terminator")
        else:
            raise ValueError("unexpected ancillary, text, or metadata chunk")
        pos = end + 4
    require(kinds == [b"IHDR", b"IDAT", b"IEND"], "unexpected PNG structure")
    stride = SIZE * 4 + 1
    zd = zlib.decompressobj()
    scan = zd.decompress(bytes(raw), SIZE * stride + 1)
    require(len(scan) == SIZE * stride and zd.eof and not zd.unconsumed_tail and not zd.unused_data, "bad bounded PNG scan data")
    require(all(scan[i] == 0 for i in range(0, len(scan), stride)), "unexpected filter type")
    return b"".join(scan[i + 1:i + stride] for i in range(0, len(scan), stride))


def read_catalog(pack: Path) -> list[dict]:
    require(pack.is_dir() and not is_link(pack), "missing or linked pack")
    data = read_plain(pack / "catalog.json")
    require(len(data) <= LIMIT_CATALOG, "catalog byte limit")
    obj = json.loads(data)
    require(obj.get("schema") == 1 and type(obj["schema"]) is int and obj.get("role") == "gptDragon", "catalog schema or role")
    runs = obj.get("actions")
    require(isinstance(runs, list) and [r.get("id") for r in runs] == list(IDS), "catalog must cover all 20 scene identifiers exactly once")
    return runs


def desc_data(root: Path, scene: str, desc: dict) -> tuple[bytes, bytes]:
    require(set(desc) == {"file", "sha256", "bytes"}, "unexpected descriptor keys")
    f = desc["file"]
    require(isinstance(f, str) and re.fullmatch(r"[0-9]{2}/[0-9]{3}\.png", f) and f[:2] == scene, "fixture descriptor escapes scene folder")
    require(isinstance(desc["sha256"], str) and re.fullmatch(r"[0-9a-f]{64}", desc["sha256"]), "invalid digest")
    require(type(desc["bytes"]) is int and 0 < desc["bytes"] <= LIMIT_FILE, "invalid asset byte count")
    p = root / f
    require(p.parent.is_dir() and not is_link(p.parent), "linked scene folder")
    b = read_plain(p)
    require(len(b) == desc["bytes"] and sha(b) == desc["sha256"], "PNG SHA or length mismatch")
    return b, parse_png(b)


def validate_pack(root: Path, widget_mode: bool) -> tuple[dict[str, bytes], int, int]:
    actions = read_catalog(root)
    visible_posters = {}
    expected_files = {"catalog.json"}
    bytes_total = 0
    exposure_total = 0
    for rec in actions:
        scene = rec["id"]
        require(set(rec) == {"id", "fps", "width", "height", "files", "sequence", "posterIndex", "entryFrames", "coreFrames", "exitFrames", "playback", "sourceNote"}, "action fields mismatch")
        require(rec["fps"] == 24 and rec["width"] == rec["height"] == SIZE and rec["sourceNote"] == SYNTHETIC_NOTE, "incorrect scene geometry or fixture designation")
        require(all(type(rec[k]) is int for k in ["fps", "width", "height", "posterIndex", "entryFrames", "coreFrames", "exitFrames"]), "noninteger scene metadata")
        files, seq = rec["files"], rec["sequence"]
        require(isinstance(files, list) and 1 <= len(files) <= 300 and isinstance(seq, list) and 1 <= len(seq) <= 300, "scene count bounds")
        require(all(type(i) is int and 0 <= i < len(files) for i in seq), "out-of-range file index")
        require(0 <= rec["posterIndex"] < len(files), "invalid poster index")
        entry, core, leave = rec["entryFrames"], rec["coreFrames"], rec["exitFrames"]
        require(0 <= entry <= 120 and 1 <= core <= 300 and 0 <= leave <= 120 and entry + core + leave == len(seq), "invalid playback phase counts")
        require(rec["posterIndex"] in seq[entry:entry + core], "poster index is not a core image")
        require(len({f["file"] for f in files}) == len(files), "duplicate descriptor")
        expected, poster_exposure = phase_variants(scene)
        if widget_mode:
            require(rec["playback"] == "posterOnly" and (entry, core, leave) == (0, 1, 0) and len(files) == 1 and seq == [0] and rec["posterIndex"] == 0 and files[0]["file"] == f"{scene}/000.png", "widget must hold one poster, no clip")
            chosen = [expected[poster_exposure]]
        else:
            mode = "continuous" if scene == "20" else "onceThenStill" if scene in ONCE_IDS else "ambient"
            require(rec["playback"] == mode and (entry, core, leave) == phase_counts(scene), "host playback mismatch")
            require(rec["posterIndex"] == seq[poster_exposure], "fixture poster mismatch")
            chosen = expected
        blobs, pixels = [], []
        for f in files:
            b, rgba = desc_data(root, scene, f)
            blobs.append(b)
            pixels.append(rgba)
            expected_files.add(f["file"])
            bytes_total += len(b)
        require(len(chosen) == len(seq), "synthetic expected timeline length mismatch")
        # Exact pixel check ensures a licensed or private image cannot be silently substituted.
        variant_by_file = {}
        for i, variant in zip(seq, chosen):
            if i not in variant_by_file:
                variant_by_file[i] = variant
                require(pixels[i] == glyph_rgba(scene, *variant), "non-synthetic image data or wrong timeline variant")
            else:
                require(variant_by_file[i] == variant, "file index conflates distinct intended fixture frames")
        require(set(variant_by_file) == set(range(len(files))), "unreferenced file descriptor")
        poster = rec["posterIndex"]
        alpha = pixels[poster][3::4]
        require(min(alpha) == 0 and max(alpha) == 255, "poster must be visible on a transparent canvas")
        visible_posters[scene] = blobs[poster]
        exposure_total += len(seq)
        if scene in {"19", "20"}:
            require(entry == leave == 0 and all(max(pixels[i][3::4]) == 255 for i in set(seq)), "sleep fixture must have no fades")
    actual_files = set()
    for path in root.rglob("*"):
        require(not is_link(path), "unexpected symlink/reparse point")
        if path.is_file():
            actual_files.add(path.relative_to(root).as_posix())
        else:
            require(path.is_dir(), "unexpected special file")
    require(actual_files == expected_files, "unexpected, missing, or extra physical media files")
    png_count = len(actual_files) - 1
    require(png_count <= (20 if widget_mode else 2000), "physical file count exceeded")
    require(bytes_total <= (3 if widget_mode else 400) * 1024 * 1024, "pack payload byte cap")
    if widget_mode:
        require(png_count == exposure_total == 20 and len({sha(x) for x in visible_posters.values()}) == 20, "widget must have exactly 20 distinct synthetic posters")
    return visible_posters, png_count, exposure_total


def validate(app: Path, widget: Path) -> None:
    app_posters, host_pngs, exposures = validate_pack(app, False)
    widget_posters, widget_pngs, _ = validate_pack(widget, True)
    require(app_posters == widget_posters, "Widget poster bytes differ from host core posters")
    print(json.dumps({"status": "PASS", "fixture": "SYNTHETIC_TEST_ONLY", "actions": 20,
                      "host_pngs": host_pngs, "host_exposures": exposures, "widget_posters": widget_pngs,
                      "true_rgba": True, "source_matches_invented_shapes": True,
                      "sha_and_size_verified": True, "no_tracked_pack_files": True}, indent=2))


def main() -> None:
    args = cli().parse_args()
    root = checked_checkout(args.checkout_root)
    app = checked_pack(root, args.app_pack, APP_RELATIVE)
    widget = checked_pack(root, args.widget_pack, WIDGET_RELATIVE)
    validate(app, widget)


if __name__ == "__main__":
    main()
