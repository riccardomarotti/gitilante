// Extern declarations for the GTK4 shim. Extern functions are private and
// named with an `_ext` suffix; the public wrappers live in api.mbt.
// Pointer parameters are annotated #borrow (read only) or #owned (stored).

#borrow(app_id)
extern "C" fn gtk_application_new_ext(app_id : Bytes, flags : UInt64) -> Obj = "gitilante_gtk_application_new"

// Generic signal connection: the signal name is passed by the caller and
// the handler receives the emitting instance as an owned Obj handle.
// The trampoline function is closed (stateless) and borrowed; the user
// closure is stored on the C side until the handler is destroyed (#owned).
#borrow(instance, signal, function)
#owned(closure)
extern "C" fn connect_noargs_ext(
  instance : Obj,
  signal : Bytes,
  function : FuncRef[(Obj, (Obj) -> Unit) -> Unit],
  closure : (Obj) -> Unit,
) -> UInt64 = "gitilante_gtk_connect_noargs"

#borrow(instance, function)
#owned(closure)
extern "C" fn connect_close_request_ext(
  instance : Obj,
  function : FuncRef[(Obj, (Obj) -> Unit) -> Unit],
  closure : (Obj) -> Unit,
) -> UInt64 = "gitilante_gtk_connect_close_request"

// Window
#borrow(application)
extern "C" fn window_new_ext(application : Obj) -> Obj = "gitilante_gtk_window_new"
#borrow(window, title)
extern "C" fn window_set_title_ext(window : Obj, title : Bytes) -> Unit = "gitilante_gtk_window_set_title"
#borrow(window)
extern "C" fn window_set_default_size_ext(window : Obj, width : Int, height : Int) -> Unit = "gitilante_gtk_window_set_default_size"
#borrow(window)
extern "C" fn window_present_ext(window : Obj) -> Unit = "gitilante_gtk_window_present"
#borrow(window)
extern "C" fn window_close_ext(window : Obj) -> Unit = "gitilante_gtk_window_close"
#borrow(window)
extern "C" fn window_is_active_ext(window : Obj) -> Bool = "gitilante_gtk_window_is_active"

#borrow(widget)
extern "C" fn widget_get_visible_ext(widget : Obj) -> Bool = "gitilante_gtk_widget_get_visible"
