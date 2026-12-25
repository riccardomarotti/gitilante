// MoonBit-side signal and draw dispatch tables for the UI shim.

///| Signal handlers, keyed by connection id.
let signal_handlers : @hashmap.HashMap[Int, (SignalEvent) -> Int] = @hashmap.HashMap([])
let next_handler_id : @ref.Ref[Int] = @ref.Ref(1)

///| Draw handlers, keyed by drawing-area id.
let draw_handlers : @hashmap.HashMap[Int, (Int64, Int, Int) -> Unit] = @hashmap.HashMap([])

fn dispatch_signal(id : Int, handle : Obj, text : Bytes, a : Int, b : Int) -> Int {
  ignore(handle)
  match signal_handlers.get(id) {
    Some(handler) =>
      handler({ id, text: from_cstr(text), a, b })
    None => 0
  }
}

fn dispatch_draw(id : Int, cr : Int64, width : Int, height : Int) -> Unit {
  match draw_handlers.get(id) {
    Some(handler) => handler(cr, width, height)
    None => ()
  }
}

///| Installs both dispatchers. Must run once before creating widgets.
pub fn init_dispatchers() -> Unit {
  set_signal_func_ext(fn(id, handle, text, a, b) { dispatch_signal(id, handle, text, a, b) })
  set_draw_func_ext(fn(id, cr, w, h) { dispatch_draw(id, cr, w, h) })
}

fn register_handler(handler : (SignalEvent) -> Int) -> Int {
  let id = next_handler_id.val
  next_handler_id.val += 1
  signal_handlers.set(id, handler)
  id
}

///| Connects a no-argument signal.
pub fn on_signal(instance : Obj, signal : String, handler : (SignalEvent) -> Unit) -> Unit {
  let id = register_handler(ev => {
    handler(ev)
    0
  })
  ignore(connect_void_ext(instance, to_cstr(signal), id))
}

///| Connects a signal that carries the widget's current editable text.
pub fn on_signal_text(instance : Obj, signal : String, handler : (SignalEvent) -> Unit) -> Unit {
  let id = register_handler(ev => {
    handler(ev)
    0
  })
  ignore(connect_text_ext(instance, to_cstr(signal), id))
}

///| Connects "row-selected" / "row-activated" on a ListBox; `a` is the row
///| index or -1.
pub fn on_listbox_row_selected(list : Obj, handler : (Int) -> Unit) -> Unit {
  let id = register_handler(ev => {
    handler(ev.a)
    0
  })
  ignore(connect_row_selected_ext(list, id))
}

pub fn on_listbox_row_activated(list : Obj, handler : (Int) -> Unit) -> Unit {
  let id = register_handler(ev => {
    handler(ev.a)
    0
  })
  ignore(connect_row_activated_ext(list, id))
}

///| Connects a key-pressed signal; the handler returns true to stop it.
pub fn on_key_pressed(controller : Obj, handler : (Int, Int) -> Bool) -> Unit {
  let id = register_handler(ev => {
    if handler(ev.a, ev.b) {
      1
    } else {
      0
    }
  })
  ignore(connect_key_pressed_ext(controller, id))
}

///| Connects a gesture's "pressed" signal with coordinates in `a` and `b`.
pub fn on_gesture_pressed(gesture : Obj, handler : (Int, Int) -> Unit) -> Unit {
  let id = register_handler(ev => {
    handler(ev.a, ev.b)
    0
  })
  ignore(gesture_connect_pressed_ext(gesture, id))
}

///| Connects the window close-request signal.
pub fn on_close_request(window : Obj, handler : () -> Unit) -> Unit {
  let id = register_handler(ev => {
    ignore(ev)
    handler()
    0
  })
  ignore(connect_close_request_ext2(window, id))
}

///| Connects a DrawArea draw callback.
pub fn on_draw(area : Obj, handler : (Int64, Int, Int) -> Unit) -> Unit {
  let id = next_handler_id.val
  next_handler_id.val += 1
  draw_handlers.set(id, handler)
  drawing_area_set_draw_ext(area, id)
}

///| Connects "value-changed" on an Adjustment.
pub fn on_value_changed(adjustment : Obj, handler : () -> Unit) -> Unit {
  let id = register_handler(ev => {
    ignore(ev)
    handler()
    0
  })
  ignore(connect_value_changed_ext(adjustment, id))
}

///| Connects an AdwAlertDialog "response"; `a` is 1 for discard, 2 for cancel.
pub fn on_alert_response(dialog : Obj, handler : (Int) -> Unit) -> Unit {
  let id = register_handler(ev => {
    handler(ev.a)
    0
  })
  ignore(connect_response_ext(dialog, id))
}

///| Connects a gesture's "released" signal.
pub fn on_gesture_released(gesture : Obj, handler : () -> Unit) -> Unit {
  let id = register_handler(ev => {
    ignore(ev)
    handler()
    0
  })
  gesture_connect_released_ext(gesture, id)
}

///| Runs `handler` once on the next main-loop idle iteration.
pub fn idle_once(handler : () -> Unit) -> Unit {
  let id = register_handler(ev => {
    ignore(ev)
    handler()
    0
  })
  idle_add_ext(id)
}

///| Runs `handler` once after `ms` milliseconds.
pub fn timeout_once(ms : Int, handler : () -> Unit) -> Unit {
  let id = register_handler(ev => {
    ignore(ev)
    handler()
    0
  })
  timeout_add_ms_ext(id, ms)
}

///| Tracks keyboard focus entering and leaving a widget.
pub fn on_focus_events(widget : Obj, on_enter : () -> Unit, on_leave : () -> Unit) -> Unit {
  let enter_id = register_handler(ev => {
    ignore(ev)
    on_enter()
    0
  })
  let leave_id = register_handler(ev => {
    ignore(ev)
    on_leave()
    0
  })
  widget_connect_focus_ext(widget, enter_id, leave_id)
}

///| Connects a text buffer's mark-set signal (selection changes).
pub fn on_mark_set(buffer : Obj, handler : () -> Unit) -> Unit {
  let id = register_handler(ev => {
    ignore(ev)
    handler()
    0
  })
  buffer_connect_mark_set_ext(buffer, id)
}


///| Connects a GObject notify::* signal (extra GParamSpec argument).
pub fn on_notify(instance : Obj, signal : String, handler : (SignalEvent) -> Unit) -> Unit {
  let id = register_handler(ev => {
    handler(ev)
    0
  })
  ignore(connect_notify_ext(instance, to_cstr(signal), id))
}
