// Unit tests for the `git grep -z` output parser.

test "parses_match_records" {
  let input = b"app.py\x003\x0010\x00def wait(timeout):\napp.py\x004\x009\x00    old: 10\n"
  let matches = @grep.parse(input).unwrap()
  assert_eq(matches.length(), 2)
  assert_eq(matches[0].path, "app.py")
  assert_eq(matches[0].line_number, 3)
  assert_eq(matches[0].column, 10)
  assert_eq(matches[0].text, "def wait(timeout):")
  assert_eq(matches[1].line_number, 4)
  assert_eq(matches[1].text, "    old: 10")
}

test "text_may_contain_colons" {
  let input = b"a:b.rs\x001\x002\x00key: value: timeout\n"
  let matches = @grep.parse(input).unwrap()
  assert_eq(matches[0].path, "a:b.rs")
  assert_eq(matches[0].text, "key: value: timeout")
}

test "next_path_keeps_its_newlines" {
  // GITILANTE_SEARCH_SPEC.md section 54: odd file names survive.
  let input = b"f\x001\x001\x00text\nwe\nird\x002\x001\x00more\n"
  let matches = @grep.parse(input).unwrap()
  assert_eq(matches.length(), 2)
  assert_eq(matches[1].path, "we\nird")
}

test "empty_input_is_an_empty_list" {
  assert_true(@grep.parse(b"").unwrap().is_empty())
}

test "malformed_records_report_an_error" {
  match @grep.parse(b"only-path\x001\n") {
    Err(_) => ()
    Ok(_) => fail("expected an error")
  }
}
