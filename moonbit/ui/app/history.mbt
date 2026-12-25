// History list in the sidebar (SPEC sections 16 and 17).

struct HistoryView {
  root : @ffi.Obj
  list : @ffi.Obj
  header : @ffi.Obj
  path_label : @ffi.Obj
  all_button : @ffi.Obj
  gutter : GraphGutter
  rows : Array[Selection?]
  mut rebuilding : Bool
  mut rebuild_token : Int
}

///| Creates the History view: section header and commit list.
fn HistoryView::HistoryView() -> HistoryView {
  let root = @ffi.box_new(vertical, 0)
  let header = @ffi.label_new("History")
  @ffi.widget_add_css_class(header, "heading")
  @ffi.label_set_xalign(header, 0.0)
  @ffi.widget_set_margin(header, 12, 4, 6, 0)
  let header_row = @ffi.box_new(horizontal, 6)
  @ffi.widget_set_hexpand(header, true)
  @ffi.box_append(header_row, header)
  let all_button = @ffi.button_new_label("All history")
  @ffi.widget_add_css_class(all_button, "flat")
  @ffi.widget_set_visible(all_button, false)
  @ffi.box_append(header_row, all_button)
  @ffi.box_append(root, header_row)
  let path_label = @ffi.label_new("")
  @ffi.label_set_xalign(path_label, 0.0)
  @ffi.label_set_ellipsize(path_label, ellipsize_middle)
  @ffi.widget_set_margin(path_label, 0, 4, 6, 0)
  @ffi.widget_set_visible(path_label, false)
  @ffi.box_append(root, path_label)

  let list = @ffi.listbox_new()
  @ffi.listbox_set_selection_mode(list, selection_single)
  @ffi.widget_add_css_class(list, "navigation-sidebar")
  @ffi.widget_add_css_class(list, "history-graph-list")
  @ffi.listbox_set_activate_on_single_click(list, true)

  // The graph is one canvas over the whole ListBox.
  let gutter = GraphGutter::GraphGutter(list)
  let overlay = @ffi.overlay_new()
  @ffi.overlay_set_child(overlay, list)
  @ffi.overlay_add_overlay(overlay, gutter.area)
  @ffi.box_append(root, overlay)

  let view : HistoryView = {
    root,
    list,
    header,
    path_label,
    all_button,
    gutter,
    rows: [],
    rebuilding: false,
    rebuild_token: 0,
  }
  view
}

///| Connects the list's signal handlers.
fn HistoryView::wire(self : HistoryView, app : App) -> Unit {
  @ffi.on_listbox_row_selected(self.list, fn(index) {
    if self.rebuilding {
      return
    }
    if index < 0 || index >= self.rows.length() {
      return
    }
    match self.rows[index] {
      Some(selection) => {
        app.changes_view.clear_selection()
        app.select(selection)
      }
      None => ()
    }
  })
  ignore(
    @ffi.connect_signal(self.all_button, "clicked", fn(_) {
      app.set_history_mode(HistoryRepository)
    }),
  )
}

///| Clears the row selection (used when a Changes entry is selected).
fn HistoryView::clear_selection(self : HistoryView) -> Unit {
  self.rebuilding = true
  @ffi.listbox_unselect_all(self.list)
  self.rebuilding = false
}

///| Rebuilds the list from the commits loaded so far.
fn HistoryView::update(
  self : HistoryView,
  app : App,
  commits : Array[@mcommit.Commit],
  graph : @graph.HistoryGraph,
  refs : @hashmap.HashMap[String, Array[@mrefs.CommitRef]],
  head : @mrefs.HeadRef?,
  dark : Bool,
  selection : Selection?,
  loading : Bool,
  exhausted : Bool,
  file_path : String?,
) -> Unit {
  match file_path {
    Some(_) => {
      @ffi.label_set_text(self.header, "File History")
      @ffi.widget_set_visible(self.all_button, true)
      @ffi.widget_set_visible(self.path_label, true)
    }
    None => {
      @ffi.label_set_text(self.header, "History")
      @ffi.widget_set_visible(self.all_button, false)
      @ffi.widget_set_visible(self.path_label, false)
    }
  }
  match file_path {
    Some(path) => {
      @ffi.label_set_text(self.path_label, path)
      @ffi.widget_set_tooltip(self.path_label, path)
    }
    None => ()
  }
  self.rebuilding = true
  clear_listbox(self.list)
  self.rows.clear()
  let graph_width : Int? = match file_path {
    None => Some(graph_gutter_width(graph.max_lanes))
    Some(_) => None
  }
  for commit in commits {
    push_history_commit(self.list, app, commit, graph_width, refs, head)
    self.rows.push(Some(CommitSel(commit.oid)))
  }
  if commits.is_empty() && exhausted && file_path is Some(_) {
    let row = @ffi.listbox_row_new()
    @ffi.listbox_row_set_selectable(row, false)
    @ffi.listbox_row_set_activatable(row, false)
    @ffi.listbox_row_set_child(row, @ffi.label_new("No commits found for this file"))
    @ffi.listbox_append(self.list, row)
    self.rows.push(None)
  }
  if !exhausted {
    push_history_footer(self.list, app, loading)
    self.rows.push(None)
  }
  // Restore the selection on the matching row, if any.
  match selection {
    Some(selection) => {
      let mut matched = false
      for index, item in self.rows {
        if item is Some(item_selection) && item_selection == selection {
          match @ffi.listbox_row_at_index(self.list, index) {
            Some(row) => @ffi.listbox_select_row(self.list, row)
            None => ()
          }
          matched = true
          break
        }
      }
      if !matched {
        @ffi.listbox_unselect_all(self.list)
      }
    }
    None => @ffi.listbox_unselect_all(self.list)
  }
  self.rebuild_token += 1
  let token = self.rebuild_token
  @ffi.idle_once(fn() {
    if self.rebuild_token == token {
      self.rebuilding = false
    }
  })
  match file_path {
    None => self.gutter.update(Some(graph), dark)
    Some(_) => self.gutter.update(None, dark)
  }
}

///| Appends one commit row, reserving graph gutter width when visible.
fn push_history_commit(
  list : @ffi.Obj,
  app : App,
  commit : @mcommit.Commit,
  graph_width : Int?,
  refs : @hashmap.HashMap[String, Array[@mrefs.CommitRef]],
  head : @mrefs.HeadRef?,
) -> Unit {
  let row = @ffi.listbox_row_new()
  @ffi.listbox_row_set_activatable(row, true)
  let outer = @ffi.box_new(horizontal, 0)
  match graph_width {
    Some(width) => {
      let spacer = @ffi.box_new(horizontal, 0)
      @ffi.widget_set_width_request(spacer, width)
      @ffi.box_append(outer, spacer)
    }
    None => ()
  }
  let box = @ffi.box_new(vertical, 2)
  @ffi.widget_set_margin(box, 6, 6, 2, 6)
  @ffi.widget_set_hexpand(box, true)
  let title = @ffi.box_new(horizontal, 8)
  let oid = @ffi.label_new(commit.short_oid())
  @ffi.widget_add_css_class(oid, "monospace")
  @ffi.widget_add_css_class(oid, "dim-label")
  @ffi.box_append(title, oid)
  let subject = @ffi.label_new(commit.subject)
  @ffi.label_set_xalign(subject, 0.0)
  @ffi.widget_set_hexpand(subject, true)
  @ffi.label_set_ellipsize(subject, ellipsize_end)
  @ffi.box_append(title, subject)
  @ffi.box_append(box, title)
  push_history_badges(box, commit, refs, head)
  let detail = @ffi.label_new(
    "\{commit.author_name} \u{b7} \{@mcommit.relative_time(commit.author_time)}",
  )
  @ffi.widget_add_css_class(detail, "dim-label")
  @ffi.widget_add_css_class(detail, "caption")
  @ffi.label_set_xalign(detail, 0.0)
  @ffi.label_set_ellipsize(detail, ellipsize_end)
  @ffi.box_append(box, detail)
  @ffi.box_append(outer, box)
  @ffi.listbox_row_set_child(row, outer)
  let sha = commit
  let info = commit
  context_menu_row(
    row,
    [
      ("Copy commit SHA", fn() { app.do_copy(@clipboard.CommitSha(sha)) }),
      ("Copy commit info", fn() { app.do_copy(@clipboard.CommitInfo(info)) }),
    ],
  )
  @ffi.listbox_append(list, row)
}

///| Appends wrapping ref badges below the commit title (BRANCH.md §39-42).
fn push_history_badges(
  title : @ffi.Obj,
  commit : @mcommit.Commit,
  refs : @hashmap.HashMap[String, Array[@mrefs.CommitRef]],
  head : @mrefs.HeadRef?,
) -> Unit {
  let badges = @ffi.flow_box_new()
  @ffi.flow_box_set_column_mode(badges)
  match refs.get(commit.oid) {
    Some(list) =>
      for commit_ref in list {
        let label = @ffi.label_new(commit_ref.name)
        @ffi.widget_add_css_class(label, "ref-badge")
        @ffi.label_set_ellipsize(label, ellipsize_end)
        @ffi.label_set_max_width_chars(label, 24)
        @ffi.widget_set_tooltip(label, commit_ref.name)
        match commit_ref.kind {
          LocalBranch => @ffi.widget_add_css_class(label, "ref-local")
          RemoteBranch => @ffi.widget_add_css_class(label, "ref-remote")
        }
        // The checked out branch stands out.
        let is_current = match (commit_ref.kind, head) {
          (LocalBranch, Some(head)) => head.branch == Some(commit_ref.name)
          _ => false
        }
        if is_current {
          @ffi.widget_add_css_class(label, "ref-current")
        }
        @ffi.flow_box_insert(badges, label, -1)
      }
    None => ()
  }
  // A detached HEAD is shown explicitly on its commit.
  match head {
    Some(head) =>
      if head.branch is None && head.oid == commit.oid {
        let label = @ffi.label_new("HEAD")
        @ffi.widget_add_css_class(label, "ref-badge")
        @ffi.widget_add_css_class(label, "ref-head")
        @ffi.flow_box_insert(badges, label, -1)
      }
    None => ()
  }
  if !@ffi.flow_box_is_empty(badges) {
    @ffi.box_append(title, badges)
  }
}

///| Appends the trailing row offering the next block of commits.
fn push_history_footer(list : @ffi.Obj, app : App, loading : Bool) -> Unit {
  let row = @ffi.listbox_row_new()
  @ffi.listbox_row_set_activatable(row, false)
  @ffi.listbox_row_set_selectable(row, false)
  let box = @ffi.box_new(horizontal, 6)
  @ffi.widget_set_margin(box, 6, 6, 6, 6)
  if loading {
    let label = @ffi.label_new("Loading\u{2026}")
    @ffi.widget_add_css_class(label, "dim-label")
    @ffi.box_append(box, label)
  } else {
    let button = @ffi.button_new_label("Load more commits")
    @ffi.widget_add_css_class(button, "flat")
    ignore(@ffi.connect_signal(button, "clicked", fn(_) { app.request_history_more() }))
    @ffi.box_append(box, button)
  }
  @ffi.listbox_row_set_child(row, box)
  @ffi.listbox_append(list, row)
}