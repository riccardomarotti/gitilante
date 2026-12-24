// GLib main loop integration for the MoonBit async runtime.
//
// The GTK/GLib default main context is pumped from `poll`: MoonBit async
// and GTK share the main thread. Foreign-thread wakeups go through
// `g_main_context_wakeup`, which only writes to a pipe (no MoonBit state).
//
// `install` must be called as the first statement of `async fn main`,
// before any actual async code, so the runtime picks the GLib loop up.

///| The GLib default main context as a MoonBit async external event loop.
struct GtkMainLoop {}

pub impl @extloop.ExternalEventLoop for GtkMainLoop with fn poll(
  self,
  timeout?,
) {
  // A periodic no-op timeout source guarantees that a blocking iteration
  // returns regularly, which bounds MoonBit timer latency.
  match timeout {
    Some(0) => context_iteration(false)
    _ => context_iteration(true)
  }
}

pub impl @extloop.ExternalEventLoop for GtkMainLoop with fn get_wakeup_callback_for_foreign_thread(
  _self,
) {
  // A pure C call, as required for foreign-thread wakeup.
  () => context_wakeup()
}

pub impl @extloop.ExternalEventLoop for GtkMainLoop with fn terminate(_self) {}

///| Installs the GLib main context as the async event loop and starts the
///| periodic timeout that bounds blocking iterations. Call this as the
///| first statement of `async fn main`.
pub fn install() -> Unit {
  add_periodic_timeout()
  @async.set_external_event_loop(GtkMainLoop::{})
}