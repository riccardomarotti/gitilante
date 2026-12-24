// Pure commit-graph layout for the History (BRANCH.md sections 14-30).
//
// The layout is computed from the commit DAG alone (object names and parent
// lists) over the topological order produced by `git log --topo-order`, where
// every commit comes before its parents (BRANCH.md section 6). Nothing here
// knows about GTK: the drawing callback only renders these rows
// (BRANCH.md section 53).
//
// Rows speak in lane indices. Every row has a top edge (the incoming lines), a
// commit node and a bottom edge (the lines towards the parents):
//
// Top(i) ───▶ Node ───▶ Bottom(j)
//
// A lane crossing the row connects `Top(i)` to `Bottom(j)`; when lanes end and
// the survivors compact left, `i` and `j` record the shift so the renderer can
// draw the transition (BRANCH.md section 27).

///| Shape of the commit node (BRANCH.md section 37).
#derive(Eq, @debug.Debug)
pub(all) enum GraphNodeKind {
  /// A commit with zero or one parents.
  Normal
  /// A merge commit (two or more parents).
  Merge
}

///| The commit node of a row.
#derive(Eq, @debug.Debug)
pub(all) struct GraphNode {
  /// Lane index of the node; stable across the top and bottom of the row.
  lane : Int
  /// Color slot: constant along a line, mapped to a palette by the renderer
  /// (BRANCH.md sections 29-31).
  color_slot : Int
  /// Node shape.
  kind : GraphNodeKind
}

///| Where a graph edge touches a row.
#derive(Eq, @debug.Debug)
pub(all) enum GraphPoint {
  /// The top edge of the row, at the given lane (incoming lines).
  Top(Int)
  /// The commit node.
  Node
  /// The bottom edge of the row, at the given lane (lines to the parents).
  Bottom(Int)
}

///| A line segment crossing a row.
#derive(Eq, @debug.Debug)
pub(all) struct GraphEdge {
  /// Where the segment starts (top of the row or the node).
  from : GraphPoint
  /// Where the segment ends (bottom of the row or the node).
  to : GraphPoint
  /// Color slot of the segment (BRANCH.md section 30).
  color_slot : Int
}

///| Everything needed to draw one History row (BRANCH.md section 16).
#derive(Eq, @debug.Debug)
pub(all) struct GraphRow {
  /// Commit shown by the row.
  oid : String
  /// The commit node.
  node : GraphNode
  /// Segments crossing the row.
  edges : Array[GraphEdge]
  /// Lanes needed to draw the row (highest lane index + 1).
  lane_count : Int
}

///| The layout of the loaded history (BRANCH.md section 54).
#derive(Eq, @debug.Debug)
pub(all) struct HistoryGraph {
  /// One row per commit, in the same order as the input.
  rows : Array[GraphRow]
  /// Widest row: the gutter is this wide for every row (BRANCH.md section 68).
  max_lanes : Int
}

///| A lane still open while walking down the history (BRANCH.md section 18).
priv struct ActiveLane {
  /// Commit the lane is waiting for.
  target_oid : String
  /// Color of the lane.
  color_slot : Int
}

///| Where a parent of the current commit continues (BRANCH.md sections 23-26).
priv enum ParentSlot {
  /// The parent is already expected on the given incoming lane.
  Existing(Int)
  /// The parent needs a new lane.
  New
  /// The same parent was already placed by an earlier position.
  Duplicate
}

///| Computes the graph layout of the given topologically ordered commits.
pub fn layout_commits(commits : Array[@mcommit.Commit]) -> HistoryGraph {
  let active : Array[ActiveLane] = []
  let next_color : @ref.Ref[Int] = @ref.Ref(0)
  let rows : Array[GraphRow] = []
  for commit in commits {
    let incoming_lanes = active.length()
    let edges : Array[GraphEdge] = []
    // The lanes already waiting for this commit converge into its node; the
    // leftmost one is the node lane (BRANCH.md sections 19 and 26).
    let matching : Array[Int] = []
    for index, lane in active {
      if lane.target_oid == commit.oid {
        matching.push(index)
      }
    }
    let node_lane = if matching.length() > 0 {
      matching[0]
    } else {
      incoming_lanes
    }
    let node_color = if matching.length() > 0 {
      active[matching[0]].color_slot
    } else {
      // A branch tip nobody expects yet: open a new lane on the right
      // (BRANCH.md section 20).
      next_color.val = next_color.val + 1
      next_color.val - 1
    }
    for index in matching {
      edges.push(
        {
          from: Top(index),
          to: Node,
          color_slot: active[index].color_slot,
        },
      )
    }
    // Classify the parents: reuse the lane of an already expected parent
    // (BRANCH.md section 25) and never open two lanes for the same parent
    // (BRANCH.md section 23).
    let slots : Array[ParentSlot] = []
    for position, parent in commit.parents {
      let duplicate = commit.parents[:position].any(earlier => earlier == parent)
      let mut existing : Int? = None
      for index, lane in active {
        if existing is None && lane.target_oid == parent {
          existing = Some(index)
        }
      }
      let slot = if duplicate {
        Duplicate
      } else {
        match existing {
          Some(lane) => Existing(lane)
          None => New
        }
      }
      slots.push(slot)
    }
    // Outgoing lane state: the resolved lanes free their slot for the new
    // parent lanes (the first parent keeps the node lane and color, the
    // others open next to it), while the surviving lanes keep their order
    // and compact left (BRANCH.md sections 21-27).
    let next : Array[ActiveLane] = []
    let relocated : Array[Int?] = Array::make(incoming_lanes, None)
    let parent_lane : Array[Int?] = Array::make(commit.parents.length(), None)
    let mut spliced = false
    for index, lane in active {
      if lane.target_oid == commit.oid {
        if !spliced {
          spliced = true
          splice_parents(commit, slots, node_color, next, parent_lane, next_color)
        }
        continue
      }
      relocated[index] = Some(next.length())
      next.push({ target_oid: lane.target_oid, color_slot: lane.color_slot })
    }
    if !spliced {
      // The node opened a new lane: its parents continue below it.
      splice_parents(commit, slots, node_color, next, parent_lane, next_color)
    }
    // The segments from the node to each parent lane.
    for position, slot in slots {
      let bottom : Int? = match slot {
        Duplicate => continue
        Existing(lane) => relocated[lane]
        New => parent_lane[position]
      }
      match bottom {
        Some(bottom) =>
          edges.push(
            {
              from: Node,
              to: Bottom(bottom),
              // A converging line takes the color of the surviving lane
              // (BRANCH.md section 30).
              color_slot: next[bottom].color_slot,
            },
          )
        None => ()
      }
    }
    // ...and the lanes crossing the row untouched.
    for index, lane in active {
      match relocated[index] {
        Some(bottom) =>
          edges.push({ from: Top(index), to: Bottom(bottom), color_slot: lane.color_slot })
        None => ()
      }
    }
    let lane_count = if incoming_lanes > next.length() {
      incoming_lanes
    } else {
      next.length()
    }
    let with_node = if lane_count > node_lane + 1 { lane_count } else { node_lane + 1 }
    let kind = if commit.parents.length() > 1 { Merge } else { Normal }
    rows.push(
      {
        oid: commit.oid,
        node: { lane: node_lane, color_slot: node_color, kind },
        edges,
        lane_count: with_node,
      },
    )
    // Replace the contents of `active` with `next` (MoonBit has no move).
    active.clear()
    for lane in next {
      active.push(lane)
    }
  }
  let mut max_lanes = 0
  for row in rows {
    if row.lane_count > max_lanes {
      max_lanes = row.lane_count
    }
  }
  { rows, max_lanes }
}

///| Places the new parent lanes into the slot freed by the resolved lanes.
fn splice_parents(
  commit : @mcommit.Commit,
  slots : Array[ParentSlot],
  node_color : Int,
  next : Array[ActiveLane],
  parent_lane : Array[Int?],
  next_color : @ref.Ref[Int],
) -> Unit {
  for position, slot in slots {
    if !(slot is New) {
      continue
    }
    // First-parent continuity: a new first parent keeps the node lane and
    // its color (BRANCH.md sections 21, 24 and 30).
    let color_slot = if position == 0 {
      node_color
    } else {
      next_color.val = next_color.val + 1
      next_color.val - 1
    }
    parent_lane[position] = Some(next.length())
    next.push(
      { target_oid: commit.parents[position], color_slot },
    )
  }
}