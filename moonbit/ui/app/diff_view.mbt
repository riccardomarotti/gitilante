// Diff renderer: file header, hunk blocks with actions, folding, splitting,
// selected-line actions, syntax-highlighted bodies.

struct DiffCallbacks {
  copy : (@clipboard.CopyAction) -> Unit
  open_editor : (String) -> Unit
  stage_hunk : (@mdiff.FileDiff, @mdiff.Hunk) -> Unit
  unstage_hunk : (@mdiff.FileDiff, @mdiff.Hunk) -> Unit
  discard_hunk : (@mdiff.FileDiff, @mdiff.Hunk) -> Unit
  revert_hunk : (@mdiff.FileDiff, @mdiff.Hunk) -> Unit
  stage_lines : (@mdiff.FileDiff, @mdiff.Hunk, Array[Int]) -> Unit
  unstage_lines : (@mdiff.FileDiff, @mdiff.Hunk, Array[Int]) -> Unit
  discard_lines : (@mdiff.FileDiff, @mdiff.Hunk, Array[Int]) -> Unit
  focus_hunk : (HunkTarget) -> Unit
  stage_file : (String) -> Unit
  unstage_file : (String) -> Unit
  discard_file : (String) -> Unit
  file_history : (@mdiff.FileDiff) -> Unit
  preview_history : (String) -> Unit
  toggle_file : (@folding.FileFoldKey) -> Unit
  toggle_hunk : (@folding.HunkFoldKey) -> Unit
  toggle_split : (@folding.HunkFoldKey) -> Unit
}

///| A plain rendered widget without searchable text.
fn plain_rendered(widget : @ffi.Obj) -> RenderedDiff {
  { widget, targets: [] }
}

///| Renders the placeholder shown for an untracked file.
fn render_untracked(path : String, callbacks : DiffCallbacks) -> RenderedDiff {
  let root = @ffi.box_new(vertical, 12)
  set_margins(root, 12)
  let header = @ffi.box_new(horizontal, 8)
  let name = @ffi.label_new(display_name(path, None))
  @ffi.widget_add_css_class(name, "heading")
  @ffi.label_set_xalign(name, 0.0)
  @ffi.label_set_ellipsize(name, ellipsize_middle)
  @ffi.widget_set_hexpand(name, true)
  @ffi.box_append(header, name)
  let stage_path = path
  @ffi.box_append(
    header,
    file_button("Stage file", fn() { (callbacks.stage_file)(stage_path) }),
  )
  let editor_path = path
  context_menu(
    header,
    [("Open in Editor", fn() { (callbacks.open_editor)(editor_path) })],
  )
  @ffi.box_append(root, header)
  @ffi.box_append(root, placeholder("Untracked file: stage it to work on its changes"))
  plain_rendered(root)
}

///| Renders the read-only file preview for the search results.
fn render_preview_file(
  path : String,
  content : String,
  dark : Bool,
  tracked : Bool,
  callbacks : DiffCallbacks,
) -> RenderedDiff {
  let max_preview_lines : Int = 5000
  let root = @ffi.box_new(vertical, 12)
  set_margins(root, 12)
  let header = @ffi.box_new(horizontal, 8)
  let name = @ffi.label_new(display_name(path, None))
  @ffi.widget_add_css_class(name, "heading")
  @ffi.label_set_xalign(name, 0.0)
  @ffi.label_set_ellipsize(name, ellipsize_middle)
  @ffi.widget_set_hexpand(name, true)
  @ffi.box_append(header, name)
  let hint = @ffi.label_new("working tree \u{b7} read-only")
  @ffi.widget_add_css_class(hint, "dim-label")
  @ffi.widget_add_css_class(hint, "caption")
  @ffi.box_append(header, hint)
  let editor_path = path
  let copy_path = path
  let copy_abs = path
  let items : Array[(String, () -> Unit)] = [
    ("Open in Editor", fn() { (callbacks.open_editor)(editor_path) }),
    ("Copy path", fn() { (callbacks.copy)(@clipboard.Path(copy_path)) }),
    ("Copy absolute path", fn() { (callbacks.copy)(@clipboard.AbsolutePath(copy_abs)) }),
  ]
  context_menu(header, items)
  if tracked {
    let history_path = path
    let button = file_button("History", fn() { (callbacks.preview_history)(history_path) })
    @ffi.widget_set_tooltip(button, "Show history of this file")
    @ffi.box_append(header, button)
  }
  @ffi.box_append(root, header)

  let all_lines = split_string_lines(content)
  let lines : Array[String] = []
  let truncated = all_lines.length() > max_preview_lines
  for index in 0..<all_lines.length() {
    if index >= max_preview_lines {
      break
    }
    lines.push(all_lines[index])
  }
  let buffer = new_source_buffer(path, dark)
  let text = StringBuilder()
  for line in lines {
    text.write_string(line)
    text.write_char('\n')
  }
  @ffi.buffer_set_text(buffer, text.to_string())
  let body = @ffi.source_view_new()
  @ffi.text_view_set_buffer(body, buffer)
  style_code_view(body)

  // Line numbers live in the gutter, never in the source text.
  let width = "\{lines.length()}".length()
  let gutter_text = StringBuilder()
  for number in 1..=lines.length() {
    gutter_text.write_string(pad_start(number.to_string(), width))
    gutter_text.write_string(" \u{2502}\n")
  }
  let gutter = @ffi.label_new(gutter_text.to_string())
  @ffi.widget_add_css_class(gutter, "monospace")
  @ffi.widget_add_css_class(gutter, "dim-label")
  @ffi.label_set_xalign(gutter, 1.0)
  @ffi.widget_set_margin(gutter, 4, 4, 8, 0)

  let frame = @ffi.box_new(horizontal, 0)
  @ffi.widget_add_css_class(frame, "frame")
  @ffi.box_append(frame, gutter)
  @ffi.box_append(frame, body)
  let copy_sel = buffer
  context_menu(
    frame,
    [
      ("Copy selected text", fn() {
        let selected = @ffi.buffer_get_selection_text(copy_sel)
        if !selected.is_empty() {
          (callbacks.copy)(@clipboard.Text(selected))
        }
      }),
    ],
  )
  @ffi.box_append(root, frame)
  if truncated {
    @ffi.box_append(
      root,
      placeholder("Preview truncated to the first \{max_preview_lines} lines"),
    )
  }
  let target : SearchTarget = {
    buffer,
    view: body,
    hunk: None,
    origin_hunk: None,
    source_start: 0,
    source_end: 0,
  }
  { widget: root, targets: [target] }
}

///| Pads a string on the left with spaces to `width`.
fn pad_start(text : String, width : Int) -> String {
  let length = text.length()
  if length >= width {
    return text
  }
  let out = StringBuilder()
  for _ in 0..<(width - length) {
    out.write_char(' ')
  }
  out.write_string(text)
  out.to_string()
}

///| Renders the diff of `file` with the per-hunk and per-file actions.
fn render_diff_view(
  file : @mdiff.FileDiff,
  side : @mdiff.DiffSide,
  dark : Bool,
  folds : @folding.DiffFoldState,
  split_keys : @hashset.HashSet[@folding.HunkFoldKey],
  focus : @folding.FoldFocus?,
  callbacks : DiffCallbacks,
) -> RenderedDiff {
  let root = @ffi.box_new(vertical, 12)
  set_margins(root, 12)
  let file_key = @folding.FileFoldKey::from_file(file)
  let collapsed = folds.is_file_collapsed(file_key)
  @ffi.box_append(root, file_header(file, side, collapsed, file_key, focus, callbacks))
  let targets : Array[SearchTarget] = []
  if collapsed {
    return { widget: root, targets }
  }
  let language_path = match file.new_path {
    Some(path) => path
    None =>
      match file.old_path {
        Some(path) => path
        None => ""
      }
  }
  if file.binary {
    @ffi.box_append(root, placeholder("Binary file changed"))
  } else if file.hunks.length() == 0 {
    if file.metadata.length() == 0 {
      @ffi.box_append(root, placeholder("No textual changes"))
    } else {
      @ffi.box_append(root, metadata_view(file))
    }
  } else {
    for hunk in file.hunks {
      let origin_key = @folding.HunkFoldKey::from_hunk(file, hunk)
      let parts = if split_keys.contains(origin_key) {
        @hunk_split.split(file, hunk)
      } else {
        None
      }
      match parts {
        Some(parts) => {
          for part in parts {
            let (widget, target) = hunk_view(
              file,
              part.hunk,
              origin_key,
              part.source_start,
              part.source_end,
              Some((part.index, part.total)),
              true,
              side,
              language_path,
              dark,
              folds,
              focus,
              callbacks,
            )
            @ffi.box_append(root, widget)
            match target {
              Some(target) => targets.push(target)
              None => ()
            }
          }
        }
        None => {
          let (widget, target) = hunk_view(
            file,
            hunk,
            origin_key,
            0,
            hunk.lines.length(),
            None,
            false,
            side,
            language_path,
            dark,
            folds,
            focus,
            callbacks,
          )
          @ffi.box_append(root, widget)
          match target {
            Some(target) => targets.push(target)
            None => ()
          }
        }
      }
    }
  }
  { widget: root, targets }
}

///| Header row of a file: name and whole-file actions.
fn file_header(
  file : @mdiff.FileDiff,
  side : @mdiff.DiffSide,
  collapsed : Bool,
  key : @folding.FileFoldKey,
  focus : @folding.FoldFocus?,
  callbacks : DiffCallbacks,
) -> @ffi.Obj {
  let header = @ffi.box_new(horizontal, 8)
  let toggle = disclosure_button(collapsed, "file", fn() { (callbacks.toggle_file)(key) })
  @ffi.box_append(header, toggle)
  match focus {
    Some(File(focused)) =>
      if focused == key {
        @ffi.widget_grab_focus(toggle)
      }
    _ => ()
  }
  let path = match file.path() {
    Some(path) => path
    None => ""
  }
  let orig = if file.status is Renamed {
    file.old_path
  } else {
    None
  }
  let name = @ffi.label_new(display_name(path, orig))
  @ffi.widget_add_css_class(name, "heading")
  @ffi.label_set_xalign(name, 0.0)
  @ffi.label_set_ellipsize(name, ellipsize_middle)
  @ffi.widget_set_hexpand(name, true)
  attach_toggle_gesture(name, fn() { (callbacks.toggle_file)(key) })
  @ffi.box_append(header, name)
  let stats = file.stats()
  @ffi.box_append(header, stats_label(stats.additions, stats.deletions))
  if side is Staged || side is Unstaged {
    let history_file = file
    let history = file_button("History", fn() { (callbacks.file_history)(history_file) })
    @ffi.widget_set_tooltip(history, "Show history of this file")
    @ffi.box_append(header, history)
  }
  if !(side is Conflicted) {
    let items : Array[(String, () -> Unit)] = []
    if side is Staged || side is Unstaged {
      let editor_path = path
      items.push(("Open in Editor", fn() { (callbacks.open_editor)(editor_path) }))
    }
    let copy_path = path
    let copy_abs = path
    let copy_file = file
    items.push(("Copy path", fn() { (callbacks.copy)(@clipboard.Path(copy_path)) }))
    items.push(
      ("Copy absolute path", fn() { (callbacks.copy)(@clipboard.AbsolutePath(copy_abs)) }),
    )
    items.push(("Copy diff", fn() { (callbacks.copy)(@clipboard.FileDiff(copy_file)) }))
    context_menu(header, items)
  }
  match side {
    Staged => {
      let target = path
      @ffi.box_append(
        header,
        file_button("Unstage file", fn() { (callbacks.unstage_file)(target) }),
      )
    }
    Unstaged => {
      let stage_path = path
      @ffi.box_append(
        header,
        file_button("Stage file", fn() { (callbacks.stage_file)(stage_path) }),
      )
      let discard_path = path
      @ffi.box_append(
        header,
        file_button("Discard file", fn() { (callbacks.discard_file)(discard_path) }),
      )
    }
    History | Conflicted => ()
  }
  header
}

///| One hunk block: header with actions, then the hunk body.
fn hunk_view(
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  origin_key : @folding.HunkFoldKey,
  source_start : Int,
  source_end : Int,
  split_label : (Int, Int)?,
  is_split : Bool,
  side : @mdiff.DiffSide,
  language_path : String,
  dark : Bool,
  folds : @folding.DiffFoldState,
  focus : @folding.FoldFocus?,
  callbacks : DiffCallbacks,
) -> (@ffi.Obj, SearchTarget?) {
  let block = @ffi.box_new(vertical, 4)
  let target : HunkTarget = { file, hunk, side }
  let header = @ffi.box_new(horizontal, 8)
  let key = @folding.HunkFoldKey::from_hunk(file, hunk)
  let collapsed = folds.is_hunk_collapsed(key)
  let toggle = disclosure_button(collapsed, "hunk", fn() { (callbacks.toggle_hunk)(key) })
  @ffi.box_append(header, toggle)
  match focus {
    Some(Hunk(focused)) =>
      if focused == key {
        @ffi.widget_grab_focus(toggle)
      }
    _ => ()
  }
  let header_label = @ffi.label_new(hunk.header_text())
  @ffi.widget_add_css_class(header_label, "monospace")
  @ffi.widget_add_css_class(header_label, "heading")
  @ffi.label_set_xalign(header_label, 0.0)
  @ffi.label_set_ellipsize(header_label, ellipsize_end)
  @ffi.widget_set_hexpand(header_label, true)
  @ffi.label_set_selectable(header_label, true)
  attach_toggle_gesture(header_label, fn() { (callbacks.toggle_hunk)(key) })
  track_focus(header_label, target, callbacks)
  @ffi.box_append(header, header_label)
  let stats = hunk.stats()
  @ffi.box_append(header, stats_label(stats.additions, stats.deletions))
  match split_label {
    Some((index, total)) => {
      let label = @ffi.label_new("split \{index}/\{total}")
      @ffi.widget_add_css_class(label, "dim-label")
      @ffi.widget_add_css_class(label, "caption")
      @ffi.box_append(header, label)
    }
    None => ()
  }
  match side {
    Staged => {
      let file_copy = file
      let hunk_copy = hunk
      @ffi.box_append(
        header,
        push_hunk_button(
          "Unstage",
          "Unstage this hunk (U)",
          target,
          callbacks,
          fn() { (callbacks.unstage_hunk)(file_copy, hunk_copy) },
        ),
      )
    }
    Unstaged => {
      let file_copy = file
      let hunk_copy = hunk
      @ffi.box_append(
        header,
        push_hunk_button(
          "Stage",
          "Stage this hunk (S)",
          target,
          callbacks,
          fn() { (callbacks.stage_hunk)(file_copy, hunk_copy) },
        ),
      )
      let file_copy = file
      let hunk_copy = hunk
      @ffi.box_append(
        header,
        push_hunk_button(
          "Discard",
          "Discard this hunk (D)",
          target,
          callbacks,
          fn() { (callbacks.discard_hunk)(file_copy, hunk_copy) },
        ),
      )
    }
    History => {
      let file_copy = file
      let hunk_copy = hunk
      @ffi.box_append(
        header,
        push_hunk_button(
          "Revert hunk",
          "Revert this hunk (R)",
          target,
          callbacks,
          fn() { (callbacks.revert_hunk)(file_copy, hunk_copy) },
        ),
      )
    }
    Conflicted => ()
  }
  if !(side is Conflicted) {
    context_menu(header, hunk_context_actions(file, hunk, origin_key, is_split, callbacks))
  }
  @ffi.box_append(block, header)
  if collapsed {
    return (block, None)
  }
  let (body, buffer, view) = hunk_body(hunk, language_path, dark)
  let search_target : SearchTarget = {
    buffer,
    view,
    hunk: Some(key),
    origin_hunk: Some(origin_key),
    source_start,
    source_end,
  }
  track_focus(body, target, callbacks)
  if !(side is Conflicted) {
    let items : Array[(String, () -> Unit)] = [
      ("Copy selected text", fn() {
        let selected = @ffi.buffer_get_selection_text(buffer)
        if !selected.is_empty() {
          (callbacks.copy)(@clipboard.Text(selected))
        }
      }),
    ]
    for item in hunk_context_actions(file, hunk, origin_key, is_split, callbacks) {
      items.push(item)
    }
    context_menu(body, items)
  }
  if (side is Staged || side is Unstaged) && @patch.supports_selected_lines(file, hunk) {
    @ffi.box_append(
      block,
      selected_line_actions(file, hunk, side, buffer, callbacks),
    )
  }
  @ffi.box_append(block, body)
  (block, Some(search_target))
}

///| Context menu entries of a hunk (split/unsplit and copy hunk diff).
fn hunk_context_actions(
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  origin_key : @folding.HunkFoldKey,
  is_split : Bool,
  callbacks : DiffCallbacks,
) -> Array[(String, () -> Unit)] {
  let actions : Array[(String, () -> Unit)] = []
  if is_split {
    actions.push(("Unsplit hunk", fn() { (callbacks.toggle_split)(origin_key) }))
  } else if @hunk_split.can_split(file, hunk) {
    actions.push(("Split hunk", fn() { (callbacks.toggle_split)(origin_key) }))
  }
  let file_copy = file
  let hunk_copy = hunk
  actions.push(
    ("Copy hunk diff", fn() { (callbacks.copy)(@clipboard.HunkDiff(file_copy, hunk_copy)) }),
  )
  actions
}

///| Reports `target` to the caller when `widget` gains keyboard focus.
fn track_focus(widget : @ffi.Obj, target : HunkTarget, callbacks : DiffCallbacks) -> Unit {
  @ffi.on_focus_events(widget, fn() { (callbacks.focus_hunk)(target) }, fn() { () })
}

///| Appends an action button that reports its hunk when focused or clicked.
fn push_hunk_button(
  label : String,
  tooltip : String,
  target : HunkTarget,
  callbacks : DiffCallbacks,
  on_click : () -> Unit,
) -> @ffi.Obj {
  let button = file_button(label, on_click)
  @ffi.widget_set_tooltip(button, tooltip)
  track_focus(button, target, callbacks)
  button
}

///| Maps a half-open text selection to changed hunk-line indexes.
fn selected_line_range(
  hunk : @mdiff.Hunk,
  first : Int,
  end_line : Int,
  end_column : Int,
) -> Array[Int] {
  let last = end_line + (if end_column > 0 { 1 } else { 0 })
  let limit = if last < hunk.lines.length() { last } else { hunk.lines.length() }
  let indexes : Array[Int] = []
  for index in first..<limit {
    let kind = hunk.lines[index].kind
    if kind is Addition || kind is Deletion {
      indexes.push(index)
    }
  }
  indexes
}

///| Contextual actions below the hunk header, visible only for changed lines.
fn selected_line_actions(
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  side : @mdiff.DiffSide,
  buffer : @ffi.Obj,
  callbacks : DiffCallbacks,
) -> @ffi.Obj {
  let row = @ffi.box_new(horizontal, 8)
  @ffi.widget_set_visible(row, false)
  let count = @ffi.label_new("")
  @ffi.widget_set_hexpand(count, true)
  @ffi.label_set_xalign(count, 0.0)
  @ffi.box_append(row, count)
  let selected : @ref.Ref[Array[Int]] = @ref.Ref([])
  if side is Staged {
    let file_copy = file
    let hunk_copy = hunk
    @ffi.box_append(
      row,
      file_button("Unstage selected", fn() {
        (callbacks.unstage_lines)(file_copy, hunk_copy, selected.val.copy())
      }),
    )
  } else {
    let file_copy = file
    let hunk_copy = hunk
    @ffi.box_append(
      row,
      file_button("Stage selected", fn() {
        (callbacks.stage_lines)(file_copy, hunk_copy, selected.val.copy())
      }),
    )
    let file_copy = file
    let hunk_copy = hunk
    @ffi.box_append(
      row,
      file_button("Discard selected", fn() {
        (callbacks.discard_lines)(file_copy, hunk_copy, selected.val.copy())
      }),
    )
  }
  @ffi.on_mark_set(buffer, fn() {
    let indexes = if @ffi.buffer_has_selection(buffer) {
      selected_line_range(
        hunk,
        @ffi.buffer_selection_start_line(buffer),
        @ffi.buffer_selection_end_line(buffer),
        @ffi.buffer_selection_end_line_offset(buffer),
      )
    } else {
      []
    }
    @ffi.label_set_text(count, "\{indexes.length()} changed lines selected")
    @ffi.widget_set_visible(row, !indexes.is_empty())
    selected.val = indexes
  })
  row
}

///| Hunk body: the diff gutter beside the clean source text.
fn hunk_body(
  hunk : @mdiff.Hunk,
  language_path : String,
  dark : Bool,
) -> (@ffi.Obj, @ffi.Obj, @ffi.Obj) {
  let buffer = new_source_buffer(language_path, dark)
  let add_tag = new_rgba_tag(buffer, "paragraph-background-rgba", addition_bg)
  let del_tag = new_rgba_tag(buffer, "paragraph-background-rgba", deletion_bg)
  let add_strong = new_rgba_tag(buffer, "background-rgba", addition_strong_bg)
  let del_strong = new_rgba_tag(buffer, "background-rgba", deletion_strong_bg)
  let dim_tag = new_rgba_tag(buffer, "foreground-rgba", dim_fg)

  let text = StringBuilder()
  for line in hunk.lines {
    text.write_string(line.text())
    text.write_char('\n')
  }
  @ffi.buffer_set_text(buffer, text.to_string())
  for index, line in hunk.lines {
    let chars = line.text().iter().count()
    let line_tag : @ffi.Obj? = match line.kind {
      Addition => Some(add_tag)
      Deletion => Some(del_tag)
      _ => None
    }
    match line_tag {
      Some(tag) => @ffi.buffer_apply_tag_line(buffer, tag, index)
      None => ()
    }
    let strong : @ffi.Obj? = match line.kind {
      Addition => Some(add_strong)
      Deletion => Some(del_strong)
      _ => None
    }
    match strong {
      Some(tag) =>
        for span in line.intraline {
          apply_line_range(buffer, index, span.start, span.end, tag)
        }
      None => ()
    }
    if line.kind is NoNewlineMarker {
      apply_line_range(buffer, index, 0, chars, dim_tag)
    }
  }

  let view = @ffi.source_view_new()
  @ffi.text_view_set_buffer(view, buffer)
  style_code_view(view)

  let gutter_text = StringBuilder()
  let width = line_number_width(hunk)
  let old_num : @ref.Ref[Int] = @ref.Ref(hunk.old_start)
  let new_num : @ref.Ref[Int] = @ref.Ref(hunk.new_start)
  for line in hunk.lines {
    match line.kind {
      NoNewlineMarker => {
        gutter_text.write_string("  ")
        gutter_text.write_string(pad_start("", width))
        gutter_text.write_string(" \u{2502}\n")
      }
      Addition => {
        let number = new_num.val
        new_num.val = new_num.val + 1
        gutter_text.write_string("+ ")
        gutter_text.write_string(pad_start(number.to_string(), width))
        gutter_text.write_string(" \u{2502}\n")
      }
      Deletion => {
        let number = old_num.val
        old_num.val = old_num.val + 1
        gutter_text.write_string("- ")
        gutter_text.write_string(pad_start(number.to_string(), width))
        gutter_text.write_string(" \u{2502}\n")
      }
      Context => {
        let number = new_num.val
        old_num.val = old_num.val + 1
        new_num.val = new_num.val + 1
        gutter_text.write_string("  ")
        gutter_text.write_string(pad_start(number.to_string(), width))
        gutter_text.write_string(" \u{2502}\n")
      }
    }
  }
  let gutter = @ffi.label_new(gutter_text.to_string())
  @ffi.widget_add_css_class(gutter, "monospace")
  @ffi.widget_add_css_class(gutter, "dim-label")
  @ffi.label_set_xalign(gutter, 0.0)
  @ffi.widget_set_margin(gutter, 4, 4, 8, 0)

  let frame = @ffi.box_new(horizontal, 0)
  @ffi.widget_add_css_class(frame, "frame")
  @ffi.box_append(frame, gutter)
  @ffi.box_append(frame, view)
  (frame, buffer, view)
}

///| Raw extended header lines, shown for diffs without hunks.
fn metadata_view(file : @mdiff.FileDiff) -> @ffi.Obj {
  let view = @ffi.text_view_new()
  let buffer = @ffi.text_buffer_new()
  @ffi.text_view_set_buffer(view, buffer)
  let text = StringBuilder()
  for line in file.metadata {
    text.write_string(@utf8.decode_lossy(line))
    text.write_char('\n')
  }
  @ffi.buffer_set_text(buffer, text.to_string())
  @ffi.text_view_set_editable(view, false)
  @ffi.text_view_set_cursor_visible(view, false)
  @ffi.text_view_set_monospace(view, true)
  @ffi.text_view_set_wrap_mode(view, wrap_none)
  @ffi.text_view_set_margins(view, 8, 8, 0, 0)
  @ffi.widget_add_css_class(view, "frame")
  view
}

///| Width of the line number column for one hunk.
fn line_number_width(hunk : @mdiff.Hunk) -> Int {
  let old_end = hunk.old_start + hunk.old_count
  let new_end = hunk.new_start + hunk.new_count
  let last_line = if old_end > new_end { old_end } else { new_end }
  let width = "\{last_line}".length()
  if width < 2 {
    2
  } else {
    width
  }
}