// Graph gutter rendering for the History (BRANCH.md sections 32-38).
//
// The whole repository History graph is rendered by one overlaid
// DrawingArea. Commit rows only reserve the gutter width.

let lane_width : Double = 16.0
let node_radius : Double = 4.0
let edge_width : Double = 2.0
let gutter_padding : Double = 6.0

let palette_light : Array[(Double, Double, Double)] = [
  (0.31, 0.27, 0.80),
  (0.00, 0.44, 0.60),
  (0.55, 0.29, 0.62),
  (0.70, 0.35, 0.05),
  (0.10, 0.48, 0.22),
  (0.62, 0.10, 0.32),
  (0.42, 0.36, 0.05),
  (0.05, 0.45, 0.50),
]

let palette_dark : Array[(Double, Double, Double)] = [
  (0.55, 0.51, 0.95),
  (0.35, 0.72, 0.85),
  (0.78, 0.55, 0.85),
  (0.95, 0.65, 0.35),
  (0.45, 0.78, 0.48),
  (0.90, 0.45, 0.62),
  (0.80, 0.72, 0.35),
  (0.40, 0.75, 0.78),
]

///| Gutter width for a graph with `max_lanes` lanes.
fn graph_gutter_width(max_lanes : Int) -> Int {
  let width = 2.0 * gutter_padding + max_lanes.to_double() * lane_width
  width.to_int()
}

struct GraphGutter {
  area : @ffi.Obj
  list : @ffi.Obj
  mut graph : @graph.HistoryGraph?
  mut dark : Bool
}

///| Creates the graph canvas for `list` (hidden until a graph is set).
fn GraphGutter::GraphGutter(list : @ffi.Obj) -> GraphGutter {
  let area = @ffi.drawing_area_new()
  @ffi.widget_set_halign(area, align_start)
  @ffi.widget_set_valign(area, align_fill)
  @ffi.widget_set_vexpand(area, true)
  @ffi.widget_set_can_target(area, false)
  @ffi.widget_set_focusable(area, false)
  @ffi.widget_set_visible(area, false)
  let gutter : GraphGutter = { area, list, graph: None, dark: false }
  @ffi.on_draw(area, fn(cr, _width, height) {
    match gutter.graph {
      Some(graph) => draw_history_graph(cr, height.to_double(), gutter.list, graph, gutter.dark)
      None => ()
    }
  })
  gutter
}

///| Replaces the graph shown by the canvas.
fn GraphGutter::update(self : GraphGutter, graph : @graph.HistoryGraph?, dark : Bool) -> Unit {
  self.dark = dark
  self.graph = graph
  match graph {
    Some(graph) => {
      @ffi.drawing_area_set_content_width(self.area, graph_gutter_width(graph.max_lanes))
      @ffi.widget_set_visible(self.area, !graph.rows.is_empty())
    }
    None => @ffi.widget_set_visible(self.area, false)
  }
  @ffi.widget_queue_draw(self.area)
}

priv struct RowGeometry {
  top : Double
  center : Double
  bottom : Double
}

///| Draws all loaded commit rows in one Cairo surface.
fn draw_history_graph(
  cr : Int64,
  canvas_height : Double,
  list : @ffi.Obj,
  graph : @graph.HistoryGraph,
  dark : Bool,
) -> Unit {
  ignore(dark)
  let palette = if dark { palette_dark } else { palette_light }
  let bounds : Array[(Double, Double)] = []
  for index, _row in graph.rows {
    let height = @ffi.listbox_row_height(list, index)
    if height <= 0.0 && @ffi.listbox_row_at_index(list, index) is None {
      break
    }
    let top = @ffi.listbox_row_y(list, index)
    bounds.push((top, top + height))
  }
  if bounds.is_empty() {
    return
  }
  let geometry : Array[RowGeometry] = []
  for index, bound in bounds {
    let (row_top, row_bottom) = bound
    let top = if index == 0 {
      if row_top > 0.0 { row_top } else { 0.0 }
    } else {
      (bounds[index - 1].1 + row_top) / 2.0
    }
    let bottom = if index + 1 == bounds.length() {
      if row_bottom < canvas_height { row_bottom } else { canvas_height }
    } else {
      (row_bottom + bounds[index + 1].0) / 2.0
    }
    geometry.push({ top, center: (row_top + row_bottom) / 2.0, bottom })
  }
  @ffi.cairo_set_line_width(cr, edge_width)
  @ffi.cairo_set_line_cap(cr, 2)
  @ffi.cairo_set_line_join(cr, 1)
  for color_index in 0..<palette.length() {
    @ffi.cairo_new_path(cr)
    let mut has_segments = false
    for row_index, row in graph.rows {
      let geo = geometry[row_index]
      for edge in row.edges {
        if edge.color_slot % palette.length() != color_index {
          continue
        }
        match (edge.from, edge.to) {
          (@graph.Top(from), @graph.Bottom(to)) => {
            graph_segment(cr, lane_x(from), geo.top, lane_x(to), geo.bottom)
            has_segments = true
          }
          (@graph.Top(from), @graph.Node) => {
            graph_segment(cr, lane_x(from), geo.top, lane_x(row.node.lane), geo.center)
            has_segments = true
          }
          (@graph.Node, @graph.Bottom(to)) => {
            graph_segment(cr, lane_x(row.node.lane), geo.center, lane_x(to), geo.bottom)
            has_segments = true
          }
          _ => ()
        }
      }
    }
    if has_segments {
      let color = palette[color_index]
      @ffi.cairo_set_color(cr, color.0, color.1, color.2, 1.0)
      @ffi.cairo_stroke(cr)
    }
  }
  @ffi.cairo_set_line_width(cr, edge_width)
  @ffi.cairo_set_line_cap(cr, 1)
  for row_index, row in graph.rows {
    let geo = geometry[row_index]
    let mut has_incoming = false
    let mut has_outgoing = false
    for edge in row.edges {
      if edge.to is @graph.Node {
        has_incoming = true
      }
      if edge.from is @graph.Node {
        has_outgoing = true
      }
    }
    if !has_incoming || has_outgoing {
      continue
    }
    let color = palette[row.node.color_slot % palette.length()]
    @ffi.cairo_set_color(cr, color.0, color.1, color.2, 1.0)
    @ffi.cairo_move_to(cr, lane_x(row.node.lane), geo.center)
    let end_y = if geo.center + 2.0 * node_radius < geo.bottom {
      geo.center + 2.0 * node_radius
    } else {
      geo.bottom
    }
    @ffi.cairo_line_to(cr, lane_x(row.node.lane), end_y)
    @ffi.cairo_stroke(cr)
  }
  for row_index, row in graph.rows {
    let geo = geometry[row_index]
    let color = palette[row.node.color_slot % palette.length()]
    @ffi.cairo_set_color(cr, color.0, color.1, color.2, 1.0)
    let node_x = lane_x(row.node.lane)
    @ffi.cairo_arc(cr, node_x, geo.center, node_radius)
    @ffi.cairo_fill(cr)
    if row.node.kind is @graph.Merge {
      @ffi.cairo_set_line_width(cr, 1.5)
      @ffi.cairo_arc(cr, node_x, geo.center, node_radius + 1.5)
      @ffi.cairo_stroke(cr)
    }
  }
}

///| Horizontal position of a lane.
fn lane_x(lane : Int) -> Double {
  gutter_padding + lane_width / 2.0 + lane.to_double() * lane_width
}

///| Strokes a segment between two points.
fn graph_segment(
  cr : Int64,
  from_x : Double,
  from_y : Double,
  to_x : Double,
  to_y : Double,
) -> Unit {
  @ffi.cairo_move_to(cr, from_x, from_y)
  let diff = from_x - to_x
  if diff < 0.0 && diff > -0.5 || diff >= 0.0 && diff < 0.5 {
    @ffi.cairo_line_to(cr, to_x, to_y)
  } else {
    let middle = (from_y + to_y) / 2.0
    @ffi.cairo_curve_to(cr, from_x, middle, to_x, middle, to_x, to_y)
  }
}