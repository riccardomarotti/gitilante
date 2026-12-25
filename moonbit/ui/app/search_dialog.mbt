// Global search UI: the Ctrl+Shift+F dialog.

struct SearchDialog {
  dialog : @ffi.Obj
  content : @ffi.Obj
  entry : @ffi.Obj
  status : @ffi.Obj
  list : @ffi.Obj
  filter_box : @ffi.Obj
  query : @query.SearchQuery
  rows : Array[@result.SearchResult?]
  mut debounce : Int
  regex_toggle : @ffi.Obj
  case_button : @ffi.Obj
  scope_buttons : Array[@ffi.Obj]
  filter_buttons : Array[@ffi.Obj]
}

///| Creates the dialog (not shown until `present`).
fn SearchDialog::SearchDialog() -> SearchDialog {
  let dialog = @ffi.dialog_new()
  @ffi.dialog_set_title(dialog, "Search repository")
  @ffi.dialog_set_size(dialog, 640, 480)
  let content = @ffi.box_new(vertical, 8)
  set_margins(content, 12)
  let entry = @ffi.search_entry_new()
  @ffi.entry_set_placeholder(entry, "Search repository\u{2026}")
  @ffi.box_append(content, entry)

  let options = @ffi.box_new(horizontal, 6)
  let regex_toggle = @ffi.toggle_button_new_label(".*")
  @ffi.widget_set_tooltip(regex_toggle, "Regular expression")
  @ffi.box_append(options, regex_toggle)
  let case_button = @ffi.button_new_label("Aa")
  @ffi.widget_set_tooltip(case_button, "Smart case \u{2014} click to change")
  @ffi.box_append(options, case_button)
  @ffi.box_append(content, options)

  let scopes = @ffi.box_new(horizontal, 0)
  @ffi.widget_add_css_class(scopes, "linked")
  let scope_all = @ffi.toggle_button_new_label("All")
  let scope_changes = @ffi.toggle_button_new_label("Changes")
  let scope_files = @ffi.toggle_button_new_label("Files")
  let scope_contents = @ffi.toggle_button_new_label("Contents")
  let scope_history = @ffi.toggle_button_new_label("History")
  let scope_history_changes = @ffi.toggle_button_new_label("History Changes")
  @ffi.toggle_button_set_group(scope_changes, scope_all)
  @ffi.toggle_button_set_group(scope_files, scope_all)
  @ffi.toggle_button_set_group(scope_contents, scope_all)
  @ffi.toggle_button_set_group(scope_history, scope_all)
  @ffi.toggle_button_set_group(scope_history_changes, scope_all)
  @ffi.toggle_button_set_active(scope_all, true)
  let scope_buttons = [
    scope_all,
    scope_changes,
    scope_files,
    scope_contents,
    scope_history,
    scope_history_changes,
  ]
  for button in scope_buttons {
    @ffi.box_append(scopes, button)
  }
  @ffi.box_append(content, scopes)

  let filter_box = @ffi.box_new(horizontal, 0)
  @ffi.widget_add_css_class(filter_box, "linked")
  let filter_both = @ffi.toggle_button_new_label("Added + Removed")
  let filter_added = @ffi.toggle_button_new_label("Added only")
  let filter_removed = @ffi.toggle_button_new_label("Removed only")
  @ffi.toggle_button_set_group(filter_added, filter_both)
  @ffi.toggle_button_set_group(filter_removed, filter_both)
  @ffi.toggle_button_set_active(filter_both, true)
  let filter_buttons = [filter_both, filter_added, filter_removed]
  for button in filter_buttons {
    @ffi.box_append(filter_box, button)
  }
  @ffi.box_append(content, filter_box)

  let list = @ffi.listbox_new()
  @ffi.listbox_set_selection_mode(list, selection_single)
  @ffi.listbox_set_activate_on_single_click(list, false)
  @ffi.widget_add_css_class(list, "navigation-sidebar")
  let scroll = @ffi.scrolled_window_new()
  @ffi.scrolled_window_set_policy(scroll, policy_never, policy_automatic)
  @ffi.widget_set_vexpand(scroll, true)
  @ffi.scrolled_window_set_child(scroll, list)
  @ffi.box_append(content, scroll)

  let status = @ffi.label_new("")
  @ffi.widget_add_css_class(status, "dim-label")
  @ffi.widget_add_css_class(status, "caption")
  @ffi.label_set_xalign(status, 0.0)
  @ffi.box_append(content, status)

  @ffi.dialog_set_child(dialog, content)
  let dialog_state : SearchDialog = {
    dialog,
    content,
    entry,
    status,
    list,
    filter_box,
    query: @query.SearchQuery::SearchQuery(),
    rows: [],
    debounce: 0,
    regex_toggle,
    case_button,
    scope_buttons,
    filter_buttons,
  }
  dialog_state.update_filter_visibility()
  dialog_state
}

///| Connects the dialog's signal handlers.
fn SearchDialog::wire(self : SearchDialog, app : App) -> Unit {
  @ffi.on_signal_text(self.entry, "search-changed", fn(ev) {
    self.query.text = ev.text
    self.search_changed(app, true)
  })
  @ffi.on_signal_text(self.entry, "activate", fn(_) { self.activate_selected(app) })
  @ffi.on_signal(self.entry, "stop-search", fn(_) { self.close() })
  ignore(
    @ffi.connect_signal(self.regex_toggle, "toggled", fn(_) {
      self.query.regex = @ffi.toggle_button_get_active(self.regex_toggle)
      self.search_changed(app, false)
    }),
  )
  ignore(
    @ffi.connect_signal(self.case_button, "clicked", fn(_) {
      let mode = match self.query.case_mode {
        @query.Smart => @query.Sensitive
        @query.Sensitive => @query.Insensitive
        @query.Insensitive => @query.Smart
      }
      self.query.case_mode = mode
      @ffi.widget_set_tooltip(
        self.case_button,
        match mode {
          @query.Smart => "Smart case \u{2014} click to change"
          @query.Sensitive => "Match case \u{2014} click to change"
          @query.Insensitive => "Ignore case \u{2014} click to change"
        },
      )
      self.search_changed(app, false)
    }),
  )
  // Scope buttons: All, Changes, Files, Contents, History, History Changes.
  let scopes : Array[@query.SearchScope] = [
    @query.All,
    @query.Changes,
    @query.Files,
    @query.Contents,
    @query.History,
    @query.HistoryChanges,
  ]
  for index, scope in scopes {
    let button = self.scope_buttons[index]
    ignore(
      @ffi.connect_signal(button, "toggled", fn(_) {
        if @ffi.toggle_button_get_active(button) {
          self.query.scope = scope
          self.update_filter_visibility()
          self.search_changed(app, false)
        }
      }),
    )
  }
  let filters : Array[@query.ChangeFilter] = [@query.AddedAndRemoved, @query.AddedOnly, @query.RemovedOnly]
  for index, filter in filters {
    let button = self.filter_buttons[index]
    ignore(
      @ffi.connect_signal(button, "toggled", fn(_) {
        if @ffi.toggle_button_get_active(button) {
          self.query.change_filter = filter
          self.search_changed(app, false)
        }
      }),
    )
  }
  let key_controller = @ffi.event_controller_key_new()
  @ffi.on_key_pressed(key_controller, fn(keyval, _state) {
    if keyval == key_down {
      self.move_selection(app, 1)
      return true
    }
    if keyval == key_up {
      self.move_selection(app, -1)
      return true
    }
    if keyval == key_return || keyval == key_kp_enter {
      self.activate_selected(app)
      return true
    }
    if keyval == key_escape {
      self.close()
      return true
    }
    false
  })
  @ffi.widget_add_controller(self.content, key_controller)
  @ffi.on_listbox_row_activated(self.list, fn(index) { self.activate_row(app, index) })
  @ffi.on_signal(self.dialog, "closed", fn(_) {
    self.cancel_search(app)
    app.suspend_hunk_shortcuts(false)
  })
}

fn SearchDialog::update_filter_visibility(self : SearchDialog) -> Unit {
  @ffi.widget_set_visible(self.filter_box, self.query.scope is @query.Changes)
}

///| Invalidates workers and debounce immediately, then clears stale rows.
fn SearchDialog::cancel_search(self : SearchDialog, app : App) -> Unit {
  self.debounce += 1
  app.invalidate_search()
  self.clear_results()
}

fn SearchDialog::clear_results(self : SearchDialog) -> Unit {
  clear_listbox(self.list)
  self.rows.clear()
  @ffi.label_set_text(self.status, "")
}

///| Starts a new intent now; only worker execution is debounced.
fn SearchDialog::search_changed(self : SearchDialog, app : App, debounce : Bool) -> Unit {
  self.cancel_search(app)
  if self.query.is_empty() {
    return
  }
  @ffi.label_set_text(self.status, "Searching\u{2026}")
  if !debounce {
    self.run_search(app)
    return
  }
  let token = self.debounce
  @ffi.timeout_once(200, fn() {
    if self.debounce == token {
      self.run_search(app)
    }
  })
}

fn SearchDialog::run_search(self : SearchDialog, app : App) -> Unit {
  if self.query.is_empty() {
    self.clear_results()
    return
  }
  @ffi.label_set_text(self.status, "Searching\u{2026}")
  app.run_search(self.query)
}

///| Moves the selection to the next/previous result row.
fn SearchDialog::move_selection(self : SearchDialog, app : App, delta : Int) -> Unit {
  ignore(app)
  let count = self.rows.length()
  if count == 0 {
    return
  }
  let mut current = -1
  match @ffi.listbox_get_selected_row(self.list) {
    Some(row) => current = @ffi.listbox_row_get_index(row)
    None => ()
  }
  let mut index = current
  for _ in 0..<count {
    index = ((index + delta) % count + count) % count
    if self.rows[index] is Some(_) {
      match @ffi.listbox_row_at_index(self.list, index) {
        Some(row) => @ffi.listbox_select_row(self.list, row)
        None => ()
      }
      return
    }
  }
}

///| Activates the selected result, or the first one when nothing is selected.
fn SearchDialog::activate_selected(self : SearchDialog, app : App) -> Unit {
  match @ffi.listbox_get_selected_row(self.list) {
    Some(row) => {
      self.activate_row(app, @ffi.listbox_row_get_index(row))
      return
    }
    None => ()
  }
  for index, row in self.rows {
    if row is Some(_) {
      self.activate_row(app, index)
      return
    }
  }
}

fn SearchDialog::activate_row(self : SearchDialog, app : App, index : Int) -> Unit {
  if index < 0 || index >= self.rows.length() {
    return
  }
  match self.rows[index] {
    Some(result) => app.activate_search_result(result, self.query)
    None => ()
  }
}

///| Shows the dialog over `parent`.
fn SearchDialog::present(self : SearchDialog, app : App, parent : @ffi.Obj) -> Unit {
  app.suspend_hunk_shortcuts(true)
  self.cancel_search(app)
  @ffi.dialog_present(self.dialog, parent)
  self.run_search(app)
  @ffi.widget_grab_focus(self.entry)
  @ffi.entry_select_region(self.entry, 0, -1)
}

///| Closes the dialog.
fn SearchDialog::close(self : SearchDialog) -> Unit {
  @ffi.dialog_close(self.dialog)
}

///| True while the dialog is visible.
fn SearchDialog::is_open(self : SearchDialog) -> Bool {
  @ffi.gget_bool(self.dialog, "visible")
}

///| Reruns the query after fresh repository data arrives.
fn SearchDialog::rerun_if_open(self : SearchDialog, app : App) -> Unit {
  if self.is_open() {
    self.run_search(app)
  }
}

///| Replaces the result list (GITILANTE_SEARCH_SPEC.md sections 31-32).
fn SearchDialog::show_results(self : SearchDialog, results : Array[@result.SearchResult]) -> Unit {
  clear_listbox(self.list)
  self.rows.clear()
  let group_titles = ["FILES", "CHANGES", "CONTENTS", "HISTORY", "HISTORY CHANGES"]
  let results_list = results
  for group in 0..<5 {
    let items : Array[@result.SearchResult] = []
    for result in results_list {
      let belongs = match (group, result) {
        (0, File(_)) => true
        (1, Change(_)) => true
        (2, Content(_)) => true
        (3, Commit(_)) => true
        (4, HistoryChange(_)) => true
        _ => false
      }
      if belongs {
        items.push(result)
      }
    }
    if items.is_empty() {
      continue
    }
    @ffi.listbox_append(self.list, search_group_header(group_titles[group]))
    self.rows.push(None)
    for result in items {
      @ffi.listbox_append(self.list, search_result_row(result))
      self.rows.push(Some(result))
    }
  }
  @ffi.label_set_text(
    self.status,
    if results_list.is_empty() {
      "No results"
    } else {
      "\{results_list.length()} results"
    },
  )
}

///| Reports a provider error near the query field.
fn SearchDialog::show_error(self : SearchDialog, message : String) -> Unit {
  @ffi.label_set_text(self.status, message)
}

///| Clears the results and the status.
fn SearchDialog::reset(self : SearchDialog) -> Unit {
  self.clear_results()
}

///| A non-selectable group header row.
fn search_group_header(title : String) -> @ffi.Obj {
  let row = @ffi.listbox_row_new()
  @ffi.listbox_row_set_activatable(row, false)
  @ffi.listbox_row_set_selectable(row, false)
  let label = @ffi.label_new(title)
  @ffi.widget_add_css_class(label, "heading")
  @ffi.widget_add_css_class(label, "caption")
  @ffi.label_set_xalign(label, 0.0)
  @ffi.widget_set_margin(label, 8, 2, 0, 0)
  @ffi.listbox_row_set_child(row, label)
  row
}

///| A two-line result row with textual badges (section 76).
fn search_result_row(result : @result.SearchResult) -> @ffi.Obj {
  let row = @ffi.listbox_row_new()
  @ffi.listbox_row_set_activatable(row, true)
  let box = @ffi.box_new(vertical, 2)
  @ffi.widget_set_margin(box, 4, 4, 0, 0)
  let title = @ffi.box_new(horizontal, 6)
  let badges : Array[String] = []
  let head : String = match result {
    Change(change) => {
      badges.push(
        match change.kind {
          @mdiff.Addition => "+ added"
          @mdiff.Deletion => "\u{2212} removed"
          _ => ""
        },
      )
      badges.push(
        match change.side {
          @mdiff.Staged => "staged"
          _ => "unstaged"
        },
      )
      change.path
    }
    File(file) => "\{file.name}  \u{b7}  \{file.path}"
    Content(content) => "\{content.path}:\{content.line_number}"
    Commit(commit) => {
      if !commit.refs.is_empty() {
        badges.push("refs")
      }
      "\{short_oid_text(commit.oid)}  \u{b7}  \{commit.subject}"
    }
    HistoryChange(change) => "\{short_oid_text(change.oid)}  \u{b7}  \{change.subject}"
  }
  let detail : String = match result {
    Change(change) => marked_snippet(change.snippet, change.match_ranges)
    File(_) => ""
    Content(content) => marked_snippet(content.snippet, content.match_ranges)
    Commit(commit) => markup_escape(commit.author)
    HistoryChange(change) => markup_escape(change.author)
  }
  let head_label = @ffi.label_new(head)
  @ffi.label_set_xalign(head_label, 0.0)
  @ffi.label_set_ellipsize(head_label, ellipsize_end)
  @ffi.widget_set_hexpand(head_label, true)
  @ffi.box_append(title, head_label)
  for badge in badges {
    if badge.is_empty() {
      continue
    }
    let badge_label = @ffi.label_new(badge)
    @ffi.widget_add_css_class(badge_label, "ref-badge")
    @ffi.widget_add_css_class(badge_label, "caption")
    @ffi.box_append(title, badge_label)
  }
  @ffi.box_append(box, title)
  if !detail.is_empty() {
    let detail_label = @ffi.label_new("")
    @ffi.label_set_markup(detail_label, detail)
    @ffi.label_set_xalign(detail_label, 0.0)
    @ffi.label_set_ellipsize(detail_label, ellipsize_end)
    @ffi.widget_add_css_class(detail_label, "monospace")
    @ffi.widget_add_css_class(detail_label, "dim-label")
    @ffi.box_append(box, detail_label)
  }
  @ffi.listbox_row_set_child(row, box)
  row
}

///| Wraps the matched character ranges in a highlight span, escaping text.
fn marked_snippet(snippet : String, ranges : Array[@result.MatchRange]) -> String {
  let trimmed = trim_end_newlines(snippet)
  let all_chars = trimmed.iter().to_array()
  let count = if all_chars.length() > 160 { 160 } else { all_chars.length() }
  let inside = fn(index : Int) -> Bool {
    for range in ranges {
      if index >= range.start && index < range.end {
        return true
      }
    }
    false
  }
  let out = StringBuilder()
  let mut index = 0
  while index < count {
    let highlight = inside(index)
    let start = index
    while index < count && inside(index) == highlight {
      index += 1
    }
    let fragment = StringBuilder()
    for pos in start..<index {
      fragment.write_char(all_chars[pos])
    }
    let escaped = markup_escape(fragment.to_string())
    if highlight {
      out.write_string("<span background=\"#fce94f\" background_alpha=\"45%\">")
      out.write_string(escaped)
      out.write_string("</span>")
    } else {
      out.write_string(escaped)
    }
  }
  if all_chars.length() > 160 {
    out.write_char('\u{2026}')
  }
  out.to_string()
}

fn trim_end_newlines(text : String) -> String {
  let mut end = text.length()
  while end > 0 {
    let ch = text[end - 1]
    if ch == '\n' || ch == '\r' {
      end -= 1
    } else {
      break
    }
  }
  text[:end].to_string()
}

fn short_oid_text(oid : String) -> String {
  let end = if oid.length() < 7 { oid.length() } else { 7 }
  oid[:end].to_string()
}