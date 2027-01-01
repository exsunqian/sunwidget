"""Create disposable, invented abstract test assets; never copy owner-local art.

Run only in a disposable git checkout whose private paths are gitignored:
  python make_synthetic_scene_fixture.py --checkout-root . \
      --app-pack App/Resources/GPTDayScenesPrivate/gptDragon \
      --widget-pack Widget/Resources/GPTDayScenesPrivate/gptDragon \
      --confirm-disposable-checkout
No third-party packages, network calls, media inputs, or user data are used.
The synthetic pack is for compile/simulator testing only, never shipping.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import stat
import struct
import subprocess
import zlib

IDS = tuple(f"{i:02d}" for i in range(1, 21))
SIZE = 320
APP_RELATIVE = Path("App/Resources/GPTDayScenesPrivate/gptDragon")
WIDGET_RELATIVE = Path("Widget/Resources/GPTDayScenesPrivate/gptDragon")
STAR_IDS = {"02", "05", "06", "07", "08", "09", "11", "14", "15"}
ONCE_IDS = {"01", "10", "12", "18", "19"}
SYNTHETIC_NOTE = "SYNTHETIC_TEST_FIXTURE; invented abstract geometric glyph; disposable simulator test only; not owner artwork; do not ship."
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
LIMIT_FILE = 1_048_576
LIMIT_CATALOG = 1_048_576


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def is_link(path: Path) -> bool:
    info = path.lstat()
    return path.is_symlink() or bool(getattr(info, "st_file_attributes", 0) & getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0x400))


def checked_checkout(checkout_root: Path) -> Path:
    raw = checkout_root.absolute()
    require(raw.is_dir() and not is_link(raw), "checkout root must be a real directory")
    root = raw.resolve()
    # Reject any symlink/reparse in the supplied path, including ancestor directories.
    for parent in (raw, *raw.parents):
        require(not is_link(parent), "checkout path traverses a symlink/reparse point")
    git_root = Path(subprocess.check_output(["git", "-C", str(root), "rev-parse", "--show-toplevel"], text=True).strip()).resolve()
    require(root == git_root, "checkout root must be the exact git root")
    return root


def checked_pack(root: Path, path: Path, relative: Path) -> Path:
    supplied = path if path.is_absolute() else root / path
    expected = root / relative
    require(supplied.absolute() == expected.absolute(), "fixture target must be the exact target-specific private pack under checkout root")
    require(supplied.resolve() == expected and supplied.resolve().is_relative_to(root), "fixture target escapes checkout")
    for p in (supplied, *supplied.parents):
        if p == root:
            break
        if p.exists() or p.is_symlink():
            require(p.is_dir() and not is_link(p), "fixture target traverses a non-directory or link")
    require(subprocess.run(["git", "-C", str(root), "check-ignore", str(relative / "catalog.json")], capture_output=True).returncode == 0, "target catalog must be gitignored")
    require(not subprocess.check_output(["git", "-C", str(root), "ls-files", "--", relative.as_posix()]).strip(), "target must contain no tracked files")
    return expected


def ensure_empty(pack: Path) -> None:
    require(not (pack / "catalog.json").exists(), "refusing to overwrite an existing catalog")
    require(not pack.exists() or not any(pack.iterdir()), "refusing to use a nonempty pack directory")


def phase_counts(scene: str) -> tuple[int, int, int]:
    if scene in STAR_IDS:
        return 12, 108, 12
    if scene == "01":
        return 18, 49, 29
    # Mimic known scheduling lengths, not the visual content or source files.
    core = {"03": 96, "04": 121, "10": 120, "12": 96, "13": 169,
            "16": 145, "17": 120, "18": 120, "19": 80, "20": 42}
    return 0, core[scene], 0


def phase_variants(scene: str) -> tuple[list[tuple[int, int]], int]:
    """Return tuples (synthetic variation, opacity); index identifies visible core poster."""
    enter, core, leave = phase_counts(scene)
    # At least three distinct core images, all visible. The values vary for each scene.
    body = [((i * 3 // core + int(scene)) % 3, 255) for i in range(core)]
    first, last = body[0][0], body[-1][0]
    # Four discrete synthetic opacity states are sufficient to exercise entry/exit.
    start = [(first, (0, 85, 170, 255)[min(3, i * 4 // enter)]) for i in range(enter)]
    end = [(last, (255, 170, 85, 0)[min(3, i * 4 // leave)]) for i in range(leave)]
    return start + body + end, enter + core // 2


def glyph_rgba(scene: str, variant: int, opacity: int) -> bytes:
    n = int(scene)
    require(scene in IDS and 0 <= variant <= 2 and opacity in {0, 85, 170, 255}, "unknown synthetic glyph variant")
    if opacity == 0:
        return bytes(SIZE * SIZE * 4)
    # Nonfigurative bars, diamonds and dots, with deliberately distinct action colors.
    tint = ((n * 47 + 67) % 180 + 48, (n * 73 + 17) % 180 + 48, (n * 29 + 111) % 180 + 48)
    cx, cy = 160 + (variant - 1) * 20, 145 + (n % 3 - 1) * 12
    out = bytearray(SIZE * SIZE * 4)
    def set_px(x: int, y: int, rgb: tuple[int, int, int], alpha: int = 255) -> None:
        i = (y * SIZE + x) * 4
        out[i:i + 4] = bytes((*rgb, (alpha * opacity) // 255))
    for y in range(50, 244):
        for x in range(50, 270):
            dx, dy = x - cx, y - cy
            if abs(dx) + abs(dy) < 59:
                set_px(x, y, tint)
            elif abs(dx) + abs(dy) < 64:
                set_px(x, y, (247, 250, 252))
            elif (x - 85) ** 2 + (y - (67 + variant * 20)) ** 2 < 11 ** 2:
                set_px(x, y, (235, 245, 248))
            elif 72 <= x <= 72 + n * 7 and 221 <= y <= 232:
                set_px(x, y, tint)
    return bytes(out)


def png_chunk(kind: bytes, body: bytes) -> bytes:
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xffffffff)


def make_png(scene: str, variant: int, opacity: int) -> bytes:
    pixels = glyph_rgba(scene, variant, opacity)
    stride = SIZE * 4
    scan = b"".join(b"\x00" + pixels[j:j + stride] for j in range(0, len(pixels), stride))
    # 8-bit RGBA PNG color type 6. Filter type zero, no ancillary/text chunks.
    ihdr = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
    return PNG_MAGIC + png_chunk(b"IHDR", ihdr) + png_chunk(b"IDAT", zlib.compress(scan, 9)) + png_chunk(b"IEND", b"")


def write_new(path: Path, data: bytes) -> None:
    require(len(data) <= LIMIT_FILE, "fixture asset exceeds size limit")
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("xb") as f:
        f.write(data)


def serialize_catalog(actions: list[dict]) -> bytes:
    data = (json.dumps({"schema": 1, "role": "gptDragon", "actions": actions}, separators=(",", ":")) + "\n").encode("utf-8")
    require(len(data) <= LIMIT_CATALOG, "fixture catalog exceeds size limit")
    return data


def build_fixture(root: Path, app: Path, widget: Path) -> None:
    ensure_empty(app)
    ensure_empty(widget)  # preflight BOTH before any writes
    host_records, widget_records = [], []
    for scene in IDS:
        variants, poster_exposure = phase_variants(scene)
        enter, core, leave = phase_counts(scene)
        files, sequence, seen = [], [], {}
        for variant in variants:
            if variant not in seen:
                data = make_png(scene, *variant)
                idx = len(files)
                rel = f"{scene}/{idx:03d}.png"
                write_new(app / rel, data)
                files.append({"file": rel, "sha256": sha(data), "bytes": len(data)})
                seen[variant] = idx
            sequence.append(seen[variant])
        poster = sequence[poster_exposure]
        mode = "continuous" if scene == "20" else "onceThenStill" if scene in ONCE_IDS else "ambient"
        host_records.append({"id": scene, "fps": 24, "width": SIZE, "height": SIZE,
                             "files": files, "sequence": sequence, "posterIndex": poster,
                             "entryFrames": enter, "coreFrames": core, "exitFrames": leave,
                             "playback": mode, "sourceNote": SYNTHETIC_NOTE})
        data = (app / files[poster]["file"]).read_bytes()
        wrel = f"{scene}/000.png"
        write_new(widget / wrel, data)
        widget_records.append({"id": scene, "fps": 24, "width": SIZE, "height": SIZE,
                               "files": [{"file": wrel, "sha256": sha(data), "bytes": len(data)}],
                               "sequence": [0], "posterIndex": 0, "entryFrames": 0,
                               "coreFrames": 1, "exitFrames": 0, "playback": "posterOnly",
                               "sourceNote": SYNTHETIC_NOTE})
    write_new(app / "catalog.json", serialize_catalog(host_records))
    write_new(widget / "catalog.json", serialize_catalog(widget_records))
    print(json.dumps({"fixture": "SYNTHETIC_TEST_ONLY", "actions": len(host_records),
                      "host_pngs": sum(len(r["files"]) for r in host_records),
                      "host_exposures": sum(len(r["sequence"]) for r in host_records),
                      "widget_posters": len(widget_records)}, indent=2))


def cli() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkout-root", required=True, type=Path, help="explicit disposable git checkout root")
    parser.add_argument("--app-pack", required=True, type=Path, help="explicit App private target path, relative to checkout or absolute")
    parser.add_argument("--widget-pack", required=True, type=Path, help="explicit Widget private target path, relative to checkout or absolute")
    return parser


def main() -> None:
    parser = cli()
    parser.add_argument("--confirm-disposable-checkout", action="store_true", required=True,
                        help="explicitly acknowledge temporary test checkout; never overwrite owner-local assets")
    args = parser.parse_args()
    root = checked_checkout(args.checkout_root)
    app = checked_pack(root, args.app_pack, APP_RELATIVE)
    widget = checked_pack(root, args.widget_pack, WIDGET_RELATIVE)
    build_fixture(root, app, widget)


if __name__ == "__main__":
    main()
