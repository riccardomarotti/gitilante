// Gitilante application entry point (MoonBit port).
// Phase 0: show a window to validate the FFI and event loop integration.

async fn main {
  @ffi.install()
  let app = @ffi.adw_application("dev.gitilante.Gitilante")
  let shown : @ref.Ref[@ffi.Obj?] = { val: None }
  let handler = fn(app) {
    let window = @ffi.adw_application_window(app)
    @ffi.window_set_title(window, "Gitilante (MoonBit port)")
    @ffi.window_set_default_size(window, 1000, 700)
    @ffi.window_present(window)
    shown.val = Some(window)
    let on_close = fn(_window) {
      println("window closed")
      @ffi.application_release(app)
    }
    ignore(@ffi.connect_close_request(window, on_close))
  }
  ignore(@ffi.connect_signal(app, "activate", handler))
  @ffi.application_hold(app)
  if !@ffi.application_register(app) {
    return
  }
  @ffi.application_activate(app)
  println("activated")
  // Verify the loop pumps GTK while parked.
  let mut tick = 0
  while tick < 6 {
    @async.sleep(500)
    tick += 1
    match shown.val {
      Some(window) =>
        println(
          "tick \{tick}: active=\{@ffi.window_is_active(window)} visible=\{@ffi.widget_is_visible(window)}",
        )
      None => println("tick \{tick}: no window yet")
    }
  }
  println("Phase 0 verification complete")
}
