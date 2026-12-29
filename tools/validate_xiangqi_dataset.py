#!/usr/bin/env python3
"""Validate a folder-based Xiangqi piece-classification dataset.

Expected layout:
  dataset/
    train/<class>/*.(png|jpg|jpeg)
    val/<class>/*.(png|jpg|jpeg)
    test/<class>/*.(png|jpg|jpeg)

Optional metadata.csv columns: relative_path,label,split,game_id
When metadata is supplied, game_id values must not cross data splits.
"""
from __future__ import annotations

import argparse
import csv
import sys
from collections import Counter, defaultdict
from pathlib import Path

CLASSES = {
    "empty",
    "red_r", "red_n", "red_b", "red_a", "red_k", "red_c", "red_p",
    "black_r", "black_n", "black_b", "black_a", "black_k", "black_c", "black_p",
}
SPLITS = {"train", "val", "test"}
EXTENSIONS = {".png", ".jpg", ".jpeg"}
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
JPEG_MAGIC = b"\xff\xd8\xff"


def image_signature_ok(path: Path) -> bool:
    try:
        with path.open("rb") as handle:
            head = handle.read(8)
        if path.suffix.lower() == ".png":
            return head.startswith(PNG_MAGIC)
        return head.startswith(JPEG_MAGIC)
    except OSError:
        return False


def validate(root: Path, metadata: Path | None) -> int:
    errors: list[str] = []
    counts: dict[str, Counter[str]] = defaultdict(Counter)
    total = 0

    for split in sorted(SPLITS):
        split_dir = root / split
        if not split_dir.is_dir():
            errors.append(f"missing split directory: {split_dir}")
            continue
        for class_dir in sorted(p for p in split_dir.iterdir() if p.is_dir()):
            label = class_dir.name
            if label not in CLASSES:
                errors.append(f"unknown class folder: {class_dir}")
                continue
            for path in class_dir.rglob("*"):
                if not path.is_file():
                    continue
                if path.suffix.lower() not in EXTENSIONS:
                    errors.append(f"unsupported file type: {path}")
                    continue
                if path.stat().st_size == 0 or not image_signature_ok(path):
                    errors.append(f"empty or invalid image file: {path}")
                    continue
                counts[split][label] += 1
                total += 1

    for split in sorted(SPLITS):
        missing = sorted(CLASSES - set(counts[split]))
        if missing:
            errors.append(f"{split} has no samples for: {', '.join(missing)}")

    if metadata is not None:
        if not metadata.is_file():
            errors.append(f"metadata file not found: {metadata}")
        else:
            game_splits: dict[str, set[str]] = defaultdict(set)
            with metadata.open("r", encoding="utf-8-sig", newline="") as handle:
                reader = csv.DictReader(handle)
                required = {"relative_path", "label", "split", "game_id"}
                if not reader.fieldnames or not required.issubset(reader.fieldnames):
                    errors.append("metadata.csv must contain: relative_path,label,split,game_id")
                else:
                    for row_number, row in enumerate(reader, start=2):
                        split = (row.get("split") or "").strip()
                        label = (row.get("label") or "").strip()
                        game_id = (row.get("game_id") or "").strip()
                        relative = (row.get("relative_path") or "").strip()
                        if split not in SPLITS:
                            errors.append(f"metadata row {row_number}: invalid split '{split}'")
                        if label not in CLASSES:
                            errors.append(f"metadata row {row_number}: invalid label '{label}'")
                        if not game_id:
                            errors.append(f"metadata row {row_number}: game_id is empty")
                        elif split in SPLITS:
                            game_splits[game_id].add(split)
                        if not relative:
                            errors.append(f"metadata row {row_number}: relative_path is empty")
                        else:
                            candidate = (root / relative).resolve()
                            try:
                                candidate.relative_to(root.resolve())
                            except ValueError:
                                errors.append(f"metadata row {row_number}: path escapes dataset root: {relative}")
                            else:
                                if not candidate.is_file():
                                    errors.append(f"metadata row {row_number}: file not found: {relative}")
                                else:
                                    parts = Path(relative).parts
                                    if len(parts) < 3 or parts[0] != split or parts[1] != label:
                                        errors.append(
                                            f"metadata row {row_number}: label/split do not match file path: {relative}"
                                        )
            for game_id, split_names in game_splits.items():
                if len(split_names) > 1:
                    errors.append(
                        f"game_id '{game_id}' leaks across splits: {', '.join(sorted(split_names))}"
                    )
    else:
        print("WARNING: no metadata supplied; game/session leakage cannot be checked.")

    print(f"Validated {total} image files under {root}")
    for split in sorted(SPLITS):
        summary = ", ".join(
            f"{label}={counts[split][label]}" for label in sorted(CLASSES)
        )
        print(f"{split}: {summary or '(no valid images)'}")

    if errors:
        print(f"\nFAILED: {len(errors)} issue(s)", file=sys.stderr)
        for error in errors:
            print(f"- {error}", file=sys.stderr)
        return 1
    print("\nDataset structure and image signatures look valid.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset", type=Path, help="dataset root directory")
    parser.add_argument("--metadata", type=Path, help="optional metadata.csv")
    args = parser.parse_args()
    return validate(args.dataset, args.metadata)


if __name__ == "__main__":
    raise SystemExit(main())
