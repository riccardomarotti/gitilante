# Gitilante MoonBit Port — Implementation Plan

Rewrite of Gitilante (Rust reference implementation in `src/`, `tests/`)
in MoonBit, targeting native Linux with GTK4 + libadwaita + GtkSourceView 5.
The Rust sources remain untouched as the functional specification.

## Goals

- Functionally equivalent application, same features and user interactions.
- MoonBit `native` target only; `git` executable remains the Git backend.
- C used only for the native interop shim; all application logic in
  idiomatic MoonBit.
- Automated tests ported from `tests/*.rs` preserving intent and coverage.

## Verified environment facts

- `moon 0.1.20261207` (Arch package `moonbit-bin`); core library at
  `/usr/share/moonbit/lib/core`, runtime C sources at
  `/usr/lib/moonbit/runtime`, headers at `/usr/include/moonbit`.
  `~/.moon/lib/{core,runtime}` and `~/.moon/include` are symlinks into
  those locations (the distro package does not create them itself).
- Native builds support C stubs via `native-stub` in `moon.pkg`, extra
  flags via `link: { native: { cc-flags / cc-link-flags / stub-cc-flags } }`.
- `moonbitlang/core` provides an async runtime for native:
  - `@process.run/spawn` — spawn processes with pipes (replaces the Rust
    `std::process::Command` backend; the async event loop keeps the UI
    responsive without a worker thread).
  - `@event_loop.with_event_loop` + `set_external_event_loop`
    (`ExternalEventLoop` trait, see
    `core/async/external_loop_integration`) — designed exactly for GUI
    main loops: MoonBit async runs on the main thread and alternates
    `poll(timeout)` (we pump GLib's default main context with
    `g_main_context_iteration`) with async event processing.
  - `async fn main` / `async test` supported.
- String FFI: MoonBit `String` is UTF-16; C wants UTF-8. Use
  `@encoding/utf8.encode` / `.decode_lossy` on `Bytes`; the C shim
  receives/returns `moonbit_bytes_t` (plus explicit lengths or NUL
  termination written by the shim).
- Object handles: opaque `#external type` wrappers; C shim returns
  borrowed/refcounted pointers. A periodic GLib timeout source bounds the
  blocking iteration so MoonBit timers stay reasonably precise.

## Architecture

### Package layout (under `moonbit/`)

```
moonbit/
  moon.mod                 module gitilante, preferred_target native
  build.js                 prebuild: pkg-config → vars + link_configs
  ffi/                     C shim + MoonBit externs (native-only)
    glib.c/gtk.c/adw.c/sourceview.c (+ headers)
    (one .mbt per shim area declaring extern "C" functions)
  model/                   diff, status, commit, refs (pure data)
  git/                     error, command, repository, status, diff,
                           history, refs, files, grep, conflict, patch
  cli/                     open-target resolution
  graph/                   commit graph lanes
  hunk_split/              visual hunk splitting
  intraline/               intraline diff spans
  search/                  query, matcher, result, changes, contents,
                           files, history, history_changes
  conflict/                model, markers, context, presentation, resolution
  syntax/                  language detection, highlight (needs sourceview FFI)
  ui/                      app, main_window, changes, history, diff_view,
                           conflict_view, search, search_dialog, clipboard,
                           folding, graph_gutter, splitting, external_editor
  main/                    executable package
```

Tests from `tests/*.rs` are ported as per-package blackbox tests
(`*_test.mbt`) against real temporary git repositories, using async
process spawning, mirroring the Rust helpers in `tests/common/mod.rs`.

### FFI design

- No third-party registry dependencies; the shim is written by hand,
  exposing exactly what Gitilante needs.
- Widgets/windows are opaque handles; functions named after the GTK API.
- Signals: the shim exports one `*_connect_<signal>` per needed signal,
  storing a callback id; a single C trampoline calls one globally
  registered MoonBit dispatcher with (callback_id, widget, detail...);
  the dispatcher looks up a MoonBit closure registered in a global
  registry. All signal handling happens on the GTK main thread, which is
  also the MoonBit async thread, so closures may capture freely.
- GLib values/variants are avoided; the shim takes/returns primitives,
  bytes and handles only.

### Event loop integration

`fn main` becomes `async fn main` with
`@event_loop.with_event_loop` + `set_external_event_loop(GtkLoop())`:
- `GtkLoop::poll(Some(0))` → `g_main_context_iteration(NULL, FALSE)`
- `GtkLoop::poll(Some(t)|None)` → `g_main_context_iteration(NULL, TRUE)`
  (a periodic no-op GLib timeout source returns control regularly so
  MoonBit timers fire; `g_main_context_wakeup` handles foreign-thread
  wakeups)
- wakeup callback for foreign threads → `g_main_context_wakeup(NULL)`
  (pure C call, satisfies the trait's safety requirement)

### Threading model

- All application code (UI + git calls) runs on the main thread;
  process IO is multiplexed by the async runtime (epoll), so slow git
  calls do not block the UI — replacing the Rust worker thread +
  channel design from `src/ui/worker.rs`.

## Phases

1. **Phase 0 — skeleton + FFI proof**: moonbit/ module, build.js
   pkg-config wiring, minimal C shim, a window that shows (adw
   Application + window). Verify native build & run.
2. **Phase 1 — data model + git backend**: model/*, git/error, command,
   status, diff, history, refs, files, grep, patch, repository; cli/.
   Port tests: status, diff, edge, history, file_history, repository,
   hunks, revert, selected_lines, search (backend parts).
3. **Phase 2 — pure algorithms**: graph, hunk_split, intraline; port
   tests graph, hunk_split, intraline.
4. **Phase 3 — conflict logic**: conflict/*; port tests/conflict.rs.
5. **Phase 4 — search providers**: search/*; port remaining
   tests/search.rs parts.
6. **Phase 5 — FFI surface**: complete C shim for all widgets used by
   the UI (ListBox, Paned, ScrolledWindow, TextView/SourceView,
   SearchEntry, PopoverMenu/GtkMenu if needed, gestures, clipboard,
   toasts, dialogs, CSS provider, Gdk events used).
7. **Phase 6 — UI core**: app, main_window, changes sidebar, history
   sidebar + graph gutter, diff_view + folding + splitting, clipboard,
   shortcuts, external editor.
8. **Phase 7 — UI extras**: search bar (in-view search), search dialog
   (repository search), conflict solver view.
9. **Phase 8 — polish & verification**: end-to-end run against this
   repository, keyboard matrix, packaging notes (desktop file etc. are
   out of scope for the MoonBit tree itself).

## Current status (see PROGRESS.md)

All phases 0-7 are complete: backend, algorithms, search, conflict logic,
FFI surface and the GTK UI in `moonbit/ui/app`. 299/299 tests pass and the
GUI is verified under Xvfb against real repositories. See PROGRESS.md for
the verified feature list and minor known deviations.

## Non-goals

- No Windows/macOS support (Rust reference is Linux-only as well).
- No changes to Rust sources; `cargo` tree remains the reference build.