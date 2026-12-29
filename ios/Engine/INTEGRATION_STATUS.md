# Pikafish iOS integration status

## Implemented Swift adapter

- `EngineManager` communicates through an injected line-oriented `PikafishTransport`.
- It performs UCI and readiness handshakes, validates six-field FEN, parses depth/score/PV/bestmove, and fails explicitly when no native transport is configured.
- `MoveNotationFormatter` converts engine coordinates to Chinese notation using the exact pre-move FEN.
- `ios/Tests/EngineManagerTests.swift` uses a deterministic fake transport. It verifies UCI command flow, result parsing, invalid-FEN rejection, missing-transport reporting, and a notation conversion case. These are adapter tests, not proof of real engine strength.

## Native work still required

1. Pin an official Pikafish source revision and build it for iOS arm64 as code linked into the app.
2. Adapt the UCI runtime behind a C-compatible interface so Swift can send commands and receive output lines in-process. iOS apps cannot rely on launching an arbitrary engine executable using `Process()`.
3. Bundle/load an NNUE network only where its licence permits the intended use, and surface network-load/version errors.
4. Implement the Swift `PikafishTransport` with the native interface.
5. Add integration tests against the real engine and known-position regression tests.
6. Include GPLv3 notices and corresponding source for distributed Pikafish code. Obtain separate NNUE permission for any commercial use.

## Usage boundary

This project scope is offline study, analysis of user-owned games, and training. It is not intended to recommend moves during live online games against other people. Do not use restricted NNUE weights for online cheating or other prohibited uses.

## Readiness rule

The app must not claim engine analysis is available until a real native transport is configured and the engine plus network pass a startup self-test.
