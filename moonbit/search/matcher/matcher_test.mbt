// Unit tests for the shared matcher, mirroring the Rust inline tests
// (GITILANTE_SEARCH_SPEC.md sections 8, 40 and 49).

test "regex_matches_keep_character_offsets" {
  let found = @matcher.find_matches_regex("citt\u{e0} 42, caf\u{e9} 7", "[0-9]+", true).unwrap()
  assert_eq(found, [(6, 8), (15, 16)])
  let found = @matcher.find_matches_regex("\u{1f600} value = 42", "value = [0-9]+", true).unwrap()
  assert_eq(found, [(2, 12)])
}

test "invalid_regex_reports_an_error" {
  assert_true(@matcher.find_matches_regex("text", "[invalid(", true) is Err(_))
  assert_true(@matcher.find_matches_regex("text", "(unclosed", true) is Err(_))
}

test "regex_respects_the_case_mode" {
  let found = @matcher.find_matches_regex("Value value", "value", false).unwrap()
  assert_eq(found, [(0, 5), (6, 11)])
  let found = @matcher.find_matches_regex("Value value", "value", true).unwrap()
  assert_eq(found, [(6, 11)])
}

test "finds_plain_matches" {
  assert_eq(@matcher.find_matches("ab abc ab", "ab", true), [(0, 2), (3, 5), (7, 9)])
  assert_true(@matcher.find_matches("abc", "abcd", true).is_empty())
  assert_true(@matcher.find_matches("abc", "", true).is_empty())
}

test "matches_do_not_overlap" {
  assert_eq(@matcher.find_matches("aaaa", "aa", true), [(0, 2), (2, 4)])
}

test "smart_case_follows_the_query" {
  assert_false(@query.is_case_sensitive_text("timeout"))
  assert_true(@query.is_case_sensitive_text("Timeout"))
  assert_eq(
    @matcher.find_matches("Timeout timeout TIMEOUT", "timeout", false),
    [(0, 7), (8, 15), (16, 23)],
  )
  assert_eq(@matcher.find_matches("Timeout timeout", "Timeout", true), [(0, 7)])
}

test "offsets_are_character_based" {
  // GITILANTE_SEARCH_SPEC.md section 40: città, café, 日本語, 😀.
  assert_eq(@matcher.find_matches("citt\u{e0} citt\u{e0}", "citt\u{e0}", true), [(0, 5), (6, 11)])
  assert_eq(@matcher.find_matches("caf\u{e9} caf\u{e9}", "caf\u{e9}", true), [(0, 4), (5, 9)])
  assert_eq(@matcher.find_matches("\u{65e5}\u{672c}\u{8a9e}\u{306e}\u{30c6}\u{30ad}\u{30b9}\u{30c8}", "\u{65e5}\u{672c}\u{8a9e}", true), [(0, 3)])
  assert_eq(@matcher.find_matches("\u{1f600}\u{1f600}", "\u{1f600}", true), [(0, 1), (1, 2)])
}

test "insensitive_matching_spans_lines" {
  let text = "first line\nsecond line\nfirst again"
  assert_eq(@matcher.find_matches(text, "first", false), [(0, 5), (23, 28)])
}

test "rust_style_shorthands_are_translated" {
  // The core regex engine has POSIX classes, not \d and \w.
  let found = @matcher.find_matches_regex("port 8080 and 42", "\\d+", true).unwrap()
  assert_eq(found, [(5, 9), (14, 16)])
  let found = @matcher.find_matches_regex("abc def", "\\w+", true).unwrap()
  assert_eq(found, [(0, 3), (4, 7)])
  let found = @matcher.find_matches_regex("a  b", "\\s+", true).unwrap()
  assert_eq(found, [(1, 3)])
}

test "text_helpers_respect_case" {
  assert_true(@matcher.text_equals("Main", "main", false))
  assert_false(@matcher.text_equals("Main", "main", true))
  assert_true(@matcher.text_starts_with("refs/heads/main", "REFS/", false))
  assert_false(@matcher.text_starts_with("refs/heads/main", "REFS/", true))
  assert_true(@matcher.text_contains("Hello World", "world", false))
  assert_false(@matcher.text_contains("Hello World", "world", true))
}

test "validate_accepts_plain_and_valid_regex_and_rejects_bad_regex" {
  let plain = @query.query_with_text("[some")
  assert_true(@matcher.validate(plain) is Ok(_))
  let regex_query = @query.query_with_text("[invalid(")
  regex_query.regex = true
  assert_true(@matcher.validate(regex_query) is Err(_))
  let valid = @query.query_with_text("[a-z]+")
  valid.regex = true
  assert_true(@matcher.validate(valid) is Ok(_))
}