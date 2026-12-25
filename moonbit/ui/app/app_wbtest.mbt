// White-box tests for the pure UI helpers, ported from the Rust inline
// tests in src/ui/main_window.rs and src/ui/diff_view.rs.

fn test_line(kind : @mdiff.DiffLineKind, content : Bytes) -> @mdiff.DiffLine {
  { kind, content, intraline: [] }
}

fn test_file(path : String, starts : Array[Int]) -> @mdiff.FileDiff {
  let hunks = []
  for start in starts {
    let hunk : @mdiff.Hunk = {
      old_start: start,
      old_count: 2,
      new_start: start,
      new_count: 3,
      header: @utf8.encode("@@ -\{start},2 +\{start},3 @@"),
      lines: [test_line(@mdiff.Addition, b"change\n"), test_line(@mdiff.Deletion, b"old\n")],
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

test "selected_line_range_matches_the_reference" {
  let hunk : @mdiff.Hunk = {
    old_start: 1,
    old_count: 2,
    new_start: 1,
    new_count: 2,
    header: b"@@ -1,2 +1,2 @@",
    lines: [
      test_line(@mdiff.Context, b"text"),
      test_line(@mdiff.Deletion, b"text"),
      test_line(@mdiff.Addition, b"text"),
      test_line(@mdiff.Context, b"text"),
    ],
  }
  assert_eq(selected_line_range(hunk, 0, 2, 0), [1])
  assert_eq(selected_line_range(hunk, 1, 2, 1), [1, 2])
  assert_true(selected_line_range(hunk, 0, 1, 0).is_empty())
}

test "global_changed_line_maps_to_its_split_child_and_local_line" {
  let file = test_file("file.rs", [1])
  let original = file.hunks[0]
  // Build a splittable hunk: two change blocks separated by context.
  let splittable : @mdiff.FileDiff = {
    header: file.header,
    metadata: [],
    old_path: file.old_path,
    new_path: file.new_path,
    status: file.status,
    binary: false,
    hunks: [
      {
        old_start: 1,
        old_count: 6,
        new_start: 1,
        new_count: 6,
        header: b"@@ -1,6 +1,6 @@",
        lines: [
          test_line(@mdiff.Context, b"a\n"),
          test_line(@mdiff.Deletion, b"old A\n"),
          test_line(@mdiff.Addition, b"new A\n"),
          test_line(@mdiff.Context, b"between\n"),
          test_line(@mdiff.Deletion, b"old B\n"),
          test_line(@mdiff.Addition, b"new B\n"),
          test_line(@mdiff.Context, b"after\n"),
        ],
      },
    ],
  }
  ignore(original)
  let hunk = splittable.hunks[0]
  let origin = @folding.HunkFoldKey::from_hunk(splittable, hunk)
  let split_keys : @hashset.HashSet[@folding.HunkFoldKey] = @hashset.HashSet([])
  split_keys.insert(origin)
  let mapped = map_source_line(splittable, hunk, 5, split_keys).unwrap()
  let parts = @hunk_split.split(splittable, hunk).unwrap()
  assert_eq(mapped.0, @folding.HunkFoldKey::from_hunk(splittable, hunk))
  assert_eq(mapped.1, @folding.HunkFoldKey::from_hunk(splittable, parts[1].hunk))
  assert_eq(mapped.2, 2)
}

test "presented_diff_exposes_children_but_retains_original_for_pruning" {
  let splittable : @mdiff.FileDiff = {
    header: b"diff --git a/file.rs b/file.rs",
    metadata: [],
    old_path: Some("file.rs"),
    new_path: Some("file.rs"),
    status: @mdiff.Modified,
    binary: false,
    hunks: [
      {
        old_start: 1,
        old_count: 6,
        new_start: 1,
        new_count: 6,
        header: b"@@ -1,6 +1,6 @@",
        lines: [
          test_line(@mdiff.Context, b"before\n"),
          test_line(@mdiff.Deletion, b"old A\n"),
          test_line(@mdiff.Addition, b"new A\n"),
          test_line(@mdiff.Context, b"between\n"),
          test_line(@mdiff.Deletion, b"old B\n"),
          test_line(@mdiff.Addition, b"new B\n"),
          test_line(@mdiff.Context, b"after\n"),
        ],
      },
    ],
  }
  let raw : @mdiff.Diff = { files: [splittable] }
  let origin = @folding.HunkFoldKey::from_hunk(splittable, splittable.hunks[0])
  let split_keys : @hashset.HashSet[@folding.HunkFoldKey] = @hashset.HashSet([])
  split_keys.insert(origin)
  let presented = diff_with_split_parts(raw, split_keys, false)
  let fold_live = diff_with_split_parts(raw, split_keys, true)
  assert_eq(presented.files[0].hunks.length(), 2)
  assert_eq(fold_live.files[0].hunks.length(), 3)
  assert_eq(raw.files[0].hunks.length(), 1)
}

test "first_selection_prefers_unstaged_then_staged_then_untracked" {
  let status = @mstatus.Status::Status()
  assert_eq(first_selection(status), None)
  status.entries.push(
    {
      path: "u.txt",
      orig_path: None,
      kind: @mstatus.Untracked,
    },
  )
  assert_eq(first_selection(status), Some(UntrackedSel("u.txt")))
  status.entries.push(
    {
      path: "s.txt",
      orig_path: None,
      kind: @mstatus.Tracked(index=@mstatus.Modified, worktree=@mstatus.Unmodified),
    },
  )
  assert_eq(first_selection(status), Some(StagedSel("s.txt")))
  status.entries.push(
    {
      path: "w.txt",
      orig_path: None,
      kind: @mstatus.Tracked(index=@mstatus.Unmodified, worktree=@mstatus.Modified),
    },
  )
  assert_eq(first_selection(status), Some(UnstagedSel("w.txt")))
}

test "selection_exists_checks_the_matching_section" {
  let status = @mstatus.Status::Status()
  status.entries.push(
    {
      path: "s.txt",
      orig_path: None,
      kind: @mstatus.Tracked(index=@mstatus.Modified, worktree=@mstatus.Unmodified),
    },
  )
  assert_true(selection_exists(status, StagedSel("s.txt")))
  assert_false(selection_exists(status, UnstagedSel("s.txt")))
  assert_true(selection_exists(status, CommitSel("abc")))
  assert_true(selection_exists(status, FilePreviewSel("any", None)))
}

test "staged_rename_seed_resolution_is_shared" {
  let status = @mstatus.Status::Status()
  status.entries.push(
    {
      path: "src/new.rs",
      orig_path: Some("src/old.rs"),
      kind: @mstatus.Tracked(index=@mstatus.Renamed, worktree=@mstatus.Unmodified),
    },
  )
  assert_eq(seed_path_for(status, "src/new.rs"), "src/old.rs")
  assert_eq(seed_path_for(status, "src/other.rs"), "src/other.rs")
}

test "subtitle_shows_short_path_and_branch" {
  let status = @mstatus.Status::Status()
  status.branch.head = @mstatus.Branch("main")
  let subtitle = subtitle_text("/tmp/project", status)
  assert_true(subtitle.contains("\u{2014} main"))
  let detached = @mstatus.Status::Status()
  detached.branch.head = @mstatus.Detached
  assert_true(subtitle_text("/tmp/project", detached).contains("(detached)"))
}

test "pad_start_and_markup_escape" {
  assert_eq(pad_start("7", 3), "  7")
  assert_eq(pad_start("123", 2), "123")
  assert_eq(markup_escape("a<b & \"c\""), "a&lt;b &amp; &quot;c&quot;")
  assert_eq(trim_end_newlines("line\r\n"), "line")
}

test "marked_snippet_highlights_match_ranges" {
  let ranges : Array[@result.MatchRange] = [{ start: 0, end: 4 }]
  let snippet = marked_snippet("line here\n", ranges)
  assert_true(snippet.contains("<span background="))
  assert_true(snippet.contains(">line</span>"))
  assert_true(snippet.contains(" here"))
  let plain = marked_snippet("no match\n", [])
  assert_false(plain.contains("<span"))
}

test "conflict_counter_and_status_texts" {
  assert_eq(conflict_counter_text(3, 1), "3 conflicts \u{b7} 1 resolved")
  assert_eq(conflict_status_text(1, false), "\u{25cb} Conflict 2 \u{2014} unresolved")
  assert_eq(conflict_status_text(0, true), "\u{2713} Conflict 1 \u{2014} resolved")
}
