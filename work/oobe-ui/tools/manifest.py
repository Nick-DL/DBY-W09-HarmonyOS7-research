#!/usr/bin/env python3
"""Regenerate assets/MANIFEST.md (sha256 + dimensions)."""
import hashlib
from pathlib import Path
from PIL import Image

A = Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/assets")
rows = []
for p in sorted(A.rglob("*")):
    if not p.is_file() or p.name == "MANIFEST.md":
        continue
    rel = p.relative_to(A)
    h = hashlib.sha256(p.read_bytes()).hexdigest()
    dim = ""
    if p.suffix.lower() in (".png", ".jpg", ".jpeg"):
        try:
            im = Image.open(p)
            dim = f"{im.width}x{im.height}"
        except Exception:
            pass
    rows.append((str(rel), p.stat().st_size, dim, h))
lines = ["# OOBE assets manifest (H7 HwStartupGuide v7.0.0.145, source HAP sha256 32e3e0a8...)",
         "", "| file | bytes | dim | sha256 |", "|---|---|---|---|"]
for rel, size, dim, h in rows:
    lines.append(f"| `{rel}` | {size} | {dim} | `{h}` |")
(A / "MANIFEST.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
print("manifest rows:", len(rows))
