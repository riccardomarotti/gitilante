// Extended GTK4 / libadwaita / GtkSourceView shims for the Gitilante UI.
//
// Signal delivery: GTK signals are delivered to a single MoonBit dispatcher
// registered once at startup. Each connection stores a numeric callback id;
// the trampoline calls the dispatcher with (id, boxed_instance, text, a, b).
//
// Drawing: DrawingArea draw callbacks call a separate MoonBit dispatcher with
// the cairo_t* passed as a 64-bit integer.
#include "shim.h"
#include <adwaita.h>
#include <cairo.h>
#include <gtk/gtk.h>
#include <gtksourceview/gtksource.h>
#include <pango/pangocairo.h>
#include <stdio.h>

typedef int32_t (*GitilanteSignalFunc)(int32_t id, void *handle,
                                       moonbit_bytes_t text, int32_t a,
                                       int32_t b);
static GitilanteSignalFunc g_signal_func = NULL;

void gitilante_set_signal_func(GitilanteSignalFunc f) { g_signal_func = f; }

typedef void (*GitilanteDrawFunc)(int32_t id, int64_t cr, int32_t width,
                                  int32_t height);
static GitilanteDrawFunc g_draw_func = NULL;

void gitilante_set_draw_func(GitilanteDrawFunc f) { g_draw_func = f; }

static moonbit_bytes_t moonbit_from_cstr(const char *text) {
  if (text == NULL)
    return moonbit_make_bytes(0, 0);
  int32_t len = (int32_t)strlen(text);
  moonbit_bytes_t bytes = moonbit_make_bytes(len, 0);
  memcpy(bytes, text, len);
  return bytes;
}

// --- Generic property access ---

void gitilante_gset_str(void *handle, const char *prop, const char *value) {
  g_object_set(gitilante_unbox(handle), prop, value, NULL);
}

void gitilante_gset_str_or_null(void *handle, const char *prop,
                                const char *value) {
  g_object_set(gitilante_unbox(handle), prop, value, NULL);
}

void gitilante_gset_bool(void *handle, const char *prop, int32_t value) {
  g_object_set(gitilante_unbox(handle), prop, (gboolean)value, NULL);
}

void gitilante_gset_int(void *handle, const char *prop, int32_t value) {
  g_object_set(gitilante_unbox(handle), prop, value, NULL);
}

void gitilante_gset_double(void *handle, const char *prop, double value) {
  g_object_set(gitilante_unbox(handle), prop, value, NULL);
}

void gitilante_gset_obj(void *handle, const char *prop, void *value) {
  g_object_set(gitilante_unbox(handle), prop, gitilante_unbox(value), NULL);
}

moonbit_bytes_t gitilante_gget_str(void *handle, const char *prop) {
  char *value = NULL;
  g_object_get(gitilante_unbox(handle), prop, &value, NULL);
  moonbit_bytes_t bytes = moonbit_from_cstr(value ? value : "");
  g_free(value);
  return bytes;
}

int32_t gitilante_gget_bool(void *handle, const char *prop) {
  gboolean value = FALSE;
  g_object_get(gitilante_unbox(handle), prop, &value, NULL);
  return (int32_t)value;
}

int32_t gitilante_gget_int(void *handle, const char *prop) {
  int value = 0;
  g_object_get(gitilante_unbox(handle), prop, &value, NULL);
  return (int32_t)value;
}

// --- Generic widget operations ---

void gitilante_widget_set_visible(void *handle, int32_t visible) {
  gtk_widget_set_visible((GtkWidget *)gitilante_unbox(handle),
                         (gboolean)visible);
}

void gitilante_widget_set_hexpand(void *handle, int32_t expand) {
  gtk_widget_set_hexpand((GtkWidget *)gitilante_unbox(handle), expand);
}

void gitilante_widget_set_vexpand(void *handle, int32_t expand) {
  gtk_widget_set_vexpand((GtkWidget *)gitilante_unbox(handle), expand);
}

void gitilante_widget_set_size_request(void *handle, int32_t w, int32_t h) {
  gtk_widget_set_size_request((GtkWidget *)gitilante_unbox(handle), w, h);
}

void gitilante_widget_set_halign(void *handle, int32_t align) {
  gtk_widget_set_halign((GtkWidget *)gitilante_unbox(handle),
                        (GtkAlign)align);
}

void gitilante_widget_set_valign(void *handle, int32_t align) {
  gtk_widget_set_valign((GtkWidget *)gitilante_unbox(handle),
                        (GtkAlign)align);
}

void gitilante_widget_set_margin(void *handle, int32_t top, int32_t bottom,
                                 int32_t start, int32_t end) {
  GtkWidget *widget = (GtkWidget *)gitilante_unbox(handle);
  gtk_widget_set_margin_top(widget, top);
  gtk_widget_set_margin_bottom(widget, bottom);
  gtk_widget_set_margin_start(widget, start);
  gtk_widget_set_margin_end(widget, end);
}

void gitilante_widget_add_css_class(void *handle, const char *name) {
  gtk_widget_add_css_class((GtkWidget *)gitilante_unbox(handle), name);
}

void gitilante_widget_set_tooltip(void *handle, const char *text) {
  gtk_widget_set_tooltip_text((GtkWidget *)gitilante_unbox(handle), text);
}

void gitilante_widget_set_sensitive(void *handle, int32_t sensitive) {
  gtk_widget_set_sensitive((GtkWidget *)gitilante_unbox(handle),
                           (gboolean)sensitive);
}

void gitilante_widget_grab_focus(void *handle) {
  gtk_widget_grab_focus((GtkWidget *)gitilante_unbox(handle));
}

void gitilante_widget_queue_draw(void *handle) {
  gtk_widget_queue_draw((GtkWidget *)gitilante_unbox(handle));
}

void gitilante_widget_set_can_target(void *handle, int32_t can_target) {
  gtk_widget_set_can_target((GtkWidget *)gitilante_unbox(handle), can_target);
}

void gitilante_widget_set_focusable(void *handle, int32_t focusable) {
  gtk_widget_set_focusable((GtkWidget *)gitilante_unbox(handle), focusable);
}

void gitilante_widget_unparent(void *handle) {
  gtk_widget_unparent((GtkWidget *)gitilante_unbox(handle));
}

int32_t gitilante_widget_width(void *handle) {
  return gtk_widget_get_width((GtkWidget *)gitilante_unbox(handle));
}

int32_t gitilante_widget_height(void *handle) {
  return gtk_widget_get_height((GtkWidget *)gitilante_unbox(handle));
}

// --- Signal connection ---

typedef struct {
  int32_t id;
  int32_t kind;
} GitilanteSigData;

static void gitilante_sig_free(gpointer data, GClosure *closure) {
  (void)closure;
  free(data);
}

static void *gitilante_sig_new(int32_t id, int32_t kind) {
  GitilanteSigData *sd = malloc(sizeof(GitilanteSigData));
  sd->id = id;
  sd->kind = kind;
  return sd;
}

// kind 0: no arguments.
static void trampoline_noargs(void *instance, gpointer user_data) {
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return;
  void *boxed = gitilante_box_gobject(g_object_ref(instance));
  g_signal_func(sd->id, boxed, moonbit_from_cstr(""), 0, 0);
}

uint64_t gitilante_connect_void(void *handle, const char *signal,
                                int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), signal, G_CALLBACK(trampoline_noargs),
      gitilante_sig_new(id, 0), (GClosureNotify)gitilante_sig_free, 0);
}

// kind 2: text-bearing (entry changed/activate): pass current editable text.
static void trampoline_text(void *instance, gpointer user_data) {
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return;
  void *boxed = gitilante_box_gobject(g_object_ref(instance));
  const char *text = "";
  if (GTK_IS_EDITABLE(instance)) {
    text = gtk_editable_get_text(GTK_EDITABLE(instance));
  }
  g_signal_func(sd->id, boxed, moonbit_from_cstr(text), 0, 0);
}

uint64_t gitilante_connect_text(void *handle, const char *signal,
                                int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), signal, G_CALLBACK(trampoline_text),
      gitilante_sig_new(id, 2), (GClosureNotify)gitilante_sig_free, 0);
}

// kind 3: row selected/activated (listbox, row): pass row index or -1.
static void trampoline_row(void *instance, GtkListBoxRow *row,
                           gpointer user_data) {
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return;
  void *boxed = gitilante_box_gobject(g_object_ref(instance));
  int32_t index = row == NULL ? -1 : gtk_list_box_row_get_index(row);
  g_signal_func(sd->id, boxed, moonbit_from_cstr(""), index, 0);
}

uint64_t gitilante_connect_row_selected(void *handle, int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), "row-selected", G_CALLBACK(trampoline_row),
      gitilante_sig_new(id, 3), (GClosureNotify)gitilante_sig_free, 0);
}

uint64_t gitilante_connect_row_activated(void *handle, int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), "row-activated", G_CALLBACK(trampoline_row),
      gitilante_sig_new(id, 3), (GClosureNotify)gitilante_sig_free, 0);
}

// kind 4: gesture pressed: (gesture, n_press, x, y) -> x, y as ints.
static void trampoline_gesture_pressed(GtkGestureClick *gesture, int n_press,
                                       double x, double y, gpointer user_data) {
  (void)n_press;
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return;
  void *boxed = gitilante_box_gobject(g_object_ref(gesture));
  g_signal_func(sd->id, boxed, moonbit_from_cstr(""), (int32_t)x, (int32_t)y);
}

uint64_t gitilante_gesture_connect_pressed(void *handle, int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), "pressed",
      G_CALLBACK(trampoline_gesture_pressed), gitilante_sig_new(id, 4),
      (GClosureNotify)gitilante_sig_free, 0);
}

// kind 5: close-request on a window: always allows the close.
static gboolean trampoline_close_request(void *instance, gpointer user_data) {
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return FALSE;
  void *boxed = gitilante_box_gobject(g_object_ref(instance));
  g_signal_func(sd->id, boxed, moonbit_from_cstr(""), 0, 0);
  return FALSE;
}

uint64_t gitilante_connect_close_request(void *handle, int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), "close-request",
      G_CALLBACK(trampoline_close_request), gitilante_sig_new(id, 5),
      (GClosureNotify)gitilante_sig_free, 0);
}

// kind 6: key-pressed on a widget controller: (controller, keyval, keycode,
// state) -> bool (TRUE stops propagation).
static gboolean trampoline_key_pressed(void *controller, guint keyval,
                                       guint keycode, GdkModifierType state,
                                       gpointer user_data) {
  (void)keycode;
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return FALSE;
  void *boxed = gitilante_box_gobject(g_object_ref(controller));
  return (gboolean)g_signal_func(sd->id, boxed, moonbit_from_cstr(""), (int32_t)keyval,
                                 (int32_t)state);
}

uint64_t gitilante_connect_key_pressed(void *handle, int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), "key-pressed",
      G_CALLBACK(trampoline_key_pressed), gitilante_sig_new(id, 6),
      (GClosureNotify)gitilante_sig_free, 0);
}

// kind 7: adjustment value-changed.
uint64_t gitilante_connect_value_changed(void *handle, int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), "value-changed", G_CALLBACK(trampoline_noargs),
      gitilante_sig_new(id, 7), (GClosureNotify)gitilante_sig_free, 0);
}

// kind 8: alert dialog response: (dialog, response) -> a = response.
static void trampoline_response(AdwAlertDialog *dialog, const char *response,
                                gpointer user_data) {
  (void)dialog;
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return;
  int32_t value = 0;
  if (strcmp(response, "discard") == 0)
    value = 1;
  else if (strcmp(response, "cancel") == 0)
    value = 2;
  g_signal_func(sd->id, NULL, moonbit_from_cstr(""), value, 0);
}

uint64_t gitilante_connect_response(void *handle, int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), "response", G_CALLBACK(trampoline_response),
      gitilante_sig_new(id, 8), (GClosureNotify)gitilante_sig_free, 0);
}

static void gitilante_sig_free_data(gpointer data) { free(data); }

// --- Drawing ---

static void trampoline_draw(GtkDrawingArea *area, cairo_t *cr, int width,
                            int height, gpointer user_data) {
  (void)area;
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_draw_func == NULL)
    return;
  g_draw_func(sd->id, (int64_t)(intptr_t)cr, width, height);
}

void gitilante_drawing_area_set_draw(void *handle, int32_t id) {
  gtk_drawing_area_set_draw_func(
      (GtkDrawingArea *)gitilante_unbox(handle), trampoline_draw,
      gitilante_sig_new(id, 9), (GDestroyNotify)gitilante_sig_free_data);
}

// --- Widget constructors ---

void *gitilante_box_new(int32_t orientation, int32_t spacing) {
  return gitilante_box_new_gobject(
      g_object_new(gtk_box_get_type(), "orientation", orientation, "spacing",
                   spacing, NULL));
}

void gitilante_box_append(void *box, void *child) {
  gtk_box_append((GtkBox *)gitilante_unbox(box), (GtkWidget *)gitilante_unbox(child));
}

void gitilante_box_remove(void *box, void *child) {
  gtk_box_remove((GtkBox *)gitilante_unbox(box), (GtkWidget *)gitilante_unbox(child));
}

void *gitilante_label_new_bytes(const char *text) {
  return gitilante_box_new_gobject(
      g_object_new(gtk_label_get_type(), "label", text ? text : "", NULL));
}

void gitilante_label_set_text(void *handle, const char *text) {
  gtk_label_set_text((GtkLabel *)gitilante_unbox(handle), text ? text : "");
}

void gitilante_label_set_xalign(void *handle, double align) {
  gtk_label_set_xalign((GtkLabel *)gitilante_unbox(handle), (float)align);
}

void gitilante_label_set_ellipsize(void *handle, int32_t mode) {
  gtk_label_set_ellipsize((GtkLabel *)gitilante_unbox(handle),
                          (PangoEllipsizeMode)mode);
}

void gitilante_label_set_max_width_chars(void *handle, int32_t chars) {
  gtk_label_set_max_width_chars((GtkLabel *)gitilante_unbox(handle), chars);
}

void gitilante_label_set_wrap(void *handle, int32_t wrap) {
  gtk_label_set_wrap((GtkLabel *)gitilante_unbox(handle), (gboolean)wrap);
}

void *gitilante_button_new_label(const char *label) {
  return gitilante_box_new_gobject(
      g_object_new(gtk_button_get_type(), "label", label ? label : "", NULL));
}

void *gitilante_button_new_icon(const char *icon) {
  GtkWidget *button = gtk_button_new_from_icon_name(icon);
  return gitilante_box_new_gobject(button);
}

void gitilante_button_set_label(void *handle, const char *label) {
  gtk_button_set_label((GtkButton *)gitilante_unbox(handle), label ? label : "");
}

void *gitilante_image_new_icon(const char *icon) {
  return gitilante_box_new_gobject(gtk_image_new_from_icon_name(icon));
}

void *gitilante_spinner_new(void) {
  return gitilante_box_new_gobject(gtk_spinner_new());
}

void gitilante_spinner_start(void *handle) {
  gtk_spinner_start((GtkSpinner *)gitilante_unbox(handle));
}

void gitilante_spinner_stop(void *handle) {
  gtk_spinner_stop((GtkSpinner *)gitilante_unbox(handle));
}

void *gitilante_scrolled_window_new(void) {
  return gitilante_box_new_gobject(gtk_scrolled_window_new());
}

void gitilante_scrolled_window_set_child(void *handle, void *child) {
  gtk_scrolled_window_set_child((GtkScrolledWindow *)gitilante_unbox(handle),
                                (GtkWidget *)gitilante_unbox(child));
}

void gitilante_scrolled_window_set_policy(void *handle, int32_t h, int32_t v) {
  gtk_scrolled_window_set_policy((GtkScrolledWindow *)gitilante_unbox(handle),
                                 (GtkPolicyType)h, (GtkPolicyType)v);
}

void *gitilante_scrolled_window_get_vadjustment(void *handle) {
  GtkAdjustment *adj = gtk_scrolled_window_get_vadjustment(
      (GtkScrolledWindow *)gitilante_unbox(handle));
  return gitilante_box_gobject(g_object_ref(adj));
}

double gitilante_adjustment_get_value(void *handle) {
  return gtk_adjustment_get_value((GtkAdjustment *)gitilante_unbox(handle));
}

double gitilante_adjustment_get_upper(void *handle) {
  return gtk_adjustment_get_upper((GtkAdjustment *)gitilante_unbox(handle));
}

void *gitilante_paned_new(int32_t orientation) {
  return gitilante_box_new_gobject(g_object_new(gtk_paned_get_type(), "orientation", orientation, NULL));
}

void gitilante_paned_set_start_child(void *handle, void *child) {
  gtk_paned_set_start_child((GtkPaned *)gitilante_unbox(handle),
                            (GtkWidget *)gitilante_unbox(child));
}

void gitilante_paned_set_end_child(void *handle, void *child) {
  gtk_paned_set_end_child((GtkPaned *)gitilante_unbox(handle),
                          (GtkWidget *)gitilante_unbox(child));
}

void gitilante_paned_set_position(void *handle, int32_t position) {
  gtk_paned_set_position((GtkPaned *)gitilante_unbox(handle), position);
}

void gitilante_paned_set_resize_start_child(void *handle, int32_t resize) {
  gtk_paned_set_resize_start_child((GtkPaned *)gitilante_unbox(handle), resize);
}

void gitilante_paned_set_shrink_start_child(void *handle, int32_t shrink) {
  gtk_paned_set_shrink_start_child((GtkPaned *)gitilante_unbox(handle), shrink);
}

void *gitilante_listbox_new(void) {
  return gitilante_box_new_gobject(gtk_list_box_new());
}

void gitilante_listbox_set_selection_mode(void *handle, int32_t mode) {
  gtk_list_box_set_selection_mode((GtkListBox *)gitilante_unbox(handle),
                                  (GtkSelectionMode)mode);
}

void gitilante_listbox_set_activate_on_single_click(void *handle,
                                                    int32_t single) {
  gtk_list_box_set_activate_on_single_click((GtkListBox *)gitilante_unbox(handle),
                                            single);
}

void gitilante_listbox_append(void *handle, void *row) {
  gtk_list_box_append((GtkListBox *)gitilante_unbox(handle),
                      (GtkWidget *)gitilante_unbox(row));
}

void gitilante_listbox_remove(void *handle, void *row) {
  gtk_list_box_remove((GtkListBox *)gitilante_unbox(handle),
                      (GtkWidget *)gitilante_unbox(row));
}

void *gitilante_listbox_row_at_index(void *handle, int32_t index) {
  GtkListBoxRow *row =
      gtk_list_box_get_row_at_index((GtkListBox *)gitilante_unbox(handle), index);
  if (row == NULL)
    return NULL;
  return gitilante_box_gobject(g_object_ref(row));
}

int32_t gitilante_listbox_row_count(void *handle) {
  int count = 0;
  GtkListBoxRow *row = gtk_list_box_get_row_at_index((GtkListBox *)gitilante_unbox(handle), 0);
  while (row != NULL) {
    count++;
    row = gtk_list_box_get_row_at_index((GtkListBox *)gitilante_unbox(handle), count);
  }
  return count;
}


void gitilante_listbox_unselect_all(void *handle) {
  gtk_list_box_unselect_all((GtkListBox *)gitilante_unbox(handle));
}

void *gitilante_listbox_row_new(void) {
  return gitilante_box_new_gobject(gtk_list_box_row_new());
}

void gitilante_listbox_row_set_child(void *handle, void *child) {
  gtk_list_box_row_set_child((GtkListBoxRow *)gitilante_unbox(handle),
                             (GtkWidget *)gitilante_unbox(child));
}

void *gitilante_entry_new(void) {
  return gitilante_box_new_gobject(g_object_new(gtk_entry_get_type(), NULL));
}

void *gitilante_search_entry_new(void) {
  return gitilante_box_new_gobject(g_object_new(gtk_search_entry_get_type(), NULL));
}

void gitilante_entry_set_placeholder(void *handle, const char *text) {
  GtkWidget *widget = (GtkWidget *)gitilante_unbox(handle);
  if (GTK_IS_SEARCH_ENTRY(widget)) {
    gtk_search_entry_set_placeholder_text(GTK_SEARCH_ENTRY(widget), text);
  } else {
    gtk_entry_set_placeholder_text(GTK_ENTRY(widget), text);
  }
}

moonbit_bytes_t gitilante_editable_get_text(void *handle) {
  const char *text = gtk_editable_get_text((GtkEditable *)gitilante_unbox(handle));
  return moonbit_from_cstr(text);
}

void gitilante_editable_set_text(void *handle, const char *text) {
  gtk_editable_set_text((GtkEditable *)gitilante_unbox(handle), text ? text : "");
}

// --- Text buffers, views, source views ---

void *gitilante_text_buffer_new(void) {
  return gitilante_box_new_gobject(gtk_text_buffer_new(NULL));
}

void *gitilante_text_view_new(void) {
  return gitilante_box_new_gobject(gtk_text_view_new());
}

void *gitilante_source_view_new_with_buffer(void *buffer) {
  GtkWidget *view = gtk_source_view_new_with_buffer((GtkSourceBuffer *)gitilante_unbox(buffer));
  return gitilante_box_new_gobject(view);
}

void *gitilante_source_buffer_new(void) {
  return gitilante_box_new_gobject(gtk_source_buffer_new(NULL));
}

void gitilante_text_view_set_buffer(void *handle, void *buffer) {
  gtk_text_view_set_buffer((GtkTextView *)gitilante_unbox(handle),
                           (GtkTextBuffer *)gitilante_unbox(buffer));
}

void gitilante_text_view_set_editable(void *handle, int32_t editable) {
  gtk_text_view_set_editable((GtkTextView *)gitilante_unbox(handle), editable);
}

void gitilante_text_view_set_monospace(void *handle, int32_t mono) {
  gtk_text_view_set_monospace((GtkTextView *)gitilante_unbox(handle), mono);
}

void gitilante_text_view_set_cursor_visible(void *handle, int32_t visible) {
  gtk_text_view_set_cursor_visible((GtkTextView *)gitilante_unbox(handle), visible);
}

void gitilante_text_view_set_wrap_mode(void *handle, int32_t mode) {
  gtk_text_view_set_wrap_mode((GtkTextView *)gitilante_unbox(handle), (GtkWrapMode)mode);
}

void gitilante_text_view_set_margins(void *handle, int32_t left, int32_t right,
                                     int32_t top, int32_t bottom) {
  GtkTextView *view = (GtkTextView *)gitilante_unbox(handle);
  gtk_text_view_set_left_margin(view, left);
  gtk_text_view_set_right_margin(view, right);
  gtk_text_view_set_top_margin(view, top);
  gtk_text_view_set_bottom_margin(view, bottom);
}

void gitilante_text_view_set_pixels(void *handle, int32_t above, int32_t below) {
  GtkTextView *view = (GtkTextView *)gitilante_unbox(handle);
  gtk_text_view_set_pixels_above_lines(view, above);
  gtk_text_view_set_pixels_below_lines(view, below);
}

void gitilante_text_view_set_accepts_tab(void *handle, int32_t accepts) {
  gtk_text_view_set_accepts_tab((GtkTextView *)gitilante_unbox(handle), accepts);
}

void gitilante_text_view_set_highlight_current_line(void *handle, int32_t on) {
  gtk_source_view_set_highlight_current_line((GtkSourceView *)gitilante_unbox(handle), on);
}

void gitilante_text_view_scroll_to_mark(void *handle, void *buffer, const char *mark_name,
                                        double yalign) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(buffer);
  GtkTextMark *mark = gtk_text_buffer_get_mark(buf, mark_name);
  if (mark == NULL) {
    mark = gtk_text_buffer_create_mark(buf, mark_name, NULL, FALSE);
  }
  gtk_text_view_scroll_to_mark((GtkTextView *)gitilante_unbox(handle), mark, 0.1, TRUE, 0.0, yalign);
}

void gitilante_text_view_scroll_to_line(void *handle, void *buffer, int32_t line) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(buffer);
  GtkTextIter iter;
  gtk_text_buffer_get_iter_at_line(buf, &iter, line);
  gtk_text_buffer_place_cursor(buf, &iter);
  GtkTextMark *mark = gtk_text_buffer_get_mark(buf, "insert");
  if (mark != NULL) {
    gtk_text_view_scroll_to_mark((GtkTextView *)gitilante_unbox(handle), mark, 0.1, TRUE, 0.0, 0.3);
  }
}

void gitilante_buffer_set_text(void *handle, moonbit_bytes_t bytes) {
  int32_t len = bytes == NULL ? 0 : Moonbit_array_length(bytes);
  // Strings cross as NUL-terminated UTF-8; drop the terminator while keeping
  // any embedded NUL bytes intact (binary conflict previews).
  if (len > 0 && bytes[len - 1] == 0)
    len--;
  gtk_text_buffer_set_text((GtkTextBuffer *)gitilante_unbox(handle),
                           (const char *)bytes, len);
}

moonbit_bytes_t gitilante_buffer_get_text(void *handle) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  gtk_text_buffer_get_bounds(buf, &start, &end);
  char *text = gtk_text_buffer_get_text(buf, &start, &end, TRUE);
  moonbit_bytes_t bytes = moonbit_from_cstr(text);
  g_free(text);
  return bytes;
}

int32_t gitilante_buffer_line_count(void *handle) {
  return gtk_text_buffer_get_line_count((GtkTextBuffer *)gitilante_unbox(handle));
}

void gitilante_text_buffer_remove_all_tags(void *handle) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  gtk_text_buffer_get_bounds(buf, &start, &end);
  gtk_text_buffer_remove_all_tags(buf, &start, &end);
}

void *gitilante_text_buffer_create_tag(void *handle, const char *name) {
  return gitilante_box_new_gobject(
      gtk_text_buffer_create_tag((GtkTextBuffer *)gitilante_unbox(handle), name, NULL));
}

void gitilante_tag_set_str(void *handle, const char *prop, const char *value) {
  g_object_set(gitilante_unbox(handle), prop, value, NULL);
}

void gitilante_tag_set_bool(void *handle, const char *prop, int32_t value) {
  g_object_set(gitilante_unbox(handle), prop, (gboolean)value, NULL);
}

void gitilante_tag_set_int(void *handle, const char *prop, int32_t value) {
  g_object_set(gitilante_unbox(handle), prop, value, NULL);
}

void gitilante_tag_set_rgb(void *handle, const char *prop, double r, double g, double b) {
  GdkRGBA color = {r, g, b, 1.0};
  g_object_set(gitilante_unbox(handle), prop, &color, NULL);
}

// Applies a tag to the [start_char, end_char) character range.
void gitilante_buffer_apply_tag_chars(void *handle, void *tag, int32_t start_char, int32_t end_char) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  gtk_text_buffer_get_iter_at_offset(buf, &start, start_char);
  gtk_text_buffer_get_iter_at_offset(buf, &end, end_char);
  gtk_text_buffer_apply_tag(buf, (GtkTextTag *)gitilante_unbox(tag), &start, &end);
}

void gitilante_buffer_apply_tag_line(void *handle, void *tag, int32_t line) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  gtk_text_buffer_get_iter_at_line(buf, &start, line);
  end = start;
  if (!gtk_text_iter_ends_line(&end)) {
    gtk_text_iter_forward_to_line_end(&end);
  }
  gtk_text_buffer_apply_tag(buf, (GtkTextTag *)gitilante_unbox(tag), &start, &end);
}

void gitilante_buffer_insert_at_end(void *handle, const char *text, void *tag) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter end;
  gtk_text_buffer_get_end_iter(buf, &end);
  if (tag == NULL) {
    gtk_text_buffer_insert(buf, &end, text, -1);
  } else {
    gtk_text_buffer_insert_with_tags(buf, &end, text, -1, (GtkTextTag *)gitilante_unbox(tag), NULL);
  }
}

// --- Syntax highlighting ---

void gitilante_source_buffer_set_language_for_path(void *buffer, const char *path) {
  GtkSourceLanguageManager *manager = gtk_source_language_manager_get_default();
  GtkSourceLanguage *language =
      gtk_source_language_manager_guess_language(manager, path, NULL);
  gtk_source_buffer_set_language((GtkSourceBuffer *)gitilante_unbox(buffer), language);
}

void gitilante_source_buffer_set_highlight(void *buffer, int32_t highlight) {
  gtk_source_buffer_set_highlight_syntax((GtkSourceBuffer *)gitilante_unbox(buffer), highlight);
}

void gitilante_source_buffer_set_scheme_for_dark(void *buffer, int32_t dark) {
  GtkSourceStyleSchemeManager *manager = gtk_source_style_scheme_manager_get_default();
  GtkSourceStyleScheme *scheme =
      gtk_source_style_scheme_manager_get_scheme(manager, dark ? "Adwaita-dark" : "Adwaita");
  gtk_source_buffer_set_style_scheme((GtkSourceBuffer *)gitilante_unbox(buffer), scheme);
}

// --- Dialogs, toasts, clipboard, CSS ---

bool gitilante_style_dark(void) {
  AdwStyleManager *manager = adw_style_manager_get_default();
  return adw_style_manager_get_dark(manager);
}

void *gitilante_alert_dialog_new(const char *heading, const char *body,
                                 const char *confirm, const char *cancel) {
  AdwDialog *dialog = adw_alert_dialog_new(heading, body);
  if (confirm != NULL)
    adw_alert_dialog_add_responses(ADW_ALERT_DIALOG(dialog), "discard", confirm, "cancel", cancel, NULL);
  adw_alert_dialog_set_close_response(ADW_ALERT_DIALOG(dialog), "cancel");
  adw_alert_dialog_set_response_appearance(ADW_ALERT_DIALOG(dialog), "discard",
                                           ADW_RESPONSE_DESTRUCTIVE);
  return gitilante_box_new_gobject(dialog);
}

void gitilante_alert_dialog_choose(void *dialog, void *parent) {
  adw_alert_dialog_choose(ADW_ALERT_DIALOG(gitilante_unbox(dialog)), GTK_WIDGET(gitilante_unbox(parent)), NULL, NULL, NULL);
}

void *gitilante_dialog_new(void) {
  return gitilante_box_new_gobject(adw_dialog_new());
}

void gitilante_dialog_set_child(void *dialog, void *child) {
  adw_dialog_set_child(ADW_DIALOG(gitilante_unbox(dialog)), GTK_WIDGET(gitilante_unbox(child)));
}

void gitilante_dialog_set_title(void *dialog, const char *title) {
  adw_dialog_set_title(ADW_DIALOG(gitilante_unbox(dialog)), title);
}

void gitilante_dialog_set_size(void *dialog, int32_t width, int32_t height) {
  adw_dialog_set_content_width(ADW_DIALOG(gitilante_unbox(dialog)), width);
  adw_dialog_set_content_height(ADW_DIALOG(gitilante_unbox(dialog)), height);
}

void gitilante_dialog_present(void *dialog, void *parent) {
  adw_dialog_present(ADW_DIALOG(gitilante_unbox(dialog)), GTK_WIDGET(gitilante_unbox(parent)));
}

void gitilante_dialog_close(void *dialog) {
  adw_dialog_close(ADW_DIALOG(gitilante_unbox(dialog)));
}

void *gitilante_toolbar_view_new(void) {
  return gitilante_box_new_gobject(adw_toolbar_view_new());
}

void gitilante_toolbar_view_add_top_bar(void *handle, void *widget) {
  adw_toolbar_view_add_top_bar(ADW_TOOLBAR_VIEW(gitilante_unbox(handle)),
                               GTK_WIDGET(gitilante_unbox(widget)));
}

void gitilante_toolbar_view_set_content(void *handle, void *widget) {
  adw_toolbar_view_set_content(ADW_TOOLBAR_VIEW(gitilante_unbox(handle)),
                               GTK_WIDGET(gitilante_unbox(widget)));
}

void *gitilante_header_bar_new(void) {
  return gitilante_box_new_gobject(adw_header_bar_new());
}

void gitilante_header_bar_pack_start(void *handle, void *widget) {
  adw_header_bar_pack_start(ADW_HEADER_BAR(gitilante_unbox(handle)),
                            GTK_WIDGET(gitilante_unbox(widget)));
}

void gitilante_header_bar_pack_end(void *handle, void *widget) {
  adw_header_bar_pack_end(ADW_HEADER_BAR(gitilante_unbox(handle)),
                          GTK_WIDGET(gitilante_unbox(widget)));
}

void gitilante_header_bar_set_title_widget(void *handle, void *widget) {
  adw_header_bar_set_title_widget(ADW_HEADER_BAR(gitilante_unbox(handle)),
                                  GTK_WIDGET(gitilante_unbox(widget)));
}

void *gitilante_window_title_new(const char *title, const char *subtitle) {
  return gitilante_box_new_gobject(adw_window_title_new(title, subtitle));
}

void gitilante_window_title_set_title(void *handle, const char *title) {
  adw_window_title_set_title(ADW_WINDOW_TITLE(gitilante_unbox(handle)), title);
}

void gitilante_window_title_set_subtitle(void *handle, const char *subtitle) {
  adw_window_title_set_subtitle(ADW_WINDOW_TITLE(gitilante_unbox(handle)), subtitle);
}

void *gitilante_toast_overlay_new(void) {
  return gitilante_box_new_gobject(adw_toast_overlay_new());
}

void gitilante_toast_overlay_set_child(void *handle, void *child) {
  adw_toast_overlay_set_child(ADW_TOAST_OVERLAY(gitilante_unbox(handle)),
                              GTK_WIDGET(gitilante_unbox(child)));
}

void gitilante_toast_overlay_add_toast(void *handle, const char *message,
                                      int32_t timeout_seconds) {
  AdwToast *toast = adw_toast_new(message);
  if (timeout_seconds > 0) {
    adw_toast_set_timeout(toast, (guint)timeout_seconds);
  }
  adw_toast_overlay_add_toast(ADW_TOAST_OVERLAY(gitilante_unbox(handle)), toast);
}

void *gitilante_gesture_click_new(void) {
  return gitilante_box_new_gobject(gtk_gesture_click_new());
}

void gitilante_gesture_set_button(void *handle, int32_t button) {
  gtk_gesture_single_set_button((GtkGestureSingle *)gitilante_unbox(handle), button);
}

void gitilante_gesture_click_set_propagation(void *handle, int32_t phase) {
  gtk_event_controller_set_propagation_phase((GtkEventController *)gitilante_unbox(handle),
                                             (GtkPropagationPhase)phase);
}

void gitilante_widget_add_controller(void *handle, void *controller) {
  gtk_widget_add_controller((GtkWidget *)gitilante_unbox(handle),
                            (GtkEventController *)gitilante_unbox(controller));
}

void *gitilante_event_controller_key_new(void) {
  return gitilante_box_new_gobject(gtk_event_controller_key_new());
}

void *gitilante_drawing_area_new(void) {
  return gitilante_box_new_gobject(gtk_drawing_area_new());
}

void gitilante_drawing_area_set_content_width(void *handle, int32_t width) {
  gtk_drawing_area_set_content_width((GtkDrawingArea *)gitilante_unbox(handle), width);
}

void gitilante_clipboard_set_text(const char *text) {
  GdkDisplay *display = gdk_display_get_default();
  if (display == NULL)
    return;
  GdkClipboard *clipboard = gdk_display_get_clipboard(display);
  gdk_clipboard_set_text(clipboard, text);
}

void gitilante_add_css(const char *css) {
  GtkCssProvider *provider = gtk_css_provider_new();
  gtk_css_provider_load_from_string(provider, css);
  GdkDisplay *display = gdk_display_get_default();
  if (display != NULL) {
    gtk_style_context_add_provider_for_display(
        display, GTK_STYLE_PROVIDER(provider), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
  }
  g_object_unref(provider);
}

void gitilante_window_set_content(void *window, void *content) {
  adw_application_window_set_content((AdwApplicationWindow *)gitilante_unbox(window),
                                     GTK_WIDGET(gitilante_unbox(content)));
}

void gitilante_window_set_default_size_ext(void *window, int32_t w, int32_t h) {
  gtk_window_set_default_size((GtkWindow *)gitilante_unbox(window), w, h);
}

void gitilante_widget_add_tick_cb_not_used(void) {}

void gitilante_window_is_active_connect(void *window, int32_t id);

void gitilante_window_is_active_connect(void *window, int32_t id) {
  (void)window;
  (void)id;
}

// --- Cairo drawing helpers ---

static cairo_t *as_cr(int64_t value) { return (cairo_t *)(intptr_t)value; }

void gitilante_cairo_set_color(int64_t cr, double r, double g, double b, double a) {
  cairo_set_source_rgba(as_cr(cr), r, g, b, a);
}

void gitilante_cairo_set_line_width(int64_t cr, double width) {
  cairo_set_line_width(as_cr(cr), width);
}

void gitilante_cairo_set_line_cap(int64_t cr, int32_t cap) {
  cairo_set_line_cap(as_cr(cr), (cairo_line_cap_t)cap);
}

void gitilante_cairo_set_line_join(int64_t cr, int32_t join) {
  cairo_set_line_join(as_cr(cr), (cairo_line_join_t)join);
}

void gitilante_cairo_new_path(int64_t cr) { cairo_new_path(as_cr(cr)); }

void gitilante_cairo_move_to(int64_t cr, double x, double y) {
  cairo_move_to(as_cr(cr), x, y);
}

void gitilante_cairo_line_to(int64_t cr, double x, double y) {
  cairo_line_to(as_cr(cr), x, y);
}

void gitilante_cairo_stroke(int64_t cr) { cairo_stroke(as_cr(cr)); }

void gitilante_cairo_fill(int64_t cr) { cairo_fill(as_cr(cr)); }

void gitilante_cairo_rectangle(int64_t cr, double x, double y, double w, double h) {
  cairo_rectangle(as_cr(cr), x, y, w, h);
}

void gitilante_cairo_arc(int64_t cr, double x, double y, double r) {
  cairo_arc(as_cr(cr), x, y, r, 0.0, 6.283185307179586);
}

// Draws a short text label at baseline (x, y) with the given font size.
void gitilante_cairo_draw_text(int64_t cr, double x, double y, const char *text,
                               double font_size, double r, double g, double b, double a) {
  cairo_t *context = as_cr(cr);
  PangoLayout *layout = pango_cairo_create_layout(context);
  PangoFontDescription *font = pango_font_description_from_string("Monospace");
  pango_font_description_set_absolute_size(font, font_size * PANGO_SCALE);
  pango_layout_set_font_description(layout, font);
  pango_layout_set_text(layout, text ? text : "", -1);
  cairo_set_source_rgba(context, r, g, b, a);
  cairo_move_to(context, x, y);
  pango_cairo_show_layout(context, layout);
  pango_font_description_free(font);
  g_object_unref(layout);
}

// Measures the pixel width of a text run in the given font size.
double gitilante_cairo_text_width(int64_t cr, const char *text, double font_size) {
  cairo_t *context = as_cr(cr);
  PangoLayout *layout = pango_cairo_create_layout(context);
  PangoFontDescription *font = pango_font_description_from_string("Monospace");
  pango_font_description_set_absolute_size(font, font_size * PANGO_SCALE);
  pango_layout_set_font_description(layout, font);
  pango_layout_set_text(layout, text ? text : "", -1);
  int width = 0;
  int height = 0;
  pango_layout_get_pixel_size(layout, &width, &height);
  pango_font_description_free(font);
  g_object_unref(layout);
  return (double)width;
}

// Position of a row within the listbox coordinate space: y and height.
void gitilante_listbox_row_bounds(void *list_handle, int32_t index, double *out_y,
                                  double *out_height) {
  *out_y = 0;
  *out_height = 0;
  GtkListBox *list = (GtkListBox *)gitilante_unbox(list_handle);
  GtkListBoxRow *row = gtk_list_box_get_row_at_index(list, index);
  if (row == NULL)
    return;
  graphene_rect_t bounds;
  if (!gtk_widget_compute_bounds(GTK_WIDGET(row), GTK_WIDGET(list), &bounds))
    return;
  *out_y = (double)bounds.origin.y;
  *out_height = (double)bounds.size.height;
}

// --- Phase 6 additions ---

void gitilante_widget_set_width_request(void *handle, int32_t width) {
  gtk_widget_set_size_request((GtkWidget *)gitilante_unbox(handle), width, -1);
}

void gitilante_label_set_selectable(void *handle, int32_t selectable) {
  gtk_label_set_selectable((GtkLabel *)gitilante_unbox(handle), selectable);
}

void gitilante_button_set_has_frame(void *handle, int32_t frame) {
  gtk_button_set_has_frame((GtkButton *)gitilante_unbox(handle), frame);
}



void *gitilante_toggle_button_new_label(const char *label) {
  return gitilante_box_new_gobject(g_object_new(gtk_toggle_button_get_type(), "label", label ? label : "", NULL));
}

void gitilante_toggle_button_set_group(void *handle, void *other) {
  gtk_toggle_button_set_group((GtkToggleButton *)gitilante_unbox(handle),
                              (GtkToggleButton *)gitilante_unbox(other));
}

void gitilante_toggle_button_set_active(void *handle, int32_t active) {
  gtk_toggle_button_set_active((GtkToggleButton *)gitilante_unbox(handle), active);
}

int32_t gitilante_toggle_button_get_active(void *handle) {
  return gtk_toggle_button_get_active((GtkToggleButton *)gitilante_unbox(handle));
}

void *gitilante_flow_box_new(void) {
  return gitilante_box_new_gobject(gtk_flow_box_new());
}

void gitilante_flow_box_set_column_mode(void *handle) {
  GtkFlowBox *box = (GtkFlowBox *)gitilante_unbox(handle);
  gtk_flow_box_set_selection_mode(box, GTK_SELECTION_NONE);
  gtk_flow_box_set_min_children_per_line(box, 1);
  gtk_flow_box_set_max_children_per_line(box, 100);
  gtk_flow_box_set_row_spacing(box, 2);
  gtk_flow_box_set_column_spacing(box, 4);
  gtk_flow_box_set_homogeneous(box, FALSE);
}

void gitilante_flow_box_insert(void *handle, void *child, int32_t position) {
  gtk_flow_box_insert((GtkFlowBox *)gitilante_unbox(handle),
                      (GtkWidget *)gitilante_unbox(child), position);
}

int32_t gitilante_flow_box_is_empty(void *handle) {
  return gtk_widget_get_first_child((GtkWidget *)gitilante_unbox(handle)) == NULL;
}

void *gitilante_overlay_new(void) {
  return gitilante_box_new_gobject(gtk_overlay_new());
}

void gitilante_overlay_set_child(void *handle, void *child) {
  gtk_overlay_set_child((GtkOverlay *)gitilante_unbox(handle), (GtkWidget *)gitilante_unbox(child));
}

void gitilante_overlay_add_overlay(void *handle, void *child) {
  gtk_overlay_add_overlay((GtkOverlay *)gitilante_unbox(handle), (GtkWidget *)gitilante_unbox(child));
}

void gitilante_listbox_select_row(void *handle, void *row) {
  gtk_list_box_select_row((GtkListBox *)gitilante_unbox(handle),
                          (GtkListBoxRow *)gitilante_unbox(row));
}

void *gitilante_listbox_get_selected_row(void *handle) {
  GtkListBoxRow *row = gtk_list_box_get_selected_row((GtkListBox *)gitilante_unbox(handle));
  if (row == NULL)
    return NULL;
  return gitilante_box_gobject(g_object_ref(row));
}

int32_t gitilante_listbox_row_get_index(void *handle) {
  return gtk_list_box_row_get_index((GtkListBoxRow *)gitilante_unbox(handle));
}

void gitilante_listbox_row_set_activatable(void *handle, int32_t activatable) {
  gtk_list_box_row_set_activatable((GtkListBoxRow *)gitilante_unbox(handle), activatable);
}

void gitilante_listbox_row_set_selectable(void *handle, int32_t selectable) {
  gtk_list_box_row_set_selectable((GtkListBoxRow *)gitilante_unbox(handle), selectable);
}

double gitilante_adjustment_get_page_size(void *handle) {
  return gtk_adjustment_get_page_size((GtkAdjustment *)gitilante_unbox(handle));
}

double gitilante_adjustment_get_lower(void *handle) {
  return gtk_adjustment_get_lower((GtkAdjustment *)gitilante_unbox(handle));
}

void gitilante_adjustment_set_value(void *handle, double value) {
  gtk_adjustment_set_value((GtkAdjustment *)gitilante_unbox(handle), value);
}

void gitilante_listbox_row_bounds(void *list_handle, int32_t index, double *out_y, double *out_height);

double gitilante_listbox_row_y(void *list_handle, int32_t index) {
  double y = 0, h = 0;
  gitilante_listbox_row_bounds(list_handle, index, &y, &h);
  return y;
}

double gitilante_listbox_row_height(void *list_handle, int32_t index) {
  double y = 0, h = 0;
  gitilante_listbox_row_bounds(list_handle, index, &y, &h);
  return h;
}

static void trampoline_mark_set(void *instance, void *iter, void *mark, gpointer user_data);

void gitilante_buffer_connect_mark_set(void *handle, int32_t id) {
  g_signal_connect_data(gitilante_unbox(handle), "mark-set", G_CALLBACK(trampoline_mark_set),
                        gitilante_sig_new(id, 0), (GClosureNotify)gitilante_sig_free, 0);
}

int32_t gitilante_buffer_has_selection(void *handle) {
  return gtk_text_buffer_get_has_selection((GtkTextBuffer *)gitilante_unbox(handle));
}

void gitilante_buffer_selection_lines(void *handle, int32_t *out) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  if (!gtk_text_buffer_get_selection_bounds(buf, &start, &end)) {
    out[0] = 0;
    out[1] = 0;
    out[2] = 0;
    return;
  }
  out[0] = gtk_text_iter_get_line(&start);
  out[1] = gtk_text_iter_get_line(&end);
  out[2] = gtk_text_iter_get_line_offset(&end);
}

void gitilante_buffer_apply_tag_line_range(void *handle, void *tag, int32_t line,
                                           int32_t start_char, int32_t end_char) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  gtk_text_buffer_get_iter_at_line(buf, &start, line);
  gtk_text_buffer_get_iter_at_line(buf, &end, line);
  if (!gtk_text_iter_forward_chars(&start, start_char)) {
    /* applying to end is ok */
  }
  if (!gtk_text_iter_forward_chars(&end, end_char)) {
    return;
  }
  gtk_text_buffer_apply_tag(buf, (GtkTextTag *)gitilante_unbox(tag), &start, &end);
}

void *gitilante_buffer_create_tag_anon(void *handle) {
  return gitilante_box_new_gobject(
      gtk_text_buffer_create_tag((GtkTextBuffer *)gitilante_unbox(handle), NULL, NULL));
}

void gitilante_reveal_offset(void *view_handle, void *scrolled_handle, void *buffer_handle,
                             int32_t line, int32_t char_offset) {
  GtkTextView *view = (GtkTextView *)gitilante_unbox(view_handle);
  GtkScrolledWindow *scrolled = (GtkScrolledWindow *)gitilante_unbox(scrolled_handle);
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(buffer_handle);
  GtkTextIter iter;
  gtk_text_buffer_get_iter_at_line(buf, &iter, line);
  gtk_text_iter_forward_chars(&iter, char_offset);
  gtk_text_view_scroll_to_iter(view, &iter, 0.0, FALSE, 0.0, 0.3);
  GdkRectangle location;
  gtk_text_view_get_iter_location(view, &iter, &location);
  GtkWidget *content = gtk_scrolled_window_get_child(scrolled);
  if (content == NULL)
    return;
  graphene_point_t point = GRAPHENE_POINT_INIT(0.0f, (float)location.y);
  graphene_point_t out;
  if (!gtk_widget_compute_point((GtkWidget *)view, content, &point, &out))
    return;
  GtkAdjustment *adj = gtk_scrolled_window_get_vadjustment(scrolled);
  double y = (double)out.y;
  double top = y - gtk_adjustment_get_page_size(adj) / 3.0;
  double lower = gtk_adjustment_get_lower(adj);
  double maximum = gtk_adjustment_get_upper(adj) - gtk_adjustment_get_page_size(adj);
  if (maximum < lower)
    maximum = lower;
  if (top < lower)
    top = lower;
  if (top > maximum)
    top = maximum;
  gtk_adjustment_set_value(adj, top);
}

void gitilante_gesture_connect_released(void *handle, int32_t id);

static void trampoline_gesture_released(GtkGestureClick *gesture, int n_press, double x,
                                        double y, gpointer user_data) {
  (void)n_press;
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return;
  void *boxed = gitilante_box_gobject(g_object_ref(gesture));
  g_signal_func(sd->id, boxed, moonbit_from_cstr(""), (int32_t)x, (int32_t)y);
}

void gitilante_gesture_connect_released(void *handle, int32_t id) {
  g_signal_connect_data(gitilante_unbox(handle), "released",
                        G_CALLBACK(trampoline_gesture_released), gitilante_sig_new(id, 4),
                        (GClosureNotify)gitilante_sig_free, 0);
}

void *gitilante_popover_new(void) {
  return gitilante_box_new_gobject(gtk_popover_new());
}

void gitilante_popover_attach(void *popover, void *widget) {
  gtk_widget_set_parent((GtkWidget *)gitilante_unbox(popover),
                        (GtkWidget *)gitilante_unbox(widget));
  GtkPopover *p = (GtkPopover *)gitilante_unbox(popover);
  gtk_popover_set_has_arrow(p, TRUE);
  gtk_popover_set_autohide(p, TRUE);
}

void gitilante_popover_set_child(void *popover, void *child) {
  gtk_popover_set_child((GtkPopover *)gitilante_unbox(popover),
                        (GtkWidget *)gitilante_unbox(child));
}

void gitilante_popover_popup(void *popover) {
  gtk_popover_popup((GtkPopover *)gitilante_unbox(popover));
}

void gitilante_popover_popdown(void *popover) {
  gtk_popover_popdown((GtkPopover *)gitilante_unbox(popover));
}

void gitilante_widget_detach_popovers(void *handle) {
  GtkWidget *widget = (GtkWidget *)gitilante_unbox(handle);
  GtkWidget *child = gtk_widget_get_first_child(widget);
  while (child != NULL) {
    GtkWidget *next = gtk_widget_get_next_sibling(child);
    if (GTK_IS_POPOVER(child)) {
      gtk_widget_unparent(child);
    }
    child = next;
  }
}

static gboolean gitilante_idle_trampoline(gpointer data) {
  GitilanteSigData *sd = (GitilanteSigData *)data;
  if (g_signal_func != NULL) {
    g_signal_func(sd->id, NULL, moonbit_from_cstr(""), 0, 0);
  }
  free(sd);
  return G_SOURCE_REMOVE;
}

void gitilante_idle_add(int32_t id) {
  g_idle_add(gitilante_idle_trampoline, gitilante_sig_new(id, 10));
}

static gboolean gitilante_timeout_trampoline(gpointer data) {
  GitilanteSigData *sd = (GitilanteSigData *)data;
  if (g_signal_func != NULL) {
    g_signal_func(sd->id, NULL, moonbit_from_cstr(""), 0, 0);
  }
  free(sd);
  return G_SOURCE_REMOVE;
}

void gitilante_timeout_add_ms(int32_t id, int32_t ms) {
  g_timeout_add((guint)ms, gitilante_timeout_trampoline, gitilante_sig_new(id, 11));
}

int32_t gitilante_spawn_argv(moonbit_bytes_t joined) {
  int32_t length = Moonbit_array_length(joined);
  int count = 1;
  for (int32_t i = 0; i < length; i++) {
    if (joined[i] == 0)
      count++;
  }
  if (length == 0)
    return 0;
  char **argv = malloc(sizeof(char *) * (count + 1));
  int index = 0;
  argv[index++] = (char *)joined;
  for (int32_t i = 0; i < length; i++) {
    if (joined[i] == 0 && i + 1 < length) {
      argv[index++] = (char *)joined + i + 1;
    }
  }
  argv[index] = NULL;
  GError *error = NULL;
  gboolean ok = g_spawn_async(NULL, argv, NULL, G_SPAWN_DEFAULT, NULL, NULL, NULL, &error);
  free(argv);
  if (error != NULL) {
    g_error_free(error);
    return 0;
  }
  return ok ? 1 : 0;
}

int32_t gitilante_launch_default(const char *path) {
  gchar *uri = g_filename_to_uri(path, NULL, NULL);
  if (uri == NULL)
    return 0;
  GError *error = NULL;
  gboolean ok = g_app_info_launch_default_for_uri(uri, NULL, &error);
  g_free(uri);
  if (error != NULL) {
    g_error_free(error);
    return 0;
  }
  return ok ? 1 : 0;
}

void *gitilante_style_manager_default(void) {
  return gitilante_box_gobject(g_object_ref(adw_style_manager_get_default()));
}

void *gitilante_source_view_new(void) {
  return gitilante_box_new_gobject(gtk_source_view_new());
}

void gitilante_widget_connect_focus(void *handle, int32_t enter_id, int32_t leave_id) {
  GtkEventController *controller = gtk_event_controller_focus_new();
  g_signal_connect_data(controller, "enter", G_CALLBACK(trampoline_noargs),
                        gitilante_sig_new(enter_id, 0), (GClosureNotify)gitilante_sig_free, 0);
  g_signal_connect_data(controller, "leave", G_CALLBACK(trampoline_noargs),
                        gitilante_sig_new(leave_id, 0), (GClosureNotify)gitilante_sig_free, 0);
  gtk_widget_add_controller((GtkWidget *)gitilante_unbox(handle), controller);
}

void gitilante_entry_select_region(void *handle, int32_t start, int32_t end) {
  gtk_editable_select_region((GtkEditable *)gitilante_unbox(handle), start, end);
}

void gitilante_cairo_curve_to(int64_t cr, double x1, double y1, double x2, double y2,
                              double x3, double y3) {
  cairo_curve_to(as_cr(cr), x1, y1, x2, y2, x3, y3);
}

void gitilante_cairo_set_source_rgb(int64_t cr, double r, double g, double b) {
  cairo_set_source_rgb(as_cr(cr), r, g, b);
}

int32_t gitilante_buffer_selection_start_line(void *handle) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  if (!gtk_text_buffer_get_selection_bounds(buf, &start, &end))
    return 0;
  return gtk_text_iter_get_line(&start);
}

int32_t gitilante_buffer_selection_end_line(void *handle) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  if (!gtk_text_buffer_get_selection_bounds(buf, &start, &end))
    return 0;
  return gtk_text_iter_get_line(&end);
}

int32_t gitilante_buffer_selection_end_line_offset(void *handle) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  if (!gtk_text_buffer_get_selection_bounds(buf, &start, &end))
    return 0;
  return gtk_text_iter_get_line_offset(&end);
}

void *gitilante_widget_first_child(void *handle) {
  GtkWidget *child = gtk_widget_get_first_child((GtkWidget *)gitilante_unbox(handle));
  if (child == NULL)
    return NULL;
  return gitilante_box_gobject(g_object_ref(child));
}

void gitilante_box_remove_child(void *box, void *child) {
  gtk_box_remove((GtkBox *)gitilante_unbox(box), (GtkWidget *)gitilante_unbox(child));
}

void gitilante_flow_box_remove_all(void *handle) {
  GtkWidget *box = (GtkWidget *)gitilante_unbox(handle);
  GtkWidget *child = gtk_widget_get_first_child(box);
  while (child != NULL) {
    GtkWidget *next = gtk_widget_get_next_sibling(child);
    gtk_flow_box_remove((GtkFlowBox *)box, child);
    child = next;
  }
}

int32_t gitilante_file_is_regular(const char *path) {
  return g_file_test(path, G_FILE_TEST_IS_REGULAR) ? 1 : 0;
}

void gitilante_buffer_remove_tag(void *handle, void *tag) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  gtk_text_buffer_get_bounds(buf, &start, &end);
  gtk_text_buffer_remove_tag(buf, (GtkTextTag *)gitilante_unbox(tag), &start, &end);
}

moonbit_bytes_t gitilante_buffer_get_selection_text(void *handle) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  if (!gtk_text_buffer_get_selection_bounds(buf, &start, &end)) {
    return moonbit_make_bytes(0, 0);
  }
  char *text = gtk_text_buffer_get_text(buf, &start, &end, TRUE);
  moonbit_bytes_t bytes = moonbit_from_cstr(text);
  g_free(text);
  return bytes;
}

void gitilante_reveal_char_offset(void *view_handle, void *scrolled_handle, void *buffer_handle,
                                  int32_t char_offset) {
  GtkTextView *view = (GtkTextView *)gitilante_unbox(view_handle);
  GtkScrolledWindow *scrolled = (GtkScrolledWindow *)gitilante_unbox(scrolled_handle);
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(buffer_handle);
  GtkTextIter iter;
  gtk_text_buffer_get_iter_at_offset(buf, &iter, char_offset);
  gtk_text_view_scroll_to_iter(view, &iter, 0.0, FALSE, 0.0, 0.3);
  GdkRectangle location;
  gtk_text_view_get_iter_location(view, &iter, &location);
  GtkWidget *content = gtk_scrolled_window_get_child(scrolled);
  if (content == NULL)
    return;
  graphene_point_t point = GRAPHENE_POINT_INIT(0.0f, (float)location.y);
  graphene_point_t out;
  if (!gtk_widget_compute_point((GtkWidget *)view, content, &point, &out))
    return;
  GtkAdjustment *adj = gtk_scrolled_window_get_vadjustment(scrolled);
  double top = (double)out.y - gtk_adjustment_get_page_size(adj) / 3.0;
  double lower = gtk_adjustment_get_lower(adj);
  double maximum = gtk_adjustment_get_upper(adj) - gtk_adjustment_get_page_size(adj);
  if (maximum < lower)
    maximum = lower;
  if (top < lower)
    top = lower;
  if (top > maximum)
    top = maximum;
  gtk_adjustment_set_value(adj, top);
}

void gitilante_label_set_markup(void *handle, const char *markup) {
  gtk_label_set_markup((GtkLabel *)gitilante_unbox(handle), markup ? markup : "");
}

void gitilante_buffer_insert_at_end_tagged(void *handle, const char *text, void *tag) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter end;
  gtk_text_buffer_get_end_iter(buf, &end);
  if (tag == NULL) {
    gtk_text_buffer_insert(buf, &end, text, -1);
  } else {
    gtk_text_buffer_insert_with_tags(buf, &end, text, -1, (GtkTextTag *)gitilante_unbox(tag), NULL);
  }
}

int32_t gitilante_buffer_line_char_count(void *handle, int32_t line) {
  GtkTextBuffer *buf = (GtkTextBuffer *)gitilante_unbox(handle);
  GtkTextIter start, end;
  gtk_text_buffer_get_iter_at_line(buf, &start, line);
  end = start;
  if (!gtk_text_iter_ends_line(&end)) {
    gtk_text_iter_forward_to_line_end(&end);
  }
  return gtk_text_iter_get_line_offset(&end);
}

void gitilante_tag_set_rgba(void *handle, const char *prop, double r, double g, double b, double a) {
  GdkRGBA color = {r, g, b, a};
  g_object_set(gitilante_unbox(handle), prop, &color, NULL);
}

void gitilante_write_stdout(const char *text) {
  fputs(text ? text : "", stdout);
  fflush(stdout);
}

int32_t gitilante_is_null(void *handle) {
  return handle == NULL ? 1 : 0;
}

int32_t gitilante_gtk_init_check(void) {
  return gtk_init_check() ? 1 : 0;
}

static void trampoline_notify(void *instance, void *pspec, gpointer user_data) {
  (void)pspec;
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return;
  void *boxed = gitilante_box_gobject(g_object_ref(instance));
  g_signal_func(sd->id, boxed, moonbit_from_cstr(""), 0, 0);
}

uint64_t gitilante_connect_notify(void *handle, const char *signal, int32_t id) {
  return (uint64_t)g_signal_connect_data(
      gitilante_unbox(handle), signal, G_CALLBACK(trampoline_notify),
      gitilante_sig_new(id, 0), (GClosureNotify)gitilante_sig_free, 0);
}

static void trampoline_mark_set(void *instance, void *iter, void *mark,
                                gpointer user_data) {
  (void)iter;
  (void)mark;
  GitilanteSigData *sd = (GitilanteSigData *)user_data;
  if (g_signal_func == NULL)
    return;
  void *boxed = gitilante_box_gobject(g_object_ref(instance));
  g_signal_func(sd->id, boxed, moonbit_from_cstr(""), 0, 0);
}


double gitilante_widget_y_in_parent(void *handle) {
  GtkWidget *widget = (GtkWidget *)gitilante_unbox(handle);
  GtkWidget *parent = gtk_widget_get_parent(widget);
  if (parent == NULL)
    return 0.0;
  graphene_point_t point = GRAPHENE_POINT_INIT(0.0f, 0.0f);
  graphene_point_t out;
  if (!gtk_widget_compute_point(widget, parent, &point, &out))
    return 0.0;
  return (double)out.y;
}
