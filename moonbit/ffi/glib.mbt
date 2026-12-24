// Extern declarations for the GLib / GApplication shim.
extern "C" fn context_iteration(may_block : Bool) -> Unit = "gitilante_glib_context_iteration"
extern "C" fn context_wakeup() -> Unit = "gitilante_glib_context_wakeup"
extern "C" fn add_periodic_timeout() -> Unit = "gitilante_glib_add_periodic_timeout"
extern "C" fn context_pending() -> Bool = "gitilante_glib_context_pending"

#borrow(app)
extern "C" fn g_application_hold(app : Obj) -> Unit = "gitilante_g_application_hold"

#borrow(app)
extern "C" fn g_application_release(app : Obj) -> Unit = "gitilante_g_application_release"

#borrow(app)
extern "C" fn g_application_activate(app : Obj) -> Unit = "gitilante_g_application_activate"

#borrow(app)
extern "C" fn g_application_quit(app : Obj) -> Unit = "gitilante_g_application_quit"

#borrow(app)
extern "C" fn g_application_get_is_registered(app : Obj) -> Bool = "gitilante_g_application_get_is_registered"

#borrow(app)
extern "C" fn g_application_register_ext(app : Obj) -> Bool = "gitilante_g_application_register"