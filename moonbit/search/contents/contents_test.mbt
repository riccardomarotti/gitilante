// Unit tests for the Contents provider scan, mirroring the Rust inline
// tests (GITILANTE_SEARCH_SPEC.md sections 20, 34, 40, 65, 69).

///| Creates a scratch directory with a single file and returns its path.
async fn scratch_dir_with(name : String, content : Bytes) -> String raise {
  let dir = @fs.tmpdir(prefix="gitilante-contents-test")
  @fs.write_binary("\{dir}/\{name}", content)
  dir
}

fn contents(results : Array[@result.SearchResult]) -> Array[(String, Int, String)] raise {
  let rows = []
  for result in results {
    match result {
      Content(content) => rows.push((content.path, content.line_number, content.snippet))
      _ => fail("expected a content result")
    }
  }
  rows
}

async test "scans_untracked_files_with_line_numbers" {
  let dir = scratch_dir_with("a.txt", b"nothing\nneedle here\n")
  let results : Array[@result.SearchResult] = []
  @contents.scan_file(dir, "a.txt", @query.query_with_text("needle"), results)
  assert_eq(contents(results), [("a.txt", 2, "needle here")])
}

async test "skips_binary_files" {
  // GITILANTE_SEARCH_SPEC.md sections 20 and 65.
  let dir = scratch_dir_with("blob.bin", b"needle\x00needle")
  let results : Array[@result.SearchResult] = []
  @contents.scan_file(dir, "blob.bin", @query.query_with_text("needle"), results)
  assert_true(results.is_empty())
}

async test "short_queries_run_nothing" {
  // GITILANTE_SEARCH_SPEC.md section 34.
  let repo = @support.TestRepo::new()
  let backend = repo.repository()
  let results = @contents.search(@query.query_with_text("x"), backend, [])
  assert_true(results.is_empty())
}

async test "unicode_offsets_are_character_based" {
  let dir = scratch_dir_with("citt\u{e0}.txt", @utf8.encode("\u{1f600} citt\u{e0} citt\u{e0}\n"))
  let results : Array[@result.SearchResult] = []
  @contents.scan_file(dir, "citt\u{e0}.txt", @query.query_with_text("citt\u{e0}"), results)
  let content = match results[0] {
    Content(content) => content
    _ => fail("expected a content result")
  }
  assert_eq(content.match_ranges, [{ start: 2, end: 7 }, { start: 8, end: 13 }])
}

async test "searches_tracked_files_through_git_grep" {
  let repo = @support.TestRepo::new()
  repo.write("tracked.txt", b"first\nneedle here\n")
  repo.commit_all("initial")
  repo.write("tracked.txt", b"first\nneedle here\nneedle again\n")
  let backend = repo.repository()
  let results = @contents.search(@query.query_with_text("needle"), backend, [])
  let rows = contents(results)
  assert_eq(rows.length(), 2)
  assert_eq(rows[0], ("tracked.txt", 2, "needle here"))
  assert_eq(rows[1], ("tracked.txt", 3, "needle again"))
}