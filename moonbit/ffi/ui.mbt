// Extern declarations and thin wrappers for the extended UI shim
// (ui_shim.c). All handles are `Obj`; strings cross as NUL-terminated UTF-8
// bytes created with `to_cstr`.

// Dynamic allocator for C strings passed to the shim from MoonBit: we keep
// C-side copies transiently because extern calls borrow the Bytes value for
// the duration of the call only.

#borrow(handle, prop, value)
extern "C" fn gset_str_ext(handle : Obj, prop : Bytes, value : Bytes) -> Unit = "gitilante_gset_str"
#borrow(handle, prop)
extern "C" fn gset_bool_ext(handle : Obj, prop : Bytes, value : Bool) -> Unit = "gitilante_gset_bool"
#borrow(handle, prop)
extern "C" fn gset_int_ext(handle : Obj, prop : Bytes, value : Int) -> Unit = "gitilante_gset_int"
#borrow(handle, prop)
extern "C" fn gset_double_ext(handle : Obj, prop : Bytes, value : Double) -> Unit = "gitilante_gset_double"
#borrow(handle, prop, value)
extern "C" fn gset_obj_ext(handle : Obj, prop : Bytes, value : Obj) -> Unit = "gitilante_gset_obj"
#borrow(handle, prop)
extern "C" fn gget_str_ext(handle : Obj, prop : Bytes) -> Bytes = "gitilante_gget_str"
#borrow(handle, prop)
extern "C" fn gget_bool_ext(handle : Obj, prop : Bytes) -> Bool = "gitilante_gget_bool"
#borrow(handle, prop)
extern "C" fn gget_int_ext(handle : Obj, prop : Bytes) -> Int = "gitilante_gget_int"

pub fn gset_str(handle : Obj, prop : String, value : String) -> Unit {
  gset_str_ext(handle, to_cstr(prop), to_cstr(value))
}

pub fn gset_bool(handle : Obj, prop : String, value : Bool) -> Unit {
  gset_bool_ext(handle, to_cstr(prop), value)
}

pub fn gset_int(handle : Obj, prop : String, value : Int) -> Unit {
  gset_int_ext(handle, to_cstr(prop), value)
}

pub fn gset_double(handle : Obj, prop : String, value : Double) -> Unit {
  gset_double_ext(handle, to_cstr(prop), value)
}

pub fn gset_obj(handle : Obj, prop : String, value : Obj) -> Unit {
  gset_obj_ext(handle, to_cstr(prop), value)
}

pub fn gget_str(handle : Obj, prop : String) -> String {
  from_cstr(gget_str_ext(handle, to_cstr(prop)))
}

pub fn gget_bool(handle : Obj, prop : String) -> Bool {
  gget_bool_ext(handle, to_cstr(prop))
}

pub fn gget_int(handle : Obj, prop : String) -> Int {
  gget_int_ext(handle, to_cstr(prop))
}

// --- Widgets ---
#borrow(handle, name)
extern "C" fn widget_add_css_class_ext(handle : Obj, name : Bytes) -> Unit = "gitilante_widget_add_css_class"
#borrow(handle, text)
extern "C" fn widget_set_tooltip_ext(handle : Obj, text : Bytes) -> Unit = "gitilante_widget_set_tooltip"
#borrow(handle)
extern "C" fn widget_set_visible_ext(handle : Obj, visible : Bool) -> Unit = "gitilante_widget_set_visible"
#borrow(handle)
extern "C" fn widget_set_hexpand_ext(handle : Obj, expand : Bool) -> Unit = "gitilante_widget_set_hexpand"
#borrow(handle)
extern "C" fn widget_set_vexpand_ext(handle : Obj, expand : Bool) -> Unit = "gitilante_widget_set_vexpand"
#borrow(handle)
extern "C" fn widget_set_size_request_ext(handle : Obj, w : Int, h : Int) -> Unit = "gitilante_widget_set_size_request"
#borrow(handle)
extern "C" fn widget_set_halign_ext(handle : Obj, align : Int) -> Unit = "gitilante_widget_set_halign"
#borrow(handle)
extern "C" fn widget_set_valign_ext(handle : Obj, align : Int) -> Unit = "gitilante_widget_set_valign"
#borrow(handle)
extern "C" fn widget_set_margin_ext(handle : Obj, top : Int, bottom : Int, start : Int, end : Int) -> Unit = "gitilante_widget_set_margin"
#borrow(handle)
extern "C" fn widget_set_sensitive_ext(handle : Obj, sensitive : Bool) -> Unit = "gitilante_widget_set_sensitive"
#borrow(handle)
extern "C" fn widget_grab_focus_ext(handle : Obj) -> Unit = "gitilante_widget_grab_focus"
#borrow(handle)
extern "C" fn widget_queue_draw_ext(handle : Obj) -> Unit = "gitilante_widget_queue_draw"
#borrow(handle)
extern "C" fn widget_set_can_target_ext(handle : Obj, can_target : Bool) -> Unit = "gitilante_widget_set_can_target"
#borrow(handle)
extern "C" fn widget_set_focusable_ext(handle : Obj, focusable : Bool) -> Unit = "gitilante_widget_set_focusable"
#borrow(handle)
extern "C" fn widget_unparent_ext(handle : Obj) -> Unit = "gitilante_widget_unparent"
#borrow(handle)
extern "C" fn widget_width_ext(handle : Obj) -> Int = "gitilante_widget_width"
#borrow(handle)
extern "C" fn widget_height_ext(handle : Obj) -> Int = "gitilante_widget_height"

pub fn widget_add_css_class(handle : Obj, name : String) -> Unit {
  widget_add_css_class_ext(handle, to_cstr(name))
}

pub fn widget_set_tooltip(handle : Obj, text : String) -> Unit {
  widget_set_tooltip_ext(handle, to_cstr(text))
}

pub fn widget_set_visible(handle : Obj, visible : Bool) -> Unit {
  widget_set_visible_ext(handle, visible)
}

pub fn widget_set_hexpand(handle : Obj, expand : Bool) -> Unit {
  widget_set_hexpand_ext(handle, expand)
}

pub fn widget_set_vexpand(handle : Obj, expand : Bool) -> Unit {
  widget_set_vexpand_ext(handle, expand)
}

pub fn widget_set_size_request(handle : Obj, w : Int, h : Int) -> Unit {
  widget_set_size_request_ext(handle, w, h)
}

pub fn widget_set_halign(handle : Obj, align : Int) -> Unit {
  widget_set_halign_ext(handle, align)
}

pub fn widget_set_valign(handle : Obj, align : Int) -> Unit {
  widget_set_valign_ext(handle, align)
}

pub fn widget_set_margin(handle : Obj, top : Int, bottom : Int, start : Int, end : Int) -> Unit {
  widget_set_margin_ext(handle, top, bottom, start, end)
}

pub fn widget_set_sensitive(handle : Obj, sensitive : Bool) -> Unit {
  widget_set_sensitive_ext(handle, sensitive)
}

pub fn widget_grab_focus(handle : Obj) -> Unit {
  widget_grab_focus_ext(handle)
}

pub fn widget_queue_draw(handle : Obj) -> Unit {
  widget_queue_draw_ext(handle)
}

pub fn widget_set_can_target(handle : Obj, can_target : Bool) -> Unit {
  widget_set_can_target_ext(handle, can_target)
}

pub fn widget_set_focusable(handle : Obj, focusable : Bool) -> Unit {
  widget_set_focusable_ext(handle, focusable)
}

pub fn widget_unparent(handle : Obj) -> Unit {
  widget_unparent_ext(handle)
}

pub fn widget_width(handle : Obj) -> Int {
  widget_width_ext(handle)
}

pub fn widget_height(handle : Obj) -> Int {
  widget_height_ext(handle)
}

// --- Signal dispatcher ---

///| A signal delivered from GTK into MoonBit.
#derive(@debug.Debug)
pub(all) struct SignalEvent {
  id : Int
  text : String
  a : Int
  b : Int
}

#borrow(f)
extern "C" fn set_signal_func_ext(
  f : FuncRef[(Int, Obj, Bytes, Int, Int) -> Int],
) -> Unit = "gitilante_set_signal_func"

#borrow(handle, signal)
extern "C" fn connect_void_ext(handle : Obj, signal : Bytes, id : Int) -> UInt64 = "gitilante_connect_void"
#borrow(handle, signal)
extern "C" fn connect_text_ext(handle : Obj, signal : Bytes, id : Int) -> UInt64 = "gitilante_connect_text"
#borrow(handle)
extern "C" fn connect_row_selected_ext(handle : Obj, id : Int) -> UInt64 = "gitilante_connect_row_selected"
#borrow(handle)
extern "C" fn connect_row_activated_ext(handle : Obj, id : Int) -> UInt64 = "gitilante_connect_row_activated"
#borrow(handle)
extern "C" fn gesture_connect_pressed_ext(handle : Obj, id : Int) -> UInt64 = "gitilante_gesture_connect_pressed"
#borrow(handle)
extern "C" fn connect_close_request_ext2(handle : Obj, id : Int) -> UInt64 = "gitilante_connect_close_request"
#borrow(handle)
extern "C" fn connect_key_pressed_ext(handle : Obj, id : Int) -> UInt64 = "gitilante_connect_key_pressed"
#borrow(handle)
extern "C" fn connect_value_changed_ext(handle : Obj, id : Int) -> UInt64 = "gitilante_connect_value_changed"
#borrow(handle)
extern "C" fn connect_response_ext(handle : Obj, id : Int) -> UInt64 = "gitilante_connect_response"

// --- Drawing ---
#borrow(f)
extern "C" fn set_draw_func_ext(
  f : FuncRef[(Int, Int64, Int, Int) -> Unit],
) -> Unit = "gitilante_set_draw_func"

#borrow(handle)
extern "C" fn drawing_area_set_draw_ext(handle : Obj, id : Int) -> Unit = "gitilante_drawing_area_set_draw"

// --- Widget constructors and methods ---
#borrow(text)
extern "C" fn label_new_ext(text : Bytes) -> Obj = "gitilante_label_new_bytes"
#borrow(handle, text)
extern "C" fn label_set_text_ext(handle : Obj, text : Bytes) -> Unit = "gitilante_label_set_text"
#borrow(handle)
extern "C" fn label_set_xalign_ext(handle : Obj, align : Double) -> Unit = "gitilante_label_set_xalign"
#borrow(handle)
extern "C" fn label_set_ellipsize_ext(handle : Obj, mode : Int) -> Unit = "gitilante_label_set_ellipsize"
#borrow(handle)
extern "C" fn label_set_max_width_chars_ext(handle : Obj, chars : Int) -> Unit = "gitilante_label_set_max_width_chars"
#borrow(handle)
extern "C" fn label_set_wrap_ext(handle : Obj, wrap : Bool) -> Unit = "gitilante_label_set_wrap"
#borrow(label)
extern "C" fn button_new_label_ext(label : Bytes) -> Obj = "gitilante_button_new_label"
#borrow(icon)
extern "C" fn button_new_icon_ext(icon : Bytes) -> Obj = "gitilante_button_new_icon"
#borrow(handle, label)
extern "C" fn button_set_label_ext(handle : Obj, label : Bytes) -> Unit = "gitilante_button_set_label"
#borrow(icon)
extern "C" fn image_new_icon_ext(icon : Bytes) -> Obj = "gitilante_image_new_icon"
extern "C" fn spinner_new_ext() -> Obj = "gitilante_spinner_new"
#borrow(handle)
extern "C" fn spinner_start_ext(handle : Obj) -> Unit = "gitilante_spinner_start"
#borrow(handle)
extern "C" fn spinner_stop_ext(handle : Obj) -> Unit = "gitilante_spinner_stop"
extern "C" fn box_new_ext(orientation : Int, spacing : Int) -> Obj = "gitilante_box_new"
#borrow(box, child)
extern "C" fn box_append_ext(box : Obj, child : Obj) -> Unit = "gitilante_box_append"
#borrow(box, child)
extern "C" fn box_remove_ext(box : Obj, child : Obj) -> Unit = "gitilante_box_remove"
extern "C" fn scrolled_window_new_ext() -> Obj = "gitilante_scrolled_window_new"
#borrow(handle, child)
extern "C" fn scrolled_window_set_child_ext(handle : Obj, child : Obj) -> Unit = "gitilante_scrolled_window_set_child"
#borrow(handle)
extern "C" fn scrolled_window_set_policy_ext(handle : Obj, h : Int, v : Int) -> Unit = "gitilante_scrolled_window_set_policy"
#borrow(handle)
extern "C" fn scrolled_window_get_vadjustment_ext(handle : Obj) -> Obj = "gitilante_scrolled_window_get_vadjustment"
#borrow(handle)
extern "C" fn adjustment_get_value_ext(handle : Obj) -> Double = "gitilante_adjustment_get_value"
#borrow(handle)
extern "C" fn adjustment_get_upper_ext(handle : Obj) -> Double = "gitilante_adjustment_get_upper"
extern "C" fn paned_new_ext(orientation : Int) -> Obj = "gitilante_paned_new"
#borrow(handle, child)
extern "C" fn paned_set_start_child_ext(handle : Obj, child : Obj) -> Unit = "gitilante_paned_set_start_child"
#borrow(handle, child)
extern "C" fn paned_set_end_child_ext(handle : Obj, child : Obj) -> Unit = "gitilante_paned_set_end_child"
#borrow(handle)
extern "C" fn paned_set_position_ext(handle : Obj, position : Int) -> Unit = "gitilante_paned_set_position"
#borrow(handle)
extern "C" fn paned_set_resize_start_child_ext(handle : Obj, resize : Bool) -> Unit = "gitilante_paned_set_resize_start_child"
#borrow(handle)
extern "C" fn paned_set_shrink_start_child_ext(handle : Obj, shrink : Bool) -> Unit = "gitilante_paned_set_shrink_start_child"
extern "C" fn listbox_new_ext() -> Obj = "gitilante_listbox_new"
#borrow(handle)
extern "C" fn listbox_set_selection_mode_ext(handle : Obj, mode : Int) -> Unit = "gitilante_listbox_set_selection_mode"
#borrow(handle)
extern "C" fn listbox_set_activate_on_single_click_ext(handle : Obj, single : Bool) -> Unit = "gitilante_listbox_set_activate_on_single_click"
#borrow(handle, row)
extern "C" fn listbox_append_ext(handle : Obj, row : Obj) -> Unit = "gitilante_listbox_append"
#borrow(handle, row)
extern "C" fn listbox_remove_ext(handle : Obj, row : Obj) -> Unit = "gitilante_listbox_remove"
#borrow(handle)
extern "C" fn listbox_row_at_index_ext(handle : Obj, index : Int) -> Obj = "gitilante_listbox_row_at_index"
#borrow(handle)
extern "C" fn listbox_row_count_ext(handle : Obj) -> Int = "gitilante_listbox_row_count"
#borrow(handle)
extern "C" fn listbox_unselect_all_ext(handle : Obj) -> Unit = "gitilante_listbox_unselect_all"
extern "C" fn listbox_row_new_ext() -> Obj = "gitilante_listbox_row_new"
#borrow(handle, child)
extern "C" fn listbox_row_set_child_ext(handle : Obj, child : Obj) -> Unit = "gitilante_listbox_row_set_child"
extern "C" fn entry_new_ext() -> Obj = "gitilante_entry_new"
extern "C" fn search_entry_new_ext() -> Obj = "gitilante_search_entry_new"
#borrow(handle, text)
extern "C" fn entry_set_placeholder_ext(handle : Obj, text : Bytes) -> Unit = "gitilante_entry_set_placeholder"
#borrow(handle)
extern "C" fn editable_get_text_ext(handle : Obj) -> Bytes = "gitilante_editable_get_text"
#borrow(handle, text)
extern "C" fn editable_set_text_ext(handle : Obj, text : Bytes) -> Unit = "gitilante_editable_set_text"

pub fn label_new(text : String) -> Obj {
  label_new_ext(to_cstr(text))
}

pub fn label_set_text(handle : Obj, text : String) -> Unit {
  label_set_text_ext(handle, to_cstr(text))
}

pub fn label_set_xalign(handle : Obj, align : Double) -> Unit {
  label_set_xalign_ext(handle, align)
}

pub fn label_set_ellipsize(handle : Obj, mode : Int) -> Unit {
  label_set_ellipsize_ext(handle, mode)
}

pub fn label_set_max_width_chars(handle : Obj, chars : Int) -> Unit {
  label_set_max_width_chars_ext(handle, chars)
}

pub fn label_set_wrap(handle : Obj, wrap : Bool) -> Unit {
  label_set_wrap_ext(handle, wrap)
}

pub fn button_new_label(label : String) -> Obj {
  button_new_label_ext(to_cstr(label))
}

pub fn button_new_icon(icon : String) -> Obj {
  button_new_icon_ext(to_cstr(icon))
}

pub fn button_set_label(handle : Obj, label : String) -> Unit {
  button_set_label_ext(handle, to_cstr(label))
}

pub fn image_new_icon(icon : String) -> Obj {
  image_new_icon_ext(to_cstr(icon))
}

pub fn box_new(orientation : Int, spacing : Int) -> Obj {
  box_new_ext(orientation, spacing)
}

pub fn entry_set_placeholder(handle : Obj, text : String) -> Unit {
  entry_set_placeholder_ext(handle, to_cstr(text))
}

pub fn editable_get_text(handle : Obj) -> String {
  from_cstr(editable_get_text_ext(handle))
}

pub fn editable_set_text(handle : Obj, text : String) -> Unit {
  editable_set_text_ext(handle, to_cstr(text))
}

// --- Text buffer and tags ---

extern "C" fn text_buffer_new_ext() -> Obj = "gitilante_text_buffer_new"
extern "C" fn text_view_new_ext() -> Obj = "gitilante_text_view_new"
#borrow(buffer)
extern "C" fn source_view_new_with_buffer_ext(buffer : Obj) -> Obj = "gitilante_source_view_new_with_buffer"
extern "C" fn source_buffer_new_ext() -> Obj = "gitilante_source_buffer_new"
#borrow(handle, buffer)
extern "C" fn text_view_set_buffer_ext(handle : Obj, buffer : Obj) -> Unit = "gitilante_text_view_set_buffer"
#borrow(handle)
extern "C" fn text_view_set_editable_ext(handle : Obj, editable : Bool) -> Unit = "gitilante_text_view_set_editable"
#borrow(handle)
extern "C" fn text_view_set_monospace_ext(handle : Obj, mono : Bool) -> Unit = "gitilante_text_view_set_monospace"
#borrow(handle)
extern "C" fn text_view_set_cursor_visible_ext(handle : Obj, visible : Bool) -> Unit = "gitilante_text_view_set_cursor_visible"
#borrow(handle)
extern "C" fn text_view_set_wrap_mode_ext(handle : Obj, mode : Int) -> Unit = "gitilante_text_view_set_wrap_mode"
#borrow(handle)
extern "C" fn text_view_set_margins_ext(handle : Obj, left : Int, right : Int, top : Int, bottom : Int) -> Unit = "gitilante_text_view_set_margins"
#borrow(handle)
extern "C" fn text_view_set_pixels_ext(handle : Obj, above : Int, below : Int) -> Unit = "gitilante_text_view_set_pixels"
#borrow(handle)
extern "C" fn text_view_set_accepts_tab_ext(handle : Obj, accepts : Bool) -> Unit = "gitilante_text_view_set_accepts_tab"
#borrow(handle)
extern "C" fn text_view_set_highlight_current_line_ext(handle : Obj, on : Bool) -> Unit = "gitilante_text_view_set_highlight_current_line"
#borrow(handle, buffer)
extern "C" fn text_view_scroll_to_line_ext(handle : Obj, buffer : Obj, line : Int) -> Unit = "gitilante_text_view_scroll_to_line"
#borrow(handle, buffer, mark)
extern "C" fn text_view_scroll_to_mark_ext(handle : Obj, buffer : Obj, mark : Bytes, yalign : Double) -> Unit = "gitilante_text_view_scroll_to_mark"
#borrow(handle, text)
extern "C" fn buffer_set_text_ext(handle : Obj, text : Bytes) -> Unit = "gitilante_buffer_set_text"
#borrow(handle)
extern "C" fn buffer_get_text_ext(handle : Obj) -> Bytes = "gitilante_buffer_get_text"
#borrow(handle)
extern "C" fn buffer_line_count_ext(handle : Obj) -> Int = "gitilante_buffer_line_count"
#borrow(handle)
extern "C" fn buffer_remove_all_tags_ext(handle : Obj) -> Unit = "gitilante_text_buffer_remove_all_tags"
#borrow(handle, name)
extern "C" fn buffer_create_tag_ext(handle : Obj, name : Bytes) -> Obj = "gitilante_text_buffer_create_tag"
#borrow(handle, prop, value)
extern "C" fn tag_set_str_ext(handle : Obj, prop : Bytes, value : Bytes) -> Unit = "gitilante_tag_set_str"
#borrow(handle, prop)
extern "C" fn tag_set_bool_ext(handle : Obj, prop : Bytes, value : Bool) -> Unit = "gitilante_tag_set_bool"
#borrow(handle, prop)
extern "C" fn tag_set_int_ext(handle : Obj, prop : Bytes, value : Int) -> Unit = "gitilante_tag_set_int"
#borrow(handle, prop)
extern "C" fn tag_set_rgb_ext(handle : Obj, prop : Bytes, r : Double, g : Double, b : Double) -> Unit = "gitilante_tag_set_rgb"
#borrow(handle, tag)
extern "C" fn buffer_apply_tag_chars_ext(handle : Obj, tag : Obj, start : Int, end : Int) -> Unit = "gitilante_buffer_apply_tag_chars"
#borrow(handle, tag)
extern "C" fn buffer_apply_tag_line_ext(handle : Obj, tag : Obj, line : Int) -> Unit = "gitilante_buffer_apply_tag_line"

pub fn buffer_set_text(handle : Obj, text : String) -> Unit {
  buffer_set_text_ext(handle, to_cstr(text))
}

pub fn buffer_get_text(handle : Obj) -> String {
  from_cstr(buffer_get_text_ext(handle))
}

pub fn buffer_create_tag(handle : Obj, name : String) -> Obj {
  buffer_create_tag_ext(handle, to_cstr(name))
}

pub fn tag_set_str(handle : Obj, prop : String, value : String) -> Unit {
  tag_set_str_ext(handle, to_cstr(prop), to_cstr(value))
}

pub fn tag_set_bool(handle : Obj, prop : String, value : Bool) -> Unit {
  tag_set_bool_ext(handle, to_cstr(prop), value)
}

pub fn tag_set_int(handle : Obj, prop : String, value : Int) -> Unit {
  tag_set_int_ext(handle, to_cstr(prop), value)
}

pub fn tag_set_rgb(handle : Obj, prop : String, r : Double, g : Double, b : Double) -> Unit {
  tag_set_rgb_ext(handle, to_cstr(prop), r, g, b)
}

pub fn text_view_scroll_to_mark(handle : Obj, buffer : Obj, mark : String, yalign : Double) -> Unit {
  text_view_scroll_to_mark_ext(handle, buffer, to_cstr(mark), yalign)
}

// --- Syntax highlighting ---
#borrow(buffer, path)
extern "C" fn source_buffer_guess_language_ext(buffer : Obj, path : Bytes) -> Unit = "gitilante_source_buffer_set_language_for_path"
#borrow(buffer)
extern "C" fn source_buffer_set_highlight_ext(buffer : Obj, highlight : Bool) -> Unit = "gitilante_source_buffer_set_highlight"
#borrow(buffer)
extern "C" fn source_buffer_set_scheme_for_dark_ext(buffer : Obj, dark : Bool) -> Unit = "gitilante_source_buffer_set_scheme_for_dark"

pub fn source_buffer_set_language_for_path(buffer : Obj, path : String) -> Unit {
  source_buffer_guess_language_ext(buffer, to_cstr(path))
}

// --- Dialogs, toasts, clipboard, CSS ---
extern "C" fn style_dark_ext() -> Bool = "gitilante_style_dark"
#borrow(heading, body, confirm, cancel)
extern "C" fn alert_dialog_new_ext(heading : Bytes, body : Bytes, confirm : Bytes, cancel : Bytes) -> Obj = "gitilante_alert_dialog_new"
extern "C" fn dialog_new_ext() -> Obj = "gitilante_dialog_new"
#borrow(dialog, child)
extern "C" fn dialog_set_child_ext(dialog : Obj, child : Obj) -> Unit = "gitilante_dialog_set_child"
#borrow(dialog, title)
extern "C" fn dialog_set_title_ext(dialog : Obj, title : Bytes) -> Unit = "gitilante_dialog_set_title"
#borrow(dialog)
extern "C" fn dialog_set_size_ext(dialog : Obj, width : Int, height : Int) -> Unit = "gitilante_dialog_set_size"
#borrow(dialog, parent)
extern "C" fn dialog_present_ext(dialog : Obj, parent : Obj) -> Unit = "gitilante_dialog_present"
#borrow(dialog)
extern "C" fn dialog_close_ext(dialog : Obj) -> Unit = "gitilante_dialog_close"
#borrow(dialog, parent)
extern "C" fn alert_dialog_choose_ext(dialog : Obj, parent : Obj) -> Unit = "gitilante_alert_dialog_choose"
extern "C" fn toolbar_view_new_ext() -> Obj = "gitilante_toolbar_view_new"
#borrow(handle, widget)
extern "C" fn toolbar_view_add_top_bar_ext(handle : Obj, widget : Obj) -> Unit = "gitilante_toolbar_view_add_top_bar"
#borrow(handle, widget)
extern "C" fn toolbar_view_set_content_ext(handle : Obj, widget : Obj) -> Unit = "gitilante_toolbar_view_set_content"
extern "C" fn header_bar_new_ext() -> Obj = "gitilante_header_bar_new"
#borrow(handle, widget)
extern "C" fn header_bar_pack_start_ext(handle : Obj, widget : Obj) -> Unit = "gitilante_header_bar_pack_start"
#borrow(handle, widget)
extern "C" fn header_bar_pack_end_ext(handle : Obj, widget : Obj) -> Unit = "gitilante_header_bar_pack_end"
#borrow(handle, widget)
extern "C" fn header_bar_set_title_widget_ext(handle : Obj, widget : Obj) -> Unit = "gitilante_header_bar_set_title_widget"
#borrow(title, subtitle)
extern "C" fn window_title_new_ext(title : Bytes, subtitle : Bytes) -> Obj = "gitilante_window_title_new"
#borrow(handle, title)
extern "C" fn window_title_set_title_ext(handle : Obj, title : Bytes) -> Unit = "gitilante_window_title_set_title"
#borrow(handle, subtitle)
extern "C" fn window_title_set_subtitle_ext(handle : Obj, subtitle : Bytes) -> Unit = "gitilante_window_title_set_subtitle"
extern "C" fn toast_overlay_new_ext() -> Obj = "gitilante_toast_overlay_new"
#borrow(handle, child)
extern "C" fn toast_overlay_set_child_ext(handle : Obj, child : Obj) -> Unit = "gitilante_toast_overlay_set_child"
#borrow(handle, message)
extern "C" fn toast_overlay_add_toast_ext(handle : Obj, message : Bytes, timeout_seconds : Int) -> Unit = "gitilante_toast_overlay_add_toast"
extern "C" fn gesture_click_new_ext() -> Obj = "gitilante_gesture_click_new"
#borrow(handle)
extern "C" fn gesture_set_button_ext(handle : Obj, button : Int) -> Unit = "gitilante_gesture_set_button"
#borrow(handle)
extern "C" fn gesture_click_set_propagation_ext(handle : Obj, phase : Int) -> Unit = "gitilante_gesture_click_set_propagation"
#borrow(handle, controller)
extern "C" fn widget_add_controller_ext(handle : Obj, controller : Obj) -> Unit = "gitilante_widget_add_controller"
extern "C" fn event_controller_key_new_ext() -> Obj = "gitilante_event_controller_key_new"
extern "C" fn drawing_area_new_ext() -> Obj = "gitilante_drawing_area_new"
#borrow(handle)
extern "C" fn drawing_area_set_content_width_ext(handle : Obj, width : Int) -> Unit = "gitilante_drawing_area_set_content_width"
#borrow(text)
extern "C" fn clipboard_set_text_ext(text : Bytes) -> Unit = "gitilante_clipboard_set_text"
#borrow(css)
extern "C" fn add_css_ext(css : Bytes) -> Unit = "gitilante_add_css"
#borrow(window, content)
extern "C" fn window_set_content_ext(window : Obj, content : Obj) -> Unit = "gitilante_window_set_content"

pub fn style_dark() -> Bool {
  style_dark_ext()
}

pub fn alert_dialog_new(heading : String, body : String, confirm : String, cancel : String) -> Obj {
  alert_dialog_new_ext(to_cstr(heading), to_cstr(body), to_cstr(confirm), to_cstr(cancel))
}

pub fn dialog_new() -> Obj {
  dialog_new_ext()
}

pub fn dialog_set_title(dialog : Obj, title : String) -> Unit {
  dialog_set_title_ext(dialog, to_cstr(title))
}

pub fn window_title_new(title : String, subtitle : String) -> Obj {
  window_title_new_ext(to_cstr(title), to_cstr(subtitle))
}

pub fn window_title_set_title(handle : Obj, title : String) -> Unit {
  window_title_set_title_ext(handle, to_cstr(title))
}

pub fn window_title_set_subtitle(handle : Obj, subtitle : String) -> Unit {
  window_title_set_subtitle_ext(handle, to_cstr(subtitle))
}

pub fn toast_overlay_add_toast(handle : Obj, message : String, timeout_seconds : Int) -> Unit {
  toast_overlay_add_toast_ext(handle, to_cstr(message), timeout_seconds)
}

pub fn clipboard_set_text(text : String) -> Unit {
  clipboard_set_text_ext(to_cstr(text))
}

pub fn add_css(css : String) -> Unit {
  add_css_ext(to_cstr(css))
}

// --- Cairo ---
extern "C" fn cairo_set_color_ext(cr : Int64, r : Double, g : Double, b : Double, a : Double) -> Unit = "gitilante_cairo_set_color"
extern "C" fn cairo_set_line_width_ext(cr : Int64, width : Double) -> Unit = "gitilante_cairo_set_line_width"
extern "C" fn cairo_set_line_cap_ext(cr : Int64, cap : Int) -> Unit = "gitilante_cairo_set_line_cap"
extern "C" fn cairo_set_line_join_ext(cr : Int64, join : Int) -> Unit = "gitilante_cairo_set_line_join"
extern "C" fn cairo_new_path_ext(cr : Int64) -> Unit = "gitilante_cairo_new_path"
extern "C" fn cairo_move_to_ext(cr : Int64, x : Double, y : Double) -> Unit = "gitilante_cairo_move_to"
extern "C" fn cairo_line_to_ext(cr : Int64, x : Double, y : Double) -> Unit = "gitilante_cairo_line_to"
extern "C" fn cairo_stroke_ext(cr : Int64) -> Unit = "gitilante_cairo_stroke"
extern "C" fn cairo_fill_ext(cr : Int64) -> Unit = "gitilante_cairo_fill"
extern "C" fn cairo_rectangle_ext(cr : Int64, x : Double, y : Double, w : Double, h : Double) -> Unit = "gitilante_cairo_rectangle"
extern "C" fn cairo_arc_ext(cr : Int64, x : Double, y : Double, r : Double) -> Unit = "gitilante_cairo_arc"
#borrow(text)
extern "C" fn cairo_draw_text_ext(cr : Int64, x : Double, y : Double, text : Bytes, size : Double, r : Double, g : Double, b : Double, a : Double) -> Unit = "gitilante_cairo_draw_text"
#borrow(text)
extern "C" fn cairo_text_width_ext(cr : Int64, text : Bytes, size : Double) -> Double = "gitilante_cairo_text_width"

pub fn cairo_set_color(cr : Int64, r : Double, g : Double, b : Double, a : Double) -> Unit {
  cairo_set_color_ext(cr, r, g, b, a)
}

pub fn cairo_set_line_width(cr : Int64, width : Double) -> Unit {
  cairo_set_line_width_ext(cr, width)
}

pub fn cairo_set_line_cap(cr : Int64, cap : Int) -> Unit {
  cairo_set_line_cap_ext(cr, cap)
}

pub fn cairo_set_line_join(cr : Int64, join : Int) -> Unit {
  cairo_set_line_join_ext(cr, join)
}

pub fn cairo_move_to(cr : Int64, x : Double, y : Double) -> Unit {
  cairo_move_to_ext(cr, x, y)
}

pub fn cairo_line_to(cr : Int64, x : Double, y : Double) -> Unit {
  cairo_line_to_ext(cr, x, y)
}

pub fn cairo_rectangle(cr : Int64, x : Double, y : Double, w : Double, h : Double) -> Unit {
  cairo_rectangle_ext(cr, x, y, w, h)
}

pub fn cairo_arc(cr : Int64, x : Double, y : Double, r : Double) -> Unit {
  cairo_arc_ext(cr, x, y, r)
}

pub fn cairo_draw_text(cr : Int64, x : Double, y : Double, text : String, size : Double, r : Double, g : Double, b : Double, a : Double) -> Unit {
  cairo_draw_text_ext(cr, x, y, to_cstr(text), size, r, g, b, a)
}

pub fn cairo_text_width(cr : Int64, text : String, size : Double) -> Double {
  cairo_text_width_ext(cr, to_cstr(text), size)
}
// --- Phase 6 additions ---

#borrow(handle)
extern "C" fn widget_set_width_request_ext(handle : Obj, width : Int) -> Unit = "gitilante_widget_set_width_request"
#borrow(handle)
extern "C" fn label_set_selectable_ext(handle : Obj, selectable : Bool) -> Unit = "gitilante_label_set_selectable"
#borrow(handle)
extern "C" fn button_set_has_frame_ext(handle : Obj, frame : Bool) -> Unit = "gitilante_button_set_has_frame"
#borrow(label)
extern "C" fn toggle_button_new_label_ext(label : Bytes) -> Obj = "gitilante_toggle_button_new_label"
#borrow(handle, other)
extern "C" fn toggle_button_set_group_ext(handle : Obj, other : Obj) -> Unit = "gitilante_toggle_button_set_group"
#borrow(handle)
extern "C" fn toggle_button_set_active_ext(handle : Obj, active : Bool) -> Unit = "gitilante_toggle_button_set_active"
#borrow(handle)
extern "C" fn toggle_button_get_active_ext(handle : Obj) -> Bool = "gitilante_toggle_button_get_active"
extern "C" fn flow_box_new_ext() -> Obj = "gitilante_flow_box_new"
#borrow(handle)
extern "C" fn flow_box_set_column_mode_ext(handle : Obj) -> Unit = "gitilante_flow_box_set_column_mode"
#borrow(handle, child)
extern "C" fn flow_box_insert_ext(handle : Obj, child : Obj, position : Int) -> Unit = "gitilante_flow_box_insert"
#borrow(handle)
extern "C" fn flow_box_is_empty_ext(handle : Obj) -> Bool = "gitilante_flow_box_is_empty"
extern "C" fn overlay_new_ext() -> Obj = "gitilante_overlay_new"
#borrow(handle, child)
extern "C" fn overlay_set_child_ext(handle : Obj, child : Obj) -> Unit = "gitilante_overlay_set_child"
#borrow(handle, child)
extern "C" fn overlay_add_overlay_ext(handle : Obj, child : Obj) -> Unit = "gitilante_overlay_add_overlay"
#borrow(handle, row)
extern "C" fn listbox_select_row_ext(handle : Obj, row : Obj) -> Unit = "gitilante_listbox_select_row"
#borrow(handle)
extern "C" fn listbox_get_selected_row_ext(handle : Obj) -> Obj = "gitilante_listbox_get_selected_row"
#borrow(handle)
extern "C" fn listbox_row_get_index_ext(handle : Obj) -> Int = "gitilante_listbox_row_get_index"
#borrow(handle)
extern "C" fn listbox_row_set_activatable_ext(handle : Obj, activatable : Bool) -> Unit = "gitilante_listbox_row_set_activatable"
#borrow(handle)
extern "C" fn listbox_row_set_selectable_ext(handle : Obj, selectable : Bool) -> Unit = "gitilante_listbox_row_set_selectable"
#borrow(handle)
extern "C" fn adjustment_get_page_size_ext(handle : Obj) -> Double = "gitilante_adjustment_get_page_size"
#borrow(handle)
extern "C" fn adjustment_get_lower_ext(handle : Obj) -> Double = "gitilante_adjustment_get_lower"
#borrow(handle)
extern "C" fn adjustment_set_value_ext(handle : Obj, value : Double) -> Unit = "gitilante_adjustment_set_value"
#borrow(handle)
extern "C" fn listbox_row_y_ext(handle : Obj, index : Int) -> Double = "gitilante_listbox_row_y"
#borrow(handle)
extern "C" fn listbox_row_height_ext(handle : Obj, index : Int) -> Double = "gitilante_listbox_row_height"
#borrow(handle)
extern "C" fn buffer_connect_mark_set_ext(handle : Obj, id : Int) -> Unit = "gitilante_buffer_connect_mark_set"
#borrow(handle)
extern "C" fn buffer_has_selection_ext(handle : Obj) -> Bool = "gitilante_buffer_has_selection"
#borrow(handle)
extern "C" fn buffer_selection_start_line_ext(handle : Obj) -> Int = "gitilante_buffer_selection_start_line"
#borrow(handle)
extern "C" fn buffer_selection_end_line_ext(handle : Obj) -> Int = "gitilante_buffer_selection_end_line"
#borrow(handle)
extern "C" fn buffer_selection_end_line_offset_ext(handle : Obj) -> Int = "gitilante_buffer_selection_end_line_offset"
#borrow(handle, tag)
extern "C" fn buffer_apply_tag_line_range_ext(handle : Obj, tag : Obj, line : Int, start : Int, end : Int) -> Unit = "gitilante_buffer_apply_tag_line_range"
#borrow(handle)
extern "C" fn buffer_create_tag_anon_ext(handle : Obj) -> Obj = "gitilante_buffer_create_tag_anon"
#borrow(view_handle, scrolled_handle, buffer_handle)
extern "C" fn reveal_offset_ext(view_handle : Obj, scrolled_handle : Obj, buffer_handle : Obj, line : Int, char_offset : Int) -> Unit = "gitilante_reveal_offset"
#borrow(handle)
extern "C" fn gesture_connect_released_ext(handle : Obj, id : Int) -> Unit = "gitilante_gesture_connect_released"
extern "C" fn popover_new_ext() -> Obj = "gitilante_popover_new"
#borrow(popover, widget)
extern "C" fn popover_attach_ext(popover : Obj, widget : Obj) -> Unit = "gitilante_popover_attach"
#borrow(popover, child)
extern "C" fn popover_set_child_ext(popover : Obj, child : Obj) -> Unit = "gitilante_popover_set_child"
#borrow(popover)
extern "C" fn popover_popup_ext(popover : Obj) -> Unit = "gitilante_popover_popup"
#borrow(popover)
extern "C" fn popover_popdown_ext(popover : Obj) -> Unit = "gitilante_popover_popdown"
#borrow(handle)
extern "C" fn widget_detach_popovers_ext(handle : Obj) -> Unit = "gitilante_widget_detach_popovers"
extern "C" fn idle_add_ext(id : Int) -> Unit = "gitilante_idle_add"
extern "C" fn timeout_add_ms_ext(id : Int, ms : Int) -> Unit = "gitilante_timeout_add_ms"
#borrow(joined)
extern "C" fn spawn_argv_ext(joined : Bytes) -> Bool = "gitilante_spawn_argv"
#borrow(path)
extern "C" fn launch_default_ext(path : Bytes) -> Bool = "gitilante_launch_default"
extern "C" fn style_manager_default_ext() -> Obj = "gitilante_style_manager_default"
extern "C" fn source_view_new_ext() -> Obj = "gitilante_source_view_new"
#borrow(handle)
extern "C" fn widget_connect_focus_ext(handle : Obj, enter_id : Int, leave_id : Int) -> Unit = "gitilante_widget_connect_focus"
#borrow(handle)
extern "C" fn entry_select_region_ext(handle : Obj, start : Int, end : Int) -> Unit = "gitilante_entry_select_region"
extern "C" fn cairo_curve_to_ext(cr : Int64, x1 : Double, y1 : Double, x2 : Double, y2 : Double, x3 : Double, y3 : Double) -> Unit = "gitilante_cairo_curve_to"
extern "C" fn cairo_set_source_rgb_ext(cr : Int64, r : Double, g : Double, b : Double) -> Unit = "gitilante_cairo_set_source_rgb"

pub fn cairo_new_path(cr : Int64) -> Unit {
  cairo_new_path_ext(cr)
}

pub fn cairo_stroke(cr : Int64) -> Unit {
  cairo_stroke_ext(cr)
}

pub fn cairo_fill(cr : Int64) -> Unit {
  cairo_fill_ext(cr)
}

pub fn toggle_button_new_label(label : String) -> Obj {
  toggle_button_new_label_ext(to_cstr(label))
}

pub fn popover_new() -> Obj {
  popover_new_ext()
}

pub fn source_view_new() -> Obj {
  source_view_new_ext()
}

pub fn style_manager_default() -> Obj {
  style_manager_default_ext()
}

pub fn spawn_argv(args : Array[String]) -> Bool {
  let buffer = @buffer.Buffer()
  for arg in args {
    buffer.write_bytesview(to_cstr(arg).exact_view())
  }
  spawn_argv_ext(buffer.to_bytes())
}

pub fn launch_default(path : String) -> Bool {
  launch_default_ext(to_cstr(path))
}

pub fn cairo_curve_to(cr : Int64, x1 : Double, y1 : Double, x2 : Double, y2 : Double, x3 : Double, y3 : Double) -> Unit {
  cairo_curve_to_ext(cr, x1, y1, x2, y2, x3, y3)
}

pub fn cairo_set_source_rgb(cr : Int64, r : Double, g : Double, b : Double) -> Unit {
  cairo_set_source_rgb_ext(cr, r, g, b)
}

#borrow(handle)
extern "C" fn widget_first_child_ext(handle : Obj) -> Obj = "gitilante_widget_first_child"
#borrow(box, child)
extern "C" fn box_remove_child_ext(box : Obj, child : Obj) -> Unit = "gitilante_box_remove_child"
#borrow(handle)
extern "C" fn flow_box_remove_all_ext(handle : Obj) -> Unit = "gitilante_flow_box_remove_all"


pub fn box_remove_child(box : Obj, child : Obj) -> Unit {
  box_remove_child_ext(box, child)
}

#borrow(path)
extern "C" fn file_is_regular_ext(path : Bytes) -> Bool = "gitilante_file_is_regular"

pub fn file_is_regular(path : String) -> Bool {
  file_is_regular_ext(to_cstr(path))
}

// --- Generated public wrappers for the extern declarations above ---

pub fn set_signal_func(f : FuncRef[(Int, Obj, Bytes, Int, Int) -> Int],
) -> Unit {
  set_signal_func_ext(f)
}

pub fn connect_void(handle : Obj, signal : String, id : Int) -> UInt64 {
  connect_void_ext(handle, to_cstr(signal), id)
}

pub fn connect_text(handle : Obj, signal : String, id : Int) -> UInt64 {
  connect_text_ext(handle, to_cstr(signal), id)
}

pub fn connect_row_selected(handle : Obj, id : Int) -> UInt64 {
  connect_row_selected_ext(handle, id)
}

pub fn connect_row_activated(handle : Obj, id : Int) -> UInt64 {
  connect_row_activated_ext(handle, id)
}

pub fn gesture_connect_pressed(handle : Obj, id : Int) -> UInt64 {
  gesture_connect_pressed_ext(handle, id)
}

pub fn connect_key_pressed(handle : Obj, id : Int) -> UInt64 {
  connect_key_pressed_ext(handle, id)
}

pub fn connect_value_changed(handle : Obj, id : Int) -> UInt64 {
  connect_value_changed_ext(handle, id)
}

pub fn connect_response(handle : Obj, id : Int) -> UInt64 {
  connect_response_ext(handle, id)
}

pub fn set_draw_func(f : FuncRef[(Int, Int64, Int, Int) -> Unit],
) -> Unit {
  set_draw_func_ext(f)
}

pub fn drawing_area_set_draw(handle : Obj, id : Int) -> Unit {
  drawing_area_set_draw_ext(handle, id)
}

pub fn spinner_new() -> Obj {
  spinner_new_ext()
}

pub fn spinner_start(handle : Obj) -> Unit {
  spinner_start_ext(handle)
}

pub fn spinner_stop(handle : Obj) -> Unit {
  spinner_stop_ext(handle)
}

pub fn box_append(box : Obj, child : Obj) -> Unit {
  box_append_ext(box, child)
}

pub fn box_remove(box : Obj, child : Obj) -> Unit {
  box_remove_ext(box, child)
}

pub fn scrolled_window_new() -> Obj {
  scrolled_window_new_ext()
}

pub fn scrolled_window_set_child(handle : Obj, child : Obj) -> Unit {
  scrolled_window_set_child_ext(handle, child)
}

pub fn scrolled_window_set_policy(handle : Obj, h : Int, v : Int) -> Unit {
  scrolled_window_set_policy_ext(handle, h, v)
}

pub fn scrolled_window_get_vadjustment(handle : Obj) -> Obj {
  scrolled_window_get_vadjustment_ext(handle)
}

pub fn adjustment_get_value(handle : Obj) -> Double {
  adjustment_get_value_ext(handle)
}

pub fn adjustment_get_upper(handle : Obj) -> Double {
  adjustment_get_upper_ext(handle)
}

pub fn paned_new(orientation : Int) -> Obj {
  paned_new_ext(orientation)
}

pub fn paned_set_start_child(handle : Obj, child : Obj) -> Unit {
  paned_set_start_child_ext(handle, child)
}

pub fn paned_set_end_child(handle : Obj, child : Obj) -> Unit {
  paned_set_end_child_ext(handle, child)
}

pub fn paned_set_position(handle : Obj, position : Int) -> Unit {
  paned_set_position_ext(handle, position)
}

pub fn paned_set_resize_start_child(handle : Obj, resize : Bool) -> Unit {
  paned_set_resize_start_child_ext(handle, resize)
}

pub fn paned_set_shrink_start_child(handle : Obj, shrink : Bool) -> Unit {
  paned_set_shrink_start_child_ext(handle, shrink)
}

pub fn listbox_new() -> Obj {
  listbox_new_ext()
}

pub fn listbox_set_selection_mode(handle : Obj, mode : Int) -> Unit {
  listbox_set_selection_mode_ext(handle, mode)
}

pub fn listbox_set_activate_on_single_click(handle : Obj, single : Bool) -> Unit {
  listbox_set_activate_on_single_click_ext(handle, single)
}

pub fn listbox_append(handle : Obj, row : Obj) -> Unit {
  listbox_append_ext(handle, row)
}

pub fn listbox_remove(handle : Obj, row : Obj) -> Unit {
  listbox_remove_ext(handle, row)
}


pub fn listbox_row_count(handle : Obj) -> Int {
  listbox_row_count_ext(handle)
}

pub fn listbox_unselect_all(handle : Obj) -> Unit {
  listbox_unselect_all_ext(handle)
}

pub fn listbox_row_new() -> Obj {
  listbox_row_new_ext()
}

pub fn listbox_row_set_child(handle : Obj, child : Obj) -> Unit {
  listbox_row_set_child_ext(handle, child)
}

pub fn entry_new() -> Obj {
  entry_new_ext()
}

pub fn search_entry_new() -> Obj {
  search_entry_new_ext()
}

pub fn text_buffer_new() -> Obj {
  text_buffer_new_ext()
}

pub fn text_view_new() -> Obj {
  text_view_new_ext()
}

pub fn source_view_new_with_buffer(buffer : Obj) -> Obj {
  source_view_new_with_buffer_ext(buffer)
}

pub fn source_buffer_new() -> Obj {
  source_buffer_new_ext()
}

pub fn text_view_set_buffer(handle : Obj, buffer : Obj) -> Unit {
  text_view_set_buffer_ext(handle, buffer)
}

pub fn text_view_set_editable(handle : Obj, editable : Bool) -> Unit {
  text_view_set_editable_ext(handle, editable)
}

pub fn text_view_set_monospace(handle : Obj, mono : Bool) -> Unit {
  text_view_set_monospace_ext(handle, mono)
}

pub fn text_view_set_cursor_visible(handle : Obj, visible : Bool) -> Unit {
  text_view_set_cursor_visible_ext(handle, visible)
}

pub fn text_view_set_wrap_mode(handle : Obj, mode : Int) -> Unit {
  text_view_set_wrap_mode_ext(handle, mode)
}

pub fn text_view_set_margins(handle : Obj, left : Int, right : Int, top : Int, bottom : Int) -> Unit {
  text_view_set_margins_ext(handle, left, right, top, bottom)
}

pub fn text_view_set_pixels(handle : Obj, above : Int, below : Int) -> Unit {
  text_view_set_pixels_ext(handle, above, below)
}

pub fn text_view_set_accepts_tab(handle : Obj, accepts : Bool) -> Unit {
  text_view_set_accepts_tab_ext(handle, accepts)
}

pub fn text_view_set_highlight_current_line(handle : Obj, on : Bool) -> Unit {
  text_view_set_highlight_current_line_ext(handle, on)
}

pub fn text_view_scroll_to_line(handle : Obj, buffer : Obj, line : Int) -> Unit {
  text_view_scroll_to_line_ext(handle, buffer, line)
}

pub fn buffer_line_count(handle : Obj) -> Int {
  buffer_line_count_ext(handle)
}

pub fn buffer_remove_all_tags(handle : Obj) -> Unit {
  buffer_remove_all_tags_ext(handle)
}

pub fn buffer_apply_tag_chars(handle : Obj, tag : Obj, start : Int, end : Int) -> Unit {
  buffer_apply_tag_chars_ext(handle, tag, start, end)
}

pub fn buffer_apply_tag_line(handle : Obj, tag : Obj, line : Int) -> Unit {
  buffer_apply_tag_line_ext(handle, tag, line)
}

pub fn source_buffer_guess_language(buffer : Obj, path : String) -> Unit {
  source_buffer_guess_language_ext(buffer, to_cstr(path))
}

pub fn source_buffer_set_highlight(buffer : Obj, highlight : Bool) -> Unit {
  source_buffer_set_highlight_ext(buffer, highlight)
}

pub fn source_buffer_set_scheme_for_dark(buffer : Obj, dark : Bool) -> Unit {
  source_buffer_set_scheme_for_dark_ext(buffer, dark)
}

pub fn dialog_set_child(dialog : Obj, child : Obj) -> Unit {
  dialog_set_child_ext(dialog, child)
}

pub fn dialog_set_size(dialog : Obj, width : Int, height : Int) -> Unit {
  dialog_set_size_ext(dialog, width, height)
}

pub fn dialog_present(dialog : Obj, parent : Obj) -> Unit {
  dialog_present_ext(dialog, parent)
}

pub fn dialog_close(dialog : Obj) -> Unit {
  dialog_close_ext(dialog)
}

pub fn alert_dialog_choose(dialog : Obj, parent : Obj) -> Unit {
  alert_dialog_choose_ext(dialog, parent)
}

pub fn toolbar_view_new() -> Obj {
  toolbar_view_new_ext()
}

pub fn toolbar_view_add_top_bar(handle : Obj, widget : Obj) -> Unit {
  toolbar_view_add_top_bar_ext(handle, widget)
}

pub fn toolbar_view_set_content(handle : Obj, widget : Obj) -> Unit {
  toolbar_view_set_content_ext(handle, widget)
}

pub fn header_bar_new() -> Obj {
  header_bar_new_ext()
}

pub fn header_bar_pack_start(handle : Obj, widget : Obj) -> Unit {
  header_bar_pack_start_ext(handle, widget)
}

pub fn header_bar_pack_end(handle : Obj, widget : Obj) -> Unit {
  header_bar_pack_end_ext(handle, widget)
}

pub fn header_bar_set_title_widget(handle : Obj, widget : Obj) -> Unit {
  header_bar_set_title_widget_ext(handle, widget)
}

pub fn toast_overlay_new() -> Obj {
  toast_overlay_new_ext()
}

pub fn toast_overlay_set_child(handle : Obj, child : Obj) -> Unit {
  toast_overlay_set_child_ext(handle, child)
}

pub fn gesture_click_new() -> Obj {
  gesture_click_new_ext()
}

pub fn gesture_set_button(handle : Obj, button : Int) -> Unit {
  gesture_set_button_ext(handle, button)
}

pub fn gesture_click_set_propagation(handle : Obj, phase : Int) -> Unit {
  gesture_click_set_propagation_ext(handle, phase)
}

pub fn widget_add_controller(handle : Obj, controller : Obj) -> Unit {
  widget_add_controller_ext(handle, controller)
}

pub fn event_controller_key_new() -> Obj {
  event_controller_key_new_ext()
}

pub fn drawing_area_new() -> Obj {
  drawing_area_new_ext()
}

pub fn drawing_area_set_content_width(handle : Obj, width : Int) -> Unit {
  drawing_area_set_content_width_ext(handle, width)
}

pub fn window_set_content(window : Obj, content : Obj) -> Unit {
  window_set_content_ext(window, content)
}

pub fn widget_set_width_request(handle : Obj, width : Int) -> Unit {
  widget_set_width_request_ext(handle, width)
}

pub fn label_set_selectable(handle : Obj, selectable : Bool) -> Unit {
  label_set_selectable_ext(handle, selectable)
}

pub fn button_set_has_frame(handle : Obj, frame : Bool) -> Unit {
  button_set_has_frame_ext(handle, frame)
}

pub fn toggle_button_set_group(handle : Obj, other : Obj) -> Unit {
  toggle_button_set_group_ext(handle, other)
}

pub fn toggle_button_set_active(handle : Obj, active : Bool) -> Unit {
  toggle_button_set_active_ext(handle, active)
}

pub fn toggle_button_get_active(handle : Obj) -> Bool {
  toggle_button_get_active_ext(handle)
}

pub fn flow_box_new() -> Obj {
  flow_box_new_ext()
}

pub fn flow_box_set_column_mode(handle : Obj) -> Unit {
  flow_box_set_column_mode_ext(handle)
}

pub fn flow_box_insert(handle : Obj, child : Obj, position : Int) -> Unit {
  flow_box_insert_ext(handle, child, position)
}

pub fn flow_box_is_empty(handle : Obj) -> Bool {
  flow_box_is_empty_ext(handle)
}

pub fn overlay_new() -> Obj {
  overlay_new_ext()
}

pub fn overlay_set_child(handle : Obj, child : Obj) -> Unit {
  overlay_set_child_ext(handle, child)
}

pub fn overlay_add_overlay(handle : Obj, child : Obj) -> Unit {
  overlay_add_overlay_ext(handle, child)
}

pub fn listbox_select_row(handle : Obj, row : Obj) -> Unit {
  listbox_select_row_ext(handle, row)
}


pub fn listbox_row_get_index(handle : Obj) -> Int {
  listbox_row_get_index_ext(handle)
}

pub fn listbox_row_set_activatable(handle : Obj, activatable : Bool) -> Unit {
  listbox_row_set_activatable_ext(handle, activatable)
}

pub fn listbox_row_set_selectable(handle : Obj, selectable : Bool) -> Unit {
  listbox_row_set_selectable_ext(handle, selectable)
}

pub fn adjustment_get_page_size(handle : Obj) -> Double {
  adjustment_get_page_size_ext(handle)
}

pub fn adjustment_get_lower(handle : Obj) -> Double {
  adjustment_get_lower_ext(handle)
}

pub fn adjustment_set_value(handle : Obj, value : Double) -> Unit {
  adjustment_set_value_ext(handle, value)
}

pub fn listbox_row_y(handle : Obj, index : Int) -> Double {
  listbox_row_y_ext(handle, index)
}

pub fn listbox_row_height(handle : Obj, index : Int) -> Double {
  listbox_row_height_ext(handle, index)
}

pub fn buffer_connect_mark_set(handle : Obj, id : Int) -> Unit {
  buffer_connect_mark_set_ext(handle, id)
}

pub fn buffer_has_selection(handle : Obj) -> Bool {
  buffer_has_selection_ext(handle)
}

pub fn buffer_selection_start_line(handle : Obj) -> Int {
  buffer_selection_start_line_ext(handle)
}

pub fn buffer_selection_end_line(handle : Obj) -> Int {
  buffer_selection_end_line_ext(handle)
}

pub fn buffer_selection_end_line_offset(handle : Obj) -> Int {
  buffer_selection_end_line_offset_ext(handle)
}

pub fn buffer_apply_tag_line_range(handle : Obj, tag : Obj, line : Int, start : Int, end : Int) -> Unit {
  buffer_apply_tag_line_range_ext(handle, tag, line, start, end)
}

pub fn buffer_create_tag_anon(handle : Obj) -> Obj {
  buffer_create_tag_anon_ext(handle)
}

pub fn reveal_offset(view_handle : Obj, scrolled_handle : Obj, buffer_handle : Obj, line : Int, char_offset : Int) -> Unit {
  reveal_offset_ext(view_handle, scrolled_handle, buffer_handle, line, char_offset)
}

pub fn gesture_connect_released(handle : Obj, id : Int) -> Unit {
  gesture_connect_released_ext(handle, id)
}

pub fn popover_attach(popover : Obj, widget : Obj) -> Unit {
  popover_attach_ext(popover, widget)
}

pub fn popover_set_child(popover : Obj, child : Obj) -> Unit {
  popover_set_child_ext(popover, child)
}

pub fn popover_popup(popover : Obj) -> Unit {
  popover_popup_ext(popover)
}

pub fn popover_popdown(popover : Obj) -> Unit {
  popover_popdown_ext(popover)
}

pub fn widget_detach_popovers(handle : Obj) -> Unit {
  widget_detach_popovers_ext(handle)
}

pub fn idle_add(id : Int) -> Unit {
  idle_add_ext(id)
}

pub fn timeout_add_ms(id : Int, ms : Int) -> Unit {
  timeout_add_ms_ext(id, ms)
}

pub fn widget_connect_focus(handle : Obj, enter_id : Int, leave_id : Int) -> Unit {
  widget_connect_focus_ext(handle, enter_id, leave_id)
}

pub fn entry_select_region(handle : Obj, start : Int, end : Int) -> Unit {
  entry_select_region_ext(handle, start, end)
}

pub fn flow_box_remove_all(handle : Obj) -> Unit {
  flow_box_remove_all_ext(handle)
}

#borrow(handle, tag)
extern "C" fn buffer_remove_tag_ext(handle : Obj, tag : Obj) -> Unit = "gitilante_buffer_remove_tag"
#borrow(handle)
extern "C" fn buffer_get_selection_text_ext(handle : Obj) -> Bytes = "gitilante_buffer_get_selection_text"
#borrow(view_handle, scrolled_handle, buffer_handle)
extern "C" fn reveal_char_offset_ext(view_handle : Obj, scrolled_handle : Obj, buffer_handle : Obj, char_offset : Int) -> Unit = "gitilante_reveal_char_offset"
#borrow(handle, markup)
extern "C" fn label_set_markup_ext(handle : Obj, markup : Bytes) -> Unit = "gitilante_label_set_markup"
#borrow(handle, text)
extern "C" fn buffer_insert_at_end_tagged_ext(handle : Obj, text : Bytes, tag : Obj) -> Unit = "gitilante_buffer_insert_at_end_tagged"
#borrow(handle)
extern "C" fn buffer_line_char_count_ext(handle : Obj, line : Int) -> Int = "gitilante_buffer_line_char_count"

pub fn buffer_remove_tag(handle : Obj, tag : Obj) -> Unit {
  buffer_remove_tag_ext(handle, tag)
}

pub fn buffer_get_selection_text(handle : Obj) -> String {
  from_cstr(buffer_get_selection_text_ext(handle))
}

pub fn reveal_char_offset(view_handle : Obj, scrolled_handle : Obj, buffer_handle : Obj, char_offset : Int) -> Unit {
  reveal_char_offset_ext(view_handle, scrolled_handle, buffer_handle, char_offset)
}

pub fn label_set_markup(handle : Obj, markup : String) -> Unit {
  label_set_markup_ext(handle, to_cstr(markup))
}

pub fn buffer_insert_at_end_tagged(handle : Obj, text : String, tag : Obj) -> Unit {
  buffer_insert_at_end_tagged_ext(handle, to_cstr(text), tag)
}

pub fn buffer_line_char_count(handle : Obj, line : Int) -> Int {
  buffer_line_char_count_ext(handle, line)
}

#borrow(handle, prop)
extern "C" fn tag_set_rgba_ext(handle : Obj, prop : Bytes, r : Double, g : Double, b : Double, a : Double) -> Unit = "gitilante_tag_set_rgba"

pub fn tag_set_rgba(handle : Obj, prop : String, r : Double, g : Double, b : Double, a : Double) -> Unit {
  tag_set_rgba_ext(handle, to_cstr(prop), r, g, b, a)
}

#borrow(text)
extern "C" fn write_stdout_ext(text : Bytes) -> Unit = "gitilante_write_stdout"

#borrow(handle, signal)
extern "C" fn connect_notify_ext(handle : Obj, signal : Bytes, id : Int) -> UInt64 = "gitilante_connect_notify"

pub fn write_stdout(text : String) -> Unit {
  write_stdout_ext(to_cstr(text))
}

#borrow(handle)
extern "C" fn is_null_ext(handle : Obj) -> Bool = "gitilante_is_null"

pub fn is_null(handle : Obj) -> Bool {
  is_null_ext(handle)
}

pub fn listbox_row_at_index(handle : Obj, index : Int) -> Obj? {
  let row = listbox_row_at_index_ext(handle, index)
  if is_null(row) {
    None
  } else {
    Some(row)
  }
}

pub fn listbox_get_selected_row(handle : Obj) -> Obj? {
  let row = listbox_get_selected_row_ext(handle)
  if is_null(row) {
    None
  } else {
    Some(row)
  }
}

pub fn widget_first_child(handle : Obj) -> Obj? {
  let child = widget_first_child_ext(handle)
  if is_null(child) {
    None
  } else {
    Some(child)
  }
}

extern "C" fn gtk_init_check_ext() -> Bool = "gitilante_gtk_init_check"

pub fn gtk_init_check() -> Bool {
  gtk_init_check_ext()
}

#borrow(handle)
extern "C" fn widget_y_in_parent_ext(handle : Obj) -> Double = "gitilante_widget_y_in_parent"

pub fn widget_y_in_parent(handle : Obj) -> Double {
  widget_y_in_parent_ext(handle)
}
