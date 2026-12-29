# 15-class Xiangqi Core ML recognition

## Required model resource

Add a trained Core ML model named `PieceClassifier.mlmodel` to the iOS app target. Xcode compiles it to `PieceClassifier.mlmodelc` in the app bundle.

The model must output exactly these class identifiers:

```
empty
red_r red_n red_b red_a red_k red_c red_p
black_r black_n black_b black_a black_k black_c black_p
```

The Swift label mapping is centralized in `XiangqiPieceLabel`.

## What is implemented

- Vision/Core ML model loading from the compiled app-bundle resource.
- Classification of a supplied crop rectangle.
- Confidence threshold with explicit failure for low-confidence predictions.
- Explicit distinction between `empty` and unknown/failed classification.
- End-to-end frame recognition service connecting Vision rectangle detection, Core Image perspective correction, and the piece-classification pipeline.\n- Heuristic first-pass board quadrilateral detection with Vision rectangle requests.\n- Four-corner perspective rectification using Vision's quadrilateral observation and Core Image.\n- Generation of 90 intersection-centered crop rectangles in FEN order.\n- Sequential 90-point recognition pipeline with frame-stability gating.\n- FEN builder requiring exactly 90 square results and exactly one red king and one black king.
- Full six-field FEN output, with side-to-move supplied by the caller.

## What is not included

The trained `.mlmodel` is not in this repository yet. A folder tree with 15 class names is only a dataset layout; it is not training data and cannot produce a trained classifier by itself.

Collect real board-intersection crops from the supported Xiangqi apps. Split training/validation by source game or recording session to avoid near-duplicate leakage. Include empty intersections across different board themes, piece designs, lighting, scaling and compression. Keep class names identical to the labels above.

Do not use the whole 9x10 rectangular board-cell crop blindly: Xiangqi pieces sit on line intersections. The caller must first detect the board quadrilateral. `BoardImageGeometry.rectify` performs perspective correction, and `allIntersectionCrops` derives the 90 intersection-centered crops. The pipeline then classifies one crop at a time to limit memory spikes.

## Runtime integration sequence

1. Detect and calibrate board geometry.
2. Generate 90 intersection-centered crop rectangles.
3. Classify each crop. Any low-confidence or failed result remains unknown and invalidates that frame; it must not be silently changed to `empty`.
4. Require stable matching board results across multiple frames; an unchanged stable FEN is reported separately and should not start another engine search.
5. Feed captured frames through `BoardFrameRecognitionService`; overlapping frames are dropped while one frame is being processed.\n6. Determine the real side to move from game state / move tracking.
7. Build full FEN with `XiangqiBoardFENBuilder`.
8. Send the full FEN to `EngineManager`.

## Important limitations

- The current classifier is a model-loading and inference wrapper, not a trained model. The model resource must be included in whichever target runs recognition (app or broadcast extension).
- The FEN builder checks square count and king counts, not every Xiangqi legality rule.
- The included Vision rectangle detector is heuristic: it ranks candidates by confidence, area, and an approximate 8:9 bounding-box ratio. It can still select a UI panel or miss unusual board themes; real screenshots and a manual-corner fallback are needed for production reliability.\n- The current geometry assumes the rectified image is framed tightly around the outermost 9x10 intersections and oriented Red-at-bottom. Real app screenshots must be used to calibrate margins and orientation.\n- Side-to-move is an external input; the pipeline does not infer whose turn it is.
- Recognition accuracy must be measured on real captures before claiming live reliability.
