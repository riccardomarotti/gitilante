// Extern declarations for the libadwaita shim.
#borrow(app_id)
extern "C" fn adw_application_new_ext(app_id : Bytes, flags : UInt64) -> Obj = "gitilante_adw_application_new"
#borrow(application)
extern "C" fn adw_application_window_new_ext(application : Obj) -> Obj = "gitilante_adw_application_window_new"
extern "C" fn adw_style_manager_get_dark_ext() -> Bool = "gitilante_adw_style_manager_get_dark"