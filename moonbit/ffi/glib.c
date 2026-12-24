// GLib main-loop integration and misc GLib helpers.
#include "shim.h"
#include <gio/gio.h>
#include <stdio.h>
#include <glib.h>

// The default main context iteration: block until an event arrives or the
// timeout source fires. `may_block` selects the blocking mode.
void gitilante_glib_context_iteration(int32_t may_block) {
  g_main_context_iteration(NULL, (gboolean)may_block);
}

// Wake the default main context from a foreign thread. Safe to call from
// any thread; performs no MoonBit operation.
void gitilante_glib_context_wakeup(void) {
  g_main_context_wakeup(NULL);
}

// Install a periodic no-op timeout so that a blocking iteration returns
// regularly even without GTK events; this bounds MoonBit timer latency.
static gboolean gitilante_periodic_noop(gpointer data) {
  (void)data;
  return G_SOURCE_CONTINUE;
}

void gitilante_glib_add_periodic_timeout(void) {
  g_timeout_add(15, gitilante_periodic_noop, NULL);
}

// Returns whether the default context still has pending events.
int32_t gitilante_glib_context_pending(void) {
  return (int32_t)g_main_context_pending(NULL);
}

// --- GApplication (gio) ---

void gitilante_g_application_hold(void *application) {
  g_application_hold((GApplication *)gitilante_unbox(application));
}

void gitilante_g_application_release(void *application) {
  g_application_release((GApplication *)gitilante_unbox(application));
}

void gitilante_g_application_activate(void *application) {
  g_application_activate((GApplication *)gitilante_unbox(application));
}

void gitilante_g_application_quit(void *application) {
  g_application_quit((GApplication *)gitilante_unbox(application));
}

int32_t gitilante_g_application_get_is_registered(void *application) {
  return (int32_t)g_application_get_is_registered((GApplication *)gitilante_unbox(application));
}
// Registers the application (required before manual activate when not
// using g_application_run). Returns 1 (true) on success; failures are
// printed to stderr and reported as 0.
// MoonBit Bool convention: 1 = true. Returns true on success.
int32_t gitilante_g_application_register(void *application) {
  GError *error = NULL;
  g_application_register((GApplication *)gitilante_unbox(application), NULL,
                         &error);
  if (error != NULL) {
    fprintf(stderr, "g_application_register: %s\n", error->message);
    g_error_free(error);
    return 0;
  }
  return 1;
}


