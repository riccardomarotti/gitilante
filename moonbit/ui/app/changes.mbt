// Sidebar with the Staged, Unstaged, Conflicted and Untracked file lists.

struct ChangesRow {
  group : Int?
  selection : Selection?
}

struct ChangesView {
  list : @ffi.Obj
  rows : Array[ChangesRow]
  collapsed : Array[Bool]
  mut last_status : @mstatus.Status?
  mut last_selection : Selection?
  mut rebuilding : Bool
  mut rebuild_token : Int
}

fn ChangesView::group_titles() -> Array[String] {
  ["Staged", "Unstaged", "Conflicted", "Untracked"]
}

fn ChangesView::ChangesView(initially_collapsed : Bool) -> ChangesView {
  let list = @ffi.listbox_new()
  @ffi.listbox_set_selection_mode(list, selection_single)
  @ffi.widget_add_css_class(list, "navigation-sidebar")
  @ffi.listbox_set_activate_on_single_click(list, true)
  let collapsed : Array[Bool] = []
  for _ in 0..<4 {
    collapsed.push(initially_collapsed)
  }
  let view : ChangesView = {
    list,
    rows: [],
    collapsed,
    last_status: None,
    last_selection: None,
    rebuilding: false,
    rebuild_token: 0,
  }
  view
}

///| Connects the list's signal handlers.
fn ChangesView::wire(self : ChangesView, app : App) -> Unit {
  @ffi.on_listbox_row_selected(self.list, fn(index) {
    if self.rebuilding {
      return
    }
    if index < 0 || index >= self.rows.length() {
      return
    }
    match self.rows[index].selection {
      Some(selection) => {
        app.history_view.clear_selection()
        app.select(selection)
      }
      None => ()
    }
  })
  @ffi.on_listbox_row_activated(self.list, fn(index) {
    if index < 0 || index >= self.rows.length() {
      return
    }
    match self.rows[index].group {
      Some(group) => {
        self.collapsed[group] = !self.collapsed[group]
        self.rebuild(app)
      }
      None => ()
    }
  })
}

///| Rebuilds the list from `status`, keeping `selection` when possible.
fn ChangesView::update(
  self : ChangesView,
  app : App,
  status : @mstatus.Status,
  selection : Selection?,
) -> Unit {
  self.last_status = Some(status)
  self.last_selection = selection
  self.rebuild(app)
}

///| Clears the row selection (used when a History commit is selected).
fn ChangesView::clear_selection(self : ChangesView) -> Unit {
  self.rebuilding = true
  @ffi.listbox_unselect_all(self.list)
  self.last_selection = None
  self.rebuilding = false
}

///| Rebuilds the whole list from the last stored status.
fn ChangesView::rebuild(self : ChangesView, app : App) -> Unit {
  self.rebuilding = true
  clear_listbox(self.list)
  self.rows.clear()
  match self.last_status {
    None => {
      self.rebuilding = false
      return
    }
    Some(status) => ()
  }
  let status = match self.last_status {
    Some(status) => status
    None => {
      self.rebuilding = false
      return
    }
  }
  let titles = ChangesView::group_titles()
  for group in 0..<4 {
    push_change_header(self.list, titles[group], self.collapsed[group])
    self.rows.push({ group: Some(group), selection: None })
    if self.collapsed[group] {
      continue
    }
    let entries : Array[@mstatus.StatusEntry] = match group {
      0 => status.staged_entries()
      1 => status.unstaged_entries()
      2 => status.unmerged_entries()
      _ => status.untracked_entries()
    }
    for entry in entries {
      let (selection, letter, buttons) : (Selection, String, Array[(String, Int)]) = match group {
        0 => (
          StagedSel(entry.path),
          match entry.staged_change() {
            Some(kind) => change_letter(kind)
            None => " "
          },
          [("Unstage", 1)],
        )
        1 => (
          UnstagedSel(entry.path),
          match entry.unstaged_change() {
            Some(kind) => change_letter(kind)
            None => " "
          },
          [("Stage", 0), ("Discard", 2)],
        )
        2 => (ConflictedSel(entry.path), "U", [])
        _ => (UntrackedSel(entry.path), "?", [("Stage", 0)])
      }
      push_change_entry(self.list, app, entry, selection, letter, buttons)
      self.rows.push({ group: None, selection: Some(selection) })
    }
  }
  // Restore the selection on the matching row, if any.
  match self.last_selection {
    Some(selection) => {
      for index, row in self.rows {
        if row.selection is Some(sel) && sel == selection {
          match @ffi.listbox_row_at_index(self.list, index) {
            Some(list_row) => @ffi.listbox_select_row(self.list, list_row)
            None => ()
          }
          break
        }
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
}

///| Appends a collapsible section header row.
fn push_change_header(list : @ffi.Obj, title : String, collapsed : Bool) -> Unit {
  let row = @ffi.listbox_row_new()
  @ffi.listbox_row_set_activatable(row, true)
  @ffi.listbox_row_set_selectable(row, false)
  let box = @ffi.box_new(horizontal, 6)
  @ffi.widget_set_margin(box, 12, 4, 6, 0)
  let arrow = @ffi.label_new(if collapsed { "\u{25b6}" } else { "\u{25bc}" })
  @ffi.widget_add_css_class(arrow, "dim-label")
  @ffi.box_append(box, arrow)
  let label = @ffi.label_new(title)
  @ffi.widget_add_css_class(label, "heading")
  @ffi.label_set_xalign(label, 0.0)
  @ffi.box_append(box, label)
  @ffi.listbox_row_set_child(row, box)
  @ffi.listbox_append(list, row)
}

///| Appends a file row with its action buttons.
fn push_change_entry(
  list : @ffi.Obj,
  app : App,
  entry : @mstatus.StatusEntry,
  selection : Selection,
  letter : String,
  buttons : Array[(String, Int)],
) -> Unit {
  ignore(selection)
  let list_row = @ffi.listbox_row_new()
  @ffi.listbox_row_set_activatable(list_row, true)
  let box = @ffi.box_new(horizontal, 6)
  @ffi.widget_set_margin(box, 4, 4, 6, 6)
  let letter_label = @ffi.label_new(letter)
  @ffi.widget_add_css_class(letter_label, "dim-label")
  @ffi.label_set_xalign(letter_label, 0.5)
  @ffi.box_append(box, letter_label)
  let name = @ffi.label_new(display_name(entry.path, entry.orig_path))
  @ffi.label_set_xalign(name, 0.0)
  @ffi.widget_set_hexpand(name, true)
  @ffi.label_set_ellipsize(name, ellipsize_middle)
  @ffi.box_append(box, name)
  for pair in buttons {
    let (label, op) = pair
    let button = @ffi.button_new_label(label)
    @ffi.widget_add_css_class(button, "flat")
    @ffi.widget_set_valign(button, align_center)
    @ffi.widget_set_tooltip(button, change_op_tooltip(op, entry.path))
    let path = entry.path
    ignore(
      @ffi.connect_signal(button, "clicked", fn(_) {
        match op {
          0 => app.stage_file(path)
          1 => app.unstage_file(path)
          _ => app.confirm_discard_file(path)
        }
      }),
    )
    @ffi.box_append(box, button)
  }
  @ffi.listbox_row_set_child(list_row, box)
  let copy_path = entry.path
  let absolute_path = entry.path
  let editor_path = entry.path
  context_menu_row(
    list_row,
    [
      ("Open in Editor", fn() { app.open_editor(editor_path) }),
      ("Copy path", fn() { app.do_copy(@clipboard.Path(copy_path)) }),
      (
        "Copy absolute path",
        fn() { app.do_copy(@clipboard.AbsolutePath(absolute_path)) },
      ),
    ],
  )
  @ffi.listbox_append(list, list_row)
}

fn change_op_tooltip(op : Int, path : String) -> String {
  let name = display_name(path, None)
  match op {
    0 => "Stage all changes of \{name}"
    1 => "Unstage all changes of \{name}"
    _ => "Discard the working tree changes of \{name}"
  }
}