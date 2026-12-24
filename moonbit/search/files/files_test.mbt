// Unit tests for the Files provider, mirroring the Rust inline tests
// (GITILANTE_SEARCH_SPEC.md section 62 and section 14).

fn names(results : Array[@result.SearchResult]) -> Array[String] raise {
  let paths = []
  for result in results {
    match result {
      File(file) => paths.push(file.path)
      _ => fail("expected a file result")
    }
  }
  paths
}

test "fuzzy_query_prefers_basename_matches" {
  // GITILANTE_SEARCH_SPEC.md section 62.
  let all = [
    "src/git/history.rs",
    "src/ui/history.rs",
    "tests/history.rs",
    "src/git/status.rs",
  ]
  let results = @files.search(@query.query_with_text("hist rs"), all)
  assert_eq(
    names(results),
    ["src/git/history.rs", "src/ui/history.rs", "tests/history.rs"],
  )
}

test "ranking_prefers_basename_tiers" {
  // Exact basename first, then prefix, substring and path-only matches.
  let all = ["src/history.rs", "src/hist/main.c", "tests/history.rs"]
  let results = @files.search(@query.query_with_text("hist"), all)
  assert_eq(
    names(results),
    ["src/history.rs", "tests/history.rs", "src/hist/main.c"],
  )
}

test "smart_case_applies_to_files_too" {
  let all = ["src/History.rs", "src/history.rs"]
  // Lowercase query: smart case is insensitive, both match.
  assert_eq(
    names(@files.search(@query.query_with_text("history"), all)),
    ["src/History.rs", "src/history.rs"],
  )
  assert_eq(
    names(@files.search(@query.query_with_text("History"), all)),
    ["src/History.rs"],
  )
}

test "empty_query_returns_nothing" {
  assert_true(@files.search(@query.query_with_text(""), ["src/app.rs"]).is_empty())
  assert_true(@files.search(@query.query_with_text("   "), ["src/app.rs"]).is_empty())
}

test "every_token_must_match" {
  let all = ["src/git/history.rs", "src/main.rs"]
  assert_true(@files.search(@query.query_with_text("hist zz"), all).is_empty())
}