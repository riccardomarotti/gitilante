// Syntax highlighting resources and shared tag colours.

let addition_bg : (Double, Double, Double, Double) = (0.20, 0.60, 0.30, 0.18)
let addition_strong_bg : (Double, Double, Double, Double) = (0.20, 0.60, 0.30, 0.38)
let deletion_bg : (Double, Double, Double, Double) = (0.85, 0.30, 0.30, 0.18)
let deletion_strong_bg : (Double, Double, Double, Double) = (0.85, 0.30, 0.30, 0.38)
let dim_fg : (Double, Double, Double, Double) = (0.5, 0.5, 0.5, 0.8)
let search_match_bg : (Double, Double, Double, Double) = (1.0, 0.84, 0.0, 0.35)
let search_active_bg : (Double, Double, Double, Double) = (1.0, 0.62, 0.0, 0.60)

///| Creates a fresh source buffer configured for `path` and the theme.
fn new_source_buffer(path : String, dark : Bool) -> @ffi.Obj {
  let buffer = @ffi.source_buffer_new()
  @ffi.source_buffer_set_language_for_path(buffer, path)
  @ffi.source_buffer_set_highlight(buffer, true)
  @ffi.source_buffer_set_scheme_for_dark(buffer, dark)
  buffer
}

///| Applies read-only monospace view settings shared by diff bodies.
fn style_code_view(view : @ffi.Obj) -> Unit {
  @ffi.text_view_set_editable(view, false)
  @ffi.text_view_set_cursor_visible(view, false)
  @ffi.text_view_set_monospace(view, true)
  @ffi.text_view_set_wrap_mode(view, wrap_none)
  @ffi.text_view_set_margins(view, 4, 8, 4, 4)
  @ffi.widget_set_hexpand(view, true)
}

///| Creates an anonymous tag with an rgba property.
fn new_rgba_tag(buffer : @ffi.Obj, prop : String, color : (Double, Double, Double, Double)) -> @ffi.Obj {
  let (r, g, b, a) = color
  let tag = @ffi.buffer_create_tag_anon(buffer)
  @ffi.tag_set_rgba(tag, prop, r, g, b, a)
  tag
}

///| Applies a tag to a character range of one buffer line.
fn apply_line_range(buffer : @ffi.Obj, line : Int, start : Int, end : Int, tag : @ffi.Obj) -> Unit {
  if start >= end {
    return
  }
  @ffi.buffer_apply_tag_line_range(buffer, tag, line, start, end)
}

///| Current dark-theme state.
fn is_dark_theme() -> Bool {
  @ffi.style_dark()
}

///| Escapes text for Pango markup.
fn markup_escape(text : String) -> String {
  let out = StringBuilder()
  for char in text.iter() {
    match char {
      '&' => out.write_string("&amp;")
      '<' => out.write_string("&lt;")
      '>' => out.write_string("&gt;")
      '"' => out.write_string("&quot;")
      '\'' => out.write_string("&apos;")
      _ => out.write_char(char)
    }
  }
  out.to_string()
}
