// Unit tests for the search query model (mirrors the Rust inline tests).

test "smart_case_follows_the_query" {
  let query = @query.query_with_text("timeout")
  assert_false(query.is_case_sensitive())
  let query = @query.query_with_text("Timeout")
  assert_true(query.is_case_sensitive())
}

test "case_mode_overrides_smart_case" {
  let query = @query.query_with_text("Timeout")
  query.case_mode = @query.Insensitive
  assert_false(query.is_case_sensitive())
  let query = @query.query_with_text("timeout")
  query.case_mode = @query.Sensitive
  assert_true(query.is_case_sensitive())
}

test "empty_query_is_empty" {
  assert_true(@query.query_with_text("").is_empty())
  assert_false(@query.query_with_text("x").is_empty())
}
