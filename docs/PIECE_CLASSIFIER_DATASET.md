# Xiangqi piece-classifier dataset

The iOS app expects a Core ML model named `PieceClassifier.mlmodel` (or a compiled
`PieceClassifier.mlmodelc`) whose output labels exactly match the 15 labels below.
The repository does not contain a trained model or a licensed training dataset yet.

## Required labels

`empty`, `red_r`, `red_n`, `red_b`, `red_a`, `red_k`, `red_c`, `red_p`,
`black_r`, `black_n`, `black_b`, `black_a`, `black_k`, `black_c`, `black_p`.

## Folder layout

Store one crop per board intersection. Crops must include the full piece and enough
surrounding board texture to distinguish an empty intersection. Keep source game or
recording identity in metadata so adjacent frames from the same game never leak
between training, validation, and test sets.

```text
dataset/
  train/
    empty/
    red_r/
    ...
  val/
    empty/
    red_r/
    ...
  test/
    empty/
    red_r/
    ...
  metadata.csv
```

Use PNG, JPG, or JPEG files. Aim for balanced classes, and include different board
themes, piece fonts, device resolutions, compression levels, lighting, scaling,
anti-aliasing, and partially obscured intersections. Do not use near-identical
adjacent frames as independent samples across different splits.

Optional `metadata.csv` columns:

| Column | Meaning |
| --- | --- |
| `relative_path` | Path relative to the dataset root |
| `label` | One of the 15 exact labels |
| `split` | `train`, `val`, or `test` |
| `game_id` | Stable ID for the source game or recording |

If metadata is used, every `game_id` must belong to exactly one split.

## Validate before training

Run:

```bash
python3 tools/validate_xiangqi_dataset.py ./dataset --metadata ./dataset/metadata.csv
```

The validator checks required class folders, supported image signatures, empty files,
and (when metadata is supplied) game/session leakage across splits. It does not train
a model, measure accuracy, or certify image labels.

## Training and integration gates

1. Label the crops and review a sample from every class manually.
2. Split by source game/session, not by random individual frame.
3. Train a 15-class image classifier and inspect per-class precision/recall and the
   confusion matrix. Empty-vs-piece errors are especially costly.
4. Export to Core ML with the exact label strings above.
5. Add the model to the app target and, if classification runs inside the broadcast
   extension, ensure the extension can access the model resource too.
6. Test on held-out screenshots from games and themes absent from training.
7. Do not lower the runtime confidence threshold just to hide model errors; tune it
   against held-out data and preserve an explicit unknown/failure path.

No model weights are included in this repository. Do not treat this document or the
validator as evidence that recognition is production-ready.
