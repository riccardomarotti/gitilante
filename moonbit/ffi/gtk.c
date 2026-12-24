// GTK4 core shims: application, window basics, generic signal connection.
#include "shim.h"
#include <gtk/gtk.h>

// --- Generic signal connection ---

typedef struct {
  void (*function)(void *, void *);
  void *closure;
} GitilanteSignalData;

static void gitilante_signal_data_destroy(gpointer data, GClosure *closure) {
  (void)closure;
  GitilanteSignalData *sd = (GitilanteSignalData *)data;
  moonbit_decref(sd->closure);
  free(sd);
}

static void *gitilante_signal_data(void (*function)(void *, void *),
                                   void *closure) {
  // The closure arrives with #owned semantics: the C side owes exactly one
  // decref, paid by gitilante_signal_data_destroy. No incref here.
  GitilanteSignalData *sd = malloc(sizeof(GitilanteSignalData));
  sd->function = function;
  sd->closure = closure;
  return sd;
}

// Trampoline for signals without extra arguments. The instance is boxed
// into an owned MoonBit handle before invoking the trampoline function.
static void gitilante_invoke_noargs(void *instance, gpointer user_data) {
  GitilanteSignalData *sd = (GitilanteSignalData *)user_data;
  void *boxed = gitilante_box_gobject(g_object_ref(instance));
  sd->function(boxed, sd->closure);
}

uint64_t gitilante_gtk_connect_noargs(void *handle, const char *signal,
                                      void (*function)(void *, void *),
                                      void *closure) {
  return (uint64_t)g_signal_connect_data(
    gitilante_unbox(handle), signal, G_CALLBACK(gitilante_invoke_noargs),
    gitilante_signal_data(function, closure),
    (GClosureNotify)gitilante_signal_data_destroy, 0);
}

// Trampoline for close-request: (instance) -> gboolean. Gitilante never
// vetoes a close, so always return FALSE after invoking the handler.
static gboolean gitilante_invoke_close_request(void *instance,
                                               gpointer user_data) {
  GitilanteSignalData *sd = (GitilanteSignalData *)user_data;
  void *boxed = gitilante_box_gobject(g_object_ref(instance));
  sd->function(boxed, sd->closure);
  return FALSE;
}

uint64_t gitilante_gtk_connect_close_request(void *handle,
                                             void (*function)(void *, void *),
                                             void *closure) {
  return (uint64_t)g_signal_connect_data(
    gitilante_unbox(handle), "close-request",
    G_CALLBACK(gitilante_invoke_close_request),
    gitilante_signal_data(function, closure),
    (GClosureNotify)gitilante_signal_data_destroy, 0);
}

// --- Application ---

void *gitilante_gtk_application_new(const char *app_id, uint64_t flags) {
  return gitilante_box_new_gobject(
    g_object_new(gtk_application_get_type(), "application-id", app_id,
                 "flags", (GApplicationFlags)flags, NULL));
}

// --- Window basics ---

void *gitilante_gtk_window_new(void *application) {
  GtkWindow *window = g_object_new(gtk_window_get_type(), "application",
                                   gitilante_unbox(application), NULL);
  return gitilante_box_new_gobject(window);
}

void gitilante_gtk_window_set_title(void *handle, const char *title) {
  gtk_window_set_title((GtkWindow *)gitilante_unbox(handle), title);
}

void gitilante_gtk_window_set_default_size(void *handle, int32_t w, int32_t h) {
  gtk_window_set_default_size((GtkWindow *)gitilante_unbox(handle), w, h);
}

void gitilante_gtk_window_present(void *handle) {
  gtk_window_present((GtkWindow *)gitilante_unbox(handle));
}

void gitilante_gtk_window_close(void *handle) {
  gtk_window_close((GtkWindow *)gitilante_unbox(handle));
}
int32_t gitilante_gtk_window_is_active(void *handle) {
  return (int32_t)gtk_window_is_active((GtkWindow *)gitilante_unbox(handle));
}

int32_t gitilante_gtk_widget_get_visible(void *handle) {
  return (int32_t)gtk_widget_get_visible((GtkWidget *)gitilante_unbox(handle));
}
