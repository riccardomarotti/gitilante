// Opaque handle types for native objects crossing the FFI boundary.
//
// Every GObject crosses as the same `Obj` handle (like raw GTK C code):
// a MoonBit external object boxing the pointer, whose finalizer calls
// g_object_unref. Type distinctions are conventional, in the API names.

///| Any GObject-derived instance (application, widget, buffer, ...).
#external
pub type Obj

///| Convert a MoonBit string into NUL-terminated UTF-8 bytes for C.
fn to_cstr(text : String) -> Bytes {
  @encoding/utf8.encode(text) + b"\x00"
}

///| Decode raw UTF-8 bytes from C into a MoonBit string, lossily.
fn from_cstr(bytes : Bytes) -> String {
  if bytes.length() == 0 {
    return ""
  }
  @encoding/utf8.decode_lossy(bytes)
}