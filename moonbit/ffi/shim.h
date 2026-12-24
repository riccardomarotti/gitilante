// Shared helpers for the Gitilante C interop shim.
//
// Conventions:
// - GObject pointers cross the boundary inside a MoonBit external object
//   (the `Obj` handle): payload[0] is the GObject pointer, and the object
//   finalizer unrefs it. C code must unbox handles before using them and
//   box fresh/borrowed pointers before returning them to MoonBit.
// - Strings cross as UTF-8 `moonbit_bytes_t`; MoonBit converts with
//   @encoding/utf8 and appends a NUL terminator before calling.
// - Signal handlers receive a `FuncRef` trampoline plus the user closure
//   (#owned): the shim owes exactly one decref when the handler dies.
#ifndef GITILANTE_SHIM_H
#define GITILANTE_SHIM_H

#include <glib-object.h>
#include <moonbit.h>
#include <stdlib.h>
#include <string.h>

// Finalizer for boxed GObjects: payload[0] holds the object.
static void gitilante_gobject_finalize(void *payload) {
  GObject *object = *(GObject **)payload;
  if (object != NULL)
    g_object_unref(object);
}

// Unbox an `Obj` handle to the underlying GObject pointer.
static inline void *gitilante_unbox(void *handle) {
  if (handle == NULL)
    return NULL;
  return *(void **)handle;
}

// Box a GObject pointer the caller already owns a reference to.
static inline void *gitilante_box_gobject(void *object) {
  if (object == NULL)
    return NULL;
  void **payload = (void **)moonbit_make_external_object(
    gitilante_gobject_finalize, sizeof(void *)
  );
  *payload = object;
  return payload;
}

// Box a possibly floating GObject (fresh constructors), taking ownership.
static inline void *gitilante_box_new_gobject(void *object) {
  if (object == NULL)
    return NULL;
  if (g_object_is_floating(object))
    g_object_ref_sink(object);
  else
    g_object_ref(object);
  return gitilante_box_gobject(object);
}

// Copy a borrowed const char* into a fresh MoonBit bytes value (UTF-8).
static inline moonbit_bytes_t gitilante_cstring_to_bytes(const char *text) {
  if (text == NULL)
    return NULL;
  int32_t len = (int32_t)strlen(text);
  moonbit_bytes_t bytes = moonbit_make_bytes(len, 0);
  memcpy(bytes, text, len);
  return bytes;
}

#endif // GITILANTE_SHIM_H