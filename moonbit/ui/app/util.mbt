// Shared UI helpers: GTK constants, small widget builders, context menus,
// clipboard and editor actions.

// GTK enum constants (see GTK4 headers).
let horizontal : Int = 0
let vertical : Int = 1
let align_fill : Int = 0
let align_start : Int = 1
let align_end : Int = 2
let align_center : Int = 3
let policy_always : Int = 0
let policy_automatic : Int = 1
let policy_never : Int = 2
let selection_none : Int = 0
let selection_single : Int = 1
let ellipsize_none : Int = 0
let ellipsize_middle : Int = 2
let ellipsize_end : Int = 3
let wrap_none : Int = 3
let propagation_capture : Int = 1
let propagation_bubble : Int = 2
let button_primary : Int = 1
let button_secondary : Int = 3
let modifier_shift : Int = 1
let modifier_control : Int = 4
let key_escape : Int = 0xff1b
let key_return : Int = 0xff0d
let key_kp_enter : Int = 0xff8d
let key_up : Int = 0xff52
let key_down : Int = 0xff54
let key_f10 : Int = 0xffbe
let key_menu : Int = 0xff67

///| Sets the same margin on all four sides of a widget.
fn set_margins(widget : @ffi.Obj, margin : Int) -> Unit {
  @ffi.widget_set_margin(widget, margin, margin, margin, margin)
}

///| A dim informational placeholder label.
fn placeholder(text : String) -> @ffi.Obj {
  let label = @ffi.label_new(text)
  @ffi.widget_add_css_class(label, "dim-label")
  @ffi.label_set_xalign(label, 0.0)
  @ffi.widget_set_margin(label, 4, 0, 0, 0)
  label
}

///| A regular action button with a click handler.
fn file_button(label : String, on_click : () -> Unit) -> @ffi.Obj {
  let button = @ffi.button_new_label(label)
  @ffi.widget_set_valign(button, align_center)
  ignore(@ffi.connect_signal(button, "clicked", fn(_) { on_click() }))
  button
}

///| The `+N −M` summary label of a file or hunk.
fn stats_label(additions : Int, deletions : Int) -> @ffi.Obj {
  let label = @ffi.label_new("+\{additions} \u{2212}\{deletions}")
  @ffi.widget_add_css_class(label, "dim-label")
  @ffi.widget_add_css_class(label, "monospace")
  label
}

///| The disclosure button (▼/▶) of a collapsible element.
fn disclosure_button(collapsed : Bool, what : String, on_toggle : () -> Unit) -> @ffi.Obj {
  let icon = if collapsed { "pan-end-symbolic" } else { "pan-down-symbolic" }
  let button = @ffi.button_new_icon(icon)
  @ffi.button_set_has_frame(button, false)
  @ffi.widget_set_tooltip(
    button,
    if collapsed {
      "Expand this \{what}"
    } else {
      "Collapse this \{what}"
    },
  )
  ignore(@ffi.connect_signal(button, "clicked", fn(_) { on_toggle() }))
  button
}

///| Makes the header text a click target for the folding toggle.
fn attach_toggle_gesture(label : @ffi.Obj, on_toggle : () -> Unit) -> Unit {
  let gesture = @ffi.gesture_click_new()
  @ffi.gesture_set_button(gesture, button_primary)
  @ffi.on_gesture_released(gesture, on_toggle)
  @ffi.widget_add_controller(label, gesture)
}

///| Number of currently mapped context-menu popovers. Focus changes must not
///| rebuild the rows hosting an open menu.
let open_menus : @ref.Ref[Int] = @ref.Ref(0)

///| True while a context menu is open.
fn menu_is_open() -> Bool {
  open_menus.val > 0
}

///| Detaches popover context menus before a row/widget is removed.
fn detach_context_menu(widget : @ffi.Obj) -> Unit {
  @ffi.widget_detach_popovers(widget)
}

///| Attaches a right-click popover menu with the given (label, action) items.
fn context_menu(widget : @ffi.Obj, items : Array[(String, () -> Unit)]) -> Unit {
  context_menu_phase(widget, items, propagation_capture)
}

///| Context menu for ListBox rows (bubble phase: the list must not lose the
///| event to its own selection handling).
fn context_menu_row(widget : @ffi.Obj, items : Array[(String, () -> Unit)]) -> Unit {
  context_menu_phase(widget, items, propagation_bubble)
}

fn context_menu_phase(
  widget : @ffi.Obj,
  items : Array[(String, () -> Unit)],
  phase : Int,
) -> Unit {
  if items.is_empty() {
    return
  }
  let popover = @ffi.popover_new()
  @ffi.popover_attach(popover, widget)
  ignore(
    @ffi.connect_signal(popover, "map", fn(_) {
      open_menus.val = open_menus.val + 1
    }),
  )
  ignore(
    @ffi.connect_signal(popover, "unmap", fn(_) {
      if open_menus.val > 0 {
        open_menus.val = open_menus.val - 1
      }
    }),
  )
  let buttons = @ffi.box_new(vertical, 2)
  @ffi.widget_set_margin(buttons, 4, 4, 4, 4)
  for item in items {
    let (label, action) = item
    let button = @ffi.button_new_label(label)
    @ffi.widget_add_css_class(button, "flat")
    ignore(
      @ffi.connect_signal(button, "clicked", fn(_) {
        @ffi.popover_popdown(popover)
        action()
      }),
    )
    @ffi.box_append(buttons, button)
  }
  @ffi.popover_set_child(popover, buttons)
  let gesture = @ffi.gesture_click_new()
  @ffi.gesture_set_button(gesture, button_secondary)
  @ffi.gesture_click_set_propagation(gesture, phase)
  @ffi.on_gesture_pressed(gesture, fn(_x, _y) { @ffi.popover_popup(popover) })
  @ffi.widget_add_controller(widget, gesture)
}

///| Short letter describing a change kind.
fn change_letter(kind : @mstatus.ChangeKind) -> String {
  match kind {
    Unmodified => " "
    Modified => "M"
    TypeChanged => "T"
    Added => "A"
    Deleted => "D"
    Renamed => "R"
    Copied => "C"
  }
}

///| Display name of an entry, showing the original path of renames.
fn display_name(path : String, orig_path : String?) -> String {
  match orig_path {
    Some(orig) => "\{path} (from \{orig})"
    None => path
  }
}

///| Path shortened with `~` for the window subtitle.
fn short_path(path : String) -> String {
  match @env.get_env_var("HOME") {
    Some(home) =>
      if home != "" && path.has_prefix(home) {
        let rest = path.substring(start=home.length(), end=path.length())
        if rest.is_empty() {
          "~"
        } else {
          "~\{rest}"
        }
      } else {
        path
      }
    None => path
  }
}

///| The final path component of a path.
fn file_name_hint(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => path.substring(start=index + 1, end=path.length())
    None => path
  }
}

///| Shows a short toast message on the given overlay.
fn show_toast(overlay : @ffi.Obj, message : String) -> Unit {
  @ffi.toast_overlay_add_toast(overlay, message, 3)
}

///| Shows a toast message with an explicit timeout in seconds.
fn show_toast_timeout(overlay : @ffi.Obj, message : String, seconds : Int) -> Unit {
  @ffi.toast_overlay_add_toast(overlay, message, seconds)
}

///| Text payload construction and clipboard write with toast feedback.
fn copy_action(overlay : @ffi.Obj, root : String, action : @clipboard.CopyAction) -> Unit {
  match @clipboard.payload(action, root) {
    Ok(payload) => {
      let (text, message) = payload
      @ffi.clipboard_set_text(text)
      show_toast(overlay, message)
    }
    Err(message) => show_toast(overlay, message)
  }
}

///| Opens a working-tree file in the configured editor or the desktop default.
fn open_in_editor(overlay : @ffi.Obj, root : String, path : String) -> Unit {
  let absolute = match @external_editor.absolute_path(root, path) {
    Ok(absolute) => absolute
    Err(_) => {
      show_toast_timeout(overlay, "Could not open external editor", 5)
      return
    }
  }
  if !@ffi.file_is_regular(absolute) {
    show_toast_timeout(overlay, "File does not exist in the working tree", 5)
    return
  }
  let gitilante = @env.get_env_var("GITILANTE_EDITOR")
  let visual = @env.get_env_var("VISUAL")
  let editor = @env.get_env_var("EDITOR")
  match @external_editor.resolve_editor(gitilante, visual, editor) {
    Ok(choice) =>
      match choice {
        Configured(argv) => {
          let (program, args) = @external_editor.invocation(argv, absolute)
          let full = [program, ..args]
          if !@ffi.spawn_argv(full) {
            show_toast_timeout(overlay, "Could not open external editor", 5)
          }
        }
        DesktopDefault =>
          if !@ffi.launch_default(absolute) {
            show_toast_timeout(
              overlay,
              "Could not open this file with the default application",
              5,
            )
          }
      }
    Err(error) => show_toast_timeout(overlay, @external_editor.OpenError::message(error), 5)
  }
}

///| Empties a GtkBox by removing all its children.
fn clear_box(box : @ffi.Obj) -> Unit {
  while true {
    match @ffi.widget_first_child(box) {
      Some(child) => @ffi.box_remove_child(box, child)
      None => break
    }
  }
}

///| Empties a ListBox by removing all its rows (detaching popovers first).
fn clear_listbox(list : @ffi.Obj) -> Unit {
  while true {
    match @ffi.listbox_row_at_index(list, 0) {
      Some(row) => {
        detach_context_menu(row)
        @ffi.listbox_remove(list, row)
      }
      None => break
    }
  }
}