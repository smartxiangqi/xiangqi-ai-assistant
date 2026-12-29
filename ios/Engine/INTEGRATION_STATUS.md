# Pikafish iOS integration status

## Implemented

- EngineManager handles UCI startup/readiness, validates six-field FEN, parses depth/score/PV/bestmove, and reports missing transport explicitly.
- PikafishBridge.h/.mm defines a C ABI and runs the upstream UCI loop in-process on a dedicated C++ thread using queued input/output streams. It does not launch an external executable.
- PikafishNativeTransport.swift connects the C ABI to the Swift PikafishTransport protocol.
- scripts/bootstrap-pikafish-ios.sh checks out official Pikafish revision 4c17cee11f888ae1d48a9494f2e2239f019f0a1f.
- XcodeGen includes the pinned engine sources and excludes the command-line main.cpp and x86-only assembly source.
- The app activates the native transport only when PikafishNetwork.nnue is present in the app bundle.
- ios/Tests/EngineManagerTests.swift uses a deterministic fake transport. These tests validate the Swift UCI adapter, not real engine strength or native bridge operation.

## Remaining validation and assets

1. Run the Xcode simulator build and unit tests against the pinned C++ sources; resolve any upstream/platform compiler differences.
2. Add a properly licensed NNUE file named PikafishNetwork.nnue to the app target's resources. This repository intentionally does not redistribute network weights.
3. Verify the real engine starts, loads the selected network, completes a known-position search, and returns legal moves.
4. Add device-arm64 build and real-engine regression tests.
5. Include GPLv3 notices and corresponding source for distributed Pikafish code. Obtain separate NNUE permission for any commercial use.

## Usage boundary

This project scope is offline study, analysis of user-owned games, replay, and training. It is not intended to recommend moves during live online games against other people. Do not use restricted NNUE weights for online cheating or other prohibited uses.

## Readiness rule

The app must not claim engine analysis is available until a real native transport is configured and the engine plus network pass a startup self-test.
