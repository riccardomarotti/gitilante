// Gitilante main window controller and application entry point.

let app_id : String = "dev.gitilante.Gitilante"

let badge_css : String = ".ref-badge {\n    padding: 1px 6px;\n    border-radius: 6px;\n    background-color: alpha(@window_fg_color, 0.08);\n    font-size: 0.85em;\n}\n.ref-remote {\n    background-color: alpha(@accent_bg_color, 0.12);\n}\n.ref-current,\n.ref-head {\n    background-color: alpha(@accent_bg_color, 0.22);\n    font-weight: bold;\n}\n.history-graph-list > row {\n    margin-top: 0;\n    margin-bottom: 0;\n    padding-top: 0;\n    padding-bottom: 0;\n    border-top-width: 0;\n    border-bottom-width: 0;\n    box-shadow: none;\n}\n"

struct CommitDiffCache {
  oid : String
  diff : @mdiff.Diff
}

struct FilePreviewCache {
  path : String
  content : Result[Bytes, String]
}

enum GitOp {
  OpStageHunk(@mdiff.FileDiff, @mdiff.Hunk)
  OpUnstageHunk(@mdiff.FileDiff, @mdiff.Hunk)
  OpDiscardHunk(@mdiff.FileDiff, @mdiff.Hunk)
  OpRevertHunk(@mdiff.FileDiff, @mdiff.Hunk)
  OpStageLines(@mdiff.FileDiff, @mdiff.Hunk, Array[Int])
  OpUnstageLines(@mdiff.FileDiff, @mdiff.Hunk, Array[Int])
  OpDiscardLines(@mdiff.FileDiff, @mdiff.Hunk, Array[Int])
  OpStageFile(String)
  OpUnstageFile(String)
  OpDiscardFile(String)
}

enum Command {
  CmdQuit
  CmdRefresh(Int)
  CmdHistory(Bool, Int, Int, Int, HistoryMode)
  CmdLoadCommitDiff(String, Int)
  CmdLoadFilePreview(String, Int)
  CmdLoadConflict(String, Int)
  CmdSearch(@query.SearchQuery, Int, @mdiff.Diff, @mdiff.Diff)
  CmdGitOp(GitOp)
  CmdConflictApply(String, @mstatus.UnmergedInfo, Bytes?, @gconflict.ApplyAction)
}

struct App {
  root : String
  repo : @repository.Repository
  queue : @aqueue.Queue[Command]
  app_obj : @ffi.Obj
  window : @ffi.Obj
  toast_overlay : @ffi.Obj
  subtitle : @ffi.Obj
  spinner : @ffi.Obj
  fold_button : @ffi.Obj
  fold_popover : @ffi.Obj
  fold_menu_box : @ffi.Obj
  changes_view : ChangesView
  history_view : HistoryView
  search_bar : SearchBar
  search_dialog : SearchDialog
  diff_box : @ffi.Obj
  diff_scroll : @ffi.Obj
  diff_adjustment : @ffi.Obj
  sidebar_adjustment : @ffi.Obj
  paned : @ffi.Obj
  mut data : RefreshData?
  mut selection : Selection?
  mut generation : Int
  mut commits : Array[@mcommit.Commit]
  mut file_entries : Array[@ghistory.FileHistoryEntry]
  mut history_mode : HistoryMode
  mut history_generation : Int
  mut refs : @hashmap.HashMap[String, Array[@mrefs.CommitRef]]
  mut head : @mrefs.HeadRef?
  mut history_loading : Bool
  mut history_exhausted : Bool
  mut commit_diff : CommitDiffCache?
  mut file_preview : FilePreviewCache?
  mut preview_flash : Array[@result.MatchRange]?
  mut commit_flash : @query.SearchQuery?
  mut commit_diff_generation : Int
  mut current_hunk : HunkTarget?
  mut render_targets : Array[SearchTarget]
  conflict_sessions : @hashmap.HashMap[String, ConflictSession]
  conflict_errors : @hashmap.HashMap[String, String]
  folds : @folding.FoldStateStore
  splits : @splitting.SplitStateStore
  mut pending_initial_file : String?
  mut busy : Int
  mut search_generation : Int
  mut last_reveal_query : String?
  mut pending_focus : @folding.FoldFocus?
  mut shortcuts_suspended : Bool
  mut initial_focus_done : Bool
}

///| Builds the main window and all views for `repo`.
fn App::build(
  repo : @repository.Repository,
  initial : @cli.InitialView,
  queue : @aqueue.Queue[Command],
  app_obj : @ffi.Obj,
) -> App {
  let root = repo.root
  let file_history_startup = match initial {
    FileHistory(_) => true
    Repository => false
  }
  let changes_view = ChangesView::ChangesView(file_history_startup)
  let history_view = HistoryView::HistoryView()

  // Sidebar: Changes above History, one scroll.
  let sidebar = @ffi.box_new(vertical, 0)
  @ffi.box_append(sidebar, changes_view.list)
  @ffi.box_append(sidebar, history_view.root)
  let sidebar_scroll = @ffi.scrolled_window_new()
  @ffi.scrolled_window_set_child(sidebar_scroll, sidebar)
  @ffi.scrolled_window_set_policy(sidebar_scroll, policy_never, policy_automatic)
  @ffi.widget_set_width_request(sidebar_scroll, 320)
  let sidebar_adjustment = @ffi.scrolled_window_get_vadjustment(sidebar_scroll)

  let diff_scroll = @ffi.scrolled_window_new()
  @ffi.scrolled_window_set_policy(diff_scroll, policy_automatic, policy_automatic)
  @ffi.widget_set_hexpand(diff_scroll, true)
  @ffi.widget_set_vexpand(diff_scroll, true)
  let diff_box = @ffi.box_new(vertical, 0)
  @ffi.scrolled_window_set_child(diff_scroll, diff_box)
  let diff_adjustment = @ffi.scrolled_window_get_vadjustment(diff_scroll)

  // Search bar sits above the diff panel.
  let self_ref : @ref.Ref[App?] = @ref.Ref(None)
  let search_bar = SearchBar::SearchBar(
    diff_scroll,
    fn(focused) {
      match self_ref.val {
        Some(app) => app.suspend_hunk_shortcuts(focused)
        None => ()
      }
    },
    fn(query) {
      match self_ref.val {
        Some(app) => app.reveal_hidden_matches(query)
        None => ()
      }
    },
  )
  let search_dialog = SearchDialog::SearchDialog()
  let diff_panel = @ffi.box_new(vertical, 0)
  @ffi.box_append(diff_panel, search_bar.root)
  @ffi.box_append(diff_panel, diff_scroll)

  let paned = @ffi.paned_new(horizontal)
  @ffi.paned_set_start_child(paned, sidebar_scroll)
  @ffi.paned_set_end_child(paned, diff_panel)
  @ffi.paned_set_position(paned, 340)
  @ffi.paned_set_resize_start_child(paned, false)
  @ffi.paned_set_shrink_start_child(paned, false)
  @ffi.widget_set_vexpand(paned, true)

  let toolbar_view = @ffi.toolbar_view_new()
  let header = @ffi.header_bar_new()
  let subtitle = @ffi.window_title_new("Gitilante", short_path(root))
  @ffi.header_bar_set_title_widget(header, subtitle)
  let refresh_button = @ffi.button_new_icon("view-refresh-symbolic")
  @ffi.widget_set_tooltip(refresh_button, "Refresh (Ctrl+R)")
  @ffi.header_bar_pack_end(header, refresh_button)
  let fold_button = @ffi.button_new_icon("open-menu-symbolic")
  @ffi.widget_set_tooltip(fold_button, "Diff folding")
  @ffi.header_bar_pack_end(header, fold_button)
  let fold_popover = @ffi.popover_new()
  @ffi.popover_attach(fold_popover, fold_button)
  let fold_menu_box = @ffi.box_new(vertical, 2)
  @ffi.widget_set_margin(fold_menu_box, 4, 4, 4, 4)
  @ffi.popover_set_child(fold_popover, fold_menu_box)
  let spinner = @ffi.spinner_new()
  @ffi.widget_set_visible(spinner, false)
  @ffi.widget_set_tooltip(spinner, "Loading\u{2026}")
  @ffi.header_bar_pack_end(header, spinner)
  @ffi.toolbar_view_add_top_bar(toolbar_view, header)
  @ffi.toolbar_view_set_content(toolbar_view, paned)

  let toast_overlay = @ffi.toast_overlay_new()
  @ffi.toast_overlay_set_child(toast_overlay, toolbar_view)
  let window = @ffi.adw_application_window(app_obj)
  @ffi.window_set_default_size(window, 1200, 800)
  @ffi.window_set_title(window, "Gitilante")
  @ffi.window_set_content(window, toast_overlay)

  let app : App = {
    root,
    repo,
    queue,
    app_obj,
    window,
    toast_overlay,
    subtitle,
    spinner,
    fold_button,
    fold_popover,
    fold_menu_box,
    changes_view,
    history_view,
    search_bar,
    search_dialog,
    diff_box,
    diff_scroll,
    diff_adjustment,
    sidebar_adjustment,
    paned,
    data: None,
    selection: None,
    generation: 0,
    commits: [],
    file_entries: [],
    history_mode: HistoryRepository,
    history_generation: 0,
    refs: @hashmap.HashMap([]),
    head: None,
    history_loading: false,
    history_exhausted: false,
    commit_diff: None,
    file_preview: None,
    preview_flash: None,
    commit_flash: None,
    commit_diff_generation: 0,
    current_hunk: None,
    render_targets: [],
    conflict_sessions: @hashmap.HashMap([]),
    conflict_errors: @hashmap.HashMap([]),
    folds: @folding.FoldStateStore::FoldStateStore(),
    splits: @splitting.SplitStateStore::SplitStateStore(),
    pending_initial_file: match initial {
      FileHistory(path) => Some(path)
      Repository => None
    },
    busy: 0,
    search_generation: 0,
    last_reveal_query: None,
    pending_focus: None,
    shortcuts_suspended: false,
    initial_focus_done: false,
  }
  self_ref.val = Some(app)
  app.wire(refresh_button, header)

  // One-shot CLI target: applied after the first successful refresh.
  app.refresh()
  app
}

///| Connects the window-level signal handlers and keyboard shortcuts.
fn App::wire(self : App, refresh_button : @ffi.Obj, _header : @ffi.Obj) -> Unit {
  self.changes_view.wire(self)
  self.history_view.wire(self)
  self.search_dialog.wire(self)
  ignore(@ffi.connect_signal(refresh_button, "clicked", fn(_) { self.refresh() }))
  ignore(@ffi.connect_signal(self.fold_button, "clicked", fn(_) { self.show_fold_menu() }))
  @ffi.on_value_changed(self.sidebar_adjustment, fn() {
    let upper = @ffi.adjustment_get_upper(self.sidebar_adjustment)
    let value = @ffi.adjustment_get_value(self.sidebar_adjustment)
    let page = @ffi.adjustment_get_page_size(self.sidebar_adjustment)
    if upper - (value + page) < 300.0 {
      self.request_history_more()
    }
  })
  let key_controller = @ffi.event_controller_key_new()
  @ffi.on_key_pressed(key_controller, fn(keyval, state) {
    let ctrl = (state & modifier_control) != 0
    let shift = (state & modifier_shift) != 0
    if ctrl && !shift && keyval == 0x72 {
      self.refresh()
      return true
    }
    if ctrl && !shift && keyval == 0x66 {
      self.search_bar.open()
      return true
    }
    if ctrl && shift && (keyval == 0x66 || keyval == 0x46) {
      self.search_dialog.present(self, self.window)
      return true
    }
    if ctrl && !shift && keyval == 0x71 {
      enqueue(self, CmdQuit)
      return true
    }
    if !ctrl && !shift && !self.shortcuts_suspended {
      if keyval == 0x73 {
        self.shortcut_stage_hunk()
        return true
      }
      if keyval == 0x75 {
        self.shortcut_unstage_hunk()
        return true
      }
      if keyval == 0x64 {
        self.shortcut_discard_hunk()
        return true
      }
      if keyval == 0x72 {
        self.shortcut_revert_hunk()
        return true
      }
    }
    false
  })
  @ffi.widget_add_controller(self.window, key_controller)
  @ffi.on_notify(self.window, "notify::is-active", fn(_) {
    if @ffi.gget_bool(self.window, "is-active") {
      @ffi.idle_once(fn() {
        if @ffi.gget_bool(self.window, "is-active") && !menu_is_open() {
          self.refresh()
        }
      })
    }
  })
  @ffi.on_close_request(self.window, fn() { enqueue(self, CmdQuit) })
  let style_manager = @ffi.style_manager_default()
  @ffi.on_notify(style_manager, "notify::dark", fn(_) {
    self.render_diff()
    self.render_history()
  })
}

///| Enqueues a command for the async main loop.
fn enqueue(app : App, cmd : Command) -> Unit {
  try {
    ignore(app.queue.try_put(cmd))
  } catch {
    _ => ()
  }
}

///| Collapses or expands every conflict block of the current session.
fn App::fold_all_conflicts(self : App, collapse : Bool) -> Unit {
  self.with_current_session(fn(session) {
    for index in 0..<session.collapsed.length() {
      session.collapsed[index] = collapse
    }
  })
  self.render_diff()
}

///| Applies a closure to the current conflict session, when selected.
fn App::with_current_session(self : App, action : (ConflictSession) -> Unit) -> Unit {
  match self.selection {
    Some(ConflictedSel(path)) =>
      match self.conflict_sessions.get(path) {
        Some(session) => action(session)
        None => ()
      }
    _ => ()
  }
}

///| Shows the folding menu (diff or conflict actions).
fn App::show_fold_menu(self : App) -> Unit {
  clear_box(self.fold_menu_box)
  let conflict = self.selection is Some(ConflictedSel(_))
  if conflict {
    @ffi.widget_set_tooltip(self.fold_button, "Conflict folding")
    let collapse = file_button("Collapse all conflicts", fn() {
      self.fold_all_conflicts(true)
      @ffi.popover_popdown(self.fold_popover)
    })
    let expand = file_button("Expand all conflicts", fn() {
      self.fold_all_conflicts(false)
      @ffi.popover_popdown(self.fold_popover)
    })
    @ffi.box_append(self.fold_menu_box, collapse)
    @ffi.box_append(self.fold_menu_box, expand)
  } else {
    @ffi.widget_set_tooltip(self.fold_button, "Diff folding")
    let collapse_files = file_button("Collapse all files", fn() {
      self.fold_all(@folding.CollapseAllFiles)
      @ffi.popover_popdown(self.fold_popover)
    })
    let expand_files = file_button("Expand all files", fn() {
      self.fold_all(@folding.ExpandAllFiles)
      @ffi.popover_popdown(self.fold_popover)
    })
    let collapse_hunks = file_button("Collapse all hunks", fn() {
      self.fold_all(@folding.CollapseAllHunks)
      @ffi.popover_popdown(self.fold_popover)
    })
    let expand_hunks = file_button("Expand all hunks", fn() {
      self.fold_all(@folding.ExpandAllHunks)
      @ffi.popover_popdown(self.fold_popover)
    })
    @ffi.box_append(self.fold_menu_box, collapse_files)
    @ffi.box_append(self.fold_menu_box, expand_files)
    @ffi.box_append(self.fold_menu_box, collapse_hunks)
    @ffi.box_append(self.fold_menu_box, expand_hunks)
  }
  @ffi.popover_popup(self.fold_popover)
}

fn App::busy_start(self : App) -> Unit {
  self.busy += 1
  @ffi.widget_set_visible(self.spinner, true)
  @ffi.spinner_start(self.spinner)
}

fn App::busy_finish(self : App) -> Unit {
  self.busy -= 1
  if self.busy <= 0 {
    self.busy = 0
    @ffi.spinner_stop(self.spinner)
    @ffi.widget_set_visible(self.spinner, false)
  }
}

///| Requests a refresh; stale results are dropped by generation.
fn App::refresh(self : App) -> Unit {
  self.search_dialog.cancel_search(self)
  self.generation += 1
  let generation = self.generation
  self.busy_start()
  enqueue(self, CmdRefresh(generation))
  self.request_history_replace()
}

fn App::request_history_replace(self : App) -> Unit {
  self.history_generation += 1
  self.history_loading = false
  let count = if self.commits.length() > 200 { self.commits.length() } else { 200 }
  self.request_history(false, 0, count)
}

fn App::set_history_mode(self : App, mode : HistoryMode) -> Unit {
  if self.history_mode == mode {
    return
  }
  self.history_mode = mode
  self.history_generation += 1
  self.history_loading = false
  self.history_exhausted = false
  self.commits.clear()
  self.file_entries.clear()
  self.request_history_replace()
  self.render_diff()
  let history_root = self.history_view.root
  @ffi.idle_once(fn() {
    let y = @ffi.widget_y_in_parent(history_root)
    @ffi.adjustment_set_value(self.sidebar_adjustment, y)
  })
}

fn App::request_history_more(self : App) -> Unit {
  let skip = self.commits.length()
  self.request_history(true, skip, 200)
}

fn App::request_history(self : App, append : Bool, skip : Int, count : Int) -> Unit {
  if self.history_loading || (append && self.history_exhausted) {
    return
  }
  self.history_loading = true
  self.busy_start()
  self.render_history()
  enqueue(self, CmdHistory(append, skip, count, self.history_generation, self.history_mode))
}

///| Handles one queued command (runs on the async main loop).
async fn App::handle_command(self : App, cmd : Command) -> Unit {
  match cmd {
    CmdQuit => ()
    CmdRefresh(generation) => self.do_refresh(generation)
    CmdHistory(append, skip, count, generation, mode) =>
      self.do_history(append, skip, count, generation, mode)
    CmdLoadCommitDiff(oid, generation) => self.do_load_commit_diff(oid, generation)
    CmdLoadFilePreview(path, generation) => self.do_load_file_preview(path, generation)
    CmdLoadConflict(path, generation) => self.do_load_conflict(path, generation)
    CmdSearch(query, generation, worktree, staged) =>
      self.do_search(query, generation, worktree, staged)
    CmdGitOp(op) => self.do_git_op(op)
    CmdConflictApply(path, expected, snapshot, action) =>
      self.do_conflict_apply(path, expected, snapshot, action)
  }
}

async fn App::do_refresh(self : App, generation : Int) -> Unit {
  let result = try {
    let status = self.repo.status()
    let worktree = self.repo.working_tree_diff()
    let staged = self.repo.staged_diff()
    Ok({ status, worktree, staged })
  } catch {
    err => Err(err)
  }
  self.busy_finish()
  match result {
    Ok(data) => self.finish_refresh(generation, data)
    Err(error) => self.show_error(error)
  }
}

fn App::finish_refresh(self : App, generation : Int, data : RefreshData) -> Unit {
  if self.generation != generation {
    return
  }
  let previous = self.selection
  // A solver session survives only while its conflict is unchanged.
  let dead_sessions : Array[String] = []
  for path in self.conflict_sessions.keys() {
    let session = self.conflict_sessions.get(path).unwrap()
    let mut still_valid = false
    for entry in data.status.entries {
      if entry.path == path {
        match entry.unmerged() {
          Some(info) => if same_unmerged_info(info, session.load.unmerged) {
            still_valid = true
          }
          None => ()
        }
      }
    }
    if !still_valid {
      dead_sessions.push(path)
    }
  }
  for path in dead_sessions {
    self.conflict_sessions.remove(path)
  }
  let selection = match previous {
    Some(sel) => if selection_exists(data.status, sel) { Some(sel) } else { None }
    None => None
  }
  let next_conflict : Selection? = match previous {
    Some(ConflictedSel(_)) =>
      match data.status.unmerged_entries() {
        entries => if entries.length() > 0 {
          Some(ConflictedSel(entries[0].path))
        } else {
          None
        }
      }
    _ => None
  }
  let first = first_selection(data.status)
  self.data = Some(data)
  self.selection = match selection {
    Some(sel) => Some(sel)
    None =>
      match next_conflict {
        Some(sel) => Some(sel)
        None => first
      }
  }
  self.render_changes()
  self.render_diff()
  if !self.initial_focus_done {
    self.initial_focus_done = true
    @ffi.widget_grab_focus(self.changes_view.list)
  }
  // One-shot CLI target applied exactly once after a successful refresh.
  match self.pending_initial_file {
    Some(path) => {
      self.pending_initial_file = None
      self.open_preview_history(path)
    }
    None => ()
  }
  self.search_dialog.rerun_if_open(self)
  // Open the solver when a selected conflict has no session yet.
  match self.selection {
    Some(ConflictedSel(path)) =>
      if !(self.conflict_sessions.get(path) is Some(_)) {
        let generation = self.commit_diff_generation
        self.load_conflict(generation, path)
      }
    _ => ()
  }
  let status = match self.data {
    Some(data) => data.status
    None => @mstatus.Status::Status()
  }
  @ffi.window_title_set_subtitle(self.subtitle, subtitle_text(self.root, status))
}

fn same_unmerged_info(a : @mstatus.UnmergedInfo, b : @mstatus.UnmergedInfo) -> Bool {
  a.code == b.code &&
  a.submodule == b.submodule &&
  same_stage(a.base, b.base) &&
  same_stage(a.stage2, b.stage2) &&
  same_stage(a.stage3, b.stage3) &&
  a.worktree_mode == b.worktree_mode
}

fn same_stage(a : @mstatus.ConflictStage, b : @mstatus.ConflictStage) -> Bool {
  a.mode == b.mode && a.oid == b.oid
}

async fn App::do_history(
  self : App,
  append : Bool,
  skip : Int,
  count : Int,
  generation : Int,
  mode : HistoryMode,
) -> Unit {
  let result = try {
    let (commits, entries) : (Array[@mcommit.Commit], Array[@ghistory.FileHistoryEntry]) = match mode {
      HistoryRepository => (self.repo.history(skip, count), [])
      HistoryFile(_, seed_path) => {
        let entries = self.repo.file_history(seed_path, skip, count)
        let commits : Array[@mcommit.Commit] = []
        for entry in entries {
          commits.push(entry.commit)
        }
        (commits, entries)
      }
    }
    let refs = self.repo.commit_refs()
    let head = self.repo.head()
    Ok((commits, entries, refs, head))
  } catch {
    err => Err(err)
  }
  self.finish_history(generation, append, count, result)
}

fn App::finish_history(
  self : App,
  generation : Int,
  append : Bool,
  requested : Int,
  result : Result[
    (Array[@mcommit.Commit], Array[@ghistory.FileHistoryEntry], @hashmap.HashMap[String, Array[@mrefs.CommitRef]], @mrefs.HeadRef?),
    Error,
  ],
) -> Unit {
  self.busy_finish()
  if self.history_generation != generation {
    return
  }
  match result {
    Ok(data) => {
      let (commits, entries, refs, head) = data
      self.history_loading = false
      self.history_exhausted = commits.length() < requested
      self.refs = refs
      self.head = head
      if append {
        for commit in commits {
          self.commits.push(commit)
        }
        for entry in entries {
          self.file_entries.push(entry)
        }
      } else {
        self.commits = commits
        self.file_entries = entries
      }
    }
    Err(error) => {
      self.history_loading = false
      self.show_error(error)
    }
  }
  self.render_history()
  let update_file_diff = match self.history_mode {
    HistoryFile(_, _) => self.selection is Some(CommitSel(_))
    _ => false
  }
  if update_file_diff {
    self.render_diff()
  }
}

fn App::load_commit_diff(self : App, generation : Int, oid : String) -> Unit {
  self.busy_start()
  enqueue(self, CmdLoadCommitDiff(oid, generation))
}

async fn App::do_load_commit_diff(self : App, oid : String, generation : Int) -> Unit {
  let result = try {
    Ok(self.repo.commit_diff(oid))
  } catch {
    err => Err(err)
  }
  self.busy_finish()
  match result {
    Ok(diff) => {
      if self.commit_diff_generation != generation {
        return
      }
      match self.selection {
        Some(CommitSel(selected)) =>
          if selected != oid {
            return
          }
        _ => return
      }
      self.commit_diff = Some({ oid, diff })
    }
    Err(error) => self.show_error(error)
  }
  self.render_diff()
  self.flash_commit_matches()
}

fn App::load_file_preview(self : App, generation : Int, path : String) -> Unit {
  self.busy_start()
  enqueue(self, CmdLoadFilePreview(path, generation))
}

async fn App::do_load_file_preview(self : App, path : String, generation : Int) -> Unit {
  let result : Result[Bytes, String] = try {
    Ok(@fs.read_binary("\{self.root}/\{path}"))
  } catch {
    err => Err(err.to_string())
  }
  self.busy_finish()
  if self.commit_diff_generation != generation {
    return
  }
  self.file_preview = Some({ path, content: result })
  self.render_diff()
}

fn App::load_conflict(self : App, generation : Int, path : String) -> Unit {
  self.busy_start()
  enqueue(self, CmdLoadConflict(path, generation))
}

async fn App::do_load_conflict(self : App, path : String, generation : Int) -> Unit {
  let result = try {
    Ok(self.repo.conflict(path))
  } catch {
    err => Err(err)
  }
  self.busy_finish()
  if self.commit_diff_generation != generation {
    return
  }
  match result {
    Ok(load) =>
      match load {
        Some(load) => {
          self.conflict_errors.remove(path)
          let session = ConflictSession::ConflictSession(path, load)
          self.conflict_sessions.set(path, session)
        }
        None => self.conflict_sessions.remove(path)
      }
    Err(error) => {
      self.conflict_errors.set(path, error.to_string())
      self.show_error(error)
      self.render_diff()
      return
    }
  }
  self.render_diff()
}

///| Handles sidebar row selection.
fn App::select(self : App, selection : Selection) -> Unit {
  self.commit_diff_generation += 1
  let generation = self.commit_diff_generation
  let cached = match selection {
    CommitSel(oid) =>
      match self.commit_diff {
        Some(cache) => cache.oid == oid
        None => false
      }
    FilePreviewSel(path, _) =>
      match self.file_preview {
        Some(cache) => cache.path == path
        None => false
      }
    ConflictedSel(path) => self.conflict_sessions.get(path) is Some(_)
    _ => true
  }
  if !(selection is FilePreviewSel(_, _)) {
    self.preview_flash = None
  }
  self.selection = Some(selection)
  self.render_diff()
  if !cached {
    match selection {
      CommitSel(oid) => self.load_commit_diff(generation, oid)
      FilePreviewSel(path, _) => self.load_file_preview(generation, path)
      ConflictedSel(path) => self.load_conflict(generation, path)
      _ => ()
    }
  }
}

///| Rebuilds the Changes sidebar.
fn App::render_changes(self : App) -> Unit {
  match self.data {
    Some(data) => self.changes_view.update(self, data.status, self.selection)
    None => ()
  }
}

///| Rebuilds the History sidebar.
fn App::render_history(self : App) -> Unit {
  let graph = @graph.layout_commits(self.commits)
  let dark = is_dark_theme()
  let file_path : String? = match self.history_mode {
    HistoryFile(path, _) => Some(path)
    _ => None
  }
  self
    .history_view
    .update(
      self,
      self.commits,
      graph,
      self.refs,
      self.head,
      dark,
      self.selection,
      self.history_loading,
      self.history_exhausted,
      file_path,
    )
}

///| Re-renders the current diff keeping the viewport.
fn App::rerender_diff(self : App) -> Unit {
  let anchor = @ffi.adjustment_get_value(self.diff_adjustment)
  self.render_diff()
  @ffi.idle_once(fn() { @ffi.adjustment_set_value(self.diff_adjustment, anchor) })
}

///| Renders the diff panel for the current selection.
fn App::render_diff(self : App) -> Unit {
  let focus = self.pending_focus
  self.pending_focus = None
  self.current_hunk = None
  clear_box(self.diff_box)
  let mut flash = self.preview_flash
  self.preview_flash = None
  let rendered = match self.selection {
    None => plain_rendered(placeholder("Select a file to see its diff"))
    Some(UntrackedSel(path)) => render_untracked(path, self.diff_callbacks())
    Some(StagedSel(path)) =>
      match self.data {
        Some(data) => self.render_file_diff(data.staged, path, @mdiff.Staged, focus)
        None => plain_rendered(placeholder("Loading\u{2026}"))
      }
    Some(UnstagedSel(path)) =>
      match self.data {
        Some(data) => self.render_file_diff(data.worktree, path, @mdiff.Unstaged, focus)
        None => plain_rendered(placeholder("Loading\u{2026}"))
      }
    Some(ConflictedSel(path)) =>
      match self.conflict_sessions.get(path) {
        Some(session) =>
          render_conflict(
            session,
            is_dark_theme(),
            self.conflict_callbacks(),
            @ffi.widget_width(self.window),
          )
        None =>
          match self.conflict_errors.get(path) {
            Some(message) => plain_rendered(placeholder(message))
            None => plain_rendered(placeholder("Loading conflict\u{2026}"))
          }
      }
    Some(CommitSel(oid)) =>
      match self.commit_diff {
        Some(cache) =>
          if cache.oid == oid {
            let paths : Array[String]? = match self.history_mode {
              HistoryRepository => None
              HistoryFile(_, _) => {
                let mut found : Array[String]? = None
                for entry in self.file_entries {
                  if entry.commit.oid == oid {
                    found = Some(entry.paths)
                  }
                }
                found
              }
            }
            self.render_commit_diff(oid, cache.diff, focus, paths)
          } else {
            plain_rendered(placeholder("Loading diff\u{2026}"))
          }
        None => plain_rendered(placeholder("Loading diff\u{2026}"))
      }
    Some(FilePreviewSel(path, line)) =>
      match self.file_preview {
        Some(cache) =>
          if cache.path == path {
            match cache.content {
              Ok(bytes) => {
                let taken = flash
                flash = None
                let tracked = match self.data {
                  Some(data) =>
                    !data.status.untracked_entries().any(entry => path.has_prefix(entry.path))
                  None => true
                }
                self.render_file_preview(path, bytes, line, taken, tracked)
              }
              Err(_) => plain_rendered(placeholder("Cannot read this file"))
            }
          } else {
            plain_rendered(placeholder("Loading\u{2026}"))
          }
        None => plain_rendered(placeholder("Loading\u{2026}"))
      }
  }
  @ffi.box_append(self.diff_box, rendered.widget)
  self.render_targets = rendered.targets
  self.search_bar.set_targets(rendered.targets)
  @ffi.adjustment_set_value(self.diff_adjustment, 0.0)
  match flash {
    Some(_) => self.preview_flash = flash
    None => ()
  }
}

fn App::render_file_diff(
  self : App,
  diff : @mdiff.Diff,
  path : String,
  side : @mdiff.DiffSide,
  focus : @folding.FoldFocus?,
) -> RenderedDiff {
  match find_file(diff, path) {
    Some(file) => {
      let document = document_key_for_file(side, path)
      let split_keys = match document {
        Some(doc) => {
          self.splits.prune(doc, diff)
          self.splits.keys(doc)
        }
        None => @hashset.HashSet([])
      }
      let fold_live_diff = diff_with_split_parts(diff, split_keys, true)
      let folds = match document {
        Some(doc) => {
          let state = self.folds.for_document(doc)
          state.prune(fold_live_diff)
          state
        }
        None => @folding.DiffFoldState::DiffFoldState()
      }
      render_diff_view(
        file,
        side,
        is_dark_theme(),
        folds,
        split_keys,
        focus,
        self.diff_callbacks(),
      )
    }
    None => plain_rendered(placeholder("No diff available for this file"))
  }
}

fn App::render_file_preview(
  self : App,
  path : String,
  bytes : Bytes,
  line : Int?,
  flash : Array[@result.MatchRange]?,
  tracked : Bool,
) -> RenderedDiff {
  let sniff = if bytes.length() < 8192 { bytes.length() } else { 8192 }
  for index in 0..<sniff {
    if bytes[index] == 0 {
      return plain_rendered(placeholder("Binary file"))
    }
  }
  let content = @utf8.decode_lossy(bytes)
  let rendered = render_preview_file(path, content, is_dark_theme(), tracked, self.diff_callbacks())
  match (line, rendered.targets.length()) {
    (Some(line_number), count) if count > 0 => {
      let target = rendered.targets[0]
      let line_index = if line_number > 0 { line_number - 1 } else { 0 }
      @ffi.reveal_offset(target.view, self.diff_scroll, target.buffer, line_index, 0)
      match flash {
        Some(ranges) => {
          let tag = flash_tag(target.buffer)
          for range in ranges {
            apply_line_range(target.buffer, line_index, range.start, range.end, tag)
          }
          let buffer = target.buffer
          @ffi.timeout_once(1400, fn() { @ffi.buffer_remove_tag(buffer, tag) })
        }
        None => ()
      }
    }
    _ => ()
  }
  rendered
}

fn App::render_commit_diff(
  self : App,
  oid : String,
  diff : @mdiff.Diff,
  focus : @folding.FoldFocus?,
  paths : Array[String]?,
) -> RenderedDiff {
  match paths {
    Some(paths) =>
      if paths.is_empty() {
        return plain_rendered(
          placeholder("No file diff available for this history entry"),
        )
      }
    None => ()
  }
  if diff.files.is_empty() {
    return plain_rendered(placeholder("No changes in this commit"))
  }
  let key = @folding.Commit(oid)
  self.splits.prune(key, diff)
  let split_keys = self.splits.keys(key)
  let fold_live_diff = diff_with_split_parts(diff, split_keys, true)
  let folds = self.folds.for_document(key)
  folds.prune(fold_live_diff)
  let box = @ffi.box_new(vertical, 24)
  let targets : Array[SearchTarget] = []
  for file in diff.files {
    let mut keep = true
    match paths {
      Some(paths) => {
        keep = false
        for path in paths {
          if file.old_path == Some(path) || file.new_path == Some(path) {
            keep = true
          }
        }
      }
      None => ()
    }
    if !keep {
      continue
    }
    let rendered = render_diff_view(
      file,
      @mdiff.History,
      is_dark_theme(),
      folds,
      split_keys,
      focus,
      self.diff_callbacks(),
    )
    @ffi.box_append(box, rendered.widget)
    for target in rendered.targets {
      targets.push(target)
    }
  }
  if targets.is_empty() {
    return plain_rendered(
      placeholder("No file diff available for this history entry"),
    )
  }
  { widget: box, targets }
}

///| Builds the callbacks passed to the diff renderer.
fn App::diff_callbacks(self : App) -> DiffCallbacks {
  {
    copy: fn(action) { self.do_copy(action) },
    open_editor: fn(path) { self.open_editor(path) },
    stage_hunk: fn(file, hunk) { self.stage_hunk(file, hunk) },
    unstage_hunk: fn(file, hunk) { self.unstage_hunk(file, hunk) },
    discard_hunk: fn(file, hunk) { self.confirm_discard_hunk(file, hunk) },
    revert_hunk: fn(file, hunk) { self.revert_hunk(file, hunk) },
    stage_lines: fn(file, hunk, selected) { self.stage_lines(file, hunk, selected) },
    unstage_lines: fn(file, hunk, selected) { self.unstage_lines(file, hunk, selected) },
    discard_lines: fn(file, hunk, selected) { self.confirm_discard_lines(file, hunk, selected) },
    focus_hunk: fn(target) { self.focus_hunk(target) },
    stage_file: fn(path) { self.stage_file(path) },
    unstage_file: fn(path) { self.unstage_file(path) },
    discard_file: fn(path) { self.confirm_discard_file(path) },
    file_history: fn(file) { self.open_file_history(file) },
    preview_history: fn(path) { self.open_preview_history(path) },
    toggle_file: fn(key) { self.toggle_file_fold(key) },
    toggle_hunk: fn(key) { self.toggle_hunk_fold(key) },
    toggle_split: fn(key) { self.toggle_hunk_split(key) },
  }
}

///| Builds the callbacks passed to the conflict solver view.
fn App::conflict_callbacks(self : App) -> ConflictCallbacks {
  {
    open_editor: fn(path) { self.open_editor(path) },
    choose: fn(index, resolution) {
      self.with_current_session(fn(session) { session.set_resolution(index, resolution) })
    },
    reset: fn(index) {
      self.with_current_session(fn(session) {
        session.set_resolution(index, @resolution.Unresolved)
      })
    },
    toggle_collapse: fn(index) {
      self.with_current_session(fn(session) { session.toggle_collapsed(index) })
    },
    toggle_base: fn(index) {
      self.with_current_session(fn(session) { session.toggle_base(index) })
    },
    choose_file: fn(choice) {
      self.with_current_session(fn(session) { session.set_file_choice(choice) })
    },
    apply: fn() { self.apply_conflict() },
    mark_resolved: fn() { self.mark_conflict_resolved() },
    refresh: fn() { self.refresh_conflict() },
  }
}

///| Applies the current conflict session resolution and stages it.
fn App::apply_conflict(self : App) -> Unit {
  match self.selection {
    Some(ConflictedSel(path)) =>
      match self.conflict_sessions.get(path) {
        Some(session) => {
          let action : @gconflict.ApplyAction? = match session.load.presentation {
            @presentation.TextBlocks(file) =>
              match file.build_resolved(session.resolutions) {
                Ok(bytes) => Some(@gconflict.Write(bytes))
                Err(_) => None
              }
            @presentation.KeepOrDelete(_, _) =>
              match session.file_choice {
                KeepFile => Some(@gconflict.Stage)
                DeleteFile => Some(@gconflict.Delete)
                _ => None
              }
            @presentation.ResolveAsDeleted => Some(@gconflict.Delete)
            @presentation.WholeFileChoice(version_a, version_b) =>
              match session.file_choice {
                UseVersionA => Some(@gconflict.Write(version_a.bytes))
                UseVersionB => Some(@gconflict.Write(version_b.bytes))
                _ => None
              }
            @presentation.AlreadyManuallyResolved => Some(@gconflict.Stage)
            @presentation.Unsupported(_) => None
          }
          match action {
            Some(action) =>
              self.run_conflict_apply(
                path,
                session.load.unmerged,
                session.load.working_tree,
                action,
              )
            None => ()
          }
        }
        None => ()
      }
    _ => ()
  }
}

///| Stages the current content as the resolution (§41).
fn App::mark_conflict_resolved(self : App) -> Unit {
  match self.selection {
    Some(ConflictedSel(path)) =>
      match self.conflict_sessions.get(path) {
        Some(session) =>
          self.run_conflict_apply(
            path,
            session.load.unmerged,
            session.load.working_tree,
            @gconflict.Stage,
          )
        None => ()
      }
    _ => ()
  }
}

fn App::run_conflict_apply(
  self : App,
  path : String,
  expected : @mstatus.UnmergedInfo,
  snapshot : Bytes?,
  action : @gconflict.ApplyAction,
) -> Unit {
  self.busy_start()
  enqueue(self, CmdConflictApply(path, expected, snapshot, action))
}

async fn App::do_conflict_apply(
  self : App,
  path : String,
  expected : @mstatus.UnmergedInfo,
  snapshot : Bytes?,
  action : @gconflict.ApplyAction,
) -> Unit {
  let result = try {
    Ok(self.repo.resolve_conflict(path, expected, snapshot, action))
  } catch {
    err => Err(err)
  }
  self.busy_finish()
  match result {
    Ok(outcome) =>
      match outcome {
        @gconflict.Applied => {
          self.conflict_sessions.remove(path)
          self.refresh()
        }
        @gconflict.Stale => {
          self.conflict_sessions.remove(path)
          show_toast_timeout(
            self.toast_overlay,
            "The file or its conflict stages changed since the conflict solver was opened.\nRefresh the conflict and resolve it again.",
            8,
          )
          self.refresh()
        }
      }
    Err(error) =>
      match error {
        @error.Git(_) => {
          show_toast_timeout(
            self.toast_overlay,
            "The file on disk contains the resolution but is not staged yet.\nCheck the message in the logs, then apply again.",
            8,
          )
          self.refresh()
        }
        other => self.show_error(other)
      }
  }
}

///| Reloads the selected conflict (§42, §61).
fn App::refresh_conflict(self : App) -> Unit {
  match self.selection {
    Some(ConflictedSel(path)) => {
      self.conflict_sessions.remove(path)
      self.conflict_errors.remove(path)
      let generation = self.commit_diff_generation
      self.load_conflict(generation, path)
    }
    _ => ()
  }
}

///| Runs the global search (results flow back through the command loop).
fn App::run_search(self : App, query : @query.SearchQuery) -> Unit {
  let generation = self.search_generation
  match @matcher.validate(query) {
    Err(message) => {
      self.search_dialog.reset()
      self.search_dialog.show_error(message)
      return
    }
    Ok(_) => ()
  }
  let (worktree, staged) : (@mdiff.Diff, @mdiff.Diff) = match self.data {
    Some(data) => (data.worktree, data.staged)
    None => (@mdiff.Diff::Diff(), @mdiff.Diff::Diff())
  }
  enqueue(self, CmdSearch(query, generation, worktree, staged))
}

fn App::invalidate_search(self : App) -> Unit {
  self.search_generation += 1
}

async fn App::do_search(
  self : App,
  query : @query.SearchQuery,
  generation : Int,
  worktree : @mdiff.Diff,
  staged : @mdiff.Diff,
) -> Unit {
  let outcome = @search.run(query, worktree, staged, self.repo)
  if self.search_generation != generation {
    return
  }
  self.search_dialog.show_results(outcome.results)
  match outcome.error {
    Some(message) => self.search_dialog.show_error(message)
    None => ()
  }
}

///| Navigates to an activated search result.
fn App::activate_search_result(
  self : App,
  result : @result.SearchResult,
  query : @query.SearchQuery,
) -> Unit {
  match result {
    Change(change) => self.navigate_to_change(change)
    File(file) => self.navigate_to_file(file.path, None, [])
    Content(content) =>
      self.navigate_to_file(content.path, Some(content.line_number), content.match_ranges)
    Commit(commit) => self.navigate_to_commit(commit.oid)
    HistoryChange(change) => self.navigate_to_history_change(change, query)
  }
}

fn App::navigate_to_history_change(
  self : App,
  change : @result.HistoryChangeSearchResult,
  query : @query.SearchQuery,
) -> Unit {
  self.search_dialog.close()
  self.commit_flash = Some(query)
  self.select(CommitSel(change.oid))
}

fn App::navigate_to_commit(self : App, oid : String) -> Unit {
  self.search_dialog.close()
  self.select(CommitSel(oid))
}

fn App::navigate_to_file(
  self : App,
  path : String,
  line : Int?,
  ranges : Array[@result.MatchRange],
) -> Unit {
  self.search_dialog.close()
  self.preview_flash = if ranges.is_empty() { None } else { Some(ranges) }
  self.select(FilePreviewSel(path, line))
}

fn App::navigate_to_change(self : App, change : @result.ChangeSearchResult) -> Unit {
  self.search_dialog.close()
  let side_diff = match self.data {
    Some(data) =>
      match change.side {
        @mdiff.Staged => data.staged
        _ => data.worktree
      }
    None => @mdiff.Diff::Diff()
  }
  let located : (@mdiff.FileDiff, @mdiff.Hunk)? = match find_file(side_diff, change.path) {
    Some(file) =>
      if change.hunk_index < file.hunks.length() {
        Some((file, file.hunks[change.hunk_index]))
      } else {
        None
      }
    None => None
  }
  let document = document_key_for_file(change.side, change.path)
  let mapped = match located {
    Some(pair) => {
      let (file, hunk) = pair
      let split_keys = match document {
        Some(doc) => self.splits.keys(doc)
        None => @hashset.HashSet([])
      }
      match map_source_line(file, hunk, change.line_index, split_keys) {
        Some(m) => {
          let (origin_key, shown_key, child_line) = m
          match document {
            Some(doc) => self.folds.for_document(doc).reveal_key(shown_key)
            None => ()
          }
          Some((origin_key, child_line))
        }
        None => None
      }
    }
    None => None
  }
  let selection = match change.side {
    @mdiff.Staged => StagedSel(change.path)
    _ => UnstagedSel(change.path)
  }
  self.select(selection)
  self.render_changes()
  match mapped {
    Some(m) => {
      let (origin_key, child_line) = m
      let mut target_found : SearchTarget? = None
      for target in self.render_targets {
        match target.origin_hunk {
          Some(origin) =>
            if origin == origin_key &&
              change.line_index >= target.source_start &&
              change.line_index < target.source_end {
              target_found = Some(target)
            }
          None => ()
        }
      }
      match target_found {
        Some(target) => {
          let tag = flash_tag(target.buffer)
          for range in change.match_ranges {
            apply_line_range(target.buffer, child_line, range.start, range.end, tag)
          }
          let offset = if change.match_ranges.length() > 0 {
            change.match_ranges[0].start
          } else {
            0
          }
          @ffi.reveal_offset(target.view, self.diff_scroll, target.buffer, child_line, offset)
          let buffer = target.buffer
          @ffi.timeout_once(1400, fn() { @ffi.buffer_remove_tag(buffer, tag) })
        }
        None => ()
      }
    }
    None => ()
  }
}

///| Flashes the first match of the pending query on a commit diff.
fn App::flash_commit_matches(self : App) -> Unit {
  let query = match self.commit_flash {
    Some(query) => query
    None => return
  }
  self.commit_flash = None
  let diff = match self.commit_diff {
    Some(cache) => cache.diff
    None => return
  }
  let oid = match self.commit_diff {
    Some(cache) => cache.oid
    None => return
  }
  let case_sensitive = query.is_case_sensitive()
  let found : (@mdiff.FileDiff, @mdiff.Hunk, Int, Array[(Int, Int)])? = {
    let mut result : (@mdiff.FileDiff, @mdiff.Hunk, Int, Array[(Int, Int)])? = None
    let mut stop = false
    for file in diff.files {
      if stop {
        break
      }
      for hunk in file.hunks {
        if stop {
          break
        }
        for line_index, line in hunk.lines {
          if !(line.kind is @mdiff.Addition || line.kind is @mdiff.Deletion) {
            continue
          }
          let ranges = @matcher.find_matches(line.text(), query.text, case_sensitive)
          if !ranges.is_empty() {
            result = Some((file, hunk, line_index, ranges))
            stop = true
            break
          }
        }
      }
    }
    result
  }
  match found {
    Some(found_data) => {
      let (file, hunk, source_line, ranges) = found_data
      let origin_key = @folding.HunkFoldKey::from_hunk(file, hunk)
      let document = @folding.Commit(oid)
      let split_keys = self.splits.keys(document)
      match map_source_line(file, hunk, source_line, split_keys) {
        Some(mapped) => {
          let (_, shown_key, child_line) = mapped
          let mut has_target = false
          for target in self.render_targets {
            match target.origin_hunk {
              Some(origin) =>
                if origin == origin_key &&
                  source_line >= target.source_start &&
                  source_line < target.source_end {
                  has_target = true
                }
              None => ()
            }
          }
          if !has_target {
            self.folds.for_document(document).reveal_key(shown_key)
            self.rerender_diff()
          }
          let mut found_target : SearchTarget? = None
          for target in self.render_targets {
            match target.origin_hunk {
              Some(origin) =>
                if origin == origin_key &&
                  source_line >= target.source_start &&
                  source_line < target.source_end {
                  found_target = Some(target)
                }
              None => ()
            }
          }
          match found_target {
            Some(target) => {
              let tag = flash_tag(target.buffer)
              for range in ranges {
                let (start, end) = range
                apply_line_range(target.buffer, child_line, start, end, tag)
              }
              @ffi.reveal_offset(target.view, self.diff_scroll, target.buffer, child_line, 0)
              let buffer = target.buffer
              @ffi.timeout_once(1400, fn() { @ffi.buffer_remove_tag(buffer, tag) })
            }
            None => ()
          }
        }
        None => ()
      }
    }
    None => ()
  }
}

///| Expands collapsed elements whose text matches the query.
fn App::reveal_hidden_matches(self : App, query : String) -> Unit {
  if self.last_reveal_query is Some(previous) && previous == query {
    return
  }
  self.last_reveal_query = Some(query)
  if query.is_empty() {
    return
  }
  let current = self.current_document()
  match current {
    Some(pair) => {
      let (document, diff) = pair
      let case_sensitive = @query.is_case_sensitive_text(query)
      let split_keys = self.splits.keys(document)
      let mut revealed = false
      let state = self.folds.for_document(document)
      for file in diff.files {
        let file_key = @folding.FileFoldKey::from_file(file)
        for hunk in file.hunks {
          let origin_key = @folding.HunkFoldKey::from_hunk(file, hunk)
          let parts = if split_keys.contains(origin_key) {
            @hunk_split.split(file, hunk)
          } else {
            None
          }
          match parts {
            Some(parts) =>
              for part in parts {
                let child_key = @folding.HunkFoldKey::from_hunk(file, part.hunk)
                if !state.is_file_collapsed(file_key) &&
                  !state.is_hunk_collapsed(child_key) {
                  continue
                }
                let hit = part.hunk.lines.any(line => {
                  !@matcher.find_matches(line.text(), query, case_sensitive).is_empty()
                })
                if hit {
                  state.reveal_key(child_key)
                  revealed = true
                }
              }
            None => {
              if !state.is_file_collapsed(file_key) &&
                !state.is_hunk_collapsed(origin_key) {
                continue
              }
              let hit = hunk.lines.any(line => {
                !@matcher.find_matches(line.text(), query, case_sensitive).is_empty()
              })
              if hit {
                state.reveal_key(origin_key)
                revealed = true
              }
            }
          }
        }
      }
      if revealed {
        self.rerender_diff()
      }
    }
    None => ()
  }
}

///| The rendered document and its fold key.
fn App::current_document(
  self : App,
) -> (@folding.DiffDocumentKey, @mdiff.Diff)? {
  let selection = match self.selection {
    Some(selection) => selection
    None => return None
  }
  let key = match document_key_for_selection(selection) {
    Some(key) => key
    None => return None
  }
  match selection {
    CommitSel(oid) =>
      match self.commit_diff {
        Some(cache) =>
          if cache.oid == oid {
            Some((key, cache.diff))
          } else {
            None
          }
        None => None
      }
    StagedSel(path) | UnstagedSel(path) | ConflictedSel(path) => {
      let data = match self.data {
        Some(data) => data
        None => return None
      }
      let side = match selection {
        StagedSel(_) => data.staged
        _ => data.worktree
      }
      match find_file(side, path) {
        Some(file) => {
          let diff : @mdiff.Diff = { files: [file] }
          Some((key, diff))
        }
        None => None
      }
    }
    _ => None
  }
}

fn App::toggle_file_fold(self : App, key : @folding.FileFoldKey) -> Unit {
  match document_key_for_selection(self.selection.unwrap_or(StagedSel(""))) {
    Some(document) => {
      self.folds.for_document(document).toggle_file(key)
      self.pending_focus = Some(@folding.File(key))
      self.rerender_diff()
    }
    None => ()
  }
}

fn App::toggle_hunk_fold(self : App, key : @folding.HunkFoldKey) -> Unit {
  match document_key_for_selection(self.selection.unwrap_or(StagedSel(""))) {
    Some(document) => {
      self.folds.for_document(document).toggle_hunk(key)
      self.pending_focus = Some(@folding.Hunk(key))
      self.rerender_diff()
    }
    None => ()
  }
}

fn App::toggle_hunk_split(self : App, key : @folding.HunkFoldKey) -> Unit {
  match self.selection {
    Some(sel) =>
      match document_key_for_selection(sel) {
        Some(document) => {
          self.splits.toggle(document, key)
          self.rerender_diff()
        }
        None => ()
      }
    None => ()
  }
}

fn App::fold_all(self : App, action : @folding.FoldAction) -> Unit {
  match self.current_document() {
    Some(pair) => {
      let (document, diff) = pair
      let split_keys = self.splits.keys(document)
      let presented = diff_with_split_parts(diff, split_keys, false)
      self.folds.for_document(document).apply(action, presented)
      self.rerender_diff()
    }
    None => ()
  }
}

fn App::open_file_history(self : App, file : @mdiff.FileDiff) -> Unit {
  let display_path = match file.path() {
    Some(path) => path
    None => return
  }
  let seed_path = if file.status is @mdiff.Renamed {
    match file.old_path {
      Some(old) => old
      None => display_path
    }
  } else {
    self.file_history_seed(display_path)
  }
  self.set_history_mode(HistoryFile(display_path, seed_path))
}

fn App::open_preview_history(self : App, display_path : String) -> Unit {
  let seed_path = self.file_history_seed(display_path)
  self.set_history_mode(HistoryFile(display_path, seed_path))
}

fn App::file_history_seed(self : App, display_path : String) -> String {
  match self.data {
    Some(data) => seed_path_for(data.status, display_path)
    None => display_path
  }
}

///| Runs a Git operation through the queue, then refreshes.
fn App::run_op(self : App, op : GitOp) -> Unit {
  self.busy_start()
  enqueue(self, CmdGitOp(op))
}

async fn App::do_git_op(self : App, op : GitOp) -> Unit {
  let result = try {
    match op {
      OpStageHunk(file, hunk) => self.repo.stage_hunk(file, hunk)
      OpUnstageHunk(file, hunk) => self.repo.unstage_hunk(file, hunk)
      OpDiscardHunk(file, hunk) => self.repo.discard_hunk(file, hunk)
      OpRevertHunk(file, hunk) => self.repo.revert_commit_hunk(file, hunk)
      OpStageLines(file, hunk, selected) => self.repo.stage_lines(file, hunk, selected)
      OpUnstageLines(file, hunk, selected) => self.repo.unstage_lines(file, hunk, selected)
      OpDiscardLines(file, hunk, selected) => self.repo.discard_lines(file, hunk, selected)
      OpStageFile(path) =>
        match self.entry_for(path) {
          Some(entry) => self.repo.stage_file(entry)
          None => ()
        }
      OpUnstageFile(path) =>
        match self.entry_for(path) {
          Some(entry) => self.repo.unstage_file(entry)
          None => ()
        }
      OpDiscardFile(path) =>
        match self.entry_for(path) {
          Some(entry) => self.repo.discard_file(entry)
          None => ()
        }
    }
    Ok(())
  } catch {
    err => Err(err)
  }
  self.busy_finish()
  match result {
    Err(error) => self.show_error(error)
    Ok(_) => ()
  }
  self.refresh()
}

fn App::entry_for(self : App, path : String) -> @mstatus.StatusEntry? {
  match self.data {
    Some(data) => {
      for entry in data.status.entries {
        if entry.path == path {
          return Some(entry)
        }
      }
      None
    }
    None => None
  }
}

fn App::stage_hunk(self : App, file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> Unit {
  self.run_op(OpStageHunk(file, hunk))
}

fn App::unstage_hunk(self : App, file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> Unit {
  self.run_op(OpUnstageHunk(file, hunk))
}

fn App::discard_hunk(self : App, file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> Unit {
  self.run_op(OpDiscardHunk(file, hunk))
}

fn App::revert_hunk(self : App, file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> Unit {
  self.run_op(OpRevertHunk(file, hunk))
}

fn App::stage_lines(
  self : App,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
) -> Unit {
  if !selected.is_empty() {
    self.run_op(OpStageLines(file, hunk, selected))
  }
}

fn App::unstage_lines(
  self : App,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
) -> Unit {
  if !selected.is_empty() {
    self.run_op(OpUnstageLines(file, hunk, selected))
  }
}

fn App::discard_lines(
  self : App,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
) -> Unit {
  if !selected.is_empty() {
    self.run_op(OpDiscardLines(file, hunk, selected))
  }
}

fn App::stage_file(self : App, path : String) -> Unit {
  self.run_op(OpStageFile(path))
}

fn App::unstage_file(self : App, path : String) -> Unit {
  self.run_op(OpUnstageFile(path))
}

fn App::discard_file(self : App, path : String) -> Unit {
  self.run_op(OpDiscardFile(path))
}

fn App::focus_hunk(self : App, target : HunkTarget) -> Unit {
  self.current_hunk = Some(target)
}

fn App::focused_hunk(self : App, side : @mdiff.DiffSide) -> HunkTarget? {
  match self.current_hunk {
    Some(target) => if target.side == side { Some(target) } else { None }
    None => None
  }
}

fn App::shortcut_stage_hunk(self : App) -> Unit {
  match self.focused_hunk(@mdiff.Unstaged) {
    Some(target) => self.stage_hunk(target.file, target.hunk)
    None => ()
  }
}

fn App::shortcut_unstage_hunk(self : App) -> Unit {
  match self.focused_hunk(@mdiff.Staged) {
    Some(target) => self.unstage_hunk(target.file, target.hunk)
    None => ()
  }
}

fn App::shortcut_discard_hunk(self : App) -> Unit {
  match self.focused_hunk(@mdiff.Unstaged) {
    Some(target) => self.confirm_discard_hunk(target.file, target.hunk)
    None => ()
  }
}

fn App::shortcut_revert_hunk(self : App) -> Unit {
  match self.focused_hunk(@mdiff.History) {
    Some(target) => self.revert_hunk(target.file, target.hunk)
    None => ()
  }
}

///| Asks for an explicit confirmation before destroying local changes.
fn App::confirm_discard(self : App, heading : String, action : () -> Unit) -> Unit {
  let dialog = @ffi.alert_dialog_new(
    heading,
    "This will permanently remove these local changes.",
    "Discard",
    "Cancel",
  )
  @ffi.on_alert_response(dialog, fn(response) {
    if response == 1 {
      action()
    }
  })
  @ffi.alert_dialog_choose(dialog, self.window)
}

fn App::confirm_discard_hunk(self : App, file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> Unit {
  self.confirm_discard("Discard this hunk?", fn() { self.discard_hunk(file, hunk) })
}

fn App::confirm_discard_lines(
  self : App,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
) -> Unit {
  if selected.is_empty() {
    return
  }
  let heading = "Discard \{selected.length()} selected changed lines?"
  self.confirm_discard(heading, fn() { self.discard_lines(file, hunk, selected) })
}

fn App::confirm_discard_file(self : App, path : String) -> Unit {
  let name = file_name_hint(path)
  let heading = "Discard changes to \{name}?"
  self.confirm_discard(heading, fn() { self.discard_file(path) })
}

///| Copies a payload and shows a toast; failures show a toast too.
fn App::do_copy(self : App, action : @clipboard.CopyAction) -> Unit {
  copy_action(self.toast_overlay, self.root, action)
}

fn App::open_editor(self : App, path : String) -> Unit {
  open_in_editor(self.toast_overlay, self.root, path)
}

///| Shows an error toast.
fn App::show_error(self : App, error : Error) -> Unit {
  show_toast_timeout(self.toast_overlay, toast_message(error), 6)
}

fn App::suspend_hunk_shortcuts(self : App, suspended : Bool) -> Unit {
  self.shortcuts_suspended = suspended
}

///| Application entry point: builds the GTK application and runs the loop.
pub async fn run(repo : @repository.Repository, initial : @cli.InitialView) -> Unit raise {
  @ffi.init_dispatchers()
  if !@ffi.gtk_init_check() {
    eprintln("GTK init failed")
    return
  }
  @ffi.add_css(badge_css)
  let queue : @aqueue.Queue[Command] = @aqueue.Queue::Queue(kind=@aqueue.Kind::Unbounded)
  let app_obj = @ffi.adw_application(app_id)
  let slot : @ref.Ref[App?] = @ref.Ref(None)
  ignore(
    @ffi.connect_signal(app_obj, "activate", fn(_app) {
      match slot.val {
        Some(app) => @ffi.window_present(app.window)
        None => {
          let app = App::build(repo, initial, queue, app_obj)
          slot.val = Some(app)
          @ffi.window_present(app.window)
        }
      }
    }),
  )
  @ffi.application_hold(app_obj)
  if !@ffi.application_register(app_obj) {
    return
  }
  @ffi.application_activate(app_obj)
  let app = match slot.val {
    Some(app) => app
    None => return
  }
  while true {
    let cmd = app.queue.get()
    if cmd is CmdQuit {
      break
    }
    app.handle_command(cmd)
  }
  @ffi.application_release(app_obj)
}
