// Search in the current view: the Ctrl+F search bar.

struct TargetState {
  target : SearchTarget
  match_tag : @ffi.Obj
  active_tag : @ffi.Obj
}

struct MatchLoc {
  target : Int
  start : Int
  end : Int
}

struct SearchBar {
  root : @ffi.Obj
  entry : @ffi.Obj
  counter : @ffi.Obj
  regex_toggle : @ffi.Obj
  scrolled : @ffi.Obj
  mut targets : Array[TargetState]
  mut matches : Array[MatchLoc]
  mut active : Int
  mut query : String
  mut regex : Bool
  on_focus : (Bool) -> Unit
  on_query : (String) -> Unit
}

///| Creates the search bar for the content of `scrolled` (initially hidden).
fn SearchBar::SearchBar(
  scrolled : @ffi.Obj,
  on_focus : (Bool) -> Unit,
  on_query : (String) -> Unit,
) -> SearchBar {
  let root = @ffi.box_new(horizontal, 6)
  @ffi.widget_set_margin(root, 6, 6, 8, 8)
  @ffi.widget_set_visible(root, false)
  let entry = @ffi.search_entry_new()
  @ffi.widget_set_hexpand(entry, true)
  @ffi.entry_set_placeholder(entry, "Search in current view\u{2026}")
  @ffi.box_append(root, entry)
  let regex_toggle = @ffi.toggle_button_new_label(".*")
  @ffi.widget_set_tooltip(regex_toggle, "Regular expression")
  @ffi.box_append(root, regex_toggle)
  let counter = @ffi.label_new("")
  @ffi.widget_add_css_class(counter, "dim-label")
  @ffi.widget_add_css_class(counter, "monospace")
  @ffi.box_append(root, counter)
  let previous = @ffi.button_new_icon("go-up-symbolic")
  @ffi.widget_set_tooltip(previous, "Previous match (Shift+Enter)")
  @ffi.box_append(root, previous)
  let next = @ffi.button_new_icon("go-down-symbolic")
  @ffi.widget_set_tooltip(next, "Next match (Enter)")
  @ffi.box_append(root, next)
  let close_button = @ffi.button_new_icon("window-close-symbolic")
  @ffi.widget_set_tooltip(close_button, "Close the search bar (Esc)")
  @ffi.box_append(root, close_button)

  let bar : SearchBar = {
    root,
    entry,
    counter,
    regex_toggle,
    scrolled,
    targets: [],
    matches: [],
    active: 0,
    query: "",
    regex: false,
    on_focus,
    on_query,
  }
  ignore(
    @ffi.connect_signal(regex_toggle, "toggled", fn(_) {
      bar.regex = @ffi.toggle_button_get_active(regex_toggle)
      bar.refresh()
    }),
  )
  @ffi.on_signal_text(entry, "search-changed", fn(ev) {
    bar.query = ev.text
    bar.refresh()
  })
  @ffi.on_signal_text(entry, "activate", fn(_) { bar.next_match() })
  let key_controller = @ffi.event_controller_key_new()
  @ffi.on_key_pressed(key_controller, fn(keyval, state) {
    if (keyval == key_return || keyval == key_kp_enter) && (state & modifier_shift) != 0 {
      bar.previous_match()
      return true
    }
    if keyval == key_escape {
      bar.close()
      return true
    }
    false
  })
  @ffi.widget_add_controller(entry, key_controller)
  ignore(@ffi.connect_signal(next, "clicked", fn(_) { bar.next_match() }))
  ignore(@ffi.connect_signal(previous, "clicked", fn(_) { bar.previous_match() }))
  ignore(@ffi.connect_signal(close_button, "clicked", fn(_) { bar.close() }))
  bar
}

///| Shows the bar, focusing the query field.
fn SearchBar::open(self : SearchBar) -> Unit {
  @ffi.widget_set_visible(self.root, true)
  (self.on_focus)(true)
  @ffi.widget_grab_focus(self.entry)
  @ffi.entry_select_region(self.entry, 0, -1)
  self.refresh()
}

///| Hides the bar and clears the highlight.
fn SearchBar::close(self : SearchBar) -> Unit {
  self.clear_highlight()
  @ffi.widget_set_visible(self.root, false)
  (self.on_focus)(false)
}

///| True while the bar is visible.
fn SearchBar::is_open(self : SearchBar) -> Bool {
  @ffi.gget_bool(self.root, "visible")
}

///| Sets the searchable text of the current view and re-runs the query.
fn SearchBar::set_targets(self : SearchBar, targets : Array[SearchTarget]) -> Unit {
  self.clear_highlight()
  let states : Array[TargetState] = []
  for target in targets {
    let match_tag = new_rgba_tag(target.buffer, "background-rgba", search_match_bg)
    let active_tag = new_rgba_tag(target.buffer, "background-rgba", search_active_bg)
    @ffi.tag_set_int(active_tag, "underline", 1)
    states.push({ target, match_tag, active_tag })
  }
  self.targets = states
  self.refresh()
}

///| Moves to the next match (Enter), wrapping around.
fn SearchBar::next_match(self : SearchBar) -> Unit {
  let total = self.matches.length()
  if total == 0 {
    return
  }
  self.active = (self.active + 1) % total
  self.reapply()
  self.set_counter(total)
  self.reveal()
}

///| Moves to the previous match (Shift+Enter), wrapping around.
fn SearchBar::previous_match(self : SearchBar) -> Unit {
  let total = self.matches.length()
  if total == 0 {
    return
  }
  self.active = (self.active + total - 1) % total
  self.reapply()
  self.set_counter(total)
  self.reveal()
}

///| Runs the current query over every target and highlights the matches.
fn SearchBar::refresh(self : SearchBar) -> Unit {
  self.clear_highlight()
  let query = self.query
  let case_sensitive = @query.is_case_sensitive_text(query)
  if !query.is_empty() {
    (self.on_query)(query)
  }
  let matches : Array[MatchLoc] = []
  let mut error : String? = None
  if !query.is_empty() {
    for index, state in self.targets {
      let text = @ffi.buffer_get_text(state.target.buffer)
      let found = if self.regex {
        @matcher.find_matches_regex(text, query, case_sensitive)
      } else {
        Ok(@matcher.find_matches(text, query, case_sensitive))
      }
      match found {
        Ok(ranges) =>
          for range in ranges {
            let (start, end) = range
            matches.push({ target: index, start, end })
          }
        Err(message) => {
          error = Some(message)
          break
        }
      }
    }
  }
  self.active = 0
  let total = matches.length()
  self.matches = matches
  self.reapply()
  match error {
    Some(message) => {
      @ffi.label_set_text(self.counter, "invalid regex")
      @ffi.widget_set_tooltip(self.counter, message)
    }
    None => {
      @ffi.widget_set_tooltip(self.counter, "")
      self.set_counter(total)
    }
  }
  self.reveal()
}

///| Reapplies the highlight tags after the active match changed.
fn SearchBar::reapply(self : SearchBar) -> Unit {
  self.clear_highlight()
  for position, match_loc in self.matches {
    let state = self.targets[match_loc.target]
    let tag = if position == self.active {
      state.active_tag
    } else {
      state.match_tag
    }
    @ffi.buffer_apply_tag_chars(
      state.target.buffer,
      tag,
      match_loc.start,
      match_loc.end,
    )
  }
}

///| Removes every search highlight.
fn SearchBar::clear_highlight(self : SearchBar) -> Unit {
  for state in self.targets {
    @ffi.buffer_remove_tag(state.target.buffer, state.match_tag)
    @ffi.buffer_remove_tag(state.target.buffer, state.active_tag)
  }
}

///| Updates the "3 / 12" match counter.
fn SearchBar::set_counter(self : SearchBar, total : Int) -> Unit {
  if self.query.is_empty() {
    @ffi.label_set_text(self.counter, "")
    return
  }
  if total == 0 {
    @ffi.label_set_text(self.counter, "0 / 0")
    return
  }
  @ffi.label_set_text(self.counter, "\{self.active + 1} / \{total}")
}

///| Scrolls the active match into view.
fn SearchBar::reveal(self : SearchBar) -> Unit {
  if self.active < 0 || self.active >= self.matches.length() {
    return
  }
  let match_loc = self.matches[self.active]
  let target = self.targets[match_loc.target].target
  @ffi.reveal_char_offset(target.view, self.scrolled, target.buffer, match_loc.start)
}

///| Creates the temporary highlight tag for a landed search result.
fn flash_tag(buffer : @ffi.Obj) -> @ffi.Obj {
  new_rgba_tag(buffer, "background-rgba", search_active_bg)
}