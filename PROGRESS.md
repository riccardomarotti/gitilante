# Gitilante MoonBit Port — Progress

Status: **Phases 0-4 complete (289/289 tests pass); Phase 5 (FFI surface) in
progress; Phase 6-7 (full GTK UI) not started beyond the Phase 0 shell.**

The Rust implementation in `src/` and `tests/` was read in full and remains
untouched as the reference specification. Everything below lives under
`moonbit/`.

## Completed and verified

### Environment (setup, not in repo)
- Symlinked `~/.moon/lib/{core,runtime}`, `~/.moon/lib/libmoonbitrun.o` etc.
  and `~/.moon/include` to the distro `moonbit-bin` package locations
  (`/usr/share/moonbit/lib/core`, `/usr/lib/moonbit`, `/usr/include/moonbit`).
  Without these links the toolchain cannot find the standard library/runtime.
- `moon new` is broken in this package (missing moon_new.wasm); all project
  files are written by hand.

### Phase 0 — FFI + event loop proof (committed)
- `moonbit/` module (`ric/gitilante`, `preferred_target = native`),
  `build.js` prebuild injecting pkg-config cflags/libs for gtk4,
  libadwaita-1 and gtksourceview-5.
- `ffi/` package: C shim with boxed GObject handles (finalizer unrefs),
  `#borrow`/`#owned` FFI annotations, generic `signal` connection and
  GLib main-loop integration with the MoonBit async runtime via the
  `ExternalEventLoop` trait: `g_main_context_iteration` pumped from `poll`
  (blocking/non-blocking), `g_main_context_wakeup` for foreign-thread
  wakeups, periodic 15 ms no-op timeout to bound timer latency.
- Verified in Phase 0: the window shows, is active/visible, signals fire,
  the async loop keeps pumping GTK while the main coroutine sleeps.
  Test: `moonbit/main/main.mbt` (Phase 0 demonstration app).

### Phase 1-4 — Backend, algorithms, conflict logic, search (committed)
Packages (each with ported unit tests and, where the Rust tests hit real
git repositories, integration tests via `testsupport/TestRepo`):
- `model/{diff,status,commit,refs}` — pub(all) structs; diff content raw
  Bytes; paths as Strings.
- `git/{error,command,status,diff,history,refs,files,grep,patch,repository,conflict}`
- `intraline` (33 tests), `graph` (10+7 tests), `hunk_split` (4+6 tests)
- `conflict/{resolution,model,markers,context,presentation}` (17 tests)
  + git/conflict + repository conflict ops (14 integration tests)
- `search/{query,matcher,result,changes,files,contents,history,history_changes}`
  + top-level dispatch (3+11+4+5+5+10 tests)
- `cli` (9 integration tests)
- `ui/folding` (6 tests), `ui/splitting` (1 test), `ui/clipboard`
  (payload logic, 3 tests), `ui/external_editor` (4 tests)
- Integration tests ported from `tests/*.rs`: status, diff, edge,
  file_history, graph, history, hunk_split, hunks, intraline (unit),
  repository, revert, search, selected_lines, conflict (repository cases).

Full suite: `cd moonbit && moon test --target native` → **289 passed**.

## Key technical decisions / findings

- **Errors**: `suberror` variants are package-private for construction and
  the async stack raises generic `Error`; backend uses bare `raise` and
  factory functions in `git/error` (`@error.git_error(...)`). Catchers can
  pattern-match the suberror variants directly.
- **Async**: MoonBit async calls are direct (no `await`); std APIs raise
  generic `Error`.
- **String ordering pitfall**: in this core version `Compare for String` is
  *length-first*; lexicographic ordering requires `String::lexical_compare`.
  Used in `git/refs`, `search/files`, `search/history`.
- **String offsets**: `String::substring`/`length` are UTF-16 code-unit
  based, while intraline/search offsets are Unicode scalar indices; helper
  slicing via char arrays is used where needed (astral chars).
- **Regex**: core has `moonbitlang/core/string` `Regex` (lexmatch syntax:
  POSIX classes, `(?i:...)`, no `\d`/`\s`/`\w`). `search/matcher` translates
  Rust-style shorthands and wraps the pattern in `(?i:...)` when insensitive.
- **Char predicates**: the `char` package in this distro is stripped; only
  ASCII predicates exist in builtin. Non-ASCII alnum detection in intraline
  uses a pragmatic range table; smart case uses `text != text.to_lower()`.
- **core `strconv` package is empty** in this distro; local number parsers.
- **Conflict markers**: state machine with explicit side (InA/InBase/InB),
  byte-exact preservation of CRLF/trailing whitespace/no-EOF-newline.
- **Paths**: stored as (possibly lossy) Strings; the one Rust test asserting
  raw-byte path equality was adapted accordingly (noted in the test).

## Phase 5 — FFI surface (IN PROGRESS)

- `ffi/ui_shim.c` + `ffi/ui.mbt` + `ffi/ui_runtime.mbt`: compiled and linked
  into the module; provides:
  - generic GObject property get/set, widget ops (visibility, expand, margins,
    CSS classes, tooltips, sensitivity, focus, unparent, size queries);
  - generic signal dispatcher (`gitilante_set_signal_func`) with connect
    helpers: void, text-bearing (entries), listbox row selected/activated,
    gesture pressed (coordinates), close-request, key-pressed (returns bool),
    adjustment value-changed, alert-dialog response;
  - draw dispatcher (`gitilante_set_draw_func`) passing cairo_t as Int64,
    with cairo + pango text helpers;
  - constructors/methods for Box, Label, Button, Image, Spinner,
    ScrolledWindow, Adjustment, Paned, ListBox/Row, Entry, SearchEntry,
    TextView / SourceView / SourceBuffer, text buffer + tags (line and
    char ranges), sourceview language guess + style scheme by dark mode,
    ToolbarView, HeaderBar, WindowTitle, ToastOverlay/Toast, DrawingArea,
    GestureClick, EventControllerKey, AdwDialog, AdwAlertDialog, CSS
    provider, clipboard, window content.
  - MoonBit-side runtime: handler registries (`on_signal`, `on_signal_text`,
    `on_listbox_row_selected`, `on_listbox_row_activated`, `on_key_pressed`,
    `on_gesture_pressed`, `on_close_request`, `on_draw`, `on_value_changed`,
    `on_alert_response`).
- NOT yet verified end-to-end (no widget construction exercised at runtime
  beyond Phase 0's window/application).

## Remaining work (Phases 6-7)

1. **UI package (`ui/app`, `ui/main_window`, `ui/changes`, `ui/history`,
   `ui/diff_view`, `ui/search`, `ui/search_dialog`, `ui/conflict_view`,
   `ui/graph_gutter`, `ui/syntax`, `ui/clipboard` GTK glue)** — mirror
   `src/ui/*.rs` using the FFI in `ffi/ui.mbt`. Verified pure logic already
   exists in `ui/folding`, `ui/splitting`, `ui/clipboard`,
   `ui/external_editor`.
2. **`main` package**: CLI argument parsing (`parse_args` from `src/main.rs`
   including `--` handling, `-h`, `-V`, error exit code 2), usage text,
   `cli::resolve_open_target`, then launch the GUI.
3. Add remaining FFI pieces if needed while porting: `Popover` context menus
   (clipboard actions/Open in Editor), `MenuButton` + `gio::Menu` for the
   fold menu, `AdwStyleManager` dark notify, window `is-active` notify/idle,
   external editor `gio::AppInfo::launch_default_for_uri`,
   `TextView` selection handling for partial line staging in the diff view,
   `GtkSourceView` gutter/marker drawing (Phase 0 shell + cairo helpers are
   ready).
4. Verify each feature interactively (headless: `xvfb-run`) against this
   repository, matching README features and `src/ui` behavior, then update
   this file.

## Test counts (current)

`cd moonbit && moon test --target native` → 289 tests, all passing.
