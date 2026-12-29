# iOS Pikafish integration

## What is committed

- `EngineIntegration/EngineManager.swift` is the Swift-side UCI session manager and output parser.
- It deliberately has **no fake engine**. With no native transport injected, analysis returns an explicit "engine not compiled/connected" error.
- `PikafishTransport` is the boundary to the native engine. Implement it with a C/C++ bridge compiled into the iOS app.

## Important iOS constraint

Do not copy a desktop or Android Pikafish executable into the iOS app and try to launch it with `Process`. iOS app sandboxing does not provide the normal desktop process-launch model for bundled arbitrary command-line engines. Compile Pikafish source for iOS and link it into the app as native code (for example, a static library/XCFramework), then expose a narrow C ABI to Swift.

The upstream project has explicitly answered an iOS question that the engine must be compiled for the target platform and integrated as a library. See:
- https://github.com/official-pikafish/Pikafish/discussions/114
- https://github.com/official-pikafish/Pikafish
- UCI protocol: https://github.com/official-pikafish/Pikafish/wiki/UCI-&-Commands

## Native bridge contract to implement

The native side must provide an in-process engine session with these operations:

1. create/start a Pikafish session and initialize its NNUE network;
2. send one UCI command line;
3. read complete output lines without blocking the UI thread;
4. stop the current search;
5. destroy the session.

Wrap those operations in a Swift type conforming to `PikafishTransport`. The implementation must use a dedicated worker thread/queue and a thread-safe line buffer. Do not call C++ engine work from the main thread.

The C++ bridge is **not included yet**: upstream Pikafish currently exposes its UCI loop as a command-line program, so creating a robust in-process bridge requires adapting the upstream input/output loop and building it with an iOS toolchain. This cannot be truthfully marked complete until it compiles and runs on an iPhone.

## FEN and move display

- Always send a full six-field FEN to the engine.
- The current Swift adapter accepts board-only FEN for a test convenience and defaults it to `w`; production must determine the actual side to move.
- UCI score is retained from the side-to-move perspective. Do not label it as a red-perspective score without converting it.
- `bestmove` and `pv` are retained as raw UCI coordinates. Converting them into Chinese notation such as “炮二平五” requires a legal-move formatter using the exact pre-move board.

## Build and licensing checklist

- Build for supported iOS device/simulator architectures using Xcode/macOS.
- Bundle the matching NNUE network and verify its separate terms.
- Pikafish source is GPL-3.0; distribution of a linked/modified app may trigger source-code and corresponding-license obligations. Review the upstream COPYING file and network license before publishing.
- Do not submit an App Store build until the engine, network, and licensing arrangement have been checked.

## Validation before calling this integrated

1. Engine handshake returns `uciok`.
2. `isready` returns `readyok`.
3. A known legal full FEN produces `info depth ... score ...` and `bestmove ...`.
4. Stop/shutdown works without hanging.
5. The same test succeeds on a physical iPhone, not only in a desktop test.
