#!/usr/bin/env python3
"""Validate and compact-format Nitnem prayer transcript JSON files."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def fmt_lrc_time(seconds: float) -> str:
    mins = int(seconds // 60)
    secs = seconds % 60.0
    return f"[{mins:02d}:{secs:05.2f}]"


def validate_file(path: Path, expected_duration: float | None, write_compact: bool, write_lrc: Path | None) -> int:
    data = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(data, dict):
        segs = data.get("segments")
    elif isinstance(data, list):
        segs = data
    else:
        print(f"ERROR {path}: root must be object with 'segments' or array", file=sys.stderr)
        return 1

    if not isinstance(segs, list) or len(segs) == 0:
        print(f"ERROR {path}: 'segments' must be a non-empty list", file=sys.stderr)
        return 1

    errors: list[str] = []
    prev_end: float | None = None
    for idx, seg in enumerate(segs):
        if not isinstance(seg, dict):
            errors.append(f"segment[{idx}] is not an object")
            continue

        st = seg.get("startTime")
        en = seg.get("endTime")
        if st is None or en is None:
            errors.append(f"segment[{idx}] missing startTime/endTime")
            continue

        if not isinstance(st, (int, float)) or not isinstance(en, (int, float)):
            errors.append(f"segment[{idx}] non-numeric timestamps: {st!r}, {en!r}")
            continue

        if en <= st:
            errors.append(f"segment[{idx}] endTime ({en}) <= startTime ({st})")

        if prev_end is not None and st < prev_end - 0.01:
            errors.append(f"segment[{idx}] overlaps previous endTime ({st} < {prev_end})")

        pa_text = (seg.get("pa") or "").strip()
        if not pa_text:
            errors.append(f"segment[{idx}] missing 'pa' fallback text (required by mobile PrayerController)")

        prev_end = float(en)

    if expected_duration is not None and prev_end is not None:
        if abs(prev_end - expected_duration) > 0.25:
            errors.append(f"final endTime ({prev_end}) differs from audio duration ({expected_duration}) by >0.25s")

    if errors:
        print(f"FAIL {path} ({len(segs)} segments, {len(errors)} errors):", file=sys.stderr)
        for err in errors[:15]:
            print(f"  - {err}", file=sys.stderr)
        return 1

    if write_compact:
        lines = ['{\n  "segments": [']
        for i, seg in enumerate(segs):
            comma = "," if i + 1 < len(segs) else ""
            lines.append("    " + json.dumps(seg, ensure_ascii=False) + comma)
        lines.append("  ]\n}\n")
        path.write_text("\n".join(lines), encoding="utf-8")

    if write_lrc is not None:
        lrc_lines = [f"{fmt_lrc_time(float(seg['startTime']))}{seg['pa']}" for seg in segs]
        write_lrc.write_text("\n".join(lrc_lines) + "\n", encoding="utf-8")

    print(f"OK {path}: {len(segs)} timed segments (0.00s -> {prev_end:.2f}s)")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate Nitnem transcript JSON files.")
    parser.add_argument("files", nargs="+", type=Path, help="Transcript JSON file(s) to validate")
    parser.add_argument("--duration", type=float, default=None, help="Expected audio duration in seconds")
    parser.add_argument("--compact", action="store_true", help="Rewrite JSON with 1 segment per line")
    parser.add_argument("--write-lrc", type=Path, default=None, help="Optional output .lrc path (single input)")
    args = parser.parse_args()

    if args.write_lrc is not None and len(args.files) != 1:
        print("ERROR: --write-lrc only supports a single input JSON file", file=sys.stderr)
        return 1

    rc = 0
    for f in args.files:
        rc |= validate_file(f, args.duration, args.compact, args.write_lrc)
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
