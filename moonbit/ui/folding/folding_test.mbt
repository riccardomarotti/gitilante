// Unit tests for the diff folding state, mirroring the Rust inline tests
// (GITILANTE_DIFF_FOLDING_SPEC.md sections 44-51).

fn line(kind : @mdiff.DiffLineKind) -> @mdiff.DiffLine {
  { kind, content: b"change\n", intraline: [] }
}

fn make_file(path : String, starts : Array[Int]) -> @mdiff.FileDiff {
  let hunks = []
  for start in starts {
    let hunk : @mdiff.Hunk = {
      old_start: start,
      old_count: 2,
      new_start: start,
      new_count: 3,
      header: @utf8.encode("@@ -\{start},2 +\{start},3 @@"),
      lines: [line(@mdiff.Addition), line(@mdiff.Deletion)],
    }
    hunks.push(hunk)
  }
  let result : @mdiff.FileDiff = {
    header: @utf8.encode("diff --git a/\{path} b/\{path}"),
    metadata: [],
    old_path: Some(path),
    new_path: Some(path),
    status: @mdiff.Modified,
    binary: false,
    hunks,
  }
  result
}

fn sample() -> @mdiff.Diff {
  let diff : @mdiff.Diff = {
    files: [make_file("a.rs", [10, 40]), make_file("b.rs", [5])],
  }
  diff
}

test "toggles_files_and_hunks_independently" {
  // GITILANTE_DIFF_FOLDING_SPEC.md section 47.
  let diff = sample()
  let state = @folding.DiffFoldState::DiffFoldState()
  let file_key = @folding.FileFoldKey::from_file(diff.files[0])
  let hunk_key = @folding.HunkFoldKey::from_hunk(diff.files[0], diff.files[0].hunks[0])
  state.toggle_file(file_key)
  state.toggle_hunk(hunk_key)
  assert_true(state.is_file_collapsed(file_key))
  assert_true(state.is_hunk_collapsed(hunk_key))
  assert_false(state.is_file_collapsed(@folding.FileFoldKey::from_file(diff.files[1])))
  state.toggle_file(file_key)
  assert_false(state.is_file_collapsed(file_key))
  // states stay independent
  assert_true(state.is_hunk_collapsed(hunk_key))
}

test "collapsing_a_file_preserves_the_children" {
  // GITILANTE_DIFF_FOLDING_SPEC.md sections 4 and 48.
  let diff = sample()
  let state = @folding.DiffFoldState::DiffFoldState()
  let first = @folding.HunkFoldKey::from_hunk(diff.files[0], diff.files[0].hunks[0])
  let second = @folding.HunkFoldKey::from_hunk(diff.files[0], diff.files[0].hunks[1])
  state.toggle_hunk(first)
  let file_key = @folding.FileFoldKey::from_file(diff.files[0])
  state.toggle_file(file_key)
  state.toggle_file(file_key)
  assert_true(state.is_hunk_collapsed(first)) // hunk 1 stays collapsed
  assert_false(state.is_hunk_collapsed(second)) // hunk 2 stays expanded
}

test "global_actions_touch_only_their_level" {
  // GITILANTE_DIFF_FOLDING_SPEC.md section 22.
  let diff = sample()
  let state = @folding.DiffFoldState::DiffFoldState()
  let hunk = @folding.HunkFoldKey::from_hunk(diff.files[0], diff.files[0].hunks[0])
  state.toggle_hunk(hunk)
  state.collapse_all_files(diff)
  assert_true(state.is_file_collapsed(@folding.FileFoldKey::from_file(diff.files[0])))
  assert_true(state.is_file_collapsed(@folding.FileFoldKey::from_file(diff.files[1])))
  assert_true(state.is_hunk_collapsed(hunk)) // hunk states unchanged
  state.collapse_all_hunks(diff)
  assert_true(state.is_file_collapsed(@folding.FileFoldKey::from_file(diff.files[0])))
  state.expand_all_files(diff)
  assert_false(state.is_file_collapsed(@folding.FileFoldKey::from_file(diff.files[0])))
  assert_true(state.is_hunk_collapsed(hunk)) // hunk states unchanged
}

test "keys_survive_a_refresh_and_new_hunks_default_to_expanded" {
  // GITILANTE_DIFF_FOLDING_SPEC.md section 49.
  let diff = sample()
  let state = @folding.DiffFoldState::DiffFoldState()
  let hunk = @folding.HunkFoldKey::from_hunk(diff.files[0], diff.files[0].hunks[1])
  state.toggle_hunk(hunk)
  // The same diff regenerated produces the same keys.
  let refreshed = sample()
  assert_true(
    state.is_hunk_collapsed(
      @folding.HunkFoldKey::from_hunk(refreshed.files[0], refreshed.files[0].hunks[1]),
    ),
  )
  // A changed hunk is a new key: expanded by default.
  let changed : @mdiff.Diff = {
    files: [make_file("a.rs", [10, 100]), make_file("b.rs", [5])],
  }
  state.prune(changed)
  assert_false(
    state.is_hunk_collapsed(
      @folding.HunkFoldKey::from_hunk(changed.files[0], changed.files[0].hunks[1]),
    ),
  )
}

test "prune_forgets_dead_keys" {
  // GITILANTE_DIFF_FOLDING_SPEC.md section 46.
  let diff = sample()
  let state = @folding.DiffFoldState::DiffFoldState()
  state.collapse_all_files(diff)
  state.collapse_all_hunks(diff)
  let smaller : @mdiff.Diff = { files: [make_file("a.rs", [10])] }
  state.prune(smaller)
  assert_true(state.is_file_collapsed(@folding.FileFoldKey::from_file(smaller.files[0])))
  assert_eq(state.collapsed_file_count(), 1)
  assert_eq(state.collapsed_hunk_count(), 1)
}

test "reveal_hunk_expands_its_parents" {
  // GITILANTE_DIFF_FOLDING_SPEC.md section 51.
  let diff = sample()
  let state = @folding.DiffFoldState::DiffFoldState()
  state.collapse_all_files(diff)
  state.collapse_all_hunks(diff)
  state.reveal_hunk(diff.files[0], diff.files[0].hunks[1])
  assert_false(state.is_file_collapsed(@folding.FileFoldKey::from_file(diff.files[0])))
  assert_false(
    state.is_hunk_collapsed(
      @folding.HunkFoldKey::from_hunk(diff.files[0], diff.files[0].hunks[1]),
    ),
  )
  assert_true(
    state.is_hunk_collapsed(
      @folding.HunkFoldKey::from_hunk(diff.files[0], diff.files[0].hunks[0]),
    ),
  )
}