# Gitilante MoonBit Port — Progress

Status: **Phases 0-4 complete (266/266 tests); Phase 5 FFI surface next**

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

- Phase 0 (FFI + event loop): window shows and reports active/visible while
  the main coroutine parks in `@async.sleep`; GTK is pumped from the async
  runtime's `poll`. Clean exit verified.
- git/status parser: 15/15 unit tests ported from the Rust inline tests pass.
- git/diff parser: 16/16 unit tests ported from the Rust inline tests pass.
- git/refs: 4/4, git/files: 2/2, git/grep: 5/5, git/history: 4/4,
  git/patch: 2/2, intraline: 33/33. Full workspace: 81/81 tests pass.
- Note: String::substring indexes UTF-16 code units, but intraline offsets
  are Unicode scalar indices; char-based slicing helpers were added
  (matters only for astral characters such as emoji).
- Rebuilt patches verified byte-for-byte against `git diff` / `git show`
  output, and by feeding them to `git apply` (stale patches rejected).
- Paths are Strings (possibly lossy) in this port; the reference keeps raw
  bytes via OsString. The Rust tests that assert raw-byte path equality
  were adapted (noted in file_history_test.mbt); UTF-8 tests pass as-is.

## Git backend porting state

- [x] model/diff, model/status, model/commit, model/refs (pub(all) structs,
      mirroring the public Rust fields; paths as Strings, diff content as Bytes)
- [x] git/error (suberror GitBackendError + factory functions; suberror
      variants are only constructible in their own package, and the async
      stack raises generic Error, so the backend uses bare `raise`)
- [x] git/command (async @process.run wrapper; stdin feeding via
      write_to_process + task group)
- [x] git/diff (full unified diff parser + status parsing with porcelain v2)
- [x] git/status (15 unit tests)
- [x] git/refs (4), git/files (2), git/grep (5), git/history (4), git/patch (2)
- [x] git/repository (orchestrator; conflict operations deferred to Phase 3)
- [x] intraline (Phase 2 pulled forward; 33 unit tests)
- [ ] git/conflict + conflict/* (Phase 3), then repository conflict ops
- [ ] cli
- [x] testsupport TestRepo
- [x] integration tests ported: status (15), diff (17), hunks (17), revert
      (4), selected_lines (7), repository (5), edge (4), history (11),
      file_history (5). Full suite: 170/170.
      Remaining: tests/conflict.rs (with Phase 3), tests/graph.rs (with the
      graph package), tests/search.rs (with Phase 4).
- [x] graph (Phase 2): lane layout, 10 unit + 7 integration tests
- [x] hunk_split (Phase 2): split with SPLIT_CONTEXT context windows,
      4 unit + 6 integration tests
- [x] conflict/* (Phase 3): resolution, model, markers (byte-safe parser
      with diff3 base and CRLF preservation), context (operation-aware
      labels, never ours/theirs), presentation (classification, whole-file
      choices, intraline marks) + git/conflict (operation detection from
      pseudo-refs, stage blobs, guarded apply) + repository conflict ops
- [x] search/* (Phase 4): query model (smart case via lowercasing),
      matcher (char-based offsets; regex via core string regex engine with
      Rust shorthand translation and (?i:...) wrapping), result model,
      changes/files/contents/history/history_changes providers, scope
      dispatch (All never runs History Changes; invalid regex reported
      before providers). 3+11+4+5+5+10 tests.
      IMPORTANT FINDING: MoonBit core `Compare for String` is length-first
      in this version; lexicographic ordering requires `lexical_compare`.
      Fixed refs and files-provider ordering accordingly.
- [ ] cli (arg parsing + open-target resolution)