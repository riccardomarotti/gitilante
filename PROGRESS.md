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

## Phase 5 — FFI surface (COMPLETE)

- `ffi/ui_shim.c` + `ffi/ui.mbt` + `ffi/ui_runtime.mbt`: C shim + bindings
  for GLib/GTK4/libadwaita/GtkSourceView 5/cairo/pango:
  - boxed GObject handles, property get/set, widget operations, cairo
    drawing/pango text, CSS, clipboard, toasts (with timeouts), dialogs,
    alert dialogs, popovers, flow boxes, overlays, source view/buffers;
  - single MoonBit signal dispatcher with trampolines per signal shape
    (void, text-bearing editable, listbox row, gesture pressed/released,
    close-request, key-pressed returning bool, `notify::*` with GParamSpec,
    text buffer `mark-set` with iter/mark, adjustment value-changed,
    alert-dialog response); idle/timeout one-shot callbacks;
  - draw dispatcher passing `cairo_t*` as Int64;
  - process spawning by argv (no shell) and desktop default launch.

## Phases 6-7 — GTK UI (COMPLETE)

Package `ui/app` reproduces the Rust UI (`src/ui/*.rs`):
- `app.mbt`: App state, window construction (AdwApplicationWindow,
  AdwHeaderBar + WindowTitle + refresh/fold/spinner, ToolbarView,
  ToastOverlay, Paned with Changes+History sidebar and diff panel with
  search bar), async command loop on the MoonBit runtime (queue + one
  in-flight command at a time, generation checks for stale results),
  refresh/history pagination/selection/rendering dispatch, search
  navigation and flashing, folding/splitting state, conflict sessions
  and guarded applies, Git operations, confirmations, toasts, keyboard
  shortcuts (Ctrl+R/F/Shift+F/Q, s/u/d/r with suspension while typing).
- `changes.mbt`: collapsible Staged/Unstaged/Conflicted/Untracked sections,
  change letters, file rows with Stage/Unstage/Discard buttons, row
  context menu (Open in Editor / Copy path / Copy absolute path).
- `history.mbt` + `graph_gutter.mbt`: incremental commit list, ref badges
  (local/remote, current branch bold, detached HEAD), relative author
  time, Load more footer + scroll-triggered pagination, commit row
  context menu (Copy commit SHA/info), File History mode with All history
  and path label, cairo commit graph (lanes, merges, curves, root tails,
  palette by theme).
- `diff_view.mbt`: file header with folding toggle/stats/History/Stage/
  Discard/context menu; hunk header with folding toggle, ops (Stage,
  Unstage, Discard, Revert), split/unsplit + copy hunk diff context menu;
  syntax-highlighted hunk body with gutter markers/numbers, add/del line
  backgrounds, intraline strong spans, dim no-newline markers; selected
  lines row (Stage/Unstage/Discard selected) driven by buffer selection;
  untracked placeholder view, metadata view, binary placeholder, read-only
  file preview with line numbers and search flash.
- `conflict_view.mbt`: header with operation description, block counter,
  per-block disclosure and resolved status, operation-aware source panels
  with intraline marks, choice buttons (current/incoming/both/reset),
  editable Result with live custom resolution, diff3 base disclosure
  (Show/Hide base), file-level presentations (keep/delete, resolve as
  deleted, whole-file choice for binary/non-UTF-8, already manually
  resolved, unsupported), guarded apply/mark-resolved/refresh.
- `search_bar.mbt`: Ctrl+F bar with regex toggle, counter, prev/next
  buttons, Enter/Shift+Enter/Escape, highlights that win over intraline,
  auto-reveal of collapsed hunks, scroll reveal.
- `search_dialog.mbt`: Ctrl+Shift+F AdwDialog with debounced queries,
  regex/case (Aa smart/sensitive/insensitive) toggles, scope buttons
  (All/Changes/Files/Contents/History/History Changes), Added/Removed
  filter, grouped result rows with markup-highlighted snippets and ref
  badges, keyboard navigation/activation, error display, stale-search
  generation guard.
- `main/main.mbt`: CLI parsing (`-h`, `-V`, `--`, reject unknown options/
  extra paths with exit 2), `cli::resolve_open_target`, runs the GUI;
  clean exit on Ctrl+Q and window close; file path opens File History.

### Runtime verification (Xvfb, GDK_BACKEND=x11, GSK_RENDERER=cairo)

Interactively verified with screenshots/xdotool against real temp repos:
window layout & diff rendering with syntax colors + gutter + intraline;
changes sidebar selection/sections collapse; hunk stage/unstage/discard
(buttons and S/U/D/R shortcuts); discard confirmation dialogs; staged/
unstaged/untracked diff views; partial line selection actions staging
selected lines; file header actions + context menus (copy path toast,
Open in Editor via configured argv, Copy diff/SHA); folding (file/hunk
and fold menu), split hunk/Unsplit; search bar (matches, counter, Enter/
Shift+Enter, escape, regex error, auto-reveal collapsed hunks);
search dialog (grouped results, Changes scope + Added filter, regex,
invalid regex error, History Changes -S, activation to preview/commit
with flash); history graph (branches/convergence), commit diff, File
History + All history + path filter, pagination (200 + scroll load,
exhausted state); conflict solver (labels, choose/apply, manual Result
edit, diff3 base, binary whole-file, modify/delete delete, manually
resolved marking, stale apply detection toast, conflict fold menu,
block collapse); refresh (Ctrl+R), CLI file-path startup, clean exit
via Ctrl+Q and window close.

## Test counts (current)

`cd moonbit && moon test --target native` → 299 tests, all passing
(289 backend/logic + 10 UI white-box tests).

## Known minor deviations

- Sidebar initial width fixed at 340 px (Rust measures natural width and
  clamps to 280..40% of the window).
- Hunk bodies use GtkSourceView directly instead of extracting SourceView
  style tags into a plain TextView; visual output matches.
- Binary conflict previews render lossy text including embedded NULs
  through a length-aware buffer setter.
