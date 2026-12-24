// Unit tests for the Changes provider, mirroring the Rust inline tests
// (GITILANTE_SEARCH_SPEC.md sections 59-61, 40 and 69).

fn line(kind : @mdiff.DiffLineKind, text : String) -> @mdiff.DiffLine {
  { kind, content: @utf8.encode(text), intraline: [] }
}

fn file(path : String, lines : Array[@mdiff.DiffLine]) -> @mdiff.FileDiff {
  let result : @mdiff.FileDiff = {
    header: @utf8.encode("diff --git a/\{path} b/\{path}"),
    metadata: [],
    old_path: Some(path),
    new_path: Some(path),
    status: @mdiff.Modified,
    binary: false,
    hunks: [
      {
        old_start: 1,
        old_count: 2,
        new_start: 1,
        new_count: 2,
        header: b"@@ -1,2 +1,2 @@",
        lines,
      },
    ],
  }
  result
}

fn sample_diff() -> @mdiff.Diff {
  // GITILANTE_SEARCH_SPEC.md section 59:
  //   context timeout / -old_timeout = 10 / +new_timeout = 30
  let diff : @mdiff.Diff = {
    files: [
      file(
        "src/config/timeout.rs",
        [
          line(@mdiff.Context, "context timeout\n"),
          line(@mdiff.Deletion, "old_timeout = 10\n"),
          line(@mdiff.Addition, "new_timeout = 30\n"),
        ],
      ),
    ],
  }
  diff
}

fn query(text : String, filter : @query.ChangeFilter) -> @query.SearchQuery {
  let q = @query.query_with_text(text)
  q.change_filter = filter
  q
}

test "finds_only_changed_lines" {
  // GITILANTE_SEARCH_SPEC.md sections 59-60.
  let results = @changes.search(
    query("timeout", @query.AddedAndRemoved),
    sample_diff(),
    sample_diff(),
  )
  assert_eq(results.length(), 4)
  for result in results {
    match result {
      Change(change) => assert_true(change.kind != @mdiff.Context)
      _ => fail("expected a change result")
    }
  }
  let results = @changes.search(query("timeout", @query.AddedOnly), sample_diff(), sample_diff())
  assert_eq(results.length(), 2)
  for result in results {
    match result {
      Change(change) => {
        assert_eq(change.kind, @mdiff.Addition)
        assert_eq(change.snippet, "new_timeout = 30\n")
      }
      _ => fail("expected a change result")
    }
  }
  let results = @changes.search(
    query("timeout", @query.RemovedOnly),
    sample_diff(),
    sample_diff(),
  )
  assert_eq(results.length(), 2)
  for result in results {
    match result {
      Change(change) => assert_eq(change.kind, @mdiff.Deletion)
      _ => fail("expected a change result")
    }
  }
}

test "context_lines_are_never_returned" {
  // The context line contains "timeout" but must not match (section 9).
  let results = @changes.search(
    query("context", @query.AddedAndRemoved),
    sample_diff(),
    sample_diff(),
  )
  assert_true(results.is_empty())
}

test "staged_and_unstaged_are_distinguished" {
  // GITILANTE_SEARCH_SPEC.md section 61.
  let empty : @mdiff.Diff = @mdiff.Diff::Diff()
  let results = @changes.search(
    query("new_timeout", @query.AddedAndRemoved),
    sample_diff(),
    empty,
  )
  assert_eq(results.length(), 1)
  match results[0] {
    Change(change) => {
      assert_eq(change.side, @mdiff.Unstaged)
      assert_eq(change.hunk_index, 0)
      assert_eq(change.line_index, 2)
      assert_eq(change.match_ranges, [{ start: 0, end: 11 }])
    }
    _ => fail("expected a change result")
  }
}

test "unicode_offsets_are_character_based" {
  // GITILANTE_SEARCH_SPEC.md sections 40 and 69.
  let diff : @mdiff.Diff = {
    files: [file("citt\u{e0}.txt", [line(@mdiff.Addition, "citt\u{e0} citt\u{e0}\n")])],
  }
  let results = @changes.search(
    query("citt\u{e0}", @query.AddedAndRemoved),
    diff,
    diff,
  )
  match results[0] {
    Change(change) =>
      assert_eq(change.match_ranges, [{ start: 0, end: 5 }, { start: 6, end: 11 }])
    _ => fail("expected a change result")
  }
}