// Public GTK4/GLib/adw API used by the Gitilante UI, as thin wrappers over
// the extern declarations. Handle types are all `Obj` (see types.mbt).

///| A libadwaita application.
pub fn adw_application(app_id : String) -> Obj {
  adw_application_new_ext(to_cstr(app_id), 0)
}

///| A plain GTK application.
pub fn gtk_application(app_id : String) -> Obj {
  gtk_application_new_ext(to_cstr(app_id), 0)
}

///| Connects a no-argument signal (`activate`, `clicked`, ...).
pub fn connect_signal(instance : Obj, signal : String, handler : (Obj) -> Unit) -> UInt64 {
  connect_noargs_ext(instance, to_cstr(signal), fn(instance, closure) { closure(instance) }, handler)
}

///| Connects the `close-request` signal; the handler runs before the window
///| closes and Gitilante never vetoes the close.
pub fn connect_close_request(instance : Obj, handler : (Obj) -> Unit) -> UInt64 {
  connect_close_request_ext(instance, fn(instance, closure) { closure(instance) }, handler)
}

///| Creates a GTK window attached to `application`.
pub fn window(application : Obj) -> Obj {
  window_new_ext(application)
}

///| Creates an AdwApplicationWindow attached to `application`.
pub fn adw_application_window(application : Obj) -> Obj {
  adw_application_window_new_ext(application)
}

pub fn window_set_title(window : Obj, title : String) -> Unit {
  window_set_title_ext(window, to_cstr(title))
}

pub fn window_set_default_size(window : Obj, width : Int, height : Int) -> Unit {
  window_set_default_size_ext(window, width, height)
}

pub fn window_present(window : Obj) -> Unit {
  window_present_ext(window)
}

pub fn window_close(window : Obj) -> Unit {
  window_close_ext(window)
}

///| Keeps the GApplication alive (default hold).
pub fn application_hold(app : Obj) -> Unit {
  g_application_hold(app)
}

///| Activates the application without running its own main loop.
pub fn application_activate(app : Obj) -> Unit {
  g_application_activate(app)
}

///| Releases one hold; when no holds remain the application stops.
pub fn application_release(app : Obj) -> Unit {
  g_application_release(app)
}

///| True when the libadwaita style manager reports a dark theme.
pub fn style_manager_is_dark() -> Bool {
  adw_style_manager_get_dark_ext()
}
///| Registers the application; must run before `application_activate`
///| outside g_application_run. False on failure (details on stderr).
pub fn application_register(app : Obj) -> Bool {
  g_application_register_ext(app)
}

pub fn window_is_active(window : Obj) -> Bool {
  window_is_active_ext(window)
}

pub fn widget_is_visible(widget : Obj) -> Bool {
  widget_get_visible_ext(widget)
}
