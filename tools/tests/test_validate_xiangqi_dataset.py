#!/usr/bin/env python3
"""Unit tests for validate_xiangqi_dataset.py."""
import csv
import tempfile
import unittest
import sys
from pathlib import Path

# Make the tools/ directory importable when unittest discovers tests from the repo root.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from validate_xiangqi_dataset import CLASSES, validate


PNG = b"\x89PNG\r\n\x1a\n" + b"test-image-payload"


class DatasetValidatorTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name) / "dataset"
        for split in ("train", "val", "test"):
            for label in CLASSES:
                folder = self.root / split / label
                folder.mkdir(parents=True)
                (folder / "sample.png").write_bytes(PNG)

    def tearDown(self):
        self.temp.cleanup()

    def write_metadata(self, rows):
        path = self.root / "metadata.csv"
        with path.open("w", encoding="utf-8", newline="") as handle:
            writer = csv.DictWriter(
                handle, fieldnames=["relative_path", "label", "split", "game_id"]
            )
            writer.writeheader()
            writer.writerows(rows)
        return path

    def test_accepts_complete_dataset(self):
        self.assertEqual(validate(self.root, None), 0)

    def test_rejects_missing_class_samples(self):
        (self.root / "val" / "red_k" / "sample.png").unlink()
        self.assertEqual(validate(self.root, None), 1)

    def test_rejects_invalid_image_signature(self):
        (self.root / "train" / "red_r" / "sample.png").write_bytes(b"not png")
        self.assertEqual(validate(self.root, None), 1)

    def test_rejects_game_leakage_between_splits(self):
        metadata = self.write_metadata([
            {"relative_path": "train/red_r/sample.png", "label": "red_r", "split": "train", "game_id": "game-1"},
            {"relative_path": "val/red_r/sample.png", "label": "red_r", "split": "val", "game_id": "game-1"},
        ])
        self.assertEqual(validate(self.root, metadata), 1)

    def test_rejects_metadata_that_disagrees_with_file_location(self):
        metadata = self.write_metadata([
            {"relative_path": "train/red_r/sample.png", "label": "black_k", "split": "val", "game_id": "game-2"},
        ])
        self.assertEqual(validate(self.root, metadata), 1)


if __name__ == "__main__":
    unittest.main()
