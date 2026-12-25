// Visual conflict solver view.

struct ConflictCallbacks {
  open_editor : (String) -> Unit
  choose : (Int, @resolution.ConflictResolution) -> Unit
  reset : (Int) -> Unit
  toggle_collapse : (Int) -> Unit
  toggle_base : (Int) -> Unit
  choose_file : (FileChoice) -> Unit
  apply : () -> Unit
  mark_resolved : () -> Unit
  refresh : () -> Unit
}

///| Small dim informational label.
fn hint_label(text : String) -> @ffi.Obj {
  let label = @ffi.label_new(text)
  @ffi.widget_add_css_class(label, "dim-label")
  @ffi.widget_add_css_class(label, "caption")
  @ffi.label_set_xalign(label, 0.0)
  @ffi.label_set_wrap(label, true)
  label
}

///| `3 conflicts · 1 resolved` (§33).
fn conflict_counter_text(total : Int, resolved : Int) -> String {
  "\{total} conflicts \u{b7} \{resolved} resolved"
}

///| `✓ Conflict 2 — resolved` (§27).
fn conflict_status_text(index : Int, resolved : Bool) -> String {
  let mark = if resolved { "\u{2713}" } else { "\u{25cb}" }
  let state = if resolved { "resolved" } else { "unresolved" }
  "\{mark} Conflict \{index + 1} \u{2014} \{state}"
}

///| Updates the disclosure label of a conflict block.
fn set_conflict_status_label(
  button : @ffi.Obj,
  index : Int,
  collapsed : Bool,
  resolved : Bool,
) -> Unit {
  let arrow = if collapsed { "\u{25b6}" } else { "\u{25bc}" }
  @ffi.button_set_label(button, "\{arrow} \{conflict_status_text(index, resolved)}")
}

///| Replaces the Result buffer content without marking the block edited.
fn set_conflict_result_text(
  buffer : @ffi.Obj,
  bytes : Bytes?,
  updating : @ref.Ref[Bool],
) -> Unit {
  updating.val = true
  let text = match bytes {
    Some(bytes) => @utf8.decode_lossy(bytes)
    None => ""
  }
  @ffi.buffer_set_text(buffer, text)
  updating.val = false
}

///| Read-only source panel with syntax highlighting (§66).
fn conflict_source_panel(
  title : String,
  content : Bytes,
  path : String,
  dark : Bool,
  marks : Array[Array[(Int, Int)]],
  strong : (Double, Double, Double, Double)?,
) -> (@ffi.Obj, SearchTarget) {
  let root = @ffi.box_new(vertical, 2)
  @ffi.widget_set_hexpand(root, true)
  let caption = @ffi.label_new(title)
  @ffi.widget_add_css_class(caption, "caption")
  @ffi.widget_add_css_class(caption, "dim-label")
  @ffi.label_set_xalign(caption, 0.0)
  @ffi.box_append(root, caption)

  let text = @utf8.decode_lossy(content)
  let lines = split_string_lines(text)
  let buffer = new_source_buffer(path, dark)
  let joined = StringBuilder()
  for line in lines {
    joined.write_string(line)
    joined.write_char('\n')
  }
  @ffi.buffer_set_text(buffer, joined.to_string())
  match strong {
    Some(color) => {
      let tag = new_rgba_tag(buffer, "background-rgba", color)
      for row, spans in marks {
        for span in spans {
          let (start, end) = span
          apply_line_range(buffer, row, start, end, tag)
        }
      }
    }
    None => ()
  }
  let view = @ffi.source_view_new()
  @ffi.text_view_set_buffer(view, buffer)
  @ffi.text_view_set_editable(view, false)
  @ffi.text_view_set_cursor_visible(view, false)
  @ffi.text_view_set_monospace(view, true)
  @ffi.text_view_set_wrap_mode(view, wrap_none)
  @ffi.text_view_set_margins(view, 4, 4, 4, 4)
  @ffi.widget_add_css_class(view, "frame")
  @ffi.box_append(root, view)
  let target : SearchTarget = {
    buffer,
    view,
    hunk: None,
    origin_hunk: None,
    source_start: 0,
    source_end: 0,
  }
  (root, target)
}

///| Editable RESULT panel (§25-26).
fn conflict_result_panel(
  index : Int,
  path : String,
  initial : Bytes?,
  dark : Bool,
  callbacks : ConflictCallbacks,
  set_resolved_state : (Bool) -> Unit,
  updating : @ref.Ref[Bool],
) -> (@ffi.Obj, SearchTarget) {
  let buffer = new_source_buffer(path, dark)
  let text = match initial {
    Some(bytes) => @utf8.decode_lossy(bytes)
    None => ""
  }
  let view = @ffi.source_view_new()
  @ffi.text_view_set_buffer(view, buffer)
  @ffi.text_view_set_editable(view, true)
  @ffi.text_view_set_monospace(view, true)
  @ffi.text_view_set_wrap_mode(view, wrap_none)
  @ffi.text_view_set_margins(view, 4, 4, 4, 4)
  @ffi.widget_add_css_class(view, "frame")
  @ffi.widget_set_hexpand(view, true)
  updating.val = true
  @ffi.buffer_set_text(buffer, text)
  updating.val = false
  // Typing a custom result resolves the block (§22, §27).
  ignore(
    @ffi.connect_signal(buffer, "changed", fn(_) {
      if updating.val {
        return
      }
      let current = @ffi.buffer_get_text(buffer)
      (callbacks.choose)(index, @resolution.Custom(@utf8.encode(current)))
      set_resolved_state(true)
    }),
  )
  let target : SearchTarget = {
    buffer,
    view,
    hunk: None,
    origin_hunk: None,
    source_start: 0,
    source_end: 0,
  }
  (view, target)
}

///| Renders the conflict solver for one session.
fn render_conflict(
  session : ConflictSession,
  dark : Bool,
  callbacks : ConflictCallbacks,
  window_width : Int,
) -> RenderedDiff {
  let wide = window_width >= 1100
  let root = @ffi.box_new(vertical, 12)
  set_margins(root, 12)
  @ffi.box_append(root, conflict_header(session, callbacks))
  let (body, targets) = match session.load.presentation {
    TextBlocks(file) => conflict_blocks_view(session, file, dark, callbacks, wide)
    presentation => conflict_file_level_view(session, presentation, dark, callbacks)
  }
  @ffi.box_append(root, body)
  { widget: root, targets }
}

///| Header: path and operation context (§33).
fn conflict_header(session : ConflictSession, callbacks : ConflictCallbacks) -> @ffi.Obj {
  let root = @ffi.box_new(vertical, 2)
  let path = @ffi.label_new(session.path)
  @ffi.widget_add_css_class(path, "heading")
  @ffi.label_set_xalign(path, 0.0)
  @ffi.label_set_ellipsize(path, ellipsize_middle)
  @ffi.box_append(root, path)
  match session.load.context.description() {
    Some(description) => {
      let operation = @ffi.label_new(description)
      @ffi.widget_add_css_class(operation, "dim-label")
      @ffi.widget_add_css_class(operation, "caption")
      @ffi.label_set_xalign(operation, 0.0)
      @ffi.box_append(root, operation)
    }
    None => ()
  }
  @ffi.box_append(
    root,
    hint_label(
      "Nothing is written until the final apply. Manual edits outside Gitilante are never overwritten.",
    ),
  )
  let relative_path = session.path
  context_menu(
    root,
    [("Open in Editor", fn() { (callbacks.open_editor)(relative_path) })],
  )
  root
}

///| All conflict blocks with the counter and the final apply (§33-38).
fn conflict_blocks_view(
  session : ConflictSession,
  file : @cmodel.ConflictFile,
  dark : Bool,
  callbacks : ConflictCallbacks,
  wide : Bool,
) -> (@ffi.Obj, Array[SearchTarget]) {
  let root = @ffi.box_new(vertical, 12)
  let targets : Array[SearchTarget] = []
  let blocks = file.conflicts()
  let total = blocks.length()
  let resolved_flags : @ref.Ref[Array[Bool]] = @ref.Ref([])
  for _ in 0..<total {
    resolved_flags.val.push(false)
  }
  let counter = @ffi.label_new(conflict_counter_text(total, session.resolved_units()))
  @ffi.widget_add_css_class(counter, "dim-label")
  @ffi.widget_add_css_class(counter, "caption")
  @ffi.label_set_xalign(counter, 0.0)
  @ffi.box_append(root, counter)
  let apply_button = @ffi.button_new_label("Apply resolution and mark resolved")
  @ffi.widget_add_css_class(apply_button, "suggested-action")
  @ffi.widget_set_sensitive(apply_button, session.is_complete())
  for index, block in blocks {
    let (widget, new_targets) = conflict_block_view(
      index,
      block,
      session,
      dark,
      callbacks,
      resolved_flags,
      total,
      counter,
      apply_button,
      wide,
    )
    @ffi.box_append(root, widget)
    for target in new_targets {
      targets.push(target)
    }
  }
  ignore(@ffi.connect_signal(apply_button, "clicked", fn(_) { (callbacks.apply)() }))
  @ffi.box_append(root, apply_button)
  @ffi.box_append(
    root,
    hint_label(
      "Apply resolution writes the file and stages it. Continue the Git operation from the command line.",
    ),
  )
  (root, targets)
}

///| One conflict block: sources, actions, base and the editable Result.
fn conflict_block_view(
  index : Int,
  block : @cmodel.ConflictBlock,
  session : ConflictSession,
  dark : Bool,
  callbacks : ConflictCallbacks,
  resolved_flags : @ref.Ref[Array[Bool]],
  total : Int,
  counter : @ffi.Obj,
  apply_button : @ffi.Obj,
  wide : Bool,
) -> (@ffi.Obj, Array[SearchTarget]) {
  let root = @ffi.box_new(vertical, 6)
  let targets : Array[SearchTarget] = []
  let labels_a = session.load.context.source_a.label
  let labels_b = session.load.context.source_b.label
  let updating : @ref.Ref[Bool] = @ref.Ref(false)
  let collapsed : @ref.Ref[Bool] = @ref.Ref(session.collapsed[index])

  let status_button = @ffi.button_new_label("")
  @ffi.widget_add_css_class(status_button, "flat")
  @ffi.widget_set_halign(status_button, align_start)
  let body = @ffi.box_new(vertical, 8)
  @ffi.widget_set_visible(body, !collapsed.val)
  set_conflict_status_label(status_button, index, collapsed.val, resolved_flags.val[index])
  ignore(
    @ffi.connect_signal(status_button, "clicked", fn(_) {
      let visible = !collapsed.val
      collapsed.val = visible
      @ffi.widget_set_visible(body, !visible)
      set_conflict_status_label(
        status_button,
        index,
        visible,
        resolved_flags.val[index],
      )
      (callbacks.toggle_collapse)(index)
    }),
  )
  @ffi.box_append(root, status_button)

  // Source panels with operation-aware labels (§5-9) and intraline marks (§31).
  let (marks_a, marks_b) = @presentation.intraline_marks(block.source_a, block.source_b)
  let panels = @ffi.box_new(if wide { horizontal } else { vertical }, 8)
  let (panel_a, target_a) = conflict_source_panel(
    labels_a,
    block.source_a,
    session.path,
    dark,
    marks_a.marks,
    Some(deletion_strong_bg),
  )
  let (panel_b, target_b) = conflict_source_panel(
    labels_b,
    block.source_b,
    session.path,
    dark,
    marks_b.marks,
    Some(addition_strong_bg),
  )
  @ffi.box_append(panels, panel_a)
  @ffi.box_append(panels, panel_b)
  @ffi.box_append(body, panels)
  targets.push(target_a)
  targets.push(target_b)

  // Actions with the operation-aware wording (§23-24).
  let actions = @ffi.box_new(horizontal, 8)
  let result_holder : @ref.Ref[@ffi.Obj?] = @ref.Ref(None)
  let result_buffer_holder : @ref.Ref[@ffi.Obj?] = @ref.Ref(None)
  let set_resolved_state : @ref.Ref[(Bool) -> Unit] = @ref.Ref(fn(_) { () })
  set_resolved_state.val = fn(resolved : Bool) {
    resolved_flags.val[index] = resolved
    let mut done = 0
    for flag in resolved_flags.val {
      if flag {
        done += 1
      }
    }
    @ffi.label_set_text(counter, conflict_counter_text(total, done))
    @ffi.widget_set_sensitive(apply_button, done == total)
    set_conflict_status_label(status_button, index, collapsed.val, resolved)
  }

  let choice_actions : Array[(String, @resolution.ConflictResolution)] = [
    (session.load.context.use_a_action(), @resolution.SourceA),
    (session.load.context.use_b_action(), @resolution.SourceB),
    (session.load.context.a_then_b_action(), @resolution.SourceAThenB),
    (session.load.context.b_then_a_action(), @resolution.SourceBThenA),
  ]
  for pair in choice_actions {
    let (label, resolution) = pair
    let button = @ffi.button_new_label(label)
    let resolution_copy = resolution
    ignore(
      @ffi.connect_signal(button, "clicked", fn(_) {
        match @cmodel.resolved_bytes(block, resolution_copy) {
          Some(bytes) =>
            match result_buffer_holder.val {
              Some(buffer) => set_conflict_result_text(buffer, Some(bytes), updating)
              None => ()
            }
          None => ()
        }
        (set_resolved_state.val)(true)
        (callbacks.choose)(index, resolution_copy)
      }),
    )
    @ffi.box_append(actions, button)
  }
  let reset = @ffi.button_new_label("Reset")
  ignore(
    @ffi.connect_signal(reset, "clicked", fn(_) {
      match result_buffer_holder.val {
        Some(buffer) => set_conflict_result_text(buffer, None, updating)
        None => ()
      }
      (set_resolved_state.val)(false)
      (callbacks.reset)(index)
    }),
  )
  @ffi.box_append(actions, reset)
  @ffi.box_append(body, actions)

  // Base block behind a disclosure (§29-30).
  match block.base {
    Some(base) => {
      let base_visible : @ref.Ref[Bool] = @ref.Ref(session.base_visible[index])
      let base_button = @ffi.button_new_label(
        if base_visible.val {
          "\u{25bc} Hide base"
        } else {
          "\u{25b6} Show base"
        },
      )
      @ffi.widget_add_css_class(base_button, "flat")
      @ffi.widget_set_halign(base_button, align_start)
      let (base_panel, base_target) = conflict_source_panel(
        "BASE",
        base,
        session.path,
        dark,
        [],
        None,
      )
      @ffi.widget_set_visible(base_panel, base_visible.val)
      ignore(
        @ffi.connect_signal(base_button, "clicked", fn(_) {
          let visible = !base_visible.val
          base_visible.val = visible
          @ffi.widget_set_visible(base_panel, visible)
          @ffi.button_set_label(
            base_button,
            if visible {
              "\u{25bc} Hide base"
            } else {
              "\u{25b6} Show base"
            },
          )
          (callbacks.toggle_base)(index)
        }),
      )
      @ffi.box_append(body, base_button)
      @ffi.box_append(body, base_panel)
      targets.push(base_target)
    }
    None => ()
  }

  // Editable RESULT (§25-27): the only editable area of the feature.
  let result_label = @ffi.label_new("RESULT")
  @ffi.widget_add_css_class(result_label, "caption")
  @ffi.label_set_xalign(result_label, 0.0)
  @ffi.box_append(body, result_label)
  let initial = @cmodel.resolved_bytes(block, session.resolutions[index])
  let (result_widget, result_target) = conflict_result_panel(
    index,
    session.path,
    initial,
    dark,
    callbacks,
    fn(resolved) { (set_resolved_state.val)(resolved) },
    updating,
  )
  result_holder.val = Some(result_widget)
  result_buffer_holder.val = Some(result_target.buffer)
  @ffi.box_append(body, result_widget)
  targets.push(result_target)

  @ffi.box_append(root, body)
  (root, targets)
}

///| Non-textual presentations (§41-55).
fn conflict_file_level_view(
  session : ConflictSession,
  presentation : @presentation.ConflictPresentation,
  dark : Bool,
  callbacks : ConflictCallbacks,
) -> (@ffi.Obj, Array[SearchTarget]) {
  let root = @ffi.box_new(vertical, 8)
  let targets : Array[SearchTarget] = []
  let labels_a = session.load.context.source_a.label
  let labels_b = session.load.context.source_b.label
  match presentation {
    KeepOrDelete(content, content_side) => {
      let owner = match content_side {
        @presentation.SourceA => labels_a
        @presentation.SourceB => labels_b
      }
      @ffi.box_append(
        root,
        hint_label(
          "One side deleted this file. The version below comes from \{owner}.",
        ),
      )
      let (panel, target) = conflict_source_panel(
        owner,
        content,
        session.path,
        dark,
        [],
        None,
      )
      @ffi.box_append(root, panel)
      targets.push(target)
      conflict_file_actions(
        root,
        session,
        callbacks,
        [("Keep file", KeepFile), ("Delete file", DeleteFile)],
      )
    }
    ResolveAsDeleted => {
      @ffi.box_append(root, hint_label("Both sides deleted this file."))
      conflict_file_actions(
        root,
        session,
        callbacks,
        [("Resolve as deleted", ResolveAsDeleted)],
      )
    }
    WholeFileChoice(version_a, version_b) => {
      @ffi.box_append(
        root,
        hint_label(
          "This conflict cannot be merged as text. Choose one complete version.",
        ),
      )
      let caption_a = "\{labels_a} \u{b7} \{version_a.bytes.length()} bytes"
      let (panel_a, target_a) = conflict_source_panel(
        caption_a,
        version_a.bytes,
        session.path,
        dark,
        [],
        None,
      )
      @ffi.box_append(root, panel_a)
      targets.push(target_a)
      let caption_b = "\{labels_b} \u{b7} \{version_b.bytes.length()} bytes"
      let (panel_b, target_b) = conflict_source_panel(
        caption_b,
        version_b.bytes,
        session.path,
        dark,
        [],
        None,
      )
      @ffi.box_append(root, panel_b)
      targets.push(target_b)
      conflict_file_actions(
        root,
        session,
        callbacks,
        [
          (session.load.context.use_a_action(), UseVersionA),
          (session.load.context.use_b_action(), UseVersionB),
        ],
      )
    }
    AlreadyManuallyResolved => {
      @ffi.box_append(
        root,
        hint_label(
          "No conflict markers remain in the working tree.\nReview the current file and mark it as resolved when ready.",
        ),
      )
      let mark = @ffi.button_new_label("Mark current file as resolved")
      @ffi.widget_add_css_class(mark, "suggested-action")
      ignore(@ffi.connect_signal(mark, "clicked", fn(_) { (callbacks.mark_resolved)() }))
      @ffi.box_append(root, mark)
    }
    Unsupported(reason) => {
      @ffi.box_append(
        root,
        hint_label(
          "\{reason}\nThis conflict is not modified automatically; resolve it externally and refresh.",
        ),
      )
      match session.load.working_tree {
        Some(content) => {
          let text = @utf8.decode_lossy(content)
          let (panel, target) = conflict_source_panel(
            "Working tree \u{b7} read-only",
            @utf8.encode(text),
            session.path,
            dark,
            [],
            None,
          )
          @ffi.box_append(root, panel)
          targets.push(target)
        }
        None => ()
      }
      let refresh = @ffi.button_new_label("Refresh")
      ignore(@ffi.connect_signal(refresh, "clicked", fn(_) { (callbacks.refresh)() }))
      @ffi.box_append(root, refresh)
    }
    TextBlocks(_) => ()
  }
  (root, targets)
}

///| Choice buttons plus the final apply for file-level presentations.
fn conflict_file_actions(
  root : @ffi.Obj,
  session : ConflictSession,
  callbacks : ConflictCallbacks,
  choices : Array[(String, FileChoice)],
) -> Unit {
  let row = @ffi.box_new(horizontal, 8)
  let apply_button = @ffi.button_new_label("Apply resolution and mark resolved")
  @ffi.widget_add_css_class(apply_button, "suggested-action")
  @ffi.widget_set_sensitive(apply_button, !(session.file_choice is FileChoiceNone))
  for pair in choices {
    let (label, choice) = pair
    let button = @ffi.button_new_label(label)
    ignore(
      @ffi.connect_signal(button, "clicked", fn(_) {
        (callbacks.choose_file)(choice)
        @ffi.widget_set_sensitive(apply_button, true)
      }),
    )
    @ffi.box_append(row, button)
  }
  @ffi.box_append(root, row)
  ignore(@ffi.connect_signal(apply_button, "clicked", fn(_) { (callbacks.apply)() }))
  @ffi.box_append(root, apply_button)
}