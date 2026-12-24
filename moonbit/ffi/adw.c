// libadwaita shims.
#include "shim.h"
#include <adwaita.h>

void *gitilante_adw_application_new(const char *app_id, uint64_t flags) {
  return gitilante_box_new_gobject(
    g_object_new(adw_application_get_type(), "application-id", app_id,
                 "flags", (GApplicationFlags)flags, NULL));
}

void *gitilante_adw_application_window_new(void *application) {
  AdwApplicationWindow *window = g_object_new(
    adw_application_window_get_type(), "application",
    gitilante_unbox(application), NULL);
  return gitilante_box_new_gobject(window);
}

int32_t gitilante_adw_style_manager_get_dark(void) {
  AdwStyleManager *manager = adw_style_manager_get_default();
  return (int32_t)adw_style_manager_get_dark(manager);
}
