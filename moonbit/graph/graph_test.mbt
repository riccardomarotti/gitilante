// Unit tests for the commit-graph layout, mirroring the Rust inline tests
// (BRANCH.md section 58, cases A-H, and sections 48/59/7).

///| Builds a synthetic commit (the layout only needs the DAG).
fn commit(oid : String, parents : Array[String]) -> @mcommit.Commit {
  let c : @mcommit.Commit = {
    oid,
    parents,
    author_name: "Test",
    author_email: "test@example.com",
    author_time: 0L,
    subject: "commit \{oid}",
  }
  c
}

///| Builds a linear chain `c{n-1} -> ... -> c0 -> tail`.
fn chain(prefix : String, count : Int, tail : Array[String]) -> Array[@mcommit.Commit] {
  let commits = []
  for index in 0..<count {
    let parents = if index + 1 < count {
      ["\{prefix}\{index + 1}"]
    } else {
      tail.copy()
    }
    let c : @mcommit.Commit = {
      oid: "\{prefix}\{index}",
      parents,
      author_name: "Test",
      author_email: "test@example.com",
      author_time: 0L,
      subject: "commit \{prefix}\{index}",
    }
    commits.push(c)
  }
  commits
}

///| Collects the node-bottom lanes of a row's outgoing edges.
fn outgoing_bottoms(row : @graph.GraphRow) -> Array[Int] {
  let bottoms = []
  for edge in row.edges {
    match (edge.from, edge.to) {
      (Node, Bottom(bottom)) => bottoms.push(bottom)
      _ => ()
    }
  }
  bottoms
}

test "linear_history_stays_on_one_lane" {
  // Caso A (BRANCH.md section 58).
  let commits = [
    commit("A", ["B"]),
    commit("B", ["C"]),
    commit("C", []),
  ]
  let graph = @graph.layout_commits(commits)
  assert_eq(graph.max_lanes, 1)
  for row in graph.rows {
    assert_eq(row.node.lane, 0)
    assert_eq(row.lane_count, 1)
  }
  // No horizontal movement anywhere.
  for row in graph.rows {
    for edge in row.edges {
      let straight = match (edge.from, edge.to) {
        (Top(0), Node) => true
        (Node, Bottom(0)) => true
        (Top(0), Bottom(0)) => true
        _ => false
      }
      assert_true(straight)
    }
  }
}

test "simple_merge_splits_and_converges" {
  // Caso B (BRANCH.md section 58).
  let commits = [
    commit("A", ["B", "C"]),
    commit("B", ["D"]),
    commit("C", ["D"]),
    commit("D", []),
  ]
  let graph = @graph.layout_commits(commits)
  assert_eq(graph.rows[0].node.kind, Merge)
  assert_eq(graph.rows[0].node.lane, 0)
  assert_eq(graph.rows[0].lane_count, 2)
  // The merge opens one lane per parent.
  assert_eq(outgoing_bottoms(graph.rows[0]), [0, 1])
  // B keeps lane 0, C lives on lane 1.
  assert_eq(graph.rows[1].node.lane, 0)
  assert_eq(graph.rows[2].node.lane, 1)
  // C converges into D's lane instead of opening a third one.
  assert_eq(graph.rows[3].node.lane, 0)
  let expected_edge : @graph.GraphEdge = { from: Node, to: Bottom(0), color_slot: 0 }
  assert_true(graph.rows[2].edges.contains(expected_edge))
  assert_eq(graph.max_lanes, 2)
}

test "long_lived_branch_keeps_lane_and_color" {
  // Caso C (BRANCH.md section 58).
  let commits = [
    commit("A", ["B", "C"]),
    commit("B", ["D"]),
    commit("C", ["E"]),
    commit("D", ["F"]),
    commit("E", ["G"]),
    commit("F", ["H"]),
    commit("G", ["H"]),
    commit("H", []),
  ]
  let graph = @graph.layout_commits(commits)
  // Two lanes, each keeping its position and color across the branches.
  let lanes = graph.rows.map(row => row.node.lane)
  assert_eq(lanes, [0, 0, 1, 0, 1, 0, 1, 0])
  // Colors follow the lanes: the main line keeps slot 0, the branch slot 1.
  let colors = graph.rows.map(row => row.node.color_slot)
  assert_eq(colors, [0, 0, 1, 0, 1, 0, 1, 0])
  // G converges into the lane already waiting for H (opened by F).
  let expected_edge : @graph.GraphEdge = { from: Node, to: Bottom(0), color_slot: 0 }
  assert_true(graph.rows[6].edges.contains(expected_edge))
  assert_eq(graph.max_lanes, 2)
}

test "branch_tips_open_new_lanes_and_compact" {
  // Caso D (BRANCH.md section 58).
  let commits = [
    commit("A", ["B"]),
    commit("C", ["D"]),
    commit("B", []),
    commit("D", []),
  ]
  let graph = @graph.layout_commits(commits)
  assert_eq(graph.rows[0].node.lane, 0)
  // The second tip opens a new lane while the first is still open.
  assert_eq(graph.rows[1].node.lane, 1)
  assert_eq(graph.rows[1].lane_count, 2)
  // Once B ends, D compacts back to lane 0 (BRANCH.md section 27).
  assert_eq(graph.rows[3].node.lane, 0)
  assert_eq(
    graph.rows[3].edges,
    [{ from: Top(0), to: Node, color_slot: 1 }],
  )
  assert_eq(graph.max_lanes, 2)
}

test "an_expected_parent_opens_no_duplicate_lane" {
  // Caso E (BRANCH.md section 58).
  let commits = [
    commit("X", ["D"]),
    commit("M", ["B", "D"]),
    commit("B", ["D"]),
    commit("D", []),
  ]
  let graph = @graph.layout_commits(commits)
  // M connects to the lane already waiting for D and only B opens a lane.
  assert_eq(graph.rows[1].node.lane, 1)
  assert_eq(graph.rows[1].lane_count, 2)
  let expected_edge : @graph.GraphEdge = { from: Node, to: Bottom(0), color_slot: 0 }
  assert_true(graph.rows[1].edges.contains(expected_edge))
  assert_eq(graph.rows[3].node.lane, 0)
}

test "root_commit_ends_the_lane" {
  // Caso F (BRANCH.md section 58).
  let graph = @graph.layout_commits([commit("R", [])])
  assert_eq(graph.rows[0].node.lane, 0)
  assert_eq(graph.rows[0].lane_count, 1)
  assert_true(graph.rows[0].edges.is_empty())
}

test "disconnected_histories_do_not_panic" {
  // Caso G (BRANCH.md section 58).
  let commits = [
    commit("A", ["B"]),
    commit("C", ["D"]),
    commit("B", []),
    commit("D", []),
  ]
  let graph = @graph.layout_commits(commits)
  assert_eq(graph.rows.length(), 4)
  for row in graph.rows {
    assert_true(row.node.lane < row.lane_count)
  }
}

test "octopus_merge_opens_one_lane_per_new_parent" {
  // Caso H (BRANCH.md section 58): each parent keeps its lane open on a
  // continuation, so the three lines are visible at the same time.
  let commits = [
    commit("M", ["B", "C", "D"]),
    commit("B", ["B2"]),
    commit("C", ["C2"]),
    commit("D", ["D2"]),
    commit("B2", []),
    commit("C2", []),
    commit("D2", []),
  ]
  let graph = @graph.layout_commits(commits)
  assert_eq(graph.rows[0].node.kind, Merge)
  assert_eq(graph.rows[0].lane_count, 3)
  assert_eq(outgoing_bottoms(graph.rows[0]), [0, 1, 2])
  let lanes = graph.rows[1:4].map(row => row.node.lane)
  assert_eq(lanes, [0, 1, 2])
}

test "layout_is_stable_when_more_commits_are_loaded" {
  // BRANCH.md sections 48 and 59: loading the next page must not move the
  // rows already laid out.
  let commits = [commit("T", ["A0", "B0"]), ..chain("A", 10, []), ..chain("B", 5, [])]
  assert_eq(commits.length(), 16)
  let full = @graph.layout_commits(commits)
  let first_page = @graph.layout_commits(slice(commits, 7))
  assert_eq(first_page.rows, slice_rows(full.rows, 7))
  let second_page = @graph.layout_commits(slice(commits, 12))
  assert_eq(second_page.rows, slice_rows(full.rows, 12))
}

test "empty_history_has_no_rows" {
  // BRANCH.md section 7.
  let graph = @graph.layout_commits([])
  assert_true(graph.rows.is_empty())
  assert_eq(graph.max_lanes, 0)
}
///| The first `count` elements of an array, as a fresh array.
fn[T] slice(items : Array[T], count : Int) -> Array[T] {
  let result = []
  for index in 0..<count {
    result.push(items[index])
  }
  result
}

///| The first `count` rows, as a fresh array.
fn slice_rows(rows : Array[@graph.GraphRow], count : Int) -> Array[@graph.GraphRow] {
  slice(rows, count)
}
