# Gitilante MoonBit Port — Progress

Status: **Phase 0 in progress**

## Completed

- Full read-through of the Rust implementation:
  - `src/git/*` — git executable wrapper + parsers (status porcelain v2,
    unified diff, log, refs, files, grep, conflict loading, patch
    build/apply with dry-run).
  - `src/model/*` — Diff/FileDiff/Hunk/DiffLine, Commit, Status/
    StatusEntry/UnmergedInfo, CommitRef/HeadRef.
  - `src/cli.rs` — CLI arg parsing + open-target resolution
    (directory → repository view, file → file history).
  - `src/graph.rs`, `src/hunk_split.rs`, `src/intraline.rs` — pure
    algorithms (commit lanes, hunk splitting, intraline spans).
  - `src/search/*` — query model, matcher (plain/regex, smart case),
    providers (changes, files, contents, history, history changes).
  - `src/conflict/*` — markers, context, presentation, resolution.
  - `src/syntax/*` — GtkSourceView language detection + highlight.
  - `src/ui/*` — app bootstrap, main window (2724 lines), changes,
    history, diff view, conflict view, search, search dialog, clipboard,
    folding, graph gutter, splitting, external editor, worker thread.
  - `tests/*` — integration tests over real temp repositories.
- Environment setup: symlinked `~/.moon/lib/{core,runtime}` and
  `~/.moon/include` to the distro package locations.
- Verified: `moon build --target native` with C stubs, `link.native`
  options, `async fn main`, `async test`, `@process` module, FFI docs,
  external event loop integration mechanism.

## Technical decisions

- Custom C FFI shim (no tonyfettes/gtk dependency): full control,
  no registry/network dependency, GtkSourceView 5 bindings don't exist
  in the registry anyway.
- Git backend uses `moonbitlang/core/async/process` instead of a worker
  thread: same observable behavior (UI never blocks on git), simpler.
- Main-loop integration via `ExternalEventLoop` trait + GLib
  `g_main_context_iteration`/`g_main_context_wakeup`.
- Strings cross the FFI boundary as UTF-8 `Bytes`
  (`@encoding/utf8.encode/decode_lossy`).

## Issues

- `moon new` is broken in this distro package (missing
  `~/.moon/bin/moon_new.wasm`); project files are written by hand.
- `stub-cc-flags` does not perform shell substitution; pkg-config
  results must be injected via a prebuild script (build.js, unstable
  `--moonbit-unstable-prebuild` in moon.mod options) — being validated
  in Phase 0.

## Verification results

- (none yet)